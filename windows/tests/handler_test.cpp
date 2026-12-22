// The whole input handler in one process, without the service and without this computer's own dictionaries:
//   handler_test <folder with rime.dll and data>
#include "../native/RimeWithWeasel/stdafx.h"
#include <WeaselIPC.h>
#include <WeaselUI.h>
#include <array>
#include <filesystem>
#include <iostream>
#include <map>
#include <regex>
#include <vector>
#include "OrangeCellAiPipe.h"
#include "OrangeCellKeySettings.h"
#include "OrangeCellLearning.h"
#define private public  // the composition behind the candidate window
#include <RimeWithWeasel.h>
#undef private
#include "../native/RimeWithWeasel/RimeWithWeasel.cpp"

static std::filesystem::path image, home;
std::filesystem::path WeaselUserDataPath() { return home / L"OrangeCell" / L"rime"; }
std::filesystem::path WeaselSharedDataPath() { return image / L"data"; }
std::string GetCustomResource(const char*, const char*) { return {}; }

static void require(bool success, const std::string& message) {
  if (!success) throw std::runtime_error(message);
}

struct Keyboard {
  RimeWithWeaselHandler handler;
  DWORD id = 0;
  explicit Keyboard(weasel::UI& ui) : handler(&ui) { start(); }
  void start() {
    handler.Initialize();
    require(!handler.m_disabled || (handler.EndMaintenance(), !handler.m_disabled), "Rime started");
    wchar_t client[1024] = L"";
    id = handler.AddSession(client, 0);
    require(id && rime_api->select_schema(handler.to_session_id(id), "orangecell_wanxiang"), "schema");
  }
  orangecell::Composition& now() { return handler.m_orangecell[id]; }
  void key(int code, int mask = 0) {
    handler.ProcessKeyEvent(weasel::KeyEvent(code, mask), id, [](std::wstring&) { return true; });
  }
  void type(const std::string& letters) {
    now().cancel();
    for (char letter : letters) key(letter);
    require(now().input == letters, "typed " + letters);
  }
  // Takes a candidate by its number, as a person does, and returns what went to the application.
  std::wstring take(size_t index) {
    for (; index >= 5; index -= 5) handler.ChangePage(false, id, [](std::wstring&) { return true; });
    std::wstring sent;
    handler.ProcessKeyEvent(weasel::KeyEvent('1' + int(index), 0), id, [&](std::wstring& part) {
      const auto at = part.find(L"commit=");
      if (at != part.npos && (at == 0 || part[at - 1] == L'\n')) sent = part.substr(at + 7, part.find(L'\n', at) - at - 7);
      return true;
    });
    return sent;
  }
  size_t find(const std::wstring& text) {
    const auto& all = now().candidates;
    return size_t(std::find(all.begin(), all.end(), text) - all.begin());
  }
  void ai(const std::vector<std::wstring>& answers, bool assistant = false) {
    require(now().adopt(now().revision, answers, assistant), "AI answer shown");
  }
  std::string list() {
    std::string text;
    for (size_t i = 0; i < (std::min)(now().candidates.size(), size_t(8)); ++i)
      text += wtou8(now().candidates[i]) + "[" + wtou8(now().comments[i]) + "] ";
    return text;
  }
};

static void settings(bool learning) {
  std::filesystem::create_directories(home / L"OrangeCell");
  std::ofstream(home / L"OrangeCell" / L"settings.json")
      << "{\"settingsRevision\":3,\"enterOriginal\":true,\"spaceOriginal\":false,\"enabled\":false,\"learning\":"
      << (learning ? "true" : "false") << "}";
}

