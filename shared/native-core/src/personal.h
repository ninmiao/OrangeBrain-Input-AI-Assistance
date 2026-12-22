// SPDX-License-Identifier: GPL-3.0-or-later
// Learning from what was typed and what was chosen: this person's slips, and the exact strings they corrected before.
// New words are not kept here; learner.h gives them to Rime's own user dictionary.
#pragma once

#include <algorithm>
#include <charconv>
#include <cmath>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <map>
#include <random>
#include <sstream>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include "spelling.h"

namespace orangecell::typing {

// How sure it is that the text is what the person wanted.
enum class Source {
  Default = 0,  // the first candidate, taken with space
  Choice = 1,   // picked from the list
  Ai = 2,       // an AI correction, picked
};

struct Slip {
  enum Kind : uint8_t { Substitute, Drop, Extra, Swap } kind;
  char first;   // Substitute: letter wanted. Drop: letter before, 0 at the start of a syllable.
  char second;  // Substitute: letter typed. Drop: letter left out.
};

struct Piece {  // a run of characters without punctuation, one syllable per character
  std::string text;
  std::vector<std::string> syllables;
};

struct Lesson {
  std::string typed;   // letters only
  std::string text;    // what was chosen
  std::string pinyin;  // letters only
  std::vector<Piece> pieces;
  std::vector<Slip> slips;
  bool insisted = false;  // nothing was wrong, but another spelling had been put in front of it
  bool useful() const { return !pieces.empty(); }
};

inline std::vector<std::string_view> characters(std::string_view text) {
  std::vector<std::string_view> result;
  for (size_t at = 0; at < text.size();) {
    const auto lead = static_cast<unsigned char>(text[at]);
    const size_t size = lead < 0x80 ? 1 : lead < 0xe0 ? 2 : lead < 0xf0 ? 3 : 4;
    result.push_back(text.substr(at, size));
    at += size;
  }
  return result;
}

class Readings {
 public:
  struct Reading { std::string_view syllable; float cost; };
  explicit Readings(const std::filesystem::path& path) {
    std::ifstream file(path, std::ios::binary | std::ios::ate);
    const auto size = file.tellg();
    if (size <= 0 || size > 8 * 1024 * 1024) return;
    data_.resize(size_t(size));
    file.seekg(0);
    if (!file.read(data_.data(), size) || data_.back() != '\n') { data_.clear(); return; }
    for (size_t start = 0; start < data_.size(); start = data_.find('\n', start) + 1) rows_.push_back(uint32_t(start));
  }
  bool loaded() const { return !rows_.empty(); }
  std::vector<Reading> of(std::string_view character) const {
    std::vector<Reading> result;
    const auto key = [&](uint32_t start) {
      const std::string_view row(data_.data() + start, data_.size() - start);
      return row.substr(0, row.find('\t'));
    };
    const auto row = std::lower_bound(rows_.begin(), rows_.end(), character,
                                      [&](uint32_t start, std::string_view wanted) { return key(start) < wanted; });
    if (row == rows_.end() || key(*row) != character) return result;
    std::string_view rest(data_.data() + *row, data_.find('\n', *row) - *row);
    rest.remove_prefix(character.size() + 1);
    while (!rest.empty()) {
      const auto entry = rest.substr(0, rest.find(','));
      rest.remove_prefix((std::min)(rest.size(), entry.size() + 1));
      const auto colon = entry.find(':');
      if (colon == entry.npos) break;
      int share = 0;
      std::from_chars(entry.data() + colon + 1, entry.data() + entry.size(), share);
      result.push_back({entry.substr(0, colon), -0.3f * std::log(float((std::max)(1, share)) / 1000)});
    }
    return result;
  }

