// The C interface the iOS keyboard uses, on Windows with the packaged Rime: ios_typing_test <folder with rime.dll and data>
// iOS cannot be built here, and its simulator tests only run on GitHub. This finds mistakes in the shared part earlier.
#define NOMINMAX
#include <windows.h>
#include "CRime.h"
#include <filesystem>
#include <fstream>
#include <iostream>
#include <iterator>
#include <stdexcept>
#include <string>
#include <vector>

namespace {
const char kSchema[] = "orangecell_wanxiang";
struct Row { std::string text, comment; int index; };

void require(bool success, const std::string& message) {
  if (!success) throw std::runtime_error(message);
}

struct Keyboard {
  RimeApi* api = rime_get_api();
  std::string data;
  RimeSessionId session = 0;
  bool traditional = false;
  std::vector<std::string> native;
  std::vector<Row> rows;  // empty: Rime's own list is shown

  void open() {
    session = api->create_session();
    require(session && api->select_schema(session, kSchema), "schema");
    api->set_option(session, "ascii_mode", false);
  }
  void close() {
    oc_learning_stop();
    api->destroy_session(session);
    session = 0;
  }
  void show() {
    native.clear();
    rows.clear();
    std::string offered;
    RimeCandidateListIterator item{};
    if (api->candidate_list_begin(session, &item)) {
      while (native.size() < 30 && api->candidate_list_next(&item)) native.push_back(item.candidate.text);
      api->candidate_list_end(&item);
    }
    for (const auto& text : native) offered += (offered.empty() ? "" : "\n") + text;
    const char* list = oc_typing_candidates(data.c_str(), kSchema, traditional, api->get_input(session), offered.c_str());
    for (std::string rest = list ? list : ""; !rest.empty();) {
      const auto line = rest.substr(0, rest.find('\n'));
      rest.erase(0, line.size() + 1);
      const auto first = line.find('\t'), second = line.find('\t', first + 1);
      rows.push_back({line.substr(0, first), line.substr(first + 1, second - first - 1), std::stoi(line.substr(second + 1))});
    }
    for (const auto& row : rows) require(row.index < 0 || native.at(size_t(row.index)) == row.text, "index of " + row.text);
  }
  // `other`: the key the finger was close to, for the last letter.
  void type(const std::string& letters, char other = 0, float cost = 20) {
    for (size_t i = 0; i < letters.size(); ++i) {
      std::vector<float> costs(26, 20.0f);
      costs[size_t(letters[i] - 'a')] = 0;
      if (other && i + 1 == letters.size()) costs[size_t(other - 'a')] = cost;
      if (other) oc_learning_tap(letters[i], costs.data());
      else oc_learning_tap(letters[i], nullptr);
      api->process_key(session, letters[i], 0);
      show();
    }
  }
  std::string first() const { return rows.empty() ? native.empty() ? "" : native[0] : rows[0].text; }
  void clear() {
    api->clear_composition(session);
    oc_typing_candidates(data.c_str(), kSchema, traditional, "", nullptr);
  }
  // What the copy of the schema without Rime's neighbour correction has first.
  std::string plain(const std::string& letters) {
    const auto other = api->create_session();
    require(other && api->select_schema(other, "orangecell_wanxiang_exact"), "exact schema");
    api->set_option(other, "ascii_mode", false);
    api->set_input(other, letters.c_str());
    std::string result;
    RimeCandidateListIterator item{};
    if (api->candidate_list_begin(other, &item)) {
      if (api->candidate_list_next(&item)) result = item.candidate.text;
      api->candidate_list_end(&item);
    }
    api->destroy_session(other);
    return result;
  }
  std::string typed(const std::string& letters) {
    type(letters);
    const auto result = first();
    clear();
    return result;
  }
};
}  // namespace

