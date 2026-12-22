// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "OrangeCellComposition.h"
#include "../../../shared/native-core/src/learner.h"

namespace orangecell {

// Other spellings, and what was chosen for exactly these letters before, in front of the reading as typed.
template <typename Convert>
void mergeGuesses(Composition& composition, const std::vector<typing::Remembered>& remembered,
                  const std::vector<typing::Suggestion>& better, Convert toWide) {
  if (composition.partialSelection || !composition.chinese || (remembered.empty() && better.empty())) return;
  typing::insertGuesses(composition.local, composition.input, remembered, better,
                        [&](const std::string& text, const std::string& comment) {
                          return Composition::Entry{toWide(text), toWide(comment), -1};
                        });
  composition.rebuild();
}

}  // namespace orangecell
