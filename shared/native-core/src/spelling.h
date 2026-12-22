// SPDX-License-Identifier: GPL-3.0-or-later
// Between the letters that were typed and the pinyin that was meant. No words here: Rime turns pinyin into text.
#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <limits>
#include <string>
#include <string_view>
#include <vector>

namespace orangecell::typing {

// What one tap says about each letter: 0 for the key that was hit, more the further away a key is.
using TapCost = std::array<float, 26>;
struct Tap {
  char letter = 0;
  bool known = false;  // false: typed without coordinates, use the fixed neighbour costs
  TapCost cost{};
};

// Costs are natural-log odds: about how surprising it is that this slip happened.
struct SlipCost {
  static constexpr float kRow = 4.0f, kNextRow = 5.0f, kFar = 9.0f, kSoftDrop = 5.0f, kDrop = 6.5f,
                         kDouble = 4.5f, kGraze = 5.5f, kExtra = 9.0f, kSwap = 4.5f;

  // 1: beside it on the same row, 2: touching it on the next row, 0: neither.
  static int adjacency(char a, char b) {
    static const auto table = [] {
      std::array<std::array<uint8_t, 26>, 26> touching{};
      constexpr std::string_view rows[] = {"qwertyuiop", "asdfghjkl", "zxcvbnm"};
      constexpr float offsets[] = {0.0f, 0.5f, 1.5f};
      for (int r = 0; r < 3; ++r)
        for (size_t i = 0; i < rows[r].size(); ++i)
          for (int q = 0; q < 3; ++q)
            for (size_t j = 0; j < rows[q].size(); ++j) {
              const float dx = std::fabs(offsets[r] + float(i) - offsets[q] - float(j));
              auto& cell = touching[size_t(rows[r][i] - 'a')][size_t(rows[q][j] - 'a')];
              if (r == q && dx == 1.0f) cell = 1;
              if (std::abs(r - q) == 1 && dx < 0.67f) cell = 2;
            }
      return touching;
    }();
    return table[size_t(a - 'a')][size_t(b - 'a')];
  }
  static float substitute(char wanted, char typed) {
    if (wanted == typed) return 0;
    const int side = adjacency(wanted, typed);
    return side == 1 ? kRow : side == 2 ? kNextRow : kFar;
  }
  static float drop(char before, char letter) {
    return before && (letter == 'n' || letter == 'g' || letter == 'h') ? kSoftDrop : kDrop;
  }
  static float extra(std::string_view typed, size_t at) {
    if (at && typed[at] == typed[at - 1]) return kDouble;
    if ((at && adjacency(typed[at], typed[at - 1])) ||
        (at + 1 < typed.size() && adjacency(typed[at], typed[at + 1]))) return kGraze;
    return kExtra;
  }
};

// What this person tends to do, in the same unit. Negative: nothing known, use SlipCost.
struct Habits {
  std::array<float, 27 * 26> dropped;      // [letter before, 26 = start of syllable][letter left out]
  std::array<float, 26 * 26> substituted;  // [letter wanted][letter typed]
  Habits() { dropped.fill(-1); substituted.fill(-1); }

  static size_t dropIndex(char before, char letter) {
    return (before ? size_t(before - 'a') : 26) * 26 + size_t(letter - 'a');
  }
  static size_t substituteIndex(char wanted, char typed) {
    return size_t(wanted - 'a') * 26 + size_t(typed - 'a');
  }
  float drop(char before, char letter) const {
    const float own = dropped[dropIndex(before, letter)];
    return own >= 0 ? own : SlipCost::drop(before, letter);
  }
  float substitute(char wanted, char typed, const Tap* tap) const {
    if (wanted == typed) return 0;
    const float own = substituted[substituteIndex(wanted, typed)];
    if (tap && tap->known) {
      const float seen = tap->cost[size_t(wanted - 'a')];
      return own >= 0 ? (std::min)(own, seen) : seen;
    }
    return own >= 0 ? own : SlipCost::substitute(wanted, typed);
  }
};

struct Spelling {
  std::string text;                               // letters only
  std::vector<std::pair<size_t, size_t>> bounds;  // end of each syllable: in `text`, in what was typed
  float cost = 0;
  size_t initials = 0;    // letters standing for a whole syllable
  size_t runs = 0;        // groups of such letters next to each other
  bool complete = false;  // no initials and no unfinished last syllable
  size_t syllables() const { return bounds.size(); }
};

struct Guess {
  bool changed = false;
  Spelling spelling;  // the better spelling when `changed`
};

class Syllables {
 public:
  static constexpr size_t kLongest = 60;  // letters

