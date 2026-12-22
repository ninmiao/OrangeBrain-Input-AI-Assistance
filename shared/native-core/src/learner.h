// SPDX-License-Identifier: GPL-3.0-or-later
// One per process, used on the thread that owns Rime: guesses the pinyin behind a slip, and learns from what was
// chosen. Everything stays in the user's own folder.
#pragma once

#include <rime_api.h>

#include <chrono>
#include <cstring>
#include <ctime>
#include <deque>
#include <iterator>
#include <memory>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "personal.h"
#include "typing.h"

namespace orangecell::typing {

// What the user would do to add a word by hand: type the right pinyin, then pick the longest right piece again and
// again. Rime then stores it by its own rules, and no change to librime is needed.
class Teacher {
 public:
  explicit Teacher(RimeApi* api) : api_(api) {}
  ~Teacher() { close(); }
  Teacher(const Teacher&) = delete;
  Teacher& operator=(const Teacher&) = delete;

  bool open(const std::string& schema, bool traditional) {
    if (session_ && !api_->find_session(session_)) session_ = 0;
    if (!session_) { session_ = api_->create_session(); schema_.clear(); }
    if (!session_) return false;
    if (schema_ != schema) {
      if (!api_->select_schema(session_, schema.c_str())) return false;
      schema_ = schema;
    }
    api_->set_option(session_, "ascii_mode", false);
    api_->set_option(session_, "traditionalization", traditional);
    return true;
  }
  void close() {
    if (session_) api_->destroy_session(session_);
    session_ = 0;
    schema_.clear();
  }
  RimeSessionId session() const { return session_; }

  // Long texts are taught word by word: a whole sentence is not a word worth keeping.
  bool teach(const Piece& piece) {
    const auto letters = characters(piece.text);
    if (letters.size() != piece.syllables.size() || letters.empty()) return false;
    bool taught = false;
    if (letters.size() <= kWord) {
      taught = pick(piece, letters, 0, letters.size());
    } else {
      size_t from = 0;
      for (size_t at = 0; at < letters.size();) {
        input(piece, at, letters.size());
        const auto length = longest(join(letters, at, letters.size())).second;
        // Characters Rime cannot join yet stay together: they may be a new name.
        if (length == 1 && at - from < 3) { ++at; continue; }
        if (at > from) taught |= pick(piece, letters, from, at);
        const size_t next = at + (std::max)(size_t(1), length);
        taught |= pick(piece, letters, at, next);
        from = at = next;
      }
      if (from < letters.size()) taught |= pick(piece, letters, from, letters.size());
    }
    // Rime writes a word down when the next query starts.
    api_->set_input(session_, "a");
    api_->clear_composition(session_);
    return taught;
  }

 private:
  static constexpr size_t kWord = 8;
  using Letters = std::vector<std::string_view>;

  static std::string join(const Letters& letters, size_t from, size_t to) {
    std::string text;
    for (size_t i = from; i < to; ++i) text += letters[i];
    return text;
  }
  void input(const Piece& piece, size_t from, size_t to) {
    std::string pinyin;
    for (size_t i = from; i < to; ++i) pinyin += (i > from ? "'" : "") + piece.syllables[i];
    api_->clear_composition(session_);
    api_->set_input(session_, pinyin.c_str());
  }
  // The candidate that spells the most of `text`: its index and its length in characters.
  std::pair<int, size_t> longest(const std::string& text) {
    std::pair<int, size_t> best{-1, 0};
    size_t bytes = 0;
    RimeCandidateListIterator item{};
    if (!api_->candidate_list_begin(session_, &item)) return best;
    for (int i = 0; i < 400 && bytes < text.size() && api_->candidate_list_next(&item); ++i) {
      const size_t size = item.candidate.text ? std::strlen(item.candidate.text) : 0;
      if (size <= bytes || text.compare(0, size, item.candidate.text)) continue;
      best.first = item.index;
      bytes = size;
    }
    api_->candidate_list_end(&item);
    best.second = characters(std::string_view(text).substr(0, bytes)).size();
    return best;
  }
  bool pick(const Piece& piece, const Letters& letters, size_t from, size_t to) {
    input(piece, from, to);
    for (size_t at = from; at < to;) {
      const auto [index, length] = longest(join(letters, at, to));
      if (index < 0 || !api_->select_candidate(session_, size_t(index))) {
        api_->clear_composition(session_);
        return false;
      }
      at += length;
    }
    RIME_STRUCT(RimeCommit, commit);
    if (!api_->get_commit(session_, &commit)) { api_->clear_composition(session_); return false; }
    const bool right = commit.text && join(letters, from, to) == commit.text;
    api_->free_commit(&commit);
    return right;
  }

