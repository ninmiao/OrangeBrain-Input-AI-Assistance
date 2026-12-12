#pragma once
#include "OrangeCellComposition.h"
#include "../../../shared/native-core/src/typing.h"

namespace orangecell {
template <typename Convert>
void mergeTyping(Composition& composition, const typing::Plan& plan, Convert toWide) {
  if (composition.partialSelection || !composition.chinese) return;
  composition.ambiguousSpelling = plan.exact > 1;
  if (composition.traditional || plan.alternatives.empty()) return;
  auto& local = composition.local;
  auto position = (std::min)(plan.keepFirst(), local.size());
  for (const auto& word : plan.alternatives) {
    const auto text = toWide(word.text);
    auto match = std::find_if(local.begin(), local.end(),
        [&](const auto& entry) { return entry.text == text; });
    if (match != local.end()) {
      if (size_t(match - local.begin()) < position) continue;
      std::rotate(local.begin() + position, match, match + 1);
    } else {
      local.insert(local.begin() + position, {text, L"→ " + toWide(word.spelling), -1});
    }
    ++position;
  }
  composition.rebuild();
}
}
