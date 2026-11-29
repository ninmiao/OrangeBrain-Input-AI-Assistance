// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <algorithm>
#include <charconv>
#include <cmath>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

namespace orangecell {
struct Accent {
  std::string id, label;
  uint32_t light, dark;
};

inline const std::vector<Accent>& accents(const std::filesystem::path& data) {
  static const auto colors = [&] {
    std::vector<Accent> items;
    std::ifstream file(data / L"accents.csv");
    std::string line;
    while (std::getline(file, line)) {
      std::istringstream row(line);
      Accent item{};
      std::string light, dark;
      auto parse = [](const std::string& hex, uint32_t& value) {
        auto end = hex.data() + hex.size();
        auto result = std::from_chars(hex.data(), end, value, 16);
        return hex.size() == 6 && result.ec == std::errc{} && result.ptr == end;
      };
      if (std::getline(row, item.id, ',') && std::getline(row, item.label, ',') &&
          std::getline(row, light, ',') && std::getline(row, dark) &&
          parse(light, item.light) && parse(dark, item.dark)) items.push_back(item);
    }
    if (items.empty()) items = {{"tabby", u8"橘猫", 0xe58b42, 0xf5ac69},
                                {"indigo", u8"鸢尾紫", 0x565cc6, 0x7b80e0}};
    return items;
  }();
  return colors;
}
inline const Accent& findAccent(const std::vector<Accent>& colors, const std::string& id) {
  auto it = std::find_if(colors.begin(), colors.end(), [&](const Accent& color) { return color.id == id; });
  return it == colors.end() ? colors.front() : *it;
}
inline uint32_t weaselColor(uint32_t rgb) {
  return 0xff000000u | (rgb & 255) << 16 | (rgb & 0xff00) | (rgb >> 16);
}
inline uint32_t accentText(uint32_t rgb) {
  auto channel = [](uint32_t c) {
    double v = (c & 255) / 255.0;
    return v <= 0.04045 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4);
  };
  return .2126 * channel(rgb >> 16) + .7152 * channel(rgb >> 8) + .0722 * channel(rgb) > .179
      ? 0xff000000u : 0xffffffffu;
}
} // namespace orangecell
