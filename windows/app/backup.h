// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <map>

#include "configuration.h"
namespace zw {
// The .ocbackup file, the same on Android, Windows and iOS: docs/ai/personal-model-design.md, section 4.
struct BackupContents {
  std::string platform, version;
  long long created = 0;  // Unix seconds
  std::map<std::string, std::string> files;
};
bool backupEncrypted(const std::string& bytes);
// An empty password writes a plain file.
std::string writeBackup(const BackupContents& contents, const std::string& password, uint32_t rounds = 600000);
BackupContents readBackup(const std::string& bytes, const std::string& password);

// Copies of the user dictionaries and of what was learned, in Documents\OrangeCell\backup.
class Backups {
 public:
  static constexpr size_t MIN_PASSWORD = 6, KEPT = 5;
  using Helper = std::function<DWORD(const std::vector<std::wstring>&)>;
  // `helper` runs OrangeCellDeployer.exe with these arguments; the tests give their own.
  explicit Backups(Store store, fs::path folder = {}, Helper helper = {});
  const fs::path& folder() const { return folder_; }
  bool hasPassword() const;
  void setPassword(const std::string& password) const;
  std::string password() const;
  // Encrypted backups wait until there is a password.
  bool ready() const;
  // Up to 1.14.10 learning was on without asking. Whoever chose a password, or backups without one,
  // keeps it as it was; for everyone else it is off until they answer the introduction.
  void adoptOldSettings() const;
  std::vector<fs::path> list() const;  // newest first
  fs::path create(const std::string& version) const;
  // Adds to what is here: nothing is replaced, and twice is the same as once.
  void restore(const BackupContents& contents) const;
  void forget() const;
  bool due() const;  // never while 自定义模型 (`learning`) is off

 private:
  Store store_;
  fs::path folder_;
  Helper helper_;
  void run(const std::vector<std::wstring>& arguments) const;
};
}  // namespace zw