 private:
  std::string data_;
  std::vector<uint32_t> rows_;
};

// The likeliest slips that turn these syllables into `typed`.
inline std::vector<Slip> align(std::string_view typed, const std::vector<std::string_view>& syllables) {
  std::string wanted, before;  // `before`: the letter ahead of each one, 0 at the start of a syllable
  for (const auto syllable : syllables)
    for (size_t i = 0; i < syllable.size(); ++i) {
      before += i ? syllable[i - 1] : char(0);
      wanted += syllable[i];
    }
  const size_t n = wanted.size(), m = typed.size(), width = m + 1;
  struct Cell { float cost = 1e9f; char move = 0; };
  std::vector<Cell> table((n + 1) * width);
  table[0].cost = 0;
  const auto better = [](Cell& cell, float cost, char move) { if (cost < cell.cost) cell = {cost, move}; };
  for (size_t i = 0; i <= n; ++i)
    for (size_t j = 0; j <= m; ++j) {
      auto& cell = table[i * width + j];
      if (i && j) better(cell, table[(i - 1) * width + j - 1].cost + SlipCost::substitute(wanted[i - 1], typed[j - 1]), 'm');
      if (i) better(cell, table[(i - 1) * width + j].cost + SlipCost::drop(before[i - 1], wanted[i - 1]), 'd');
      if (j) better(cell, table[i * width + j - 1].cost + SlipCost::extra(typed, j - 1), 'i');
      if (i > 1 && j > 1 && wanted[i - 1] == typed[j - 2] && wanted[i - 2] == typed[j - 1] && wanted[i - 1] != wanted[i - 2])
        better(cell, table[(i - 2) * width + j - 2].cost + SlipCost::kSwap, 's');
    }
  std::vector<Slip> slips;
  for (size_t i = n, j = m; i || j;) {
    switch (table[i * width + j].move) {
      case 'm':
        if (wanted[i - 1] != typed[j - 1]) slips.push_back({Slip::Substitute, wanted[i - 1], typed[j - 1]});
        --i, --j;
        break;
      case 'd': slips.push_back({Slip::Drop, before[i - 1], wanted[i - 1]}); --i; break;
      case 'i': slips.push_back({Slip::Extra, 0, typed[j - 1]}); --j; break;
      default: slips.push_back({Slip::Swap, wanted[i - 2], wanted[i - 1]}); i -= 2; j -= 2;
    }
  }
  std::reverse(slips.begin(), slips.end());
  return slips;
}

// Which pinyin the chosen text stands for, given the letters that were typed. AI returns only text, so every
// reading of every character is tried and the combination nearest to the letters wins; this also settles 多音字.
inline Lesson study(const Readings& readings, std::string_view raw, const std::string& text) {
  static constexpr std::string_view skipped[] = {"，", "。", "！", "？", "、", "：", "；", "…", "“", "”", "‘", "’",
                                                 "《", "》", "（", "）", "—", "·", "～", ",", ".", "!", "?", " ", ":", ";", "(", ")"};
  Lesson lesson;
  for (char letter : raw) {
    if (letter >= 'a' && letter <= 'z') lesson.typed += letter;
    else if (letter != '\'' && letter != ' ') return {};
  }
  const auto& typed = lesson.typed;
  const size_t m = typed.size();
  if (m < 2 || m > 160 || text.empty() || text.size() > 360 || !readings.loaded()) return {};

  struct Way {  // one choice of readings so far
    std::vector<std::string_view> syllables;
    std::vector<float> row, above;  // edit costs against every length of `typed`, for the last two letters
    char last = 0;
    float likely = 0, rank = 0;
  };
  const auto extend = [&](Way& way, char before, char letter) {
    std::vector<float> next(m + 1);
    for (size_t j = 0; j <= m; ++j) {
      float cost = way.row[j] + SlipCost::drop(before, letter);
      if (j) {
        cost = (std::min)(cost, way.row[j - 1] + SlipCost::substitute(letter, typed[j - 1]));
        cost = (std::min)(cost, next[j - 1] + SlipCost::extra(typed, j - 1));
      }
      if (j > 1 && !way.above.empty() && letter == typed[j - 2] && way.last == typed[j - 1] && letter != way.last)
        cost = (std::min)(cost, way.above[j - 2] + SlipCost::kSwap);
      next[j] = cost;
    }
    way.above = std::move(way.row);
    way.row = std::move(next);
    way.last = letter;
  };
  std::vector<Way> ways(1);
  ways[0].row.resize(m + 1);
  for (size_t j = 1; j <= m; ++j) ways[0].row[j] = ways[0].row[j - 1] + SlipCost::extra(typed, j - 1);
  std::vector<std::string_view> spoken;
  std::vector<size_t> starts;  // of the pieces, in `spoken`
  bool open = false;
  for (const auto character : characters(text)) {
    if (std::find(std::begin(skipped), std::end(skipped), character) != std::end(skipped)) { open = false; continue; }
    const auto options = readings.of(character);
    if (options.empty()) return {};  // letters, digits, traditional forms without a reading: not learned
    if (!open) starts.push_back(spoken.size());
    open = true;
    spoken.push_back(character);
    std::vector<Way> next;
    for (const auto& way : ways)
      for (const auto& option : options) {
        Way longer = way;
        char before = 0;
        for (char letter : option.syllable) { extend(longer, before, letter); before = letter; }
        longer.syllables.push_back(option.syllable);
        longer.likely += option.cost;
        longer.rank = longer.likely + *std::min_element(longer.row.begin(), longer.row.end());
        next.push_back(std::move(longer));
      }
    std::sort(next.begin(), next.end(), [](const Way& a, const Way& b) { return a.rank < b.rank; });
    if (next.size() > 6) next.resize(6);
    ways = std::move(next);
  }
  if (spoken.empty()) return {};
  const auto& best = *std::min_element(ways.begin(), ways.end(), [&](const Way& a, const Way& b) {
    return a.row[m] + a.likely < b.row[m] + b.likely;
  });
  for (const auto syllable : best.syllables) lesson.pinyin += syllable;
  lesson.slips = align(typed, best.syllables);

  // Too far from the letters: initials, a completion, or AI that rewrote the text. Nothing to learn about typing.
  size_t weight = 0, run = 0;
  for (const auto& slip : lesson.slips) {
    run = slip.kind == Slip::Drop ? run + 1 : 0;
    const bool distant = slip.kind == Slip::Substitute && !SlipCost::adjacency(slip.first, slip.second);
    weight += distant || run == 2 ? 2 : 1;
  }
  if (weight > (std::max)(size_t(1), m / 4)) return {};
  for (size_t k = 0; k < starts.size(); ++k) {
    Piece piece;
    for (size_t i = starts[k]; i < (k + 1 < starts.size() ? starts[k + 1] : spoken.size()); ++i) {
      piece.text += spoken[i];
      piece.syllables.emplace_back(best.syllables[i]);
    }
    lesson.pieces.push_back(std::move(piece));
  }
  lesson.text = text;
  return lesson;
}

struct Remembered {
  std::string typed, text;
  uint32_t count = 0;
  int64_t used = 0;  // seconds since 1970
};

class Personal {
 public:
  static constexpr size_t kMostRemembered = 5000;

