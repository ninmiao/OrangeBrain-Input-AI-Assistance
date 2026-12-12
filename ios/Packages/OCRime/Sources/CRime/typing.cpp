#include "CRime.h"
#include "../../../../../shared/native-core/src/typing.h"
#include <cstring>
#include <memory>

namespace {
std::unique_ptr<orangecell::typing::Index> activeIndex;
std::filesystem::path activePath;
}

extern "C" void oc_typing_release() {
  activeIndex.reset();
  activePath.clear();
}

extern "C" int oc_typing_plan(const char* directory, const char* schema, const char* input,
                              char* output, int capacity) {
  if (!directory || !schema || !input || !output || capacity <= 0) return -1;
  const std::string_view name(schema);
  const bool wanxiang = name == "orangecell_wanxiang" || name == "orangecell_wanxiang_lts";
  if (!wanxiang && name != "rime_ai_simp") return -1;
  const auto path = std::filesystem::path(directory) /
      (wanxiang ? "typing-wanxiang.tsv" : "typing-ice.tsv");
  if (activePath != path || !activeIndex) {
    oc_typing_release();
    activeIndex = std::make_unique<orangecell::typing::Index>(path);
    activePath = path;
  }
  const auto plan = activeIndex->search(input);
  if (plan.alternatives.empty()) return -1;
  std::string rows;
  for (const auto& item : plan.alternatives)
    rows += item.text + "\t" + item.spelling + "\n";
  if (rows.size() >= static_cast<size_t>(capacity)) return -1;
  std::memcpy(output, rows.c_str(), rows.size() + 1);
  return static_cast<int>(plan.keepFirst());
}