  explicit Syllables(const std::filesystem::path& path) {
    std::ifstream file(path, std::ios::binary);
    std::string line;
    if (!std::getline(file, line) || line != "OCSY1" || !std::getline(file, line)) return;
    const int count = std::atoi(line.c_str());
    if (count < 1 || count > 1000) return;
    std::vector<std::string> names;
    for (int i = 0; i < count; ++i) {
      if (!std::getline(file, line) || line.empty() || line.size() > 8 ||
          line.find_first_not_of("abcdefghijklmnopqrstuvwxyz") != line.npos) return;
      names.push_back(line);
    }
    std::vector<uint8_t> costs(size_t(count + 1) * size_t(count));
    if (!file.read(reinterpret_cast<char*>(costs.data()), std::streamsize(costs.size()))) return;
    nodes_.emplace_back();
    for (int id = 0; id < count; ++id) {
      size_t node = 0;
      for (char letter : names[size_t(id)]) {
        auto next = nodes_[node].child[size_t(letter - 'a')];
        if (!next) {
          next = uint16_t(nodes_.size());
          nodes_[node].child[size_t(letter - 'a')] = next;
          nodes_.emplace_back();
          nodes_.back().letter = letter;
          nodes_.back().parent = uint16_t(node);
        }
        node = next;
      }
      nodes_[node].syllable = int16_t(id);
      // Likeliest syllable that starts this way: the cost of an unfinished one.
      const float alone = float(costs[size_t(count) * size_t(count) + size_t(id)]) / 12;
      for (size_t at = node; at; at = nodes_[at].parent) nodes_[at].likeliest = (std::min)(nodes_[at].likeliest, alone);
    }
    costs_ = std::move(costs);
    names_ = std::move(names);
  }

  bool loaded() const { return !names_.empty(); }
  bool contains(std::string_view name) const {
    return std::binary_search(names_.begin(), names_.end(), name);
  }

  // The likeliest pinyin for these letters, if it beats reading them as typed by a clear margin.
  // `taps` is empty or holds one entry per letter.
  Guess guess(const std::string& typed, const std::vector<Tap>& taps, const Habits& habits,
              float margin = 1.0f) const {
    Guess result;
    if (!loaded() || typed.size() < 2 || typed.size() > kLongest || (!taps.empty() && taps.size() != typed.size()) ||
        typed.find_first_not_of("abcdefghijklmnopqrstuvwxyz") != typed.npos) return result;
    Spelling asTyped, best;
    const bool readable = decode(typed, taps, habits, false, asTyped);
    // One finished syllable is what was meant, whatever else is close to it.
    if (contains(typed)) return result;
    // Mostly initials (`zhgrm`) is shorthand, not a slip, unless the taps themselves point at other keys.
    const bool shorthand = readable && typed.size() <= kShorthand && asTyped.runs == 1 &&
                           asTyped.initials * 2 > asTyped.syllables();
    if (shorthand && taps.empty()) return result;
    if (!decode(typed, taps, habits, true, best) || best.text == typed) return result;
    if (shorthand && best.text.size() != typed.size()) return result;
    if (readable && asTyped.cost - best.cost <= margin) return result;
    if (!readable && best.cost > 6.0f * float(best.syllables()) + 7.0f) return result;
    result.changed = true;
    result.spelling = std::move(best);
    return result;
  }

 private:
  struct Node {
    std::array<uint16_t, 26> child{};
    int16_t syllable = -1;
    uint16_t parent = 0;
    char letter = 0;
    float likeliest = 1e9f;
  };
  struct Step {  // one more syllable on the way from the first letter to the last
    float cost;
    int previous;  // index into the pool, -1 at the start
    uint16_t node;
    uint16_t end;  // letters used so far
    bool finished;
  };
  struct Walk { uint16_t node; uint16_t at; float cost; uint8_t slips; };