  // Reads the file, or starts empty. A damaged file is set aside, never overwritten in silence.
  void open(const std::filesystem::path& file) {
    file_ = file;
    reset();
    std::ifstream input(file, std::ios::binary);
    if (input) {
      std::stringstream text;
      text << input.rdbuf();
      input.close();
      if (!read(text.str(), true)) {
        std::error_code error;
        auto aside = file;
        aside += ".damaged";
        std::filesystem::rename(file, aside, error);
        reset();
      }
    }
    if (device_.empty()) {
      std::random_device random;
      static constexpr char digits[] = "0123456789abcdef";
      for (int i = 0; i < 12; ++i) device_ += digits[random() % 16];
    }
    refresh();
    changed_ = false;
  }
  bool opened() const { return !file_.empty(); }

  bool save() {
    if (!changed_ || file_.empty()) return true;
    auto part = file_;
    part += ".part";
    std::error_code error;
    {
      std::ofstream output(part, std::ios::binary | std::ios::trunc);
      output << dump();
      if (!output.flush()) { output.close(); std::filesystem::remove(part, error); return false; }
    }
    std::filesystem::rename(part, file_, error);
    if (error) return false;
    changed_ = false;
    return true;
  }

  const Habits& habits() const { return habits_; }

  void record(const Lesson& lesson, Source source, int64_t now) {
    if (!lesson.useful()) return;
    // Taking the first candidate says less than picking one, unless everything was typed right anyway.
    const uint32_t weight = source == Source::Default && !lesson.slips.empty() ? 1 : kWhole;
    auto& own = counts_[device_];
    for (const auto& piece : lesson.pieces)
      for (const auto& syllable : piece.syllables) {
        char before = 0;
        for (char letter : syllable) {
          own[{'c', before ? before : '-', letter}] += weight;  // chances to drop `letter` after `before`
          own[{'l', letter, '-'}] += weight;                    // chances to hit something else instead of `letter`
          before = letter;
        }
      }
    for (const auto& slip : lesson.slips) {
      if (slip.kind == Slip::Drop) own[{'d', slip.first ? slip.first : '-', slip.second}] += weight;
      if (slip.kind == Slip::Substitute) own[{'s', slip.first, slip.second}] += weight;
    }
    if (source != Source::Default && (!lesson.slips.empty() || lesson.insisted)) {
      auto& entry = remembered_[lesson.typed][lesson.text];
      entry.first += 1;
      entry.second = now;
      trim();
    }
    refresh();
    changed_ = true;
  }

