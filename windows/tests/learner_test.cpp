// Learning with the packaged Rime: learner_test <folder with rime.dll and data>
#define NOMINMAX
#include <windows.h>
#include "../../shared/native-core/src/learner.h"
#include "../../shared/native-core/src/userdata.h"
#include <iostream>
#include <stdexcept>

using namespace orangecell::typing;

static void require(bool success, const std::string& message) {
  if (!success) throw std::runtime_error(message);
}
static std::vector<std::string> candidates(RimeApi* api, RimeSessionId session, const std::string& input, int limit = 5) {
  std::vector<std::string> result;
  api->clear_composition(session);
  api->set_input(session, input.c_str());
  RimeCandidateListIterator item{};
  if (api->candidate_list_begin(session, &item)) {
    while (int(result.size()) < limit && api->candidate_list_next(&item)) result.push_back(item.candidate.text);
    api->candidate_list_end(&item);
  }
  api->clear_composition(session);
  return result;
}
static double milliseconds(std::chrono::steady_clock::time_point since) {
  return std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - since).count();
}

static void spelling(const std::filesystem::path& data) {
  const Syllables model(data / "typing-syllables.bin");
  require(model.loaded() && model.contains("zhuang") && !model.contains("shoi"), "syllable table");
  const auto better = [&](const std::string& typed, const std::vector<Tap>& taps = {}, const Habits& habits = {}) {
    const auto guess = model.guess(typed, taps, habits);
    return guess.changed ? guess.spelling.text : typed;
  };
  for (const char* right : {"women", "zhongguo", "mu", "jing", "xian", "yidian", "yidia", "nih", "zhgrm", "zgrm", "wsm", "womenqu",
                            "jintianwanshangyiqichifan", "nv", "lve", "lue", "a", ""})
    require(better(right) == right, std::string("left alone: ") + right);
  require(better("zhobgguo") == "zhongguo", "next key");
  require(better("jintianwanshangyiqixhifan") == "jintianwanshangyiqichifan", "one slip in a sentence");
  require(better("WOmen") == "WOmen" && better("wo'men") == "wo'men" && better("zhon9guo") == "zhon9guo", "letters only");
  // The same letters, but the tap says where the finger was: `p` hit in its middle, or at its edge towards `o`.
  const auto tapped = [](const std::string& typed, size_t at, char other, float cost) {
    std::vector<Tap> taps;
    for (char letter : typed) {
      Tap tap{letter, true, {}};
      tap.cost.fill(20);
      tap.cost[size_t(letter - 'a')] = 0;
      taps.push_back(tap);
    }
    taps[at].cost[size_t(other - 'a')] = cost;
    return taps;
  };
  require(better("wpmen", tapped("wpmen", 1, 'o', 0.4f)) == "women", "tap between two keys");
  require(better("wpmen", tapped("wpmen", 1, 'o', 12)) == "wpmen", "tap in the middle of the key");
  const auto guess = model.guess("zhobgguo", {}, {});
  require(guess.spelling.bounds == std::vector<std::pair<size_t, size_t>>({{5, 5}, {8, 8}}), "syllable ends");

  TapTrace trace;
  TapCost cost{};
  for (const char* now : {"w", "wo", "wom"}) { trace.next(now[std::strlen(now) - 1], cost); trace.align(now); }
  require(trace.align("wom")[2].known, "taps follow the letters");
  require(trace.align("wo").size() == 2, "a deleted letter takes its tap along");
  trace.none();
  require(!trace.align("wob")[2].known && trace.align("wob")[1].known, "a hardware key has no tap");
  require(!trace.align("xwob")[1].known, "an edit in the middle drops the rest");
}