  static constexpr float kLanguage = 0.8f, kUnfinished = 0.5f, kSyllableLimit = 13.0f;
  // An initial standing for its whole syllable: cheap where shorthand is usual (short inputs, first or after
  // another initial), otherwise about as unlikely as a slip.
  static constexpr float kInitial = 4.0f, kNextInitial = 1.0f;
  static constexpr size_t kShorthand = 10;
  static constexpr size_t kBeam = 14, kSameLast = 3;

  float follows(int before, int syllable) const {
    const size_t row = before < 0 ? names_.size() : size_t(before);
    return float(costs_[row * names_.size() + size_t(syllable)]) / 12;
  }
  float alone(const Node& node) const { return node.syllable < 0 ? 1e9f : follows(-1, node.syllable); }
  static bool isInitial(std::string_view letters) {
    if (letters.size() == 2) return letters == "zh" || letters == "ch" || letters == "sh";
    return letters.size() == 1 && std::string_view("aeiouv").find(letters[0]) == letters.npos;
  }

  bool decode(const std::string& typed, const std::vector<Tap>& taps, const Habits& habits, bool slips,
              Spelling& result) const {
    const size_t n = typed.size();
    std::vector<Step> pool;
    std::vector<std::vector<int>> reached(n + 1);
    std::vector<Walk> stack;
    std::vector<float> ends(nodes_.size() * (n + 1), -1);  // cheapest way from here to (node, letters used)
    std::vector<std::pair<uint16_t, uint16_t>> touched;
    std::vector<int> beam;
    for (size_t from = 0; from < n; ++from) {
      auto& here = reached[from];
      if (from && here.empty()) continue;
      std::sort(here.begin(), here.end(), [&](int a, int b) { return pool[size_t(a)].cost < pool[size_t(b)].cost; });
      beam.clear();
      for (int index : here) {
        const auto same = std::count_if(beam.begin(), beam.end(), [&](int other) {
          return pool[size_t(other)].node == pool[size_t(index)].node;
        });
        if (size_t(same) < kSameLast) beam.push_back(index);
        if (beam.size() == kBeam) break;
      }
      if (!from) beam.push_back(-1);

      touched.clear();
      stack.assign(1, {0, uint16_t(from), 0, 0});
      while (!stack.empty()) {
        const Walk walk = stack.back();
        stack.pop_back();
        const Node& node = nodes_[walk.node];
        if (walk.node && walk.at > from) {
          auto& known = ends[walk.node * (n + 1) + walk.at];
          if (known < 0) touched.emplace_back(walk.node, walk.at);
          if (known < 0 || walk.cost < known) known = walk.cost;
        }
        const size_t at = walk.at;
        const auto push = [&](uint16_t next, size_t end, float more, int slip) {
          const float cost = walk.cost + more;
          if (cost < kSyllableLimit && walk.slips + slip <= 1)
            stack.push_back({next, uint16_t(end), cost, uint8_t(walk.slips + slip)});
        };
        if (at < n) {
          const char got = typed[at];
          if (!slips) {
            if (const auto next = node.child[size_t(got - 'a')]) push(next, at + 1, 0, 0);
            continue;
          }
          const Tap* tap = taps.empty() ? nullptr : &taps[at];
          for (size_t letter = 0; letter < 26; ++letter) {
            const auto next = node.child[letter];
            if (!next) continue;
            const float cost = habits.substitute(char('a' + letter), got, tap);
            if (cost < 8.5f) push(next, at + 1, cost, 0);
            if (at + 1 < n && !walk.slips && typed[at + 1] == char('a' + letter) && got != typed[at + 1])
              if (const auto second = nodes_[next].child[size_t(got - 'a')]) push(second, at + 2, SlipCost::kSwap, 1);
          }
          if (!walk.slips) push(walk.node, at + 1, SlipCost::extra(typed, at), 1);
        }
        if (slips && !walk.slips)
          for (size_t letter = 0; letter < 26; ++letter)
            if (const auto next = node.child[letter]) push(next, at, habits.drop(node.letter, char('a' + letter)), 1);
      }

      for (const auto& place : touched) {
        const uint16_t id = place.first, end = place.second;
        auto& slot = ends[size_t(id) * (n + 1) + end];
        const float own = slot;
        slot = -1;
        const Node& node = nodes_[id];
        const auto reach = [&](int previous, float cost, bool finished) {
          const float before = previous < 0 ? 0 : pool[size_t(previous)].cost;
          reached[end].push_back(int(pool.size()));
          pool.push_back({before + own + cost, previous, id, end, finished});
        };
        const auto letters = [&] {
          std::string text;
          for (size_t at = id; at; at = nodes_[at].parent) text.insert(text.begin(), nodes_[at].letter);
          return text;
        };
        if (node.syllable >= 0) {
          for (int previous : beam) {
            const int before = previous < 0 || !pool[size_t(previous)].finished ? -1
                                   : nodes_[pool[size_t(previous)].node].syllable;
            reach(previous, kLanguage * follows(before, node.syllable), true);
          }
        }
        // The last syllable may still be on its way: `dia` before `dian`.
        if (end == n && own == 0 && node.likeliest < alone(node)) {
          for (int previous : beam) reach(previous, kLanguage * node.likeliest + kUnfinished, false);
        }
        if (!slips && (end < n || from) && isInitial(letters()))
          for (int previous : beam)
            reach(previous, kLanguage * node.likeliest +
                                (n <= kShorthand && (previous < 0 || !pool[size_t(previous)].finished) ? kNextInitial : kInitial), false);
      }
      // Keep the lists short: only the best few can matter later.
      for (size_t end = from + 1; end <= n; ++end) {
        auto& list = reached[end];
        if (list.size() > 400) {
          std::nth_element(list.begin(), list.begin() + 200, list.end(),
                           [&](int a, int b) { return pool[size_t(a)].cost < pool[size_t(b)].cost; });
          list.resize(200);
        }
      }
    }
    const auto& finals = reached[n];
    if (finals.empty()) return false;
    int at = *std::min_element(finals.begin(), finals.end(),
                               [&](int a, int b) { return pool[size_t(a)].cost < pool[size_t(b)].cost; });
    result = {};
    result.cost = pool[size_t(at)].cost;
    result.complete = true;
    std::vector<const Step*> steps;
    bool joined = false;
    for (; at >= 0; at = pool[size_t(at)].previous) steps.push_back(&pool[size_t(at)]);
    for (auto step = steps.rbegin(); step != steps.rend(); ++step) {
      std::string letters;
      for (size_t node = (*step)->node; node; node = nodes_[node].parent) letters += nodes_[node].letter;
      result.text.append(letters.rbegin(), letters.rend());
      result.bounds.emplace_back(result.text.size(), (*step)->end);
      if (!(*step)->finished) result.complete = false;
      const bool initial = !(*step)->finished && isInitial(std::string(letters.rbegin(), letters.rend()));
      result.initials += initial;
      result.runs += initial && !joined;
      joined = initial;
    }
    return true;
  }

  std::vector<std::string> names_;
  std::vector<uint8_t> costs_;
  std::vector<Node> nodes_;
};

// The coordinates of the letters in the composition, kept in step with what Rime holds. A letter that did not
// come from a tap (cursor edits, paste, a hardware keyboard) simply has no coordinates.
class TapTrace {
 public:
  void next(char letter, const TapCost& cost) { pending_ = {letter, true, cost}; }
  void none() { pending_ = {}; }
  const std::vector<Tap>& align(const std::string& letters) {
    size_t same = 0;
    while (same < taps_.size() && same < letters.size() && taps_[same].letter == letters[same]) ++same;
    taps_.resize(same);
    if (same + 1 == letters.size() && pending_.known && pending_.letter == letters.back()) {
      taps_.push_back(pending_);
      pending_ = {};
    }
    while (taps_.size() < letters.size()) taps_.push_back({letters[taps_.size()], false, {}});
    return taps_;
  }

 private:
  Tap pending_;
  std::vector<Tap> taps_;
};

}  // namespace orangecell::typing
