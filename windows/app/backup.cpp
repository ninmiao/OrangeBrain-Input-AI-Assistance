// SPDX-License-Identifier: GPL-3.0-or-later
#include "backup.h"

#include <bcrypt.h>
#include <shlobj.h>

#include <algorithm>
#include <ctime>
#include <regex>
namespace zw {
namespace {
constexpr char MAGIC[] = "OCBK1\n", PERSONAL[] = "personal.tsv";
constexpr size_t MAGIC_SIZE = 6, SALT = 16, NONCE = 12, HEADER = MAGIC_SIZE + 1 + 4 + SALT + NONCE, TAG = 16,
                 LIMIT = 64 * 1024 * 1024;
constexpr char DAMAGED[] = u8"备份文件已损坏 / Damaged backup",
               NEWER[] = u8"这份备份来自更新的版本，请先更新 / Backup from a newer version";

PUCHAR bytes(std::string& s) { return reinterpret_cast<PUCHAR>(s.data()); }
PUCHAR bytes(const std::string& s) { return reinterpret_cast<PUCHAR>(const_cast<char*>(s.data())); }
void wipe(std::string& s) { SecureZeroMemory(s.data(), s.size()); }

struct Algorithm {
  BCRYPT_ALG_HANDLE value = nullptr;
  Algorithm(LPCWSTR name, ULONG flags) {
    require(BCryptOpenAlgorithmProvider(&value, name, nullptr, flags) == 0, "Encryption unavailable");
  }
  ~Algorithm() { BCryptCloseAlgorithmProvider(value, 0); }
  Algorithm(const Algorithm&) = delete;
  Algorithm& operator=(const Algorithm&) = delete;
};

// The password's NFC form in UTF-8: the same accents and characters on every system.
std::string normalized(const std::string& password) {
  const auto text = wide(password);
  const int size = NormalizeString(NormalizationC, text.c_str(), int(text.size()), nullptr, 0);
  require(size > 0, "Invalid password");
  std::wstring result(size_t(size), 0);
  const int length = NormalizeString(NormalizationC, text.c_str(), int(text.size()), result.data(), size);
  require(length > 0, "Invalid password");
  result.resize(size_t(length));
  return utf8(result);
}

// AES-256-GCM with a PBKDF2-HMAC-SHA256 key; the header is authenticated too. Empty if the tag does not match.
std::string crypt(bool encrypt, const std::string& password, uint32_t rounds, const std::string& header,
                  const std::string& input) {
  std::string key(32, 0), text = normalized(password);
  {
    Algorithm hmac(BCRYPT_SHA256_ALGORITHM, BCRYPT_ALG_HANDLE_HMAC_FLAG);
    const auto status = BCryptDeriveKeyPBKDF2(hmac.value, bytes(text), ULONG(text.size()),
                                              bytes(header) + MAGIC_SIZE + 5, ULONG(SALT), rounds, bytes(key),
                                              ULONG(key.size()), 0);
    wipe(text);
    require(status == 0, "Encryption unavailable");
  }
  Algorithm aes(BCRYPT_AES_ALGORITHM, 0);
  BCRYPT_KEY_HANDLE handle = nullptr;
  const bool opened =
      BCryptSetProperty(aes.value, BCRYPT_CHAINING_MODE, reinterpret_cast<PUCHAR>(const_cast<wchar_t*>(BCRYPT_CHAIN_MODE_GCM)),
                        sizeof(BCRYPT_CHAIN_MODE_GCM), 0) == 0 &&
      BCryptGenerateSymmetricKey(aes.value, &handle, nullptr, 0, bytes(key), ULONG(key.size()), 0) == 0;
  wipe(key);
  require(opened, "Encryption unavailable");
  const size_t size = encrypt ? input.size() : input.size() - TAG;
  std::string tag = encrypt ? std::string(TAG, 0) : input.substr(size), output(size, 0);
  BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO info;
  BCRYPT_INIT_AUTH_MODE_INFO(info);
  info.pbNonce = bytes(header) + HEADER - NONCE;
  info.cbNonce = ULONG(NONCE);
  info.pbAuthData = bytes(header);
  info.cbAuthData = ULONG(HEADER);
  info.pbTag = bytes(tag);
  info.cbTag = ULONG(TAG);
  ULONG count = 0;
  const auto status = (encrypt ? BCryptEncrypt : BCryptDecrypt)(handle, bytes(input), ULONG(size), &info, nullptr, 0,
                                                                bytes(output), ULONG(size), &count, 0);
  BCryptDestroyKey(handle);
  if (status != 0 || count != size) return {};
  return encrypt ? output + tag : output;
}

bool allowed(const std::string& name) {
  static const std::regex dictionary("[A-Za-z0-9_-][A-Za-z0-9_.-]{0,80}\\.userdb\\.txt");
  return name == PERSONAL || std::regex_match(name, dictionary);
}

// Holds the words as plain text for a moment, next to the dictionaries themselves.
struct WorkFolder {
  fs::path path;
  explicit WorkFolder(const Store& store) : path(store.directory() / (L"backup-work-" + wide(uniqueId()))) {
    fs::create_directories(path);
  }
  ~WorkFolder() {
    std::error_code error;
    fs::remove_all(path, error);
  }
};
}  // namespace

bool backupEncrypted(const std::string& file) {
  require(file.size() > HEADER && file.size() <= LIMIT && file.compare(0, MAGIC_SIZE, MAGIC) == 0,
          u8"这不是橘脑一颗的备份文件 / Not an OrangeCell backup");
  const char mode = file[MAGIC_SIZE];
  require(mode == 0 || mode == 1, NEWER);
  return mode == 1;
}

std::string writeBackup(const BackupContents& contents, const std::string& password, uint32_t rounds) {
  J files = J::object();
  for (const auto& file : contents.files) files[file.first] = file.second;
  // Rime's own text may hold a broken character; the rest of it is still worth keeping.
  auto payload = J{{"format", 1},
                   {"app", "OrangeCell"},
                   {"platform", contents.platform},
                   {"version", contents.version},
                   {"created", contents.created},
                   {"files", files}}
                     .dump(-1, ' ', false, J::error_handler_t::replace);
  std::string header(MAGIC, MAGIC_SIZE);
  header += char(password.empty() ? 0 : 1);
  if (password.empty()) return header + std::string(HEADER - header.size(), 0) + payload;
  for (int shift = 24; shift >= 0; shift -= 8) header += char(rounds >> shift & 255);
  std::string random(SALT + NONCE, 0);
  require(BCryptGenRandom(nullptr, bytes(random), ULONG(random.size()), BCRYPT_USE_SYSTEM_PREFERRED_RNG) == 0,
          "Encryption unavailable");
  header += random;
  auto sealed = crypt(true, password, rounds, header, payload);
  wipe(payload);
  require(!sealed.empty(), "Encryption unavailable");
  return header + sealed;
}

BackupContents readBackup(const std::string& file, const std::string& password) {
  const bool encrypted = backupEncrypted(file);
  auto body = file.substr(HEADER);
  if (encrypted) {
    require(!password.empty(), u8"这份备份有密码 / This backup has a password");
    uint32_t rounds = 0;
    for (size_t i = 0; i < 4; ++i) rounds = rounds << 8 | static_cast<unsigned char>(file[MAGIC_SIZE + 1 + i]);
    require(rounds >= 1000 && rounds <= 10000000 && body.size() > TAG, DAMAGED);
    body = crypt(false, password, rounds, file.substr(0, HEADER), body);
    require(!body.empty(), u8"密码不对，或者文件已损坏 / Wrong password or damaged file");
  }
  const auto root = J::parse(body, nullptr, false);
  wipe(body);
  const auto files = root.is_object() ? root.value("files", J()) : J();
  require(root.is_object() && root.contains("app") && root["app"] == "OrangeCell" && files.is_object(), DAMAGED);
  require(root.contains("format") && root["format"] == 1, NEWER);
  BackupContents result;
  for (auto key : {"platform", "version"})
    if (root.contains(key) && root[key].is_string())
      (key[0] == 'p' ? result.platform : result.version) = root[key].get<std::string>();
  if (root.contains("created") && root["created"].is_number_integer()) result.created = root["created"];
  for (auto it = files.begin(); it != files.end(); ++it) {
    require(it.value().is_string(), DAMAGED);
    if (allowed(it.key())) result.files[it.key()] = it.value().get<std::string>();
  }
  return result;
}

Backups::Backups(Store store, fs::path folder, Helper helper)
    : store_(std::move(store)), folder_(std::move(folder)), helper_(std::move(helper)) {
  if (folder_.empty()) {
    PWSTR documents = nullptr;
    const auto found = SHGetKnownFolderPath(FOLDERID_Documents, 0, nullptr, &documents);
    if (SUCCEEDED(found)) folder_ = fs::path(documents) / L"OrangeCell" / L"backup";
    CoTaskMemFree(documents);
    require(SUCCEEDED(found), "Cannot find the Documents folder");
  }
  if (!helper_)
    helper_ = [](const std::vector<std::wstring>& arguments) {
      return zw::run(appDirectory() / L"OrangeCellDeployer.exe", arguments, 5 * 60 * 1000);
    };
}
bool Backups::hasPassword() const { return store_.hasSecret(L"backup-password.bin"); }
void Backups::setPassword(const std::string& password) const {
  require(wide(password).size() >= MIN_PASSWORD && password.size() <= 1024,
          u8"备份密码至少 6 位 / Use at least 6 characters");
  store_.saveSecret(L"backup-password.bin", password);
}
std::string Backups::password() const { return store_.secret(L"backup-password.bin"); }
bool Backups::ready() const { return !store_.load().at("encryptBackup").get<bool>() || hasPassword(); }
void Backups::adoptOldSettings() const {
  auto config = store_.load();
  if (config.at("learningAsked").get<bool>()) return;
  const bool agreed = ready();
  if (!agreed && !config.at("learning").get<bool>()) return;
  config[agreed ? "learningAsked" : "learning"] = agreed;
  store_.save(config);
}

std::vector<fs::path> Backups::list() const {
  std::vector<std::pair<fs::file_time_type, fs::path>> found;
  std::error_code error;
  for (const auto& entry : fs::directory_iterator(folder_, error))
    if (entry.path().extension() == L".ocbackup" && entry.is_regular_file(error))
      found.emplace_back(entry.last_write_time(error), entry.path());
  std::sort(found.rbegin(), found.rend());
  std::vector<fs::path> result;
  for (auto& file : found) result.push_back(std::move(file.second));
  return result;
}
void Backups::run(const std::vector<std::wstring>& arguments) const {
  require(helper_(arguments) == 0, u8"词库正忙，请稍后重试 / The dictionaries are busy, try again later");
}
fs::path Backups::create(const std::string& version) const {
  const bool encrypt = store_.load().at("encryptBackup").get<bool>();
  auto secret = encrypt ? password() : std::string();
  require(!encrypt || !secret.empty(), u8"请先设置备份密码 / Set a backup password first");
  BackupContents contents{"windows", version, static_cast<long long>(std::time(nullptr)), {}};
  {
    WorkFolder work(store_);
    run({L"/userdata", L"export", work.path.wstring()});
    for (const auto& entry : fs::directory_iterator(work.path)) {
      const auto name = entry.path().filename().u8string();
      if (allowed(name)) contents.files[name] = readFile(entry.path(), LIMIT);
    }
  }
  require(!contents.files.empty(), u8"还没有可以备份的内容 / Nothing to back up yet");
  const auto data = writeBackup(contents, secret);
  wipe(secret);
  SYSTEMTIME t;
  GetLocalTime(&t);
  wchar_t name[64];
  swprintf_s(name, L"OrangeCell-windows-%04u%02u%02u-%02u%02u%02u.ocbackup", t.wYear, t.wMonth, t.wDay, t.wHour,
             t.wMinute, t.wSecond);
  atomicWrite(folder_ / name, data);
  // Only this computer's own files are thinned out; a backup copied here from elsewhere stays.
  size_t own = 0;
  for (const auto& file : list())
    if (file.filename().wstring().rfind(L"OrangeCell-windows-", 0) == 0 && ++own > KEPT) {
      std::error_code error;
      fs::remove(file, error);
    }
  return folder_ / name;
}
void Backups::restore(const BackupContents& contents) const {
  require(!contents.files.empty(), u8"备份里没有词库 / No dictionaries in this backup");
  WorkFolder work(store_);
  for (const auto& file : contents.files) {
    require(allowed(file.first), DAMAGED);
    atomicWrite(work.path / fs::u8path(file.first), file.second);
  }
  run({L"/userdata", L"import", work.path.wstring()});
}
void Backups::forget() const { run({L"/userdata", L"forget"}); }
bool Backups::due() const {
  const auto config = store_.load();
  if (!config.at("learning").get<bool>() || !config.at("weeklyBackup").get<bool>() || !ready()) return false;
  const auto now = fs::file_time_type::clock::now();
  for (const auto& file : list())
    if (file.filename().wstring().rfind(L"OrangeCell-windows-", 0) == 0) {
      std::error_code error;
      return now - fs::last_write_time(file, error) >= std::chrono::hours(7 * 24);
    }
  return true;
}
}  // namespace zw
