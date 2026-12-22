// SPDX-License-Identifier: GPL-3.0-or-later
#include "CRime.h"

#include "../../../../../shared/native-core/src/learner.h"
#include "../../../../../shared/native-core/src/userdata.h"

namespace {

namespace typing = orangecell::typing;

static_assert(typing::Learner::kSettleMs == OC_LEARNING_SETTLE_MS, "header and learner agree");

bool started = false;  // between oc_learning_start and oc_learning_stop

typing::Learner& learner() { return typing::Learner::instance(); }

struct Row {
  std::string text, comment;
  int index;
};

// Swift cannot catch C++ exceptions: a keyboard without the correction is better than none.
template <typename Work>
auto guarded(Work work, decltype(work()) fallback) {
  try {
    return work();
  } catch (...) {
    return fallback;
  }
}

std::vector<Row> read(std::string_view offered) {
  std::vector<Row> rows;
  for (int index = 0; !offered.empty(); ++index) {
    const auto end = offered.find('\n');
    const auto text = offered.substr(0, end);
    offered.remove_prefix(end == offered.npos ? offered.size() : end + 1);
    if (std::none_of(rows.begin(), rows.end(), [&](const Row& row) { return row.text == text; }))
      rows.push_back({std::string(text), {}, index});
  }
  return rows;
}

// A finished syllable is what was meant: the candidates in the order Rime has without its neighbour correction, then
// the others. Returns whether that is another order.
bool reorder(std::vector<Row>& rows, const std::vector<std::string>& plain) {
  auto rest = std::move(rows);
  rows.clear();
  bool changed = false;
  for (const auto& text : plain) {
    const auto same = [&](const Row& row) { return row.text == text; };
    if (std::any_of(rows.begin(), rows.end(), same)) continue;
    const auto own = std::find_if(rest.begin(), rest.end(), same);
    changed |= own != rest.begin() || own == rest.end();
    if (own == rest.end()) {
      rows.push_back({text, {}, -1});
    } else {
      rows.push_back(std::move(*own));
      rest.erase(own);
    }
  }
  std::move(rest.begin(), rest.end(), std::back_inserter(rows));
  return changed;
}

}  // namespace

extern "C" void oc_learning_start(const char* data, const char* personal) {
  guarded([&] {
    learner().start(rime_get_api(), std::filesystem::u8path(data), std::filesystem::u8path(personal));
    return started = true;
  }, false);
}

extern "C" void oc_learning_stop() {
  if (!started) return;
  started = false;
  guarded([] { learner().stop(); return true; }, false);
}

extern "C" void oc_learning_enable(int on) { learner().enable(on != 0); }

extern "C" void oc_learning_tap(char letter, const float* costs) {
  if (!costs) return learner().taps().none();
  typing::TapCost cost;
  std::copy(costs, costs + cost.size(), cost.begin());
  learner().taps().next(letter, cost);
}

extern "C" const char* oc_typing_candidates(const char* directory, const char* schema, int traditional,
                                            const char* input, const char* offered) {
  static std::string result;
  return guarded([&]() -> const char* {
    const std::string typed = input ? input : "";
    const auto& taps = learner().taps().align(typed);
    if (typed.empty() || !offered || !directory || !schema) return nullptr;
    auto rows = read(offered);
    bool changed = started && typing::isSyllable(typed) &&
                   reorder(rows, learner().plain(schema, traditional != 0, typed, rows.size()));
    const auto make = [&](const std::string& text, const std::string& comment) {
      changed = true;
      return Row{text, comment, -1};
    };
    if (!traditional && typed.size() >= 4 && typed.size() <= 18 &&
        typed.find_first_not_of("abcdefghijklmnopqrstuvwxyz") == typed.npos)
      typing::insertPlan(rows, typing::suggest(std::filesystem::u8path(directory), schema, typed), make);
    if (started) {
      // What was remembered is in the script it was chosen in.
      const auto remembered = traditional ? std::vector<typing::Remembered>() : learner().recall(schema, typed);
      typing::insertGuesses(rows, typed, remembered, learner().respell(schema, traditional != 0, typed, taps), make);
    }
    if (!changed) return nullptr;
    result.clear();
    for (const auto& row : rows) result += row.text + '\t' + row.comment + '\t' + std::to_string(row.index) + '\n';
    return result.c_str();
  }, nullptr);
}

extern "C" void oc_typing_release() { learner().release(); }

extern "C" void oc_learning_chosen(const char* schema, int traditional, const char* input, const char* text, int source,
                                   int teach) {
  if (!started || !schema || !input || !text) return;
  guarded([&] {
    learner().chosen(schema, traditional != 0, input, text, static_cast<typing::Source>(source), teach != 0);
    return true;
  }, false);
}

extern "C" void oc_learning_withdraw() {
  if (started) learner().withdraw();
}

extern "C" int oc_learning_settle() {
  if (!started) return 0;
  return guarded([] {
    learner().settleDue();
    if (learner().waiting()) return 1;
    // iOS ends a keyboard without notice, so nothing is left for later.
    learner().save();
    return 0;
  }, 0);
}

extern "C" int oc_userdata_export(const char* personal, const char* folder) {
  return guarded([&] {
    auto* api = rime_get_api();
    api->run_task("installation_update");  // reads where Rime puts its snapshots
    return int(typing::exportUserData(api, std::filesystem::u8path(personal), std::filesystem::u8path(folder)));
  }, 0);
}

extern "C" int oc_userdata_import(const char* personal, const char* folder) {
  return guarded([&] {
    auto* api = rime_get_api();
    api->run_task("installation_update");
    return int(typing::importUserData(api, std::filesystem::u8path(personal), std::filesystem::u8path(folder)));
  }, 0);
}

extern "C" int oc_userdata_forget(const char* personal) {
  return guarded([&] {
    typing::Personal mine;
    mine.open(std::filesystem::u8path(personal));
    mine.clear();
    return int(mine.save());
  }, 0);
}
