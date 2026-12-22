#pragma once

#include <algorithm>
#include <charconv>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <iterator>
#include <memory>
#include <mutex>
#include <string>
#include <string_view>
#include <vector>

#ifdef __APPLE__
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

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

// Every complete toneless syllable of the bundled dictionaries (and lue, nue for lve, nve),
// sorted; checked by tests/typing-eval/test_typing_eval.py. The index below only holds words of two or
// more characters, so without this a correct `shou` or `jing` looks like a typo.
inline bool isSyllable(std::string_view spelling) {
  static constexpr std::string_view syllables[] = {
      "a", "ai", "an", "ang", "ao", "ba", "bai", "ban", "bang", "bao", "bei", "ben", "beng",
      "bi", "bian", "biang", "biao", "bie", "bin", "bing", "bo", "bu", "ca", "cai", "can",
      "cang", "cao", "ce", "cei", "cen", "ceng", "cha", "chai", "chan", "chang", "chao",
      "che", "chen", "cheng", "chi", "chong", "chou", "chu", "chua", "chuai", "chuan",
      "chuang", "chui", "chun", "chuo", "ci", "cong", "cou", "cu", "cuan", "cui", "cun",
      "cuo", "da", "dai", "dan", "dang", "dao", "de", "dei", "den", "deng", "di", "dia",
      "dian", "diao", "die", "ding", "diu", "dong", "dou", "du", "duan", "dui", "dun",
      "duo", "e", "ei", "en", "eng", "er", "fa", "fan", "fang", "fei", "fen", "feng",
      "fiao", "fo", "fou", "fu", "ga", "gai", "gan", "gang", "gao", "ge", "gei", "gen",
      "geng", "gong", "gou", "gu", "gua", "guai", "guan", "guang", "gui", "gun", "guo",
      "ha", "hai", "han", "hang", "hao", "he", "hei", "hen", "heng", "hong", "hou", "hu",
      "hua", "huai", "huan", "huang", "hui", "hun", "huo", "ji", "jia", "jian", "jiang",
      "jiao", "jie", "jin", "jing", "jiong", "jiu", "ju", "juan", "jue", "jun", "ka", "kai",
      "kan", "kang", "kao", "ke", "kei", "ken", "keng", "kong", "kou", "ku", "kua", "kuai",
      "kuan", "kuang", "kui", "kun", "kuo", "la", "lai", "lan", "lang", "lao", "le", "lei",
      "leng", "li", "lia", "lian", "liang", "liao", "lie", "lin", "ling", "liu", "lo",
      "long", "lou", "lu", "luan", "lue", "lun", "luo", "lv", "lve", "ma", "mai", "man", "mang",
      "mao", "me", "mei", "men", "meng", "mi", "mian", "miao", "mie", "min", "ming", "miu",
      "mo", "mou", "mu", "na", "nai", "nan", "nang", "nao", "ne", "nei", "nen", "neng",
      "ni", "nian", "niang", "niao", "nie", "nin", "ning", "niu", "nong", "nou", "nu",
      "nuan", "nue", "nun", "nuo", "nv", "nve", "o", "ou", "pa", "pai", "pan", "pang", "pao",
      "pei", "pen", "peng", "pi", "pian", "piao", "pie", "pin", "ping", "po", "pou", "pu",
      "qi", "qia", "qian", "qiang", "qiao", "qie", "qin", "qing", "qiong", "qiu", "qu",
      "quan", "que", "qun", "ran", "rang", "rao", "re", "ren", "reng", "ri", "rong", "rou",
      "ru", "rua", "ruan", "rui", "run", "ruo", "sa", "sai", "san", "sang", "sao", "se",
      "sen", "seng", "sha", "shai", "shan", "shang", "shao", "she", "shei", "shen", "sheng",
      "shi", "shou", "shu", "shua", "shuai", "shuan", "shuang", "shui", "shun", "shuo",
      "si", "song", "sou", "su", "suan", "sui", "sun", "suo", "ta", "tai", "tan", "tang",
      "tao", "te", "tei", "teng", "ti", "tian", "tiao", "tie", "ting", "tong", "tou", "tu",
      "tuan", "tui", "tun", "tuo", "wa", "wai", "wan", "wang", "wei", "wen", "weng", "wo",
      "wu", "xi", "xia", "xian", "xiang", "xiao", "xie", "xin", "xing", "xiong", "xiu",
      "xu", "xuan", "xue", "xun", "ya", "yan", "yang", "yao", "ye", "yi", "yin", "ying",
      "yo", "yong", "you", "yu", "yuan", "yue", "yun", "za", "zai", "zan", "zang", "zao",
      "ze", "zei", "zen", "zeng", "zha", "zhai", "zhan", "zhang", "zhao", "zhe", "zhei",
      "zhen", "zheng", "zhi", "zhong", "zhou", "zhu", "zhua", "zhuai", "zhuan", "zhuang",
      "zhui", "zhun", "zhuo", "zi", "zong", "zou", "zu", "zuan", "zui", "zun", "zuo",
  };
  return std::binary_search(std::begin(syllables), std::end(syllables), spelling);
}