  RimeApi* api_;
  RimeSessionId session_ = 0;
  std::string schema_;
};

class Learner {
 public:
  static Learner& instance() {
    static Learner learner;
    return learner;
  }
  static bool supports(const std::string& schema) {
    const auto base = schema.substr(0, schema.size() - (exact(schema) ? sizeof(kExact) - 1 : 0));
    return base == "orangecell_wanxiang" || base == "orangecell_wanxiang_lts" || base == "rime_ai_simp";
  }
  // On iOS a switched-off correction is a second copy of the schema with this ending.
  static bool exact(const std::string& schema) {
    const size_t size = sizeof(kExact) - 1;
    return schema.size() > size && schema.compare(schema.size() - size, size, kExact) == 0;
  }

  // `data`: the installed tables. `file`: this person's own. Without a readable table everything here is off.
  void start(RimeApi* api, const std::filesystem::path& data, const std::filesystem::path& file) {
    api_ = api;
    if (data != data_) { data_ = data; syllables_.reset(); readings_.reset(); }
    personal_.open(file);
    waiting_.clear();
  }
  // Before Rime is finalized or its user dictionary is copied: nothing waits, no session is left open.
  void stop() {
    settle();
    teacher_.reset();
    plain_.reset();
    save();
  }
  // Off: nothing is learned and nothing learned is used, as in a password field.
  void enable(bool on) { enabled_ = on; }
  bool enabled() const { return enabled_; }
  void correct(bool on) { correcting_ = on; }
  // Tables that are read again when they are needed. For a keyboard that is told to use less memory.
  void release() {
    syllables_.reset();
    readings_.reset();
    ActiveIndex::instance().release();
  }

  TapTrace& taps() { return taps_; }
  Personal& personal() { return personal_; }

  // Better pinyin for a whole input, or nothing.
  Guess guess(const std::string& schema, const std::string& typed, const std::vector<Tap>& taps = {}) {
    if (!correcting_ || exact(schema) || !supports(schema)) return {};
    if (!syllables_) syllables_.emplace(data_ / "typing-syllables.bin");
    static const Habits general;
    const bool located = taps.size() == typed.size() &&
        std::any_of(taps.begin(), taps.end(), [](const Tap& tap) { return tap.known; });
    static const std::vector<Tap> none;
    return syllables_->guess(typed, located ? taps : none, enabled_ ? personal_.habits() : general);
  }
  std::vector<Remembered> recall(const std::string& schema, const std::string& typed) const {
    return enabled_ && supports(schema) ? personal_.recall(typed) : std::vector<Remembered>();
  }
  // Whole-input candidates for the better pinyin, looked up in the second session. Empty when the letters are fine.
  std::vector<Suggestion> respell(const std::string& schema, bool traditional, const std::string& typed,
                                  const std::vector<Tap>& taps = {}) {
    std::vector<Suggestion> result;
    const auto better = guess(schema, typed, taps);
    const auto session = better.changed ? open(schema, traditional) : 0;
    if (!session) return result;
    api_->clear_composition(session);
    api_->set_input(session, better.spelling.text.c_str());
    RimeCandidateListIterator item{};
    if (api_->candidate_list_begin(session, &item)) {
      for (int i = 0; i < 30 && result.size() < 6 && api_->candidate_list_next(&item); ++i)
        if (item.candidate.text && characters(item.candidate.text).size() == better.spelling.syllables())
          result.push_back({item.candidate.text, better.spelling.text, 0});
      api_->candidate_list_end(&item);
    }
    api_->clear_composition(session);
    return result;
  }

  // Rime's candidates without its own neighbour correction, which puts other words in front of a finished syllable
  // (`mu`: 你). Android and Windows switch it off inside Rime. The librime of iOS is prebuilt, so there the second
  // copy of the schema is asked. Empty without that copy.
  std::vector<std::string> plain(const std::string& schema, bool traditional, const std::string& typed, size_t most) {
    std::vector<std::string> result;
    if (!api_ || exact(schema) || !supports(schema)) return result;
    if (!plain_) plain_ = std::make_unique<Teacher>(api_);
    opening_ = true;
    const bool ready = plain_->open(schema + kExact, traditional);
    opening_ = false;
    if (!ready) return result;
    const auto session = plain_->session();
    api_->clear_composition(session);
    api_->set_input(session, typed.c_str());
    RimeCandidateListIterator item{};
    if (api_->candidate_list_begin(session, &item)) {
      while (result.size() < most && api_->candidate_list_next(&item))
        if (item.candidate.text) result.emplace_back(item.candidate.text);
      api_->candidate_list_end(&item);
    }
    api_->clear_composition(session);
    return result;
  }