int main(int argc, char** argv) {
  if (argc != 2) return 2;
  SetConsoleOutputCP(CP_UTF8);
  try {
    const std::filesystem::path root = std::filesystem::absolute("ios-typing-test");
    // The compiled dictionary stays for the next run.
    for (const char* folder : {"user", "files", "fresh"}) std::filesystem::remove_all(root / folder);
    const auto user = (root / "user").string(), files = (root / "files").string(), log = root.string();
    const auto compiled = (root / "compiled").string();
    std::filesystem::create_directories(user);
    const auto personal = user + "/personal.tsv";
    Keyboard keyboard;
    keyboard.data = (std::filesystem::path(argv[1]) / "data").string();
    auto* api = keyboard.api;
    // As ios/scripts/build-rime-data.sh does it: Rime's neighbour correction on, and a copy of the schema without it.
    // The Windows package switches it off through orangecell_options.yaml.
    {
      std::ifstream input(std::filesystem::path(keyboard.data) / "orangecell_wanxiang.schema.yaml", std::ios::binary);
      std::string schema(std::istreambuf_iterator<char>(input), {});
      for (const auto& change : {std::pair<std::string, std::string>{"schema_id: orangecell_wanxiang", "schema_id: orangecell_wanxiang_exact"},
                                 {"enable_correction: true", "enable_correction: false"}, {"  - orangecell_options:/patch?", ""}}) {
        const auto at = schema.find(change.first);
        require(at != schema.npos, change.first);
        schema.replace(at, change.first.size(), change.second);
      }
      std::ofstream(user + "/orangecell_wanxiang_exact.schema.yaml", std::ios::binary) << schema;
      std::ofstream(user + "/orangecell_options.yaml", std::ios::binary) << "patch:\n  translator/enable_correction: true\n";
      std::ofstream(user + "/default.custom.yaml", std::ios::binary)
          << "patch:\n  schema_list:\n    - schema: orangecell_wanxiang\n    - schema: orangecell_wanxiang_exact\n";
    }
    const char* modules[] = {"default", "levers", nullptr};
    RIME_STRUCT(RimeTraits, traits);
    traits.app_name = "rime.orangecell-ios-test";
    traits.shared_data_dir = keyboard.data.c_str();
    traits.user_data_dir = user.c_str();
    traits.log_dir = log.c_str();
    traits.min_log_level = 3;
    traits.modules = modules;
    traits.staging_dir = compiled.c_str();
    api->setup(&traits);
    api->initialize(&traits);
    // iOS brings the compiled dictionary along, the Windows package does not.
    api->start_maintenance(true);
    api->join_maintenance_thread();

    const std::string zhongguo = "\xE4\xB8\xAD\xE5\x9B\xBD", women = "\xE6\x88\x91\xE4\xBB\xAC";
    const std::string word = "\xE6\xA9\x98\xE8\x84\x91\xE4\xB8\x80\xE9\xA2\x97";  // 橘脑一颗
    const std::string sentence = "\xE4\xBB\x8A\xE5\xA4\xA9\xE6\x99\x9A\xE4\xB8\x8A\xE4\xB8\x80\xE8\xB5\xB7\xE5\x90\x83\xE9\xA5\xAD";  // 今天晚上一起吃饭
    const std::string slip = "jintianwanshajgyiqichifan";  // from the row above: Rime's own correction does not find it
    // Without the user dictionary: only the word table.
    keyboard.open();
    require(keyboard.typed("zhongugo") == zhongguo, "word table alone");
    require(keyboard.typed(slip) != sentence, "no second session");
    require(keyboard.typed("women") == women, "right input: " + keyboard.typed("women"));
    oc_learning_chosen(kSchema, 0, "junsoyike", word.c_str(), 2, 1);
    require(!oc_learning_settle(), "not started, nothing waits");

    oc_learning_start(keyboard.data.c_str(), personal.c_str());
    keyboard.type(slip);
    require(keyboard.first() == sentence, "respelled: " + keyboard.first());
    require(keyboard.rows[0].comment.find("wanshangyiqichifan") != std::string::npos && keyboard.rows[0].index == -1, "says which pinyin");
    keyboard.clear();
    keyboard.type("women");
    require(keyboard.rows.empty() || keyboard.rows[0].index == 0, "right input keeps Rime's first");
    keyboard.clear();
    // Rime's own correction puts other words in front of a finished syllable; the list does not follow it.
    int misled = 0;
    for (const char* syllable : {"mu", "bu", "lu", "shou", "jing", "zhao", "wo", "ma"}) {
      const auto wanted = keyboard.plain(syllable);
      keyboard.type(syllable);
      require(!wanted.empty() && keyboard.first() == wanted, std::string(syllable) + ": " + keyboard.first() + ", not " + wanted);
      require(keyboard.rows.empty() || keyboard.rows.size() >= keyboard.native.size(), "nothing is lost");
      misled += keyboard.native.at(0) != wanted;
      keyboard.clear();
    }
    require(misled > 0, "Rime's neighbour correction is on in this test");
    keyboard.type("wp", 'o', 0.3f);
    keyboard.type("men", 'n', 20);
    require(keyboard.first() == women, "a tap between two keys: " + keyboard.first());
    keyboard.clear();
    keyboard.traditional = true;
    api->set_option(keyboard.session, "traditionalization", true);
    require(keyboard.typed("zhobgguo") == "\xE4\xB8\xAD\xE5\x9C\x8B", "respelled in traditional characters");
    keyboard.traditional = false;
    api->set_option(keyboard.session, "traditionalization", false);

    // AI put the word right; it is deleted, then chosen again and kept.
    require(keyboard.typed("junaoyike") != word, "unknown word");
    oc_learning_chosen(kSchema, 0, "junsoyike", word.c_str(), 2, 1);
    require(oc_learning_settle() == 1, "waits");
    oc_learning_withdraw();
    require(oc_learning_settle() == 0, "taken back");
    oc_learning_chosen(kSchema, 0, "junsoyike", word.c_str(), 2, 1);
    Sleep(OC_LEARNING_SETTLE_MS + 50);
    require(oc_learning_settle() == 0 && std::filesystem::exists(personal), "kept and written");
    require(keyboard.typed("junaoyike") == word, "Rime knows the word");
    oc_typing_release();
    keyboard.type("junsoyike");
    bool recalled = false;
    for (const auto& row : keyboard.rows) recalled |= row.text == word;
    require(recalled, "remembered for the same letters, after the tables were dropped");
    keyboard.clear();
    oc_learning_enable(0);
    oc_learning_chosen(kSchema, 0, "junsoyike", word.c_str(), 2, 1);
    require(oc_learning_settle() == 0 && keyboard.typed(slip) == sentence, "off: no learning, still corrected");
    oc_learning_enable(1);
    keyboard.close();

    // The keyboard is hidden: a backup, a new phone, and back.
    require(oc_userdata_export(personal.c_str(), files.c_str()) == 1, "export");
    std::string copies;
    for (const auto& file : std::filesystem::directory_iterator(files)) {
      std::ifstream input(file.path(), std::ios::binary);
      copies += file.path().filename().string() + "\n" + std::string(std::istreambuf_iterator<char>(input), {});
    }
    require(copies.find("orangecell_wanxiang.userdb.txt") != std::string::npos && copies.find(word) != std::string::npos &&
                copies.find("junsoyike") != std::string::npos, "contents of the copy");
    require(oc_userdata_forget(personal.c_str()) == 1, "forget");
    keyboard.open();
    oc_learning_start(keyboard.data.c_str(), personal.c_str());
    require(keyboard.typed("junaoyike") == word, "Rime's own words stay");
    keyboard.close();
    api->finalize();

    const auto fresh = (root / "fresh").string(), moved = fresh + "/personal.tsv";
    std::filesystem::create_directories(fresh);
    traits.user_data_dir = fresh.c_str();
    api->setup(&traits);
    api->initialize(&traits);
    require(oc_userdata_import(moved.c_str(), files.c_str()) == 1, "import");
    keyboard.open();
    oc_learning_start(keyboard.data.c_str(), moved.c_str());
    require(keyboard.typed("junaoyike") == word, "the word moved along");
    keyboard.type("junsoyike");
    recalled = false;
    for (const auto& row : keyboard.rows) recalled |= row.text == word;
    require(recalled, "the memory moved along");
    keyboard.close();
    require(oc_userdata_import(moved.c_str(), (root / "none").string().c_str()) == 0, "nothing there");
    api->finalize();
    std::cout << "iOS interface checks passed\n";
  } catch (const std::exception& error) {
    std::cerr << "FAILED: " << error.what() << "\n";
    return 1;
  }
}