static void learning(const std::filesystem::path& data, const std::filesystem::path& folder) {
  const Readings readings(data / "typing-readings.tsv");
  const auto lesson = study(readings, "zhobgguo", "\xE4\xB8\xAD\xE5\x9B\xBD");
  require(lesson.useful() && lesson.pinyin == "zhongguo" && lesson.slips.size() == 1 && lesson.slips[0].first == 'n' &&
              lesson.slips[0].second == 'b', "pinyin of the chosen text");
  require(study(readings, "chengdu", "\xE6\x88\x90\xE9\x83\xBD").pinyin == "chengdu", "reading settled by the letters");
  require(!study(readings, "zgrm", "\xE4\xB8\xAD\xE5\x9B\xBD\xE4\xBA\xBA\xE6\xB0\x91").useful(), "initials are not slips");
  require(!study(readings, "zhongguo", "\xE4\xBB\x8A\xE5\xA4\xA9").useful(), "a rewrite is not a slip");
  require(!study(readings, "zhongguo", "China").useful(), "no readings");
  const auto sentence = study(readings, "nihaowomen", "\xE4\xBD\xA0\xE5\xA5\xBD\xEF\xBC\x8C\xE6\x88\x91\xE4\xBB\xAC\xE3\x80\x82");
  require(sentence.pieces.size() == 2 && sentence.pieces[1].syllables[1] == "men", "punctuation splits the text");

  const auto file = folder / "personal.tsv";
  std::filesystem::remove(file);
  Personal mine;
  mine.open(file);
  const Syllables model(data / "typing-syllables.bin");
  const auto guess = [&](const Personal& who, const char* typed) {
    const auto result = model.guess(typed, {}, who.habits());
    return result.changed ? result.spelling.text : std::string(typed);
  };
  require(guess(mine, "zongguo") == "zongguo", "a dropped h is a fair reading at first");
  // 中国, 这个, 时候, 知道, 出来: always without the h.
  const std::pair<const char*, const char*> habit[] = {
      {"zongguo", "\xE4\xB8\xAD\xE5\x9B\xBD"}, {"zege", "\xE8\xBF\x99\xE4\xB8\xAA"}, {"sihou", "\xE6\x97\xB6\xE5\x80\x99"},
      {"zidao", "\xE7\x9F\xA5\xE9\x81\x93"}, {"culai", "\xE5\x87\xBA\xE6\x9D\xA5"}, {"zongyao", "\xE9\x87\x8D\xE8\xA6\x81"},
      {"ziyou", "\xE5\x8F\xAA\xE6\x9C\x89"}, {"zunbei", "\xE5\x87\x86\xE5\xA4\x87"}};
  for (const auto& [typed, text] : habit) mine.record(study(readings, typed, text), Source::Ai, 100);
  require(guess(mine, "zongxin") == "zhongxin", "a habit is applied to a word never seen");
  require(guess(mine, "women") == "women" && guess(mine, "zai") == "zai", "what was right stays");
  require(mine.recall("zongguo").size() == 1 && mine.recall("zongguo")[0].count == 1, "exact input remembered");
  mine.record(study(readings, "women", "\xE6\x88\x91\xE4\xBB\xAC"), Source::Choice, 101);
  require(mine.recall("women").empty(), "nothing to remember when typed right");
  require(mine.save(), "save");

  Personal again;
  again.open(file);
  require(again.dump() == mine.dump() && guess(again, "zongxin") == "zhongxin", "reload");
  require(again.merge(mine.dump()) && again.dump() == mine.dump(), "the same backup twice changes nothing");
  Personal other;
  other.open(folder / "other.tsv");
  other.record(study(readings, "zongguo", "\xE4\xB8\xAD\xE5\x9B\xBD"), Source::Ai, 200);
  require(other.merge(mine.dump()) && guess(other, "zongxin") == "zhongxin" && other.recall("zongguo")[0].used == 200, "two devices");
  require(!other.merge("something else"), "not a personal file");
  require(other.forget("zongguo", "\xE4\xB8\xAD\xE5\x9B\xBD") && other.recall("zongguo").empty(), "forget one");
  other.clear();
  require(other.all().empty() && guess(other, "zongxin") == "zongxin", "clear");
  { std::ofstream(folder / "broken.tsv") << "rubbish"; }
  Personal broken;
  broken.open(folder / "broken.tsv");
  require(broken.all().empty() && std::filesystem::exists(folder / "broken.tsv.damaged"), "a damaged file is set aside");
}

// The way of a backup: out of one folder (as OrangeCellDeployer.exe does it), into another one, twice.
static void moving(RimeApi* api, RimeTraits& traits, const std::filesystem::path& from, const std::string& word) {
  const std::filesystem::path to = "learner-test-user2", files = "learner-test-files";
  for (const auto& folder : {to, files}) std::filesystem::remove_all(folder);
  std::filesystem::create_directories(to);
  const std::filesystem::path personal = "personal-learner.tsv";
  const auto copied = [&](const std::filesystem::path& name) {
    std::ifstream input(files / name, std::ios::binary);
    return std::string(std::istreambuf_iterator<char>(input), {});
  };
  api->deployer_initialize(&traits);
  api->run_task("installation_update");
  require(exportUserData(api, from / personal, files), "export");
  api->finalize();
  bool found = false;
  for (const auto& file : std::filesystem::directory_iterator(files)) {
    const auto name = file.path().filename();
    if (name.u8string().find(".userdb.txt") != std::string::npos) found |= copied(name).find(word) != std::string::npos;
  }
  require(found && copied(kPersonalFile).find("junsoyike") != std::string::npos, "words and memories in the copy");

  const auto folder = to.string();
  traits.user_data_dir = folder.c_str();
  api->deployer_initialize(&traits);
  api->run_task("installation_update");
  require(importUserData(api, to / personal, files), "import");
  Personal first;
  first.open(to / personal);
  require(importUserData(api, to / personal, files), "import again");
  Personal second;
  second.open(to / personal);
  require(first.dump() == second.dump() && !second.recall("junsoyike").empty(), "twice is the same as once");
  api->finalize();
  api->initialize(&traits);
  api->start_maintenance(true);
  api->join_maintenance_thread();
  const auto session = api->create_session();
  require(session && api->select_schema(session, "orangecell_wanxiang"), "schema in the new folder");
  api->set_option(session, "ascii_mode", false);
  require(candidates(api, session, "junaoyike")[0] == word, "the word moved along");
  api->destroy_session(session);
  api->finalize();
}

