// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <string>
#include <vector>
#include <algorithm>
#include <numeric>
#include <cstdint>
#include "OrangeCellShortcuts.h"

namespace orangecell {
// Where completed AI suggestions go relative to the local (Rime/original) list.
//  Shift   - AI goes first, every local candidate moves back.
//  Replace - AI takes the place of the top local Rime candidates; the rest stay put.
//  Reserve - the top slots are kept empty for AI while it works; locals follow them.
enum class AiPlacement { Shift, Replace, Reserve };
inline AiPlacement aiPlacement(const std::string& value) {
  return value == "replace" ? AiPlacement::Replace : value == "reserve" ? AiPlacement::Reserve : AiPlacement::Shift;
}
constexpr int kReservedSlot = -2;
// Both language modes share this buffer. Space is a boundary, not a commit.
struct Composition {
  struct Entry { std::wstring text, comment; int rimeIndex = -1; };
  static constexpr size_t npos = size_t(-1);
  AiPlacement placement = AiPlacement::Shift;
  size_t reserved = 0;
  std::vector<Entry> local, ai;
  size_t head = 0;
  std::vector<size_t> localOrder;
  // Compose the visible list from the AI and local parts.
  void rebuild() {
    candidates.clear(); comments.clear(); rimeIndices.clear();
    auto push = [&](const Entry& e) { candidates.push_back(e.text); comments.push_back(e.comment); rimeIndices.push_back(e.rimeIndex); };
    for (const auto& e : ai) push(e);
    size_t skipped = 0;
    if (!emoticons && placement == AiPlacement::Reserve)
      for (size_t i = ai.size(); i < reserved; ++i) push({L"⋯", L"AI 预留", kReservedSlot});
    if (!emoticons && placement == AiPlacement::Replace)
      while (skipped < ai.size() && skipped < local.size() && local[skipped].rimeIndex >= 0) ++skipped;
    head = candidates.size();
    localOrder.resize(local.size());
    std::iota(localOrder.begin(), localOrder.end(), size_t(0));
    if (skipped) {
      auto split = (std::min)((std::max)(skipped, size_t(5)), local.size());
      std::rotate(localOrder.begin(), localOrder.begin() + skipped, localOrder.begin() + split);
    }
    for (const auto index : localOrder) push(local[index]);
  }
  size_t localOf(size_t index) const {
    return index >= head && index < candidates.size() ? localOrder[index - head] : npos;
  }
  size_t displayOf(size_t localIndex) const {
    const auto match = std::find(localOrder.begin(), localOrder.end(), localIndex);
    return match == localOrder.end() ? npos : head + size_t(match - localOrder.begin());
  }
  // Keep the same local choice highlighted if a mode switch adds reserved slots.
  void reserveAiSlots(size_t slots) {
    const auto localIndex = localOf(selected);
    reserved = placement == AiPlacement::Reserve ? slots : 0;
    rebuild();
    if (reserved) {
      const auto moved = displayOf(localIndex);
      selected = moved == npos ? 0 : moved;
      page = selected / 5;
    }
  }
  std::string input,before,after;
  std::string languageShortcut="shift",scriptShortcut="ctrl_shift_t";
  ShortcutState shortcuts;
  size_t caret = 0, selected = 0, page = 0;
  uint64_t revision = 0, configurationRevision = 0;
  bool chinese = true, traditional = false, segmentation = true, enterOriginal = true, spaceOriginal = false;
  std::vector<std::wstring> candidates;
  std::vector<std::wstring> comments;
  std::vector<int> rimeIndices;
  bool partialSelection = false;
  bool picked = false;  // some part of it was not the first candidate
  bool allowAutomaticAi(bool enabled) const { return enabled && !input.empty(); }
  bool refreshPending = false;
  bool manualAi = false, emoticons = false;
  std::wstring preedit;
  size_t preeditCaret = 0;
  std::wstring commit;
  std::wstring aiError,aiStatus=L"待请求";
  void changed() { manualAi=false; emoticons=false; aiError.clear(); ++revision; selected = page = 0; reserved = 0; local.clear(); ai.clear(); rebuild(); }
  void retryAi(bool requestEmoticons = false) { manualAi=true; emoticons=requestEmoticons; ++revision; aiError.clear(); adopt(revision,{}); if (emoticons) selected = page = 0; }
  bool insert(char ch) {
    if (ch < 32 || ch > 126 || input.size() >= 300) return false;
    input.insert(caret++, 1, ch); changed(); return true;
  }
  void backspace() { if(caret) { input.erase(--caret, 1); changed(); } }
  void erase() { if(caret<input.size()) { input.erase(caret,1); changed(); } }
  void clear() {
    shortcuts.reset();
    input.clear();
    before.clear();
    after.clear();
    caret = 0;
    partialSelection = false;
    picked = false;
    preedit.clear();
    changed();
  }
  void cancel() {
    clear();
    commit.clear();
    refreshPending = false;
  }
  void language() { chinese=!chinese;changed(); }
  void add(const std::wstring& text,const std::wstring& source, int rimeIndex = -1) {
    if(text.empty() || std::any_of(local.begin(),local.end(),[&](const Entry& e){return e.text==text;}))return;
    local.push_back({text,source,rimeIndex});rebuild();
  }
  bool adopt(uint64_t expected, const std::vector<std::wstring>& values, bool assistant = false) {
    if (expected != revision || input.empty()) return false;
    const size_t wasSelected = selected, wasLocal = localOf(selected);
    if (values.empty()) ai.clear();
    // Suggestions already on screen stay as shown; later frames only add new
    // ones. Each choice keeps its own action, even when the text matches Rime.
    const size_t published = ai.size();
    size_t slot = 0;
    for (size_t i = 0; i < values.size(); ++i) {
      const auto& text = values[i];
      if (text.empty() || slot++ < published) continue;
      // Slot 2 is the only assistant answer. Other slots are corrections.
      const auto label = emoticons ? L"AI 表情" : assistant && i == 1 ? L"AI 助手" : L"AI 纠错";
      if (std::any_of(ai.begin(), ai.end(), [&](const Entry& entry) {
            return entry.comment == label && entry.text == text;
          })) continue;
      ai.push_back({text, label, -1});
    }
    rebuild();
    // A highlighted local candidate stays highlighted wherever it moved; one
    // that AI replaced hands its slot to the AI suggestion.
    const size_t moved = displayOf(wasLocal);
    if (emoticons) selected = wasSelected;
    else if (placement == AiPlacement::Replace && wasLocal < ai.size() &&
             local[wasLocal].rimeIndex >= 0) selected = wasLocal;
    else if (moved != npos) selected = moved;
    else if (values.empty()) selected = 0;
    else selected = wasSelected;
    if (selected >= candidates.size()) selected = candidates.empty() ? 0 : candidates.size() - 1;
    page = selected / 5;
    return true;
  }
  bool applyConfiguration(uint64_t value) {
    if(value==configurationRevision)return false;
    configurationRevision=value;manualAi=false;emoticons=false;reserved=0;++revision;adopt(revision,{});aiError.clear();refreshPending=true;return true;
  }
  bool reservedDigit(int digit) const {
    const auto index = page * 5 + size_t(digit - 1);
    return index < rimeIndices.size() && rimeIndices[index] == kReservedSlot;
  }
  bool chooseDigit(int digit) {
    if (input.empty() || digit < 1 || digit > 5) return false;
    const size_t index = page * 5 + size_t(digit - 1);
    if (index >= candidates.size() || rimeIndices[index] == kReservedSlot) return false;
    choose(index);
    return true;
  }
  bool originalKey(bool enter, bool space) const {
    return !input.empty() && ((enter && enterOriginal) || (space && spaceOriginal));
  }
  void choose(size_t index) {
    if(index>=candidates.size() || rimeIndices[index]==kReservedSlot) return;
    commit=candidates[index];clear();
  }
};
}