// The word table: lines of "reading<Tab>frequency<Tab>word", sorted by reading.
class Index {
 public:
  explicit Index(const std::filesystem::path& path) {
#ifdef __APPLE__
    // An iOS keyboard has little memory of its own. A mapped file is not counted against it, and it is never rewritten
    // in place: it is part of the app, or of a dictionary revision with its own folder.
    const int file = ::open(path.c_str(), O_RDONLY | O_CLOEXEC);
    if (file < 0) return;
    struct stat info {};
    if (!::fstat(file, &info) && info.st_size > 0 && info.st_size <= kLargest) {
      const auto size = static_cast<size_t>(info.st_size);
      void* start = ::mmap(nullptr, size, PROT_READ, MAP_PRIVATE, file, 0);
      if (start != MAP_FAILED) rows_ = {static_cast<const char*>(start), size};
    }
    ::close(file);
#else
    std::ifstream file(path, std::ios::binary | std::ios::ate);
    const auto size = file.tellg();
    if (size <= 0 || size > kLargest) return;
    data_.resize(static_cast<size_t>(size));
    file.seekg(0);
    if (!file.read(data_.data(), size)) return;
    rows_ = data_;
#endif
    whole_ = !rows_.empty() && rows_.back() == '\n';
  }
  ~Index() {
#ifdef __APPLE__
    if (!rows_.empty()) ::munmap(const_cast<char*>(rows_.data()), rows_.size());
#endif
  }
  Index(const Index&) = delete;
  Index& operator=(const Index&) = delete;

  Plan search(const std::string& raw) const {
    Plan plan;
    if (!whole_ || raw.size() < 4 || raw.size() > 18 ||
        raw.find_first_not_of("abcdefghijklmnopqrstuvwxyz") != raw.npos)
      return plan;
    const auto lookup = [&](const std::string& spelling, int penalty) {
      for (size_t row = find(spelling); row < rows_.size() && reading(row) == spelling; row = next(row)) {
        if (spelling == raw) {
          ++plan.exact;
          continue;
        }
        const auto start = row + spelling.size() + 1;
        const auto end = rows_.find('\n', start);
        if (end == rows_.npos || end <= start) break;
        int frequency = 0;
        const auto result = std::from_chars(rows_.data() + start, rows_.data() + end, frequency);
        if (result.ec != std::errc{} || result.ptr >= rows_.data() + end ||
            *result.ptr != '\t' || frequency < 4 || frequency > 200 || result.ptr + 1 == rows_.data() + end)
          break;
        const auto word = result.ptr + 1;
        plan.alternatives.push_back({std::string(word, rows_.data() + end), spelling, frequency - penalty});
      }
    };
    lookup(raw, 0);
    // A single correct syllable is an exact reading too: its characters stay on top.
    if (!plan.exact && isSyllable(raw)) plan.exact = 1;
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
  static constexpr int kLargest = 16 * 1024 * 1024;

  // Rows are named by where they start.
  std::string_view reading(size_t row) const {
    const auto rest = rows_.substr(row);
    return rest.substr(0, rest.find('\t'));
  }
  size_t next(size_t row) const { return rows_.find('\n', row) + 1; }

  // The first row whose reading is not before `key`, or the end.
  size_t find(std::string_view key) const {
    size_t low = 0, high = rows_.size();
    while (low < high) {
      const size_t middle = low + (high - low) / 2;
      const size_t before = middle > low ? rows_.rfind('\n', middle - 1) : rows_.npos;
      const size_t row = before == rows_.npos || before < low ? low : before + 1;
      if (reading(row) < key) low = next(row);
      else high = row;
    }
    return low;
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
#ifndef __APPLE__
  std::string data_;
#endif
  std::string_view rows_;
  bool whole_ = false;
};

// The word table in use. Only one is kept: outside iOS each takes several megabytes.
struct ActiveIndex {
  std::mutex lock;
  std::filesystem::path file;
  std::unique_ptr<const Index> index;
  static ActiveIndex& instance() {
    static ActiveIndex active;
    return active;
  }
  void release() {
    const std::lock_guard<std::mutex> guard(lock);
    index.reset();
  }
};

inline Plan suggest(const std::filesystem::path& directory, const std::string& schema,
                    const std::string& input) {
  const bool wanxiang = schema == "orangecell_wanxiang" || schema == "orangecell_wanxiang_lts";
  if (!wanxiang && schema != "rime_ai_simp") return {};
  const auto file = directory / (wanxiang ? "typing-wanxiang.tsv" : "typing-ice.tsv");
  auto& active = ActiveIndex::instance();
  const std::lock_guard<std::mutex> guard(active.lock);
  if (!active.index || active.file != file) {
    active.index.reset();
    active.index = std::make_unique<Index>(file);
    active.file = file;
  }
  return active.index->search(input);
}

// Where Rime's own list cannot be changed (Windows, iOS), the candidate bar is put together from it afterwards. An
// `Entry` has a `text`; `make` turns a text and its comment into one that Rime did not offer. A text that Rime offers
// too keeps its own entry, so that Rime learns it itself.
template <typename Entry, typename Make>
void insertPlan(std::vector<Entry>& list, const Plan& plan, Make make) {
  auto position = (std::min)(plan.keepFirst(), list.size());
  for (const auto& word : plan.alternatives) {
    Entry entry = make(word.text, "→ " + word.spelling);
    const auto match = std::find_if(list.begin(), list.end(), [&](const Entry& other) { return other.text == entry.text; });
    if (match == list.end()) {
      list.insert(list.begin() + position, std::move(entry));
    } else {
      if (size_t(match - list.begin()) < position) continue;
      std::rotate(list.begin() + position, match, match + 1);
    }
    ++position;
  }
}

}