  // What was chosen before for exactly these letters, most used first.
  std::vector<Remembered> recall(const std::string& typed) const {
    std::vector<Remembered> result;
    const auto found = remembered_.find(typed);
    if (found == remembered_.end()) return result;
    for (const auto& [text, entry] : found->second) result.push_back({typed, text, entry.first, entry.second});
    std::sort(result.begin(), result.end(), [](const Remembered& a, const Remembered& b) {
      return a.count != b.count ? a.count > b.count : a.used > b.used;
    });
    return result;
  }
  std::vector<Remembered> all() const {
    std::vector<Remembered> result;
    for (const auto& [typed, texts] : remembered_)
      for (const auto& [text, entry] : texts) result.push_back({typed, text, entry.first, entry.second});
    std::sort(result.begin(), result.end(), [](const Remembered& a, const Remembered& b) {
      return a.used != b.used ? a.used > b.used : a.typed < b.typed;
    });
    return result;
  }
  bool forget(const std::string& typed, const std::string& text) {
    const auto found = remembered_.find(typed);
    if (found == remembered_.end() || !found->second.erase(text)) return false;
    if (found->second.empty()) remembered_.erase(found);
    return changed_ = true;
  }
  void clear() {
    counts_.clear();
    remembered_.clear();
    refresh();
    changed_ = true;
  }
  // Adds another copy of this file. Every device counts on its own row, so reading a backup twice changes nothing.
  bool merge(const std::string& contents) {
    Personal other;
    if (!other.read(contents, false)) return false;
    for (const auto& [device, counts] : other.counts_) {
      auto& mine = counts_[device];
      for (const auto& [key, count] : counts) mine[key] = (std::max)(mine[key], count);
    }
    for (const auto& [typed, texts] : other.remembered_)
      for (const auto& [text, entry] : texts) {
        auto& mine = remembered_[typed][text];
        mine.first = (std::max)(mine.first, entry.first);
        mine.second = (std::max)(mine.second, entry.second);
      }
    trim();
    refresh();
    return changed_ = true;
  }

  std::string dump() const {
    std::string out = std::string(kHeader) + "\ndevice\t" + device_ + "\n";
    for (const auto& [device, counts] : counts_)
      for (const auto& [key, count] : counts)
        out += std::string("count\t") + device + '\t' + key.kind + '\t' + key.a + '\t' + key.b + '\t' + std::to_string(count) + '\n';
    for (const auto& [typed, texts] : remembered_)
      for (const auto& [text, entry] : texts)
        out += "text\t" + typed + '\t' + text + '\t' + std::to_string(entry.first) + '\t' + std::to_string(entry.second) + '\n';
    return out;
  }