int main(int argc, char** argv) {
  if (argc != 2) return 2;
  SetConsoleOutputCP(CP_UTF8);
  try {
    const std::filesystem::path image = argv[1], data = image / "data";
    // A fresh user folder each time: the words below must be unknown at the start.
    const std::filesystem::path user = "learner-test-user";
    std::filesystem::remove_all(user);
    std::filesystem::create_directories(user);
    spelling(data);
    learning(data, user);

    auto module = LoadLibraryW((image / "rime.dll").c_str());
    require(module != nullptr, "load packaged Rime");
    auto api = reinterpret_cast<RimeApi* (*)()>(GetProcAddress(module, "rime_get_api"))();
    const auto shared = data.string(), folder = user.string();
    RIME_STRUCT(RimeTraits, traits);
    traits.app_name = "rime.orangecell-learner-test";
    traits.user_data_dir = folder.c_str();
    traits.shared_data_dir = shared.c_str();
    traits.log_dir = folder.c_str();
    traits.min_log_level = 3;
    api->setup(&traits);
    api->initialize(&traits);
    api->start_maintenance(true);
    api->join_maintenance_thread();
    const std::string schema = "orangecell_wanxiang";
    const auto session = api->create_session();
    require(session && api->select_schema(session, schema.c_str()), "schema");
    api->set_option(session, "ascii_mode", false);

    auto& learner = Learner::instance();
    learner.start(api, data, user / "personal-learner.tsv");
    const std::string word = "\xE6\xA9\x98\xE8\x84\x91\xE4\xB8\x80\xE9\xA2\x97";  // 橘脑一颗
    require(candidates(api, session, "junaoyike")[0] != word, "unknown word");
    // Typed with a slip (`junsoyike`), corrected by AI, picked.
    learner.chosen(schema, false, "junsoyike", word, Source::Ai, true);
    require(learner.waiting() && learner.recall(schema, "junsoyike").empty(), "nothing is kept at once");
    learner.withdraw();
    require(!learner.settle() && candidates(api, session, "junaoyike")[0] != word, "deleted right away: not learned");
    learner.chosen(schema, false, "junsoyike", word, Source::Ai, true);
    auto since = std::chrono::steady_clock::now();
    require(learner.settle(), "taught");
    std::cout << "first lesson " << milliseconds(since) << " ms\n";
    require(candidates(api, session, "junaoyike")[0] == word, "Rime knows the word");
    require(learner.recall(schema, "junsoyike").size() == 1, "the slip is remembered");

    // A sentence is taught by its words, not as one long word.
    const std::string text = "\xE4\xBB\x8A\xE5\xA4\xA9\xE4\xB8\x8B\xE5\x8D\x88\xE6\x88\x91\xE4\xBB\xAC\xE5\x8E\xBB\xE6\xA9\x98\xE8\x84\x91\xE5\xBC\x80\xE4\xBC\x9A";
    learner.chosen(schema, false, "jintianxiawuwomenqujunaokaihui", text, Source::Ai, true);
    since = std::chrono::steady_clock::now();
    require(learner.settle(), "sentence taught");
    std::cout << "sentence lesson " << milliseconds(since) << " ms\n";

    learner.chosen(schema, false, "junsoyike", word, Source::Ai, true);
    require(!learner.settleDue() && learner.waiting(), "waits a moment before keeping it");
    learner.settle();
    require(learner.recall(schema, "junsoyike")[0].count == 2, "chosen twice");
    learner.enable(false);
    learner.chosen(schema, false, "junsoyike", word, Source::Ai, true);
    require(!learner.waiting() && learner.recall(schema, "junsoyike").empty(), "off means off");
    learner.enable(true);
    learner.chosen("some_other_schema", false, "junsoyike", word, Source::Ai, true);
    require(!learner.waiting(), "only the bundled full-pinyin schemas");
    // Nothing was wrong with it, but a correction stood in front: choosing it means it.
    learner.chosen(schema, false, "zongguo", "\xE5\xAE\x97\xE5\x9B\xBD", Source::Choice, false);
    learner.settle();
    require(learner.recall(schema, "zongguo").size() == 1, "own choice against a correction");
    learner.chosen(schema, false, "women", "\xE6\x88\x91\xE4\xBB\xAC", Source::Choice, false);
    learner.settle();
    require(learner.recall(schema, "women").empty(), "no correction, nothing to insist on");

    learner.stop();
    api->destroy_session(session);
    api->finalize();
    require(std::filesystem::exists(user / "personal-learner.tsv"), "saved at the end");
    moving(api, traits, user, word);
    std::cout << "Learning checks passed\n";
  } catch (const std::exception& error) {
    std::cerr << "FAILED: " << error.what() << "\n";
    return 1;
  }
}
