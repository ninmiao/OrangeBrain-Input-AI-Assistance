// SPDX-License-Identifier: GPL-3.0-or-later
// Text copies of everything that was learned: Rime's own snapshots of its user dictionaries, and personal.tsv.
// The caller packs them into one .ocbackup file. No Rime session may be open.
#pragma once

#include <rime_api.h>
#include <rime_levers_api.h>

#include <filesystem>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>

#include "personal.h"

namespace orangecell::typing {

inline constexpr char kPersonalFile[] = "personal.tsv", kSnapshotSuffix[] = ".userdb.txt";

// Fills `folder`. Returns false if anything is missing: half a backup is none.
inline bool exportUserData(RimeApi* api, const std::filesystem::path& personal, const std::filesystem::path& folder) {
  auto* module = api->find_module("levers");
  auto* levers = module ? reinterpret_cast<RimeLeversApi*>(module->get_api()) : nullptr;
  if (!levers) return false;
  std::error_code error;
  std::filesystem::create_directories(folder, error);
  std::vector<std::string> names;
  RimeUserDictIterator dicts{};
  if (levers->user_dict_iterator_init(&dicts)) {
    while (const char* name = levers->next_user_dict(&dicts)) names.emplace_back(name);
    levers->user_dict_iterator_destroy(&dicts);
  }
  char snapshots[2048]{};
  api->get_user_data_sync_dir(snapshots, sizeof(snapshots));
  for (const auto& name : names) {
    if (!levers->backup_user_dict(name.c_str())) return false;
    const auto file = std::filesystem::u8path(name + kSnapshotSuffix);
    std::filesystem::copy_file(std::filesystem::u8path(snapshots) / file, folder / file,
                               std::filesystem::copy_options::overwrite_existing, error);
    if (error) return false;
  }
  if (std::filesystem::exists(personal, error))
    std::filesystem::copy_file(personal, folder / kPersonalFile, std::filesystem::copy_options::overwrite_existing, error);
  return !error;
}

// Adds what is in `folder` to what is here. Counts are merged by the larger one, so twice is the same as once.
inline bool importUserData(RimeApi* api, const std::filesystem::path& personal, const std::filesystem::path& folder) {
  auto* module = api->find_module("levers");
  auto* levers = module ? reinterpret_cast<RimeLeversApi*>(module->get_api()) : nullptr;
  if (!levers) return false;
  bool complete = true;
  std::error_code error;
  for (const auto& entry : std::filesystem::directory_iterator(folder, error)) {
    const auto name = entry.path().filename().u8string();
    const std::string suffix = kSnapshotSuffix;
    if (name.size() > suffix.size() && name.compare(name.size() - suffix.size(), suffix.size(), suffix) == 0)
      complete &= levers->restore_user_dict(entry.path().u8string().c_str()) != 0;
  }
  if (error) return false;
  std::ifstream input(folder / kPersonalFile, std::ios::binary);
  if (input) {
    const std::string contents(std::istreambuf_iterator<char>(input), {});
    Personal mine;
    mine.open(personal);
    complete &= mine.merge(contents) && mine.save();
  }
  return complete;
}

}  // namespace orangecell::typing
