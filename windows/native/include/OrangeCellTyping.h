#pragma once
#include "OrangeCellComposition.h"
#include "../../../shared/native-core/src/typing.h"

namespace orangecell {
template <typename Convert>
void mergeTyping(Composition& composition, const typing::Plan& plan, Convert toWide) {
  if (composition.partialSelection || !composition.chinese) return;
  if (composition.traditional || plan.alternatives.empty()) return;
  typing::insertPlan(composition.local, plan, [&](const std::string& text, const std::string& comment) {
    return Composition::Entry{toWide(text), toWide(comment), -1};
  });
  composition.rebuild();
}
}