  // The person committed `text` for the letters `raw`. `teach`: Rime did not see this choice itself. Nothing is
  // kept until settle(), so deleting the text right away also takes the lesson back. Safe to call while Rime commits.
  void chosen(const std::string& schema, bool traditional, const std::string& raw, const std::string& text,
              Source source, bool teach) {
    if (teaching_ || !enabled_ || !api_ || !supports(schema)) return;
    if (!readings_) readings_.emplace(data_ / "typing-readings.tsv");
    auto lesson = study(*readings_, raw, text);
    if (!lesson.useful()) return;
    if (source == Source::Choice && lesson.slips.empty())
      lesson.insisted = guess(schema, lesson.typed).changed || !suggest(data_, schema, lesson.typed).keepFirst();
    waiting_.push_back({std::move(lesson), source, teach, schema, traditional, std::chrono::steady_clock::now()});
  }
  // The text that was just committed is being deleted.
  void withdraw() {
    if (!waiting_.empty() && age(waiting_.back()) < kSettleMs) waiting_.pop_back();
  }
  bool waiting() const { return !waiting_.empty(); }
  // Keeps what has waited long enough, or everything. Returns whether a new word reached Rime.
  bool settleDue() { return settle(kSettleMs); }
  bool settle(int64_t after = 0) {
    bool taught = false;
    while (!waiting_.empty() && age(waiting_.front()) >= after) {
      const auto next = std::move(waiting_.front());
      waiting_.pop_front();
      personal_.record(next.lesson, next.source, int64_t(std::time(nullptr)));
      if (++unsaved_ >= 20) save();
      if (!next.teach) continue;
      teaching_ = true;
      if (open(next.schema, next.traditional))
        for (const auto& piece : next.lesson.pieces) taught |= teacher_->teach(piece);
      teaching_ = false;
    }
    return taught;
  }
  // Rime is working for the lessons, not for the person typing.
  bool teaching() const { return teaching_; }
  // The same, or the second session is being prepared: its notifications are of no interest to the keyboard.
  bool working() const { return teaching_ || opening_; }

  // Whether the composition contains a candidate that was picked from further down the list.
  void picked(bool fromList) { picked_ = picked_ || fromList; }
  Source takeSource() { return std::exchange(picked_, false) ? Source::Choice : Source::Default; }
  bool save() { unsaved_ = 0; return personal_.save(); }

  // A second session, for looking up another spelling without touching what is being typed.
  RimeSessionId open(const std::string& schema, bool traditional) {
    if (!api_) return 0;
    if (!teacher_) teacher_ = std::make_unique<Teacher>(api_);
    opening_ = true;
    const bool ready = teacher_->open(schema, traditional);
    opening_ = false;
    return ready ? teacher_->session() : 0;
  }

  static constexpr int kSettleMs = 3000;

 private:
  static constexpr char kExact[] = "_exact";
  struct Waiting {
    Lesson lesson;
    Source source;
    bool teach;
    std::string schema;
    bool traditional;
    std::chrono::steady_clock::time_point since;
  };
  static int64_t age(const Waiting& lesson) {
    return std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now() - lesson.since).count();
  }
  RimeApi* api_ = nullptr;
  std::filesystem::path data_;
  std::optional<Syllables> syllables_;
  std::optional<Readings> readings_;
  Personal personal_;
  std::deque<Waiting> waiting_;
  std::unique_ptr<Teacher> teacher_, plain_;
  TapTrace taps_;
  bool enabled_ = true, correcting_ = true, teaching_ = false, opening_ = false, picked_ = false;
  int unsaved_ = 0;
};

// After insertPlan: other spellings and what was chosen for exactly these letters before go in front of the reading as typed: the
// order of ScriptTranslator::WithGuesses on Android.
template <typename Entry, typename Make>
void insertGuesses(std::vector<Entry>& list, const std::string& typed, const std::vector<Remembered>& remembered,
                   const std::vector<Suggestion>& better, Make make) {
  if (remembered.empty() && better.empty()) return;
  auto rest = std::move(list);
  list.clear();
  const auto put = [&](const std::string& text, const std::string& comment) {
    Entry entry = make(text, comment);
    const auto same = [&](const Entry& other) { return other.text == entry.text; };
    if (std::any_of(list.begin(), list.end(), same)) return;
    const auto own = std::find_if(rest.begin(), rest.end(), same);
    if (own != rest.end()) {
      entry = std::move(*own);
      rest.erase(own);
    }
    list.push_back(std::move(entry));
  };
  const auto keep = [&](size_t count) {
    count = (std::min)(count, rest.size());
    std::move(rest.begin(), rest.begin() + count, std::back_inserter(list));
    rest.erase(rest.begin(), rest.begin() + count);
  };
  size_t next = 0, once = 0;
  const auto take = [&](size_t count) {
    for (; count && next < better.size(); --count, ++next) put(better[next].text, "→ " + better[next].spelling);
  };
  const auto recall = [&](const Remembered& entry) { put(entry.text, "↺ 上次选择"); };
  if (isSyllable(typed)) keep(1);
  while (once < remembered.size() && remembered[once].count > 1) recall(remembered[once++]);
  take(1);
  if (list.empty()) keep(1);
  for (size_t i = once; i < remembered.size() && i < once + 2; ++i) recall(remembered[i]);
  keep(1);
  take(2);
  keep(2);
  take(better.size());
  std::move(rest.begin(), rest.end(), std::back_inserter(list));
}

}  // namespace orangecell::typing
