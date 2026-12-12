#pragma once

#include <algorithm>
#include <charconv>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <string>
#include <string_view>
#include <vector>

namespace orangecell::typing {

struct Suggestion {
  std::string text;
  std::string spelling;
  int score;
};

struct Plan {
  size_t exact = 0;
  std::vector<Suggestion> alternatives;

  size_t keepFirst() const {
    if (exact) return (std::min)(size_t(8), (std::max)(size_t(3), exact));
    return alternatives.empty() || alternatives.front().score < 26 ? 1 : 0;
  }
};

class Index {
 public:
  explicit Index(const std::filesystem::path& path) {
    std::ifstream file(path, std::ios::binary | std::ios::ate);
    const auto size = file.tellg();
    if (size <= 0 || size > 16 * 1024 * 1024) return;
    data_.resize(static_cast<size_t>(size));
    file.seekg(0);
    if (!file.read(data_.data(), size) || data_.back() != '\n') return;
    for (size_t start = 0; start < data_.size();) {
      offsets_.push_back(static_cast<uint32_t>(start));
      start = data_.find('\n', start) + 1;
    }
  }

  Plan search(const std::string& raw) const {
    Plan plan;
    if (offsets_.empty() || raw.size() < 4 || raw.size() > 18 ||
        raw.find_first_not_of("abcdefghijklmnopqrstuvwxyz") != raw.npos)
      return plan;
    const auto lookup = [&](const std::string& spelling, int penalty) {
      const auto first = std::lower_bound(offsets_.begin(), offsets_.end(), spelling,
          [&](uint32_t offset, std::string_view key) {
            return reading(offset) < key;
          });
      for (auto it = first; it != offsets_.end() && reading(*it) == spelling; ++it) {
        if (spelling == raw) {
          ++plan.exact;
          continue;
        }
        const auto start = *it + spelling.size() + 1;
        const auto end = data_.find('\n', start);
        if (end == data_.npos || end <= start) break;
        int frequency = 0;
        const auto result = std::from_chars(data_.data() + start, data_.data() + end, frequency);
        if (result.ec != std::errc{} || result.ptr >= data_.data() + end ||
            *result.ptr != '\t' || frequency < 4 || frequency > 200 || result.ptr + 1 == data_.data() + end)
          break;
        const auto word = result.ptr + 1;
        plan.alternatives.push_back({std::string(word, data_.data() + end), spelling, frequency - penalty});
      }
    };
    lookup(raw, 0);
    for (size_t pos = 0; pos < raw.size(); ++pos) {
      std::string variant = raw;
      if (pos + 1 < raw.size() && raw[pos] != raw[pos + 1]) {
        std::swap(variant[pos], variant[pos + 1]);
        lookup(variant, 0);
        variant = raw;
      }
      if (!pos || raw[pos] != raw[pos - 1]) {
        variant.erase(pos, 1);
        lookup(variant, pos + 1 < raw.size() && raw[pos] == raw[pos + 1] ? 0 : 11);
        variant = raw;
      }
      for (char key : neighbors(raw[pos])) {
        variant[pos] = key;
        lookup(variant, 6);
      }
    }
    for (size_t pos = 0; pos <= raw.size(); ++pos) {
      std::string variant = raw;
      variant.insert(pos, 1, 'a');
      for (char key = 'a'; key <= 'z'; ++key) {
        if (pos && raw[pos - 1] == key) continue;
        variant[pos] = key;
        lookup(variant, key == 'n' || key == 'g' || key == 'h' ? 10 : 17);
      }
    }
    auto& words = plan.alternatives;
    std::stable_sort(words.begin(), words.end(), [](const Suggestion& left, const Suggestion& right) {
      return left.score > right.score;
    });
    if (words.empty()) return plan;
    const auto bestReading = words.front().spelling;
    words.erase(std::remove_if(words.begin(), words.end(), [&](const Suggestion& word) {
      if (plan.exact >= 7) return word.score < 26;
      return word.score < 4 && (plan.exact || word.spelling != bestReading);
    }), words.end());
    if (!plan.exact && words.size() > 5) {
      std::stable_partition(words.begin() + 5, words.end(), [&](const Suggestion& word) {
        return word.spelling == bestReading;
      });
    }
    const size_t limit = plan.exact ? (plan.exact >= 7 ? 2 : 6) : 9;
    if (words.size() > limit) words.resize(limit);
    return plan;
  }

 private:
  std::string_view reading(uint32_t offset) const {
    const std::string_view row(data_.data() + offset, data_.size() - offset);
    return row.substr(0, row.find('\t'));
  }

 public:
  static std::string_view neighbors(char key) {
    if (key < 'a' || key > 'z') return {};
    static constexpr std::string_view adjacent[] = {
        "qwsz", "vghn", "xdfv", "serfcx", "wsdr", "drtgvc", "ftyhbv",
        "gyujnb", "ujko", "huikmn", "jiolm", "kop", "njk", "bhjm",
        "iklp", "ol", "wa", "edft", "awedxz", "rfgy", "yhji", "cfgb",
        "qase", "zsdc", "tghu", "asx"};
    return adjacent[key - 'a'];
  }

 private:
  std::string data_;
  std::vector<uint32_t> offsets_;
};

inline Plan suggest(const std::filesystem::path& directory, const std::string& schema,
                    const std::string& input) {
  if (schema == "orangecell_wanxiang" || schema == "orangecell_wanxiang_lts") {
    static const Index wanxiang(directory / "typing-wanxiang.tsv");
    return wanxiang.search(input);
  }
  if (schema == "rime_ai_simp") {
    static const Index ice(directory / "typing-ice.tsv");
    return ice.search(input);
  }
  return {};
}

}