 private:
  static constexpr std::string_view kHeader = "OrangeCell personal 1";
  static constexpr uint32_t kWhole = 3;  // counts are in thirds
  struct Key {
    char kind, a, b;
    bool operator<(const Key& other) const {
      return kind != other.kind ? kind < other.kind : a != other.a ? a < other.a : b < other.b;
    }
  };

  void reset() { device_.clear(); counts_.clear(); remembered_.clear(); }

  bool read(const std::string& contents, bool own) {
    std::istringstream input(contents);
    std::string line;
    if (!std::getline(input, line) || line != kHeader) return false;
    const auto letter = [](const std::string& field) { return field.size() == 1 && (field[0] == '-' || (field[0] >= 'a' && field[0] <= 'z')); };
    const auto number = [](const std::string& field, auto& value) {
      const auto end = field.data() + field.size();
      const auto result = std::from_chars(field.data(), end, value);
      return result.ec == std::errc{} && result.ptr == end && value >= 0;
    };
    size_t rows = 0;
    while (std::getline(input, line)) {
      if (line.empty() || ++rows > 200000 || line.size() > 1000) continue;
      std::vector<std::string> field(1);
      for (char ch : line) { if (ch == '\t') field.emplace_back(); else field.back() += ch; }
      if (field[0] == "device" && field.size() == 2) {
        if (own && field[1].size() <= 32) device_ = field[1];
      } else if (field[0] == "count" && field.size() == 6 && field[1].size() <= 32 && field[2].size() == 1 &&
                 std::string_view("clds").find(field[2][0]) != std::string_view::npos && letter(field[3]) && letter(field[4])) {
        uint32_t count = 0;
        if (number(field[5], count)) counts_[field[1]][{field[2][0], field[3][0], field[4][0]}] = count;
      } else if (field[0] == "text" && field.size() == 5 && !field[1].empty() && !field[2].empty() &&
                 field[1].find_first_not_of("abcdefghijklmnopqrstuvwxyz") == std::string::npos) {
        std::pair<uint32_t, int64_t> entry{};
        if (number(field[3], entry.first) && number(field[4], entry.second)) remembered_[field[1]][field[2]] = entry;
      }
    }
    return true;
  }

  void trim() {
    size_t size = 0;
    for (const auto& [typed, texts] : remembered_) size += texts.size();
    if (size <= kMostRemembered) return;
    auto oldest = all();
    for (size_t i = kMostRemembered * 9 / 10; i < oldest.size(); ++i) forget(oldest[i].typed, oldest[i].text);
  }

  // Slip costs start at the general ones and move to this person's own rate as evidence comes in.
  void refresh() {
    std::map<Key, double> total;
    for (const auto& [device, counts] : counts_)
      for (const auto& [key, count] : counts) total[key] += double(count) / kWhole;
    habits_ = Habits();
    for (const auto& [key, times] : total) {
      if ((key.kind != 'd' && key.kind != 's') || times < 2 || key.b == '-' || (key.kind == 's' && key.a == '-')) continue;
      const bool drop = key.kind == 'd';
      const char before = key.a == '-' ? char(0) : key.a;
      const auto chance = total.find(drop ? Key{'c', key.a, key.b} : Key{'l', key.a, '-'});
      const double chances = (std::max)(times, chance == total.end() ? times : chance->second);
      const float general = drop ? SlipCost::drop(before, key.b) : SlipCost::substitute(key.a, key.b);
      const float own = float(-std::log((std::exp(-double(general)) * 20 + times) / (20 + chances)));
      auto& slot = drop ? habits_.dropped[Habits::dropIndex(before, key.b)] : habits_.substituted[Habits::substituteIndex(key.a, key.b)];
      slot = (std::min)(general, (std::max)(1.0f, own));
    }
  }

  std::filesystem::path file_;
  std::string device_;
  std::map<std::string, std::map<Key, uint32_t>> counts_;
  std::map<std::string, std::map<std::string, std::pair<uint32_t, int64_t>>> remembered_;
  Habits habits_;
  bool changed_ = false;
};

}  // namespace orangecell::typing