int main(int argc, char** argv) {
  if (argc != 2) return 2;
  SetConsoleOutputCP(CP_UTF8);
  try {
    image = std::filesystem::absolute(argv[1]);
    home = std::filesystem::absolute("handler-test-home");
    std::filesystem::remove_all(home);
    std::filesystem::create_directories(WeaselUserDataPath());
    // Settings, logs and dictionaries of the installed keyboard are out of reach from here on.
    require(SetEnvironmentVariableW(L"APPDATA", home.c_str()) != 0, "own settings folder");
    auto& learner = orangecell::typing::Learner::instance();
    weasel::UI ui;
    Keyboard keyboard(ui);
    auto& z = keyboard.now();
    const std::wstring word = L"橘脑一颗";

    // Nobody was asked yet, and there are no settings: nothing is learned.
    keyboard.type("junsoyike");
    keyboard.ai({word});
    require(keyboard.take(0) == word && !learner.waiting(), "off by default");
    settings(true);

    keyboard.type("women");
    require(z.candidates[0] == L"我们" && z.comments[0] == L"Rime", "typed right: " + keyboard.list());
    require(keyboard.take(0) == L"我们", "first candidate committed");
    learner.settle();
    keyboard.type("mu");
    require(z.candidates[0].size() == 1, "one syllable stays: " + keyboard.list());
    keyboard.type("zhobgguo");
    require(z.candidates[0] == L"中国" && z.comments[0] == L"→ zhongguo", "respelled: " + keyboard.list());
    require(z.candidates.back() == L"zhobgguo" && z.comments.back() == L"原文", "original text last");

    keyboard.type("junaoyike");
    require(keyboard.find(word) == z.candidates.size(), "unknown word: " + keyboard.list());
    keyboard.type("junsoyike");
    keyboard.ai({word});
    require(z.comments[0] == L"AI 纠错" && keyboard.take(0) == word && learner.waiting(), "AI answer taken");
    keyboard.key(ibus::BackSpace);
    require(!learner.waiting(), "deleted at once: nothing is learned");
    keyboard.type("junsoyike");
    keyboard.ai({word});
    keyboard.take(0);
    require(learner.settle(), "learned");
    keyboard.type("junaoyike");
    require(z.candidates[0] == word && z.comments[0] == L"Rime", "a word of Rime's own now: " + keyboard.list());
    keyboard.type("junsoyike");
    require(keyboard.find(word) < 3, "the same slip again, without AI: " + keyboard.list());
    require(keyboard.take(keyboard.find(word)) == word, "taken again");
    learner.settle();
    keyboard.type("junsoyike");
    require(z.candidates[0] == word, "twice is first: " + keyboard.list());

    // Corrections in front of what was typed on purpose: choosing that is remembered as well.
    keyboard.type("zongguo");
    size_t own = 1;
    while (own < z.candidates.size() && (z.rimeIndices[own] < 0 || z.candidates[own].size() != 2)) ++own;
    require(z.candidates[0] == L"中国" && own < z.candidates.size(), "corrected first: " + keyboard.list());
    const auto insisted = z.candidates[own];
    for (int i = 0; i < 2; ++i) {
      keyboard.type("zongguo");
      require(keyboard.take(keyboard.find(insisted)) == insisted, "own choice");
      learner.settle();
    }
    keyboard.type("zongguo");
    require(z.candidates[0] == insisted, "own choice first: " + keyboard.list());

    keyboard.type("junsoyike");
    keyboard.ai({L"橘脑两颗", L"你好呀"}, true);
    require(z.comments[1] == L"AI 助手", "assistant answer");
    keyboard.take(1);
    require(!learner.waiting(), "assistant answers are not corrections");
    z.language();
    keyboard.type("wrod");
    keyboard.ai({L"word"});
    keyboard.take(0);
    require(!learner.waiting(), "English is not pinyin");
    z.language();
    keyboard.type("junsoyike");
    keyboard.key(ibus::Return);
    require(!learner.waiting(), "original text teaches nothing");

    Sleep(20);
    settings(false);
    keyboard.type("junsoyike");
    require(keyboard.find(word) > 0, "off: no memory: " + keyboard.list());
    keyboard.ai({word});
    keyboard.take(0);
    require(!learner.waiting(), "off: nothing is learned");
    Sleep(20);
    settings(true);

    // The service pauses for the deployer (backups, dictionary updates) and goes on with what it knew.
    keyboard.type("junsoyike");
    require(keyboard.find(word) == 0, "on again");
    keyboard.handler.StartMaintenance();
    require(std::filesystem::exists(WeaselUserDataPath() / L"orangecell-personal.tsv"), "written before the pause");
    keyboard.start();
    keyboard.type("junsoyike");
    require(keyboard.now().candidates[0] == word, "still known: " + keyboard.list());
    keyboard.now().cancel();
    keyboard.handler.Finalize();
    std::cout << "Input handler checks passed\n";
    return 0;
  } catch (const std::exception& error) {
    std::cerr << "FAILED: " << error.what() << "\n";
    return 1;
  }
}
