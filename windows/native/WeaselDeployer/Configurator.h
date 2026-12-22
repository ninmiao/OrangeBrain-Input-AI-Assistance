#pragma once

#include <string>
#include <vector>

class UIStyleSettings;

class Configurator {
 public:
  explicit Configurator();

  void Initialize();
  int Run(bool installing);
  int UpdateWorkspace(bool report_errors = false);
  int DictManagement();
  int DictManagement(const std::vector<std::wstring>& args);
  int SyncUserData();
  // Everything learned, as text files: `export` or `import` a folder (the settings program packs
  // it), or `forget` the remembered input and typing habits.
  int UserData(const std::wstring& command, const std::wstring& folder);
};
