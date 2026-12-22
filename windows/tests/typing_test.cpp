#define NOMINMAX
#include <windows.h>
#include "OrangeCellTyping.h"
#include <rime_api.h>
#include <iostream>
#include <set>
#include <stdexcept>

void require(bool success, const char* message) {
  if (!success) throw std::runtime_error(message);
}

std::wstring wide(const std::string& text) {
  std::wstring result(text.size(), L' ');
  result.resize(MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text.data(),
                                    int(text.size()), result.data(), int(result.size())));
  return result;
}

int main(int argc, char** argv) {
  if (argc != 2) return 2;
  try {
    const std::string image = argv[1], data = image + "/data", user = "typing-test-user";
    std::filesystem::create_directories(user);
    auto module = LoadLibraryA((image + "/rime.dll").c_str());
    require(module != nullptr, "load packaged Rime");
    auto getApi = reinterpret_cast<RimeApi*(*)()>(GetProcAddress(module, "rime_get_api"));
    require(getApi != nullptr, "Rime API");
    auto api = getApi();
    RIME_STRUCT(RimeTraits, traits);
    traits.app_name = "rime.orangecell-typing-test";
    traits.user_data_dir = user.c_str();
    traits.shared_data_dir = data.c_str();
    traits.log_dir = user.c_str();
    traits.min_log_level = 3;
    api->setup(&traits);
    api->initialize(&traits);
    api->start_maintenance(true);
    api->join_maintenance_thread();
    const auto session = api->create_session();
    const char* schema = "orangecell_wanxiang";
    require(session && api->select_schema(session, schema), "select Wanxiang");
    api->set_option(session, "ascii_mode", false);
    for (const std::string input : {"xiangyu","xiagnyu","xianhyu","xiagyu","xianggyu","xianyu","zhongugo"}) {
      api->clear_composition(session);
      api->set_input(session, input.c_str());
      orangecell::Composition composition;
      composition.input = input;
      RimeCandidateListIterator iter{};
      if (api->candidate_list_begin(session, &iter)) {
        while (composition.local.size() < 60 && api->candidate_list_next(&iter))
          if (iter.candidate.text) composition.add(wide(iter.candidate.text), L"Rime", iter.index);
        api->candidate_list_end(&iter);
      }
      const auto plan = orangecell::typing::suggest(data, schema, input);
      orangecell::mergeTyping(composition, plan, wide);
      const auto& words = composition.candidates;
      std::cout << input << " choices=" << words.size() << std::endl;
      require(composition.input == input && composition.commit.empty(), "raw input preserved");
      require(words.size() >= 10 && std::set<std::wstring>(words.begin(), words.begin()+10).size() == 10,
              "ten distinct options");
      if (input == "xianyu") {
        require(words.front() == L"咸鱼" || words.front() == L"闲鱼", "valid original reading wins");
        continue;
      }
      if (input == "zhongugo") {
        require(words.front() == L"中国", "transposition");
        continue;
      }
      if (input == "xiangyu") {
        require(!composition.allowAutomaticAi(false), "off suppresses automatic AI");
        require(composition.allowAutomaticAi(true), "multiple local readings still request AI without context");
        composition.before = "楚霸王";
        require(composition.allowAutomaticAi(true), "context does not change the decision to request");
      }
      for (const auto term : {L"相遇", L"项羽", L"镶玉"})
        require(std::find(words.begin(), words.begin()+10, term) != words.begin()+10, "homophone coverage");
      const size_t slot = input == "xiangyu" ? 9 : std::find(words.begin(), words.end(), L"镶玉") - words.begin();
      const auto expected = words[slot];
      const int index = composition.rimeIndices[slot];
      if (index >= 0) {
        require(api->select_candidate(session, index), "native selection");
        RIME_STRUCT(RimeCommit, commit);
        require(api->get_commit(session, &commit) && commit.text && wide(commit.text) == expected, "native text");
        api->free_commit(&commit);
      } else {
        composition.page = slot / 5;
        require(composition.chooseDigit(int(slot % 5 + 1)) && composition.commit == expected, "paged correction");
      }
    }
    // A correct single syllable keeps its characters on top; longer words are only alternatives.
    for (const std::string input : {"shou","jing","qing","ming","ying","sheng","zhao","shuang","zhong","xiang","nian"}) {
      api->clear_composition(session);
      api->set_input(session, input.c_str());
      orangecell::Composition composition;
      composition.input = input;
      RimeCandidateListIterator iter{};
      if (api->candidate_list_begin(session, &iter)) {
        while (composition.local.size() < 60 && api->candidate_list_next(&iter))
          if (iter.candidate.text) composition.add(wide(iter.candidate.text), L"Rime", iter.index);
        api->candidate_list_end(&iter);
      }
      const auto native = composition.candidates;
      orangecell::mergeTyping(composition, orangecell::typing::suggest(data, schema, input), wide);
      const auto& words = composition.candidates;
      std::cout << input << " choices=" << words.size() << std::endl;
      require(words.size() >= 3 && native.size() >= 3 && words.front().size() == 1 &&
                  std::equal(words.begin(), words.begin() + 3, native.begin()), "correct syllable keeps its characters");
    }
    require(orangecell::typing::isSyllable("mu") && orangecell::typing::isSyllable("lue") &&
                !orangecell::typing::isSyllable("shoi") && !orangecell::typing::isSyllable("women"), "syllable list");
    require(!orangecell::typing::suggest(data, "rime_ai_simp", "zhongugo").alternatives.empty(), "Ice index");
    api->destroy_session(session);
    api->finalize();
    std::cout << "Offline spelling checks passed\n";
  } catch (const std::exception& error) {
    std::cerr << error.what() << "\n";
    return 1;
  }
}
