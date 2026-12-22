// SPDX-License-Identifier: GPL-3.0-or-later
#include <windows.h>

#include <wincrypt.h>

#include <fstream>
#include <iostream>
#include <thread>

#include "backup.h"
#include "dictionary.h"
#include "service.h"
#include "updater.h"
using namespace zw;
int main(int argc, char** argv) {
  if(argc==2 && std::string(argv[1])=="--lifetime-fixture"){Sleep(30000);return 0;}
  int checks = 0;
  auto check = [&](bool ok, const char* label) {
    if (!ok) throw std::runtime_error(label);
    checks++;
  };
  auto rejects = [&](auto fn, const char* label) {
    bool rejected = false;
    try {
      fn();
    } catch (...) {
      rejected = true;
    }
    check(rejected, label);
  };
  auto dir =
      fs::temp_directory_path() / wide("orangecell-native-test-" + uniqueId());
  try {
    Store store(dir);
    auto c = store.load();
    check(c["policies"].size() == 3, "Default policies");
    check(c["beforeLength"] == 50 && c["afterLength"] == 0 &&
              c["contextEnabled"] == true,
          "Context defaults");
    store.save(c);
    check(store.load() == c, "Configuration round trip");
    check(compareVersions("1.14.10", "1.14.9") > 0 && compareVersions("1.14.2", "1.14.2") == 0 &&
              compareVersions("1.9.0", "1.14.0") < 0,
          "Version comparison is numeric");
    {
      const std::string a(64, 'a'), b(64, 'b'), z(64, 'c');
      const std::string sums = a + "  OrangeCell-Windows-1.14.2-Setup-x86-arm64.exe\r\n" +
                               z + "  OrangeCell-1.12.2-arm64-v8a-demo.apk\n" +
                               b + "  OrangeCell-Windows-1.14.10-Setup-x86-arm64.exe\n";
      auto u = parseUpdate(sums, "1.14.2");
      check(u.newer && u.version == "1.14.10" && u.sha256 == b &&
                u.url == "https://raw.githubusercontent.com/ninmiao/"
                         "OrangeBrain-Input-AI-Assistance/main/dist/"
                         "OrangeCell-Windows-1.14.10-Setup-x86-arm64.exe",
            "Newest Windows installer chosen from SHA256SUMS");
      check(!parseUpdate(sums, "1.14.10").newer && !parseUpdate(sums, "2.0.0").newer,
            "No update when current is newest");
      rejects([&] { parseUpdate(z + "  OrangeCell-1.12.2-arm64-v8a-demo.apk\n", "1.0.0"); },
              "Missing Windows installer rejected");
      rejects([&] { downloadUpdate({"9.9.9", "x.exe", a, "https://example.com/x.exe", true}, {}, nullptr); },
              "Update from another host rejected");
    }
    if (GetEnvironmentVariableW(L"ORANGECELL_LIVE_UPDATE_TEST", nullptr, 0)) {
      // Network test, off by default: pretends to be 1.0.0 and downloads the real installer.
      auto u = checkUpdate("1.0.0", nullptr);
      uint64_t seen = 0;
      auto file = downloadUpdate(u, [&](uint64_t n) { seen = n; }, nullptr);
      check(u.newer && fs::exists(file) && sha256(file) == u.sha256 && seen > 0,
            "Live update downloaded and verified");
      check(downloadUpdate(u, {}, nullptr) == file, "Verified update reused");
      std::cout << "live update " << u.version << " -> " << utf8(file.wstring()) << "\n";
    }
    auto source = c;
    source.erase("settingsRevision");
    source["policies"].erase(2);
    source["candidateCount"] = 5;
    source["completion"] = true;
    auto migrated = normalizeConfiguration(source);
    for (bool force : {false,true}) {
      for (bool assistant : {false,true}) {
        auto legacy=c;
        legacy["forceAi"]=force;
        legacy["enabled"]=true;
        legacy["assistantEnabled"]=assistant;
        auto normalized=normalizeConfiguration(legacy);
        check(!normalized.contains("forceAi") && normalized["enabled"]==true &&
              normalized["assistantEnabled"]==assistant, "Merge legacy trigger policies, preserve roles");
      }
    }
    check(migrated["policies"].size() == 3 && migrated["candidateCount"] == 1 &&
              !migrated["completion"].get<bool>(),
          "Legacy migration");
    auto legacyModes=c;
    legacyModes["settingsRevision"]=2;
    legacyModes["assistantEnabled"]=true;
    check(normalizeConfiguration(legacyModes)["assistantEnabled"]==false,
          "Legacy disabled AI stays off automatically");
    legacyModes["enabled"]=true;
    check(normalizeConfiguration(legacyModes)["assistantEnabled"]==true,
          "Legacy enabled assistant stays enabled");
    for (auto pair : {std::pair<const char*, int>{"timeoutMs", 0},
                      {"beforeLength", 501},
                      {"outputTokenBudget", 0},
                      {"afterLength", -1}}) {
      auto bad = c;
      bad[pair.first] = pair.second;
      rejects([&] { validateConfiguration(bad); }, "Invalid settings rejected");
    }
    check(origin("https://API.OPENAI.COM/v1/responses") ==
              "https://api.openai.com:443",
          "Canonical origin");
    for (auto endpoint : {"http://api.openai.com/v1/responses",
                          "https://key@api.openai.com/v1/responses",
                          "https://api.openai.com/v1/responses?x=1",
                          "https://api.openai.com/v1/responses#fragment"})
      rejects([&] { origin(endpoint); }, "Unsafe endpoint rejected");
    store.saveKey("openai", "fixture-secret", OPENAI);
    check(store.key("openai", OPENAI) == "fixture-secret", "DPAPI round trip");
    check(readFile(dir / L"credential-openai.bin").find("fixture-secret") ==
              std::string::npos,
          "Credential encrypted at rest");
    rejects([&] { store.key("openai", OPENROUTER); },
            "Credential origin binding");
    rejects([&] { store.saveKey("../other", "secret", OPENAI); },
            "Credential path bounded");
    rejects([&] { store.saveKey("openai", "bad\r\nkey", OPENAI); },
            "Header injection rejected");
    std::string legacy =
        J{{"origin", origin(OPENROUTER)}, {"key", "old-jna-dpapi"}}.dump();
    DATA_BLOB in{DWORD(legacy.size()), reinterpret_cast<BYTE*>(legacy.data())},
        out{};
    check(
        CryptProtectData(&in, nullptr, nullptr, nullptr, nullptr, 0, &out) != 0,
        "Legacy DPAPI fixture");
    atomicWrite(dir / L"credential-openrouter.bin",
                std::string(reinterpret_cast<char*>(out.pbData), out.cbData));
    LocalFree(out.pbData);
    check(store.key("openrouter", OPENROUTER) == "old-jna-dpapi",
          "Existing JVM credential format");
    if (argc > 1) {
      // The same files are read on Android and iOS. The password's é is typed as e + an accent here.
      const auto fixtures = fs::absolute(argv[1]).parent_path().parent_path() / L"backup";
      const std::string password = u8"橘脑 Cafe\u0301 123";
      const auto sealed = readFile(fixtures / L"encrypted.ocbackup"), plain = readFile(fixtures / L"plain.ocbackup");
      check(backupEncrypted(sealed) && !backupEncrypted(plain), "Backup mode");
      const auto opened = readBackup(sealed, password), open = readBackup(plain, "");
      check(opened.files == open.files && opened.files.size() == 2 && opened.created == 1766000000 &&
                opened.files.at("personal.tsv").find(u8"text\tzongguo\t中国\t2\t1766000000") != std::string::npos,
            "Shared backup fixtures");
      check(readBackup(writeBackup(opened, u8"橘脑 Café 123", 1000), password).files == opened.files, "Backup round trip");
      rejects([&] { readBackup(sealed, "wrong password"); }, "Wrong backup password");
      rejects([&] { readBackup(sealed, ""); }, "Missing backup password");
      for (size_t at : {size_t(8), size_t(20), size_t(50), sealed.size() - 1}) {
        auto changed = sealed;
        changed[at] ^= 1;
        rejects([&] { readBackup(changed, password); }, "Tampered backup");
      }
      rejects([&] { readBackup(sealed.substr(0, 45), password); }, "Truncated backup");
      auto unsafe = open;
      unsafe.files["../settings.json"] = "x";
      check(readBackup(writeBackup(unsafe, ""), "").files == open.files, "Only dictionaries leave a backup");

      std::vector<std::string> commands;
      std::map<std::string, std::string> imported;
      DWORD answer = 0;
      Backups backups(store, dir / L"documents", [&](const std::vector<std::wstring>& a) {
        commands.push_back(utf8(a[1]));
        if (a[1] == L"export")
          for (auto& file : open.files) atomicWrite(fs::path(a[2]) / wide(file.first), file.second);
        if (a[1] == L"import")
          for (auto& file : fs::directory_iterator(a[2])) imported[file.path().filename().u8string()] = readFile(file.path());
        return answer;
      });
      auto model = [&](bool learning, bool asked, bool encrypts) {
        auto config = store.load();
        config["learning"] = learning;
        config["learningAsked"] = asked;
        config["encryptBackup"] = encrypts;
        store.save(config);
      };
      auto adopted = [&](bool learning, bool asked) {
        backups.adoptOldSettings();
        const auto config = store.load();
        return config["learning"] == learning && config["learningAsked"] == asked;
      };
      check(!c["learning"] && !c["learningAsked"] && adopted(false, false), "The model is off until it was introduced");
      model(true, false, true);
      check(adopted(false, false), "Learning that nobody agreed to is turned off");
      model(true, false, false);
      check(adopted(true, true), "Plain backups were chosen: the model stays on");
      model(true, true, true);
      check(!backups.ready() && !backups.due(), "Backups wait for a password");
      rejects([&] { backups.create("1.0.0"); }, "No unencrypted backup without asking");
      rejects([&] { backups.setPassword("12345"); }, "Short backup password");
      backups.setPassword(password);
      check(backups.ready() && backups.due() && backups.password() == password &&
                readFile(dir / L"backup-password.bin").find("Cafe") == std::string::npos,
            "Backup password protected by Windows");
      model(false, false, true);
      check(adopted(false, true) && !backups.due(), "Turned off by hand stays off, without backups");
      model(true, false, true);
      check(adopted(true, true) && backups.due(), "A password was chosen: the model stays on");
      const auto made = backups.create("1.0.0");
      check(backupEncrypted(readFile(made)) && readBackup(readFile(made), password).files == open.files && !backups.due(),
            "Encrypted backup in Documents");
      backups.restore(readBackup(readFile(made), password));
      check(imported == open.files && commands == std::vector<std::string>{"export", "import"}, "Backup restored");
      for (auto& entry : fs::directory_iterator(dir))
        check(entry.path().filename().wstring().rfind(L"backup-work-", 0) != 0, "No plain text left behind");
      for (int i = 0; i < 7; ++i) atomicWrite(dir / L"documents" / (L"OrangeCell-windows-old" + std::to_wstring(i) + L".ocbackup"), "x");
      atomicWrite(dir / L"documents/OrangeCell-android-1.ocbackup", "x");
      backups.create("1.0.0");
      check(backups.list().size() == 6 && fs::exists(dir / L"documents/OrangeCell-android-1.ocbackup"), "Five own backups kept");
      auto noEncryption = store.load();
      noEncryption["encryptBackup"] = false;
      store.save(noEncryption);
      check(!backupEncrypted(readFile(backups.create("1.0.0"))), "Plain backup only when chosen");
      answer = 1;
      rejects([&] { backups.create("1.0.0"); }, "Busy dictionaries reported");
      store.save(c);
    }
    auto copy = store.duplicate("openai");
    check(store.key(copy, OPENAI) == "fixture-secret", "Copy policy key");
    store.saveKey(copy, "independent", OPENAI);
    check(store.key("openai", OPENAI) == "fixture-secret",
          "Copied key independent");
    auto remaining = store.remove(copy);
    check(!store.hasKey(copy) && remaining["selectedPolicy"] == "openai",
          "Delete active policy and key");
    auto raw = latencySample(true);
    check(raw.input.size() > 100 && !raw.before.empty() && !raw.after.empty(),
          "Long benchmark has context");
    auto wire = "Z2\tzh\t0\t" + hex(raw.input) + "\t" + hex(raw.before) + "\t" +
                hex(raw.after);
    auto decoded = decodeWire(wire);
    check(decoded.input == raw.input && decoded.before == raw.before &&
              decoded.after == raw.after,
          "Z2 wire Unicode");
    check(decodeWire("Z1\ten\t0\t6869").input == "hi",
          "Legacy wire compatible");
    auto manual = decodeWire("Z4\ten\t0\t6869\t\t\tassistant");
    check(manual.manual && manual.input == "hi", "Explicit retry wire");
    rejects([&] { decodeWire("Z4\ten\t0\t6869\t\t\tretry"); },
            "Invalid explicit request mode");
    check(handleRequest(store,"Z4\ten\t0\t6869\t\t") == responseWire(c),
          "Both modes off suppresses automatic requests");
    rejects([&] { decodeWire("Z2\tzh\t0\txx\t\t"); },
            "Invalid wire hex rejected");
    rejects([&] { decodeWire("Z1\tzh\t0\t6869\t\t"); },
            "Invalid framing rejected");
    auto p = defaultPolicy();
    auto emoji = decodeWire("Z4\ten\t0\t6869\t\t\temoticon");
    auto emojiPrompt = requestPayload(c, p, emoji)["instructions"].get<std::string>();
    check(emoji.manual && emoji.emoticon && !manual.emoticon &&
          emojiPrompt.find("array of 5 strings") != std::string::npos,
          "Emoticons use their own prompt even with automatic AI off");
    auto payload = requestPayload(c, p, raw);
    auto compact = J::parse(payload["input"].get<std::string>());
    check(compact.contains("b") && !compact.contains("a"),
          "Context defaults in request");
    check(payload["max_output_tokens"].get<int>() >=
              int(raw.input.size()) * 4 + 32,
          "Soft budget full candidate reserve");
    auto correction=c;
    correction["enabled"]=true;
    correction["contextEnabled"]=false;
    auto correctionPayload=requestPayload(correction,p,raw);
    check(correctionPayload["instructions"]==core("prompt",{{"chinese",true},{"assistantEnabled",false}}) &&
          J::parse(correctionPayload["input"].get<std::string>()).size()==1,
          "Automatic correction uses the shared prompt and respects disabled context");
    auto assistant=correction;
    assistant["assistantEnabled"]=true;
    auto manualChinese=raw;
    manualChinese.manual=true;
    check(requestPayload(assistant,p,raw)["instructions"]==requestPayload(c,p,manualChinese)["instructions"] &&
          requestPayload(assistant,p,raw)["instructions"]!=correctionPayload["instructions"],
          "Automatic and manual assistant share the same role order");
    check(requestPayload(c,p,manual)["instructions"]==core("prompt",{{"chinese",false},{"assistantEnabled",true}}),
          "Manual request uses assistant prompt with both automatic modes off");
    auto custom=p;
    custom["chinesePrompt"]="Use preferred names";
    custom["englishPrompt"]="Keep titles";
    for (const auto& mode : {correction,assistant}) {
      for (const auto& sample : {raw,latencySample(false)}) {
        const auto prefix=sample.chinese ? "Use preferred names\n" : "Keep titles\n";
        check(requestPayload(mode,custom,sample)["instructions"]==
                  prefix+requestPayload(mode,p,sample)["instructions"].get<std::string>(),
              "Additional instructions preserve the shared output format");
      }
    }
    check(requestPayload(c,custom,emoji)["instructions"]==emojiPrompt,
          "Emoticons are independent of custom correction instructions");
    c["assistantEnabled"]=true;
    c["contextEnabled"] = false;
    payload = requestPayload(c, p, raw);
    compact = J::parse(payload["input"].get<std::string>());
    check(!compact.contains("b") && !compact.contains("a"), "Context disabled");
    c["contextEnabled"] = true;
    c["afterLength"] = 5;
    compact = J::parse(requestPayload(c, p, raw)["input"].get<std::string>());
    check(compact.contains("a"), "After context enabled");
    auto router = defaultPolicy("openrouter");
    auto rp = requestPayload(c, router, raw);
    check(rp.contains("messages") && !rp.contains("preset") &&
              rp["reasoning"]["exclude"] == true,
          "OpenRouter full prompt without presets");
    auto gemini = defaultPolicy("gemini");
    auto gp = requestPayload(c, gemini, raw);
    check(gp.contains("system_instruction") && gp["store"] == false,
          "Gemini request");
    check(gp["generation_config"]["max_output_tokens"].get<int>() >=
              int(raw.input.size()) * 4 + 32 + 768,
          "Gemini thinking does not consume the long correction reserve");
    p["model"] = "gpt-6.2-sol";
    check(reasoningOptions(p) == std::vector<std::string>{"omit","low","medium","high","xhigh","max"},
          "GPT-6.2 Sol exposes supported reasoning options");
    p = defaultPolicy();
    check(utf8(wide(u8"你好😀 café")) == u8"你好😀 café", "Unicode round trip");
    int attempts = 0,updates=0;
    auto result = requestAi(store,c,p,raw,{}, {},[&](const HttpOptions& o) {
      attempts++;
      check(J::parse(o.body)["stream"]==true,"Streaming enabled");
      auto send=[&](const J& e){auto bytes="data: "+e.dump()+"\n\n";o.consume(bytes.data(),bytes.size());};
      send({{"type","response.output_text.delta"},{"delta",u8"[\"你好\""}});
      check(updates==1,"Correction delivered before assistant");
      send({{"type","response.output_text.delta"},{"delta",u8",\"你好呀\"]"}});
      send({{"type","response.completed"},{"response",{{"usage",J::object()}}}});
      check(o.complete && o.complete(), "Terminal SSE event releases the transport");
      return HttpResponse{200,""};
    },[&](const J& r){updates++;check(r["candidates"].size()==updates,"Stable stream slots");});
    check(attempts==1 && updates==2 && result["candidates"].size()==2,"One request both candidates");
    for (bool withAssistant : {false,true}) {
      J choices=J::array({u8"相遇",u8"项羽",u8"镶玉"});
      if (withAssistant) choices.insert(choices.begin()+1,u8"很高兴见到你");
      int requests=0;
      auto variants=requestAi(store,withAssistant ? assistant : correction,p,
          decodeWire("Z4\tzh\t0\t"+hex("xiangyu")+"\t\t"),{}, {},[&](const HttpOptions& o) {
        ++requests;
        auto send=[&](const J& e){auto bytes="data: "+e.dump()+"\n\n";o.consume(bytes.data(),bytes.size());};
        send({{"type","response.output_text.delta"},{"delta",choices.dump()}});
        send({{"type","response.completed"},{"response",{{"usage",J::object()}}}});
        return HttpResponse{200,""};
      });
      check(requests==1 && variants["candidates"]==choices, "One stream preserves all correction and assistant slots");
    }
    rejects([&]{requestAi(store,c,p,raw,{}, {},[&](const HttpOptions&) {
      return HttpResponse{200,R"({"status":"incomplete","output":[]})"};
    });},"Truncated stream never silently doubles requests");
    attempts = 0;
    rejects(
        [&] {
          requestAi(store, c, p, raw, {}, {}, [&](const HttpOptions&) {
            attempts++;
            return HttpResponse{401, ""};
          });
        },
        "HTTP failure surfaced");
    check(attempts == 1, "HTTP error not retried");
    {
      auto ok=[&](const HttpOptions& o){
        auto send=[&](const J& e){auto bytes="data: "+e.dump()+"\n\n";o.consume(bytes.data(),bytes.size());};
        send({{"type","response.output_text.delta"},{"delta",u8"[\"你好\"]"}});
        send({{"type","response.completed"},{"response",{{"usage",J::object()}}}});
        return HttpResponse{200,""};};
      attempts = 0;
      auto retried = requestAi(store, c, p, raw, {}, {}, [&](const HttpOptions& o) {
        return ++attempts == 1 ? HttpResponse{503, ""} : ok(o);
      });
      check(attempts == 2 && retried["candidates"].size() == 1, "Gateway 503 retried once");
      attempts = 0;
      requestAi(store, c, p, raw, {}, {}, [&](const HttpOptions& o) -> HttpResponse {
        if (++attempts == 1) throw Error("network", 12030);
        return ok(o);
      });
      check(attempts == 2, "Connection failure before headers retried once");
      attempts = 0;
      rejects([&] { requestAi(store, c, p, raw, {}, {}, [&](const HttpOptions&) {
        attempts++; return HttpResponse{502, ""}; }); }, "Repeated gateway failure surfaced");
      check(attempts == 2, "Gateway failure retried at most once");
      attempts = 0;
      rejects([&] { requestAi(store, c, p, raw, {}, {}, [&](const HttpOptions&) {
        attempts++; return HttpResponse{429, ""}; }); }, "Rate limit surfaced");
      check(attempts == 1, "Rate limit never retried");
      attempts = 0;
      rejects([&] { requestAi(store, c, p, raw, {}, {}, [&](const HttpOptions& o) -> HttpResponse {
        attempts++; HttpResponse h{200, ""}; o.receivedHeaders(h); throw Error("network", 12030); }); },
        "Failure after response headers surfaced");
      check(attempts == 1, "Failure after headers not retried (provider may have billed)");
      attempts = 0; int probes = 0;
      try {
        requestAi(store, c, p, raw, {}, [&] { return ++probes < 3; }, [&](const HttpOptions&) {
          attempts++; return HttpResponse{503, ""}; });
        check(false, "Cancelled retry must throw");
      } catch (const Error& e) { check(e.code == "cancelled", "Typing during backoff cancels the retry"); }
      check(attempts == 1, "No retry after the client disconnects");
    }
    std::ifstream corpus(argc > 1 ? argv[1] : "");
    check(bool(corpus), "Truncation corpus available");
    std::string line;
    int corpusCount = 0;
    while (std::getline(corpus, line)) {
      if (line.empty()) continue;
      auto row = J::parse(line);
      bool error = false;
      J actual;
      try {
        actual = core("decode", {{"text", row.at("text")},
                                 {"truncated", row.value("truncated", false)}});
      } catch (...) {
        error = true;
      }
      if (!row.at("expected").empty())
        check(!error && actual["candidates"] == row["expected"],
              "Truncation corpus candidate");
      else
        check(error, "Truncation corpus rejection");
      corpusCount++;
    }
    check(corpusCount >= 24, "All truncation fixtures exercised");
    if (argc > 2) {
      std::string base = argv[2];
      HttpOptions o;
      o.url = base + "/ok";
      o.testLoopbackHttp = true;
      o.limit = 65536;
      auto r = http(o);
      check(r.status == 200 && r.body == "fixture-ok", "WinHTTP async receive");
      o.url = base + "/redirect";
      r = http(o);
      check(r.status == 302, "Credential redirects disabled");
      o.url = base + "/slow";
      o.timeoutMs = 120;
      auto start = Clock::now();
      rejects([&] { http(o); }, "Total network deadline");
      check(Clock::now() - start < std::chrono::seconds(2),
            "Deadline cancels connection");
      o.timeoutMs = 5000;
      o.cancel = std::make_shared<Cancel>();
      std::thread cancel([c = o.cancel] {
        std::this_thread::sleep_for(std::chrono::milliseconds(100));
        c->cancelled = true;
      });
      rejects([&] { http(o); }, "Cancel in-flight request");
      cancel.join();
      o.cancel.reset();
      o.url = base + "/body-slow";
      o.timeoutMs = 150;
      try {
        http(o);
        check(false, "Body deadline expected");
      } catch (const Error& e) {
        check(e.code == "timeout" && e.status == int(TimeoutPhase::Body),
              "Timeout identifies the body phase");
      }
      o.url = base + "/huge";
      o.timeoutMs = 3000;
      o.limit = 10;
      rejects([&] { http(o); }, "Bounded response size");
      o.url = base + "/slow";
      o.limit = 65536;
      o.connected = [] { return false; };
      rejects([&] { http(o); }, "Disconnected input client cancelled");
      o.connected={};o.lowLatency=true;o.url=base+"/stream";o.timeoutMs=4000;
      auto streamStart=Clock::now();std::string streamed;int firstMs=-1;
      o.consume=[&](const char* data,size_t length) {
        if(firstMs<0)firstMs=int(std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now()-streamStart).count());
        streamed.append(data,length);
      };
      http(o);
      check(firstMs>=0 && firstMs<1000,"WinHTTP does not wait to fill its buffer");
      check(streamed=="data: first\n\ndata: second\n\n","All stream chunks received");
      streamed.clear();
      o.timeoutMs = 1000;
      o.complete = [&] { return streamed == "data: first\n\n"; };
      http(o);
      check(streamed == "data: first\n\n", "Completed stream stops before waiting for more bytes");
    }
    wchar_t zipEnv[32768];
    if (GetEnvironmentVariableW(L"ORANGECELL_TEST_ZIPS", zipEnv, 32768)) {
      fs::path fixtures(zipEnv);
      extractDictionaryZip(fixtures / L"good.zip", dir / L"zip-good",
                           {"dicts/zi.dict.yaml"});
      check(readFile(dir / L"zip-good/dicts/zi.dict.yaml") == u8"词库测试\n",
            "Deflate ZIP extraction");
      rejects(
          [&] {
            extractDictionaryZip(fixtures / L"unsafe.zip", dir / L"zip-unsafe",
                                 {"dicts/zi.dict.yaml"});
          },
          "ZIP traversal rejected");
      rejects(
          [&] {
            extractDictionaryZip(fixtures / L"missing.zip",
                                 dir / L"zip-missing", {"dicts/zi.dict.yaml"});
          },
          "Missing ZIP table rejected");
      rejects(
          [&] {
            extractDictionaryZip(fixtures / L"bad-crc.zip", dir / L"zip-crc",
                                 {"dicts/zi.dict.yaml"});
          },
          "ZIP CRC rejected");
    }
    check(sha256(dir / L"settings.json").size() == 64,
          "SHA256 native implementation");
    auto first=dir/L"one"/L"service-fixture.exe",second=dir/L"two"/L"service-fixture.exe";
    fs::create_directories(first.parent_path());fs::create_directories(second.parent_path());
    wchar_t current[32768];GetModuleFileNameW(nullptr,current,32768);
    fs::copy_file(current,first);fs::copy_file(current,second);
    run(first,{L"--lifetime-fixture"});run(second,{L"--lifetime-fixture"});
    check(processRunning(first)&&processRunning(second),"Restart fixtures started");
    stopUserProcess(first);
    check(!processRunning(first)&&processRunning(second),"Restart targets exact path only");
    stopUserProcess(second);check(!processRunning(second),"Restart waits for exit");
    std::cout << "PASS: " << checks << " Windows native checks\n";
    fs::remove_all(dir);
    return 0;
  } catch (const std::exception& e) {
    std::cerr << "FAIL after " << checks << ": " << e.what()
              << "\nFixtures: " << dir.u8string() << "\n";
    return 1;
  }
}
