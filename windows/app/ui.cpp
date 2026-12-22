// SPDX-License-Identifier: GPL-3.0-or-later
#include <windows.h>

#include <commctrl.h>
#include <commdlg.h>
#include <shellapi.h>
#include <windowsx.h>

#include <algorithm>
#include <map>
#include <sstream>
#include <thread>

#include "backup.h"
#include "dictionary.h"
#include "service.h"
#include "../native/include/OrangeCellAccent.h"
#include "updater.h"
namespace zw {
namespace {
enum Id {
  POLICIES = 100,
  NEW_POLICY,
  COPY_POLICY,
  DELETE_POLICY,
  TABS,
  STATUS,
  ACTIVE,
  SAVE,
  AI_MODE = 200,
  ENTER_ORIGINAL,
  SPACE_ORIGINAL,
  SEGMENTATION,
  DEBOUNCE,
  TIMEOUT,
  LANGUAGE,
  SCRIPT,
  CONTEXT,
  BEFORE,
  AFTER,
  BUDGET,
  SERVICE_STATUS,
  SERVICE_RESTART,
  AI_SHORTCUT,
  LIGHT_ACCENT,
  DARK_ACCENT,
  AI_PLACEMENT,
  NAME = 300,
  ENDPOINT,
  MODEL,
  PROVIDER,
  REASONING,
  SPEED,
  KEY,
  MODELS_UPDATE,
  PROVIDERS_UPDATE,
  TEST_POLICY,
  TEST_RESULT,
  CHINESE_PROMPT,
  ENGLISH_PROMPT,
  KEY_STATE,
  BENCH_LIST = 400,
  BENCH_RUN,
  BENCH_RESULT,
  BENCH_CANCEL,
  DICT_CHOICE = 500,
  GRAMMAR,
  DICT_REDEPLOY,
  WANXIANG_UPDATE,
  ICE_UPDATE,
  MODEL_UPDATE,
  DICT_CANCEL,
  DICT_PROGRESS,
  DICT_STATUS,
  DICT_SOURCE,
  // App version and self-update; kept apart from the dictionary range above.
  VERSION_INFO = 600,
  GITHUB_LINK,
  APP_UPDATE,
  LEARNING = 700,
  LEARNING_FORGET,
  ENCRYPT_BACKUP,
  WEEKLY_BACKUP,
  BACKUP_NOW,
  BACKUP_RESTORE,
  BACKUP_PASSWORD,
  BACKUP_FOLDER,
  BACKUP_STATUS
};
constexpr UINT JOB_DONE = WM_APP + 20, DICT_REPORT = WM_APP + 21,
               FOCUS_ENTER = WM_APP + 22, UPDATE_REPORT = WM_APP + 23,
               OPENED = WM_APP + 24;
const std::vector<std::string> languageValues = {"shift",
                                                 "shift_left",
                                                 "shift_right",
                                                 "ctrl_space",
                                                 "ctrl_shift_space",
                                                 "disabled"},
                               scriptValues = {"ctrl_shift_t", "ctrl_shift_f",
                                               "ctrl_shift_c", "disabled"},
                               aiShortcutValues = {"f8", "f9", "f10", "ctrl_shift_f8", "disabled"},
                               aiModeValues = {u8"关闭 / Off", u8"仅纠错 / Correction only",
                                               u8"纠错＋AI 助手 / Correction + assistant"};
enum AiMode { NoAi, Correction, AssistantAndCorrection };
AiMode aiMode(const J& config) {
  if (config.at("assistantEnabled").get<bool>()) return AssistantAndCorrection;
  return config.at("enabled").get<bool>() ? Correction : NoAi;
}
const std::vector<std::string> aiPlacementValues = {"shift", "replace", "reserve"},
                               aiPlacementLabels = {u8"顶在最前，本地顺延（默认）/ AI first",
                                                    u8"替换首选，原词移至下一页 / Replace top local",
                                                    u8"首位预留给 AI / Reserve top slot"};
std::wstring text(HWND h) {
  int n = GetWindowTextLengthW(h);
  std::wstring s(n + 1, 0);
  GetWindowTextW(h, s.data(), n + 1);
  s.resize(n);
  return s;
}
void text(HWND h, const std::wstring& s) {
  std::wstring value;
  value.reserve(s.size());
  for (size_t i = 0; i < s.size(); ++i) {
    if (s[i] == L'\n' && (i == 0 || s[i-1] != L'\r')) value += L'\r';
    value += s[i];
  }
  SetWindowTextW(h, value.c_str());
}
void text(HWND h, const std::string& s) { text(h, wide(s)); }
void choices(HWND h, const std::vector<std::string>& values,
             const std::string& current) {
  SendMessageW(h, CB_RESETCONTENT, 0, 0);
  int index = -1;
  for (size_t i = 0; i < values.size(); i++) {
    auto w = wide(values[i]);
    SendMessageW(h, CB_ADDSTRING, 0, reinterpret_cast<LPARAM>(w.c_str()));
    if (values[i] == current) index = int(i);
  }
  if (index >= 0)
    SendMessageW(h, CB_SETCURSEL, index, 0);
  else
    text(h, current);
}
// A new backup password (typed twice), or the password of a backup from elsewhere (typed once).
struct PasswordPrompt {
  bool fresh = true, offersPlain = false, plain = false;
  std::wstring message, problem;
  std::string result;
  static INT_PTR CALLBACK proc(HWND h, UINT m, WPARAM w, LPARAM l) {
    if (m == WM_INITDIALOG) {
      SetWindowLongPtrW(h, DWLP_USER, l);
      const auto& self = *reinterpret_cast<PasswordPrompt*>(l);
      SetWindowTextW(h, self.fresh ? L"设置备份密码 / Backup password" : L"输入备份密码 / Backup password");
      SetDlgItemTextW(h, 201, self.message.c_str());
      SetDlgItemTextW(h, 202, L"密码 / Password");
      SetDlgItemTextW(h, 204, L"再输入一次 / Repeat");
      SetDlgItemTextW(h, 206, self.problem.c_str());
      SetDlgItemTextW(h, IDOK, L"确定 / OK");
      SetDlgItemTextW(h, IDCANCEL, L"取消 / Cancel");
      SetDlgItemTextW(h, 207, L"不加密备份 / No password");
      ShowWindow(GetDlgItem(h, 207), self.offersPlain ? SW_SHOW : SW_HIDE);
      for (int id : {203, 205}) SendDlgItemMessageW(h, id, EM_SETLIMITTEXT, 256, 0);
      for (int id : {204, 205}) ShowWindow(GetDlgItem(h, id), self.fresh ? SW_SHOW : SW_HIDE);
      return TRUE;
    }
    if (m != WM_COMMAND) return FALSE;
    auto self = reinterpret_cast<PasswordPrompt*>(GetWindowLongPtrW(h, DWLP_USER));
    if (LOWORD(w) == IDCANCEL) return EndDialog(h, IDCANCEL);
    if (LOWORD(w) == 207 && self) { self->plain = true; return EndDialog(h, IDOK); }
    if (LOWORD(w) != IDOK || !self) return FALSE;
    auto first = text(GetDlgItem(h, 203)), second = text(GetDlgItem(h, 205));
    const wchar_t* problem = nullptr;
    int field = 203;
    if (self->fresh && first.size() < Backups::MIN_PASSWORD) problem = L"至少 6 位 / At least 6 characters";
    else if (first.empty()) problem = L"请输入密码 / Enter the password";
    else if (self->fresh && first != second) { problem = L"两次输入不一致 / The two do not match"; field = 205; }
    if (problem) {
      SetDlgItemTextW(h, 206, problem);
      SendMessageW(h, WM_NEXTDLGCTL, reinterpret_cast<WPARAM>(GetDlgItem(h, field)), TRUE);
    } else {
      self->result = utf8(first);
      EndDialog(h, IDOK);
    }
    SecureZeroMemory(first.data(), first.size() * sizeof(wchar_t));
    SecureZeroMemory(second.data(), second.size() * sizeof(wchar_t));
    return TRUE;
  }
  bool ask(HINSTANCE instance, HWND owner) {
    return DialogBoxParamW(instance, MAKEINTRESOURCEW(200), owner, proc, reinterpret_cast<LPARAM>(this)) == IDOK;
  }
};
// What 自定义模型 does, shown once. `agreed` asks for the backup password; cancelling that leads back here.
struct Introduction {
  std::function<bool(HWND)> agreed;
  HFONT title = nullptr, bold = nullptr;
  ~Introduction() {
    if (title) DeleteObject(title);
    if (bold) DeleteObject(bold);
  }
  static INT_PTR CALLBACK proc(HWND h, UINT m, WPARAM w, LPARAM l) {
    if (m == WM_INITDIALOG) {
      SetWindowLongPtrW(h, DWLP_USER, l);
      auto& self = *reinterpret_cast<Introduction*>(l);
      LOGFONTW font{};
      GetObjectW(reinterpret_cast<HFONT>(SendMessageW(h, WM_GETFONT, 0, 0)), sizeof(font), &font);
      font.lfWeight = FW_SEMIBOLD;
      self.bold = CreateFontIndirectW(&font);
      font.lfHeight = font.lfHeight * 9 / 5;
      self.title = CreateFontIndirectW(&font);
      for (auto line : {std::pair<int, const wchar_t*>{211, L"自定义模型 / Custom model"},
                        {212, L"让输入法记住您的输入习惯，越用越顺手。现在是关闭的，由您决定是否打开。"},
                        {213, L"记住您的选择"},
                        {214, L"您选过的纠错词、常按错的键，以及同一串字母对应的文字。下次打出同样的错，不用等 AI。"},
                        {215, L"只存在这台电脑上"},
                        {216, L"不上传，也不发给 AI。上屏后马上按退格删除，就不会记住。"},
                        {217, L"每周自动备份一次"},
                        {218, L"用您设置的密码加密，保存在「文档」的 OrangeCell 文件夹里。换电脑或在手机上恢复时需要这个密码。"},
                        {219, L"随时可以关闭或清空"},
                        {220, L"在设置的「自定义模型」页里操作。"},
                        {221, L"OrangeCell can learn from the corrections you pick, on this computer only, with a weekly encrypted "
                              L"backup. It is off until you turn it on."},
                        {222, L"打开后设置备份密码，也可以不加密。\nNext: a backup password."},
                        {IDOK, L"打开 / Turn on"},
                        {IDCANCEL, L"暂不打开 / Not now"}})
        SetDlgItemTextW(h, line.first, line.second);
      SendDlgItemMessageW(h, 211, WM_SETFONT, reinterpret_cast<WPARAM>(self.title), TRUE);
      for (int id : {213, 215, 217, 219})
        SendDlgItemMessageW(h, id, WM_SETFONT, reinterpret_cast<WPARAM>(self.bold), TRUE);
      return TRUE;
    }
    if (m != WM_COMMAND) return FALSE;
    auto self = reinterpret_cast<Introduction*>(GetWindowLongPtrW(h, DWLP_USER));
    if (LOWORD(w) == IDCANCEL) return EndDialog(h, IDCANCEL);
    if (LOWORD(w) != IDOK || !self) return FALSE;
    try {
      if (self->agreed(h)) EndDialog(h, IDOK);
    } catch (const std::exception& e) {
      MessageBoxW(h, wide(errorText(e)).c_str(), L"OrangeCell", MB_OK | MB_ICONINFORMATION);
    }
    return TRUE;
  }
  bool ask(HINSTANCE instance, HWND owner) {
    return DialogBoxParamW(instance, MAKEINTRESOURCEW(210), owner, proc, reinterpret_cast<LPARAM>(this)) == IDOK;
  }
};
struct Done {
  int kind;
  bool partial = false, automatic = false;
  std::string policy, endpoint, model, error;
  J data;
  std::string output;
};
struct Item {
  HWND window;
  int x, y, width, height;
  bool fill;
  int column;
  int part;  // 0: whole column, 1: left half, 2: right half
};
struct Page {
  HWND window = nullptr;
  std::vector<Item> items;
  int content = 0, scroll = 0;
};
class App {
  HINSTANCE instance_;
  Store store_;
  J config_, saved_;
  std::map<std::string, std::pair<std::string, std::string>> pendingKeys_;
  bool dirty_ = false, dictionaryDirty_ = false, benchmarkInitialized_ = false;
  int column_ = -1, part_ = 0, flash_ = 0;
  std::shared_ptr<Cancel> updateCancel_;
  bool updateBusy_ = false;
  std::string updateVersion_;
  fs::path updateFile_;
  HBRUSH flashBrush_ = nullptr;
  std::vector<int> changed_, highlighted_;
  std::vector<std::string> benchmarkIds_;
  HWND window_ = nullptr;
  std::map<int, HWND> controls_;
  static constexpr int PAGE_COUNT = 7;
  Page pages_[PAGE_COUNT];
  HFONT font_ = nullptr, smallFont_ = nullptr;
  int dpi_ = 96, tab_ = 0;
  bool loading_ = false, closing_ = false, smoke_ = false;
  std::string editing_;
  std::vector<std::thread> workers_;
  std::shared_ptr<Cancel> apiCancel_, dictCancel_;
  bool apiBusy_ = false, dictBusy_ = false, dictCancelable_ = true, backupBusy_ = false;
  int px(int x) const { return MulDiv(x, dpi_, 96); }
  HWND control(int id) const { return controls_.at(id); }
  void serviceState() {
    auto dir=appDirectory();
    bool broker=processRunning(dir/L"OrangeCellBroker.exe"),server=processRunning(dir/L"OrangeCellServer.exe");
    std::string value=std::string(u8"AI 后台：")+(broker?u8"运行":u8"未运行")+u8" · 输入服务："+(server?u8"运行":u8"未运行");
    const auto config = store_.load();
    const auto mode = aiMode(config);
    value += mode == NoAi ? u8" · 手动请求" : u8" · 自动请求";
    auto path=store_.directory()/L"last-request-status.json";
    if(fs::exists(path)) {auto r=J::parse(readFile(path,4096),nullptr,false);if(r.is_object())value+=u8"\n最近请求："+r.value("state",std::string())+" · "+r.value("time",std::string());}
    else value+=u8"\n尚未收到请求结果（运行不代表 API 已连通）";
    if(utf8(text(control(SERVICE_STATUS)))!=value)text(control(SERVICE_STATUS),value);
  }
  void restartServices() {
    EnableWindow(control(SERVICE_RESTART),FALSE);text(control(SERVICE_STATUS),L"正在重启服务…");
    auto target=window_;auto dir=appDirectory();
    workers_.emplace_back([target,dir] {
      auto d=std::make_unique<Done>();d->kind=SERVICE_RESTART;
      try {stopUserProcess(dir/L"OrangeCellServer.exe");stopUserProcess(dir/L"OrangeCellBroker.exe");zw::run(dir/L"OrangeCellBroker.exe",{});}
      catch(const std::exception& e){d->error=errorText(e);}
      if(PostMessageW(target,JOB_DONE,0,reinterpret_cast<LPARAM>(d.get())))d.release();
    });
  }
  void status(const std::string& s) { text(control(STATUS), s); }
  void modified(int id = 0) {
    if (loading_) return;
    dirty_ = true;
    if (id && std::find(changed_.begin(), changed_.end(), id) == changed_.end())
      changed_.push_back(id);
    if (id == AI_MODE && SendMessageW(control(AI_MODE), CB_GETCURSEL, 0, 0) > NoAi)
      status(u8"保存后，输入停顿时即使已有本地候选也会请求 AI，可能增加 API 用量。");
    else
      status(u8"有未保存的修改 / Unsaved changes");
    text(control(SAVE), L"保存并生效 / Save");
    EnableWindow(control(SAVE), TRUE);
  }
  void savedFeedback() {
    dirty_ = false;
    highlighted_ = std::move(changed_);
    changed_.clear();
    status(u8"✓ 参数已保存并生效 / Changes saved and applied");
    text(control(SAVE), L"✓ 已保存 / Saved");
    EnableWindow(control(SAVE), FALSE);
    flash_ = 24;
    SetTimer(window_, 4, 40, nullptr);
  }
  void wipeKeys() {
    for (auto& entry : pendingKeys_)
      SecureZeroMemory(entry.second.first.data(), entry.second.first.size());
    pendingKeys_.clear();
  }
  void captureKey() {
    auto secret = utf8(text(control(KEY)));
    if (secret.empty()) return;
    auto& draft = pendingKeys_[editing_];
    SecureZeroMemory(draft.first.data(), draft.first.size());
    draft = {secret, utf8(text(control(ENDPOINT)))};
    SecureZeroMemory(secret.data(), secret.size());
  }
  static LRESULT CALLBACK focusProc(HWND h, UINT m, WPARAM w, LPARAM l,
                                    UINT_PTR, DWORD_PTR data) {
    if (m == WM_MOUSEWHEEL) {
      wchar_t cls[32]{};
      GetClassNameW(h, cls, 32);
      // Scrolling a settings page must not silently change the model or routing.
      if (!wcscmp(cls, L"ComboBox") && !SendMessageW(h, CB_GETDROPPEDSTATE, 0, 0)) {
        auto app = reinterpret_cast<App*>(data);
        for (int i = 0; i < PAGE_COUNT; ++i)
          if (GetParent(h) == app->pages_[i].window) {
            app->scroll(i, m, w);
            return 0;
          }
      }
    }
    if (m == WM_SETFOCUS) {
      auto app = reinterpret_cast<App*>(data);
      SendMessageW(app->window_, FOCUS_ENTER, 0, reinterpret_cast<LPARAM>(h));
    }
    return DefSubclassProc(h, m, w, l);
  }
  void reveal(HWND h) {
    for (auto& item : pages_[tab_].items)
      if (item.window == h || IsChild(item.window, h)) {
        auto& page = pages_[tab_];
        RECT r;
        GetClientRect(page.window, &r);
        int top = px(item.y), bottom = top + px(item.height);
        if (top < page.scroll)
          page.scroll = top;
        else if (bottom > page.scroll + r.bottom)
          page.scroll = bottom - r.bottom + px(8);
        layoutPage(tab_);
        break;
      }
  }
  static LRESULT CALLBACK proc(HWND h, UINT m, WPARAM w, LPARAM l) {
    auto self = reinterpret_cast<App*>(GetWindowLongPtrW(h, GWLP_USERDATA));
    if (m == WM_NCCREATE) {
      self = static_cast<App*>(
          reinterpret_cast<CREATESTRUCTW*>(l)->lpCreateParams);
      SetWindowLongPtrW(h, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
      self->window_ = h;
    }
    if (!self) return DefWindowProcW(h, m, w, l);
    try {
      return self->message(m, w, l);
    } catch (const std::exception& e) {
      self->loading_ = false; if (self->controls_.count(STATUS)) self->status(errorText(e));
      return 0;
    }
  }
  static LRESULT CALLBACK pageProc(HWND h, UINT m, WPARAM w, LPARAM l) {
    auto self = reinterpret_cast<App*>(GetWindowLongPtrW(h, GWLP_USERDATA));
    if (m == WM_NCCREATE) {
      self = static_cast<App*>(
          reinterpret_cast<CREATESTRUCTW*>(l)->lpCreateParams);
      SetWindowLongPtrW(h, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    }
    if (!self) return DefWindowProcW(h, m, w, l);
    if (m == WM_MEASUREITEM || m == WM_DRAWITEM) {
      const int id = static_cast<int>(w);
      if (id == LIGHT_ACCENT || id == DARK_ACCENT) {
        if (m == WM_MEASUREITEM)
          reinterpret_cast<MEASUREITEMSTRUCT*>(l)->itemHeight = self->px(26);
        else
          self->drawAccent(*reinterpret_cast<DRAWITEMSTRUCT*>(l), id == DARK_ACCENT);
        return TRUE;
      }
    }
    if (m == WM_CTLCOLOREDIT || m == WM_CTLCOLORSTATIC) {
      if (auto brush = self->colorControl(w, l)) return reinterpret_cast<LRESULT>(brush);
    }
    if (m == WM_COMMAND || m == WM_NOTIFY)
      return SendMessageW(self->window_, m, w, l);
    if (m == WM_VSCROLL || m == WM_MOUSEWHEEL) {
      int index = 0;
      while (index < PAGE_COUNT && self->pages_[index].window != h) index++;
      if (index < PAGE_COUNT) self->scroll(index, m, w);
      return 0;
    }
    return DefWindowProcW(h, m, w, l);
  }
  void drawAccent(const DRAWITEMSTRUCT& item, bool dark) {
    const auto& colors = orangecell::accents(appDirectory() / L"data");
    if (item.itemID >= colors.size()) return;
    const auto& choice = colors[item.itemID];
    const auto rgb = dark ? choice.dark : choice.light;
    const auto accent = COLORREF(orangecell::weaselColor(rgb) & 0xffffff);
    const bool selected = (item.itemState & ODS_SELECTED) != 0;
    const int saved = SaveDC(item.hDC);
    FillRect(item.hDC, &item.rcItem, GetSysColorBrush(selected ? COLOR_HIGHLIGHT : COLOR_WINDOW));
    RECT badge = item.rcItem;
    InflateRect(&badge, -px(4), -px(2));
    badge.right = badge.left + px(44);
    SetBkMode(item.hDC, TRANSPARENT);
    SetDCBrushColor(item.hDC, accent);
    FillRect(item.hDC, &badge, static_cast<HBRUSH>(GetStockObject(DC_BRUSH)));
    SetTextColor(item.hDC, orangecell::accentText(rgb) & 0xffffff);
    DrawTextW(item.hDC, L"中 简", -1, &badge, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
    RECT name = item.rcItem;
    name.left = badge.right + px(7);
    SetTextColor(item.hDC, GetSysColor(selected ? COLOR_HIGHLIGHTTEXT : COLOR_WINDOWTEXT));
    DrawTextW(item.hDC, wide(choice.label).c_str(), -1, &name, DT_LEFT | DT_VCENTER | DT_SINGLELINE);
    if (item.itemState & ODS_FOCUS) DrawFocusRect(item.hDC, &item.rcItem);
    RestoreDC(item.hDC, saved);
  }
  HBRUSH colorControl(WPARAM w, LPARAM l) {
    int id = GetDlgCtrlID(reinterpret_cast<HWND>(l));
    if (flash_ && (id == STATUS ||
        std::find(highlighted_.begin(), highlighted_.end(), id) != highlighted_.end())) {
      int tint = flash_ * 35 / 24;
      COLORREF color = RGB(255 - tint, 255, 255 - tint);
      if (flashBrush_) DeleteObject(flashBrush_);
      flashBrush_ = CreateSolidBrush(color);
      SetBkColor(reinterpret_cast<HDC>(w), color);
      return flashBrush_;
    }
    return nullptr;
  }
  HWND make(HWND parent, const wchar_t* cls, const std::wstring& label,
            DWORD style, int id) {
    HWND h = CreateWindowExW((style & WS_BORDER) ? WS_EX_CLIENTEDGE : 0, cls,
                             label.c_str(), WS_CHILD | WS_VISIBLE | WS_CLIPSIBLINGS | style, 0, 0,
                             0, 0, parent, reinterpret_cast<HMENU>(INT_PTR(id)),
                             instance_, nullptr);
    require(h != nullptr, "Cannot create settings control");
    SendMessageW(h, WM_SETFONT, reinterpret_cast<WPARAM>(font_), TRUE);
    if (id) controls_[id] = h;
    SetWindowSubclass(h, focusProc, 1, reinterpret_cast<DWORD_PTR>(this));
    return h;
  }
  HWND item(int page, const wchar_t* cls, const std::wstring& label,
            DWORD style, int id, int y, int height = 28, int x = 16,
            int width = 0) {
    auto h = make(pages_[page].window, cls, label, style, id);
    pages_[page].items.push_back({h, x, y, width, height, width == 0, column_, part_});
    pages_[page].content = std::max(pages_[page].content, y + height + 18);
    return h;
  }
  void label(int page, const wchar_t* value, int y, int height = 24) {
    item(page, L"STATIC", value, SS_LEFT, 0, y, height);
  }
  void field(int page, int id, const wchar_t* caption, int y,
             bool combo = false, bool fixed = false) {
    label(page, caption, y);
    auto h =
        item(page, combo ? L"COMBOBOX" : L"EDIT", L"",
             WS_TABSTOP | ((id == LIGHT_ACCENT || id == DARK_ACCENT) ? CBS_OWNERDRAWFIXED | CBS_HASSTRINGS : 0) |
                 (combo ? (fixed ? CBS_DROPDOWNLIST : CBS_DROPDOWN) | WS_VSCROLL
                        : WS_BORDER | ES_AUTOHSCROLL),
             id, y + 25, 28);
    if (combo) {
      pages_[page].items.back().height = 28;
      SendMessageW(h, CB_SETMINVISIBLE, 12, 0);
    } else
      SendMessageW(h, EM_SETLIMITTEXT, 8192, 0);
  }
  void check(int page, int id, const wchar_t* caption, int y) {
    item(page, L"BUTTON", caption, WS_TABSTOP | BS_AUTOCHECKBOX, id, y);
  }
  void button(int page, int id, const wchar_t* caption, int y) {
    item(page, L"BUTTON", caption, WS_TABSTOP | BS_PUSHBUTTON, id, y, 30);
  }
  void multiline(int page, int id, int y, int height, bool readOnly = false) {
    auto h = item(page, L"EDIT", L"",
                  WS_TABSTOP | WS_BORDER | WS_VSCROLL | ES_MULTILINE |
                      ES_AUTOVSCROLL | (readOnly ? ES_READONLY : 0),
                  id, y, height);
    SendMessageW(h, EM_SETLIMITTEXT, readOnly ? 65536 : 8192, 0);
  }
  void fonts() {
    if (font_) DeleteObject(font_);
    if (smallFont_) DeleteObject(smallFont_);
    font_ =
        CreateFontW(-px(14), 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
                    DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
                    DEFAULT_QUALITY, DEFAULT_PITCH, L"Segoe UI");
    smallFont_ =
        CreateFontW(-px(12), 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
                    DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
                    DEFAULT_QUALITY, DEFAULT_PITCH, L"Segoe UI");
    for (auto& c : controls_)
      SendMessageW(
          c.second, WM_SETFONT,
          reinterpret_cast<WPARAM>(c.first == POLICIES ? smallFont_ : font_),
          TRUE);
    for (auto& page : pages_)
      for (auto& i : page.items)
        SendMessageW(i.window, WM_SETFONT, reinterpret_cast<WPARAM>(font_),
                     TRUE);
  }
  void create() {
    auto dpiFunction = reinterpret_cast<UINT(WINAPI*)(HWND)>(
        GetProcAddress(GetModuleHandleW(L"user32.dll"), "GetDpiForWindow"));
    if (dpiFunction)
      dpi_ = int(dpiFunction(window_));
    else {
      auto dc = GetDC(window_);
      dpi_ = GetDeviceCaps(dc, LOGPIXELSX);
      ReleaseDC(window_, dc);
    }
    fonts();
    make(window_, L"STATIC", L"OrangeCell", SS_LEFT, ACTIVE);
    auto policies = make(window_, L"LISTBOX", L"",
                         WS_TABSTOP | WS_BORDER | WS_VSCROLL | LBS_NOTIFY |
                             LBS_OWNERDRAWFIXED | LBS_HASSTRINGS,
                         POLICIES);
    SendMessageW(policies, WM_SETFONT, reinterpret_cast<WPARAM>(smallFont_),
                 TRUE);
    SendMessageW(policies, LB_SETITEMHEIGHT, 0, px(23));
    make(window_, L"BUTTON", L"新建 / New", WS_TABSTOP, NEW_POLICY);
    make(window_, L"BUTTON", L"复制含 Key / Copy", WS_TABSTOP, COPY_POLICY);
    make(window_, L"BUTTON", L"删除 / Delete", WS_TABSTOP, DELETE_POLICY);
    auto tabs = make(window_, WC_TABCONTROLW, L"", WS_TABSTOP, TABS);
    for (auto caption : {L"输入 / Input", L"方案 / Policy", L"测速 / Benchmark",
                         L"词库 / Dictionary", L"提示词 / Prompts", L"外观 / Theme", L"自定义模型 / Model"}) {
      TCITEMW ti{};
      ti.mask = TCIF_TEXT;
      ti.pszText = const_cast<LPWSTR>(caption);
      TabCtrl_InsertItem(tabs, TabCtrl_GetItemCount(tabs), &ti);
    }
    make(window_, L"STATIC", L"", SS_LEFT, STATUS);
    make(window_, L"BUTTON", L"保存并生效 / Save", WS_TABSTOP | BS_DEFPUSHBUTTON, SAVE);
    for (auto& p : pages_)
      p.window = CreateWindowExW(WS_EX_CONTROLPARENT, L"OrangeCellNativePage", L"",
                                 WS_CHILD | WS_VISIBLE | WS_VSCROLL | WS_CLIPCHILDREN | WS_CLIPSIBLINGS, 0, 0, 0, 0,
                                 window_, nullptr, instance_, this);
    column_ = 0;
    // Compact rhythm (a field every 56, a check every 28) so the whole Input page fits the
    // default window without a scroll bar; the self-test checks that.
    field(0, AI_MODE, L"AI 增强（自动）/ Automatic AI", 8, true, true);
    check(0, ENTER_ORIGINAL, L"回车提交原文 / Enter: original", 66);
    check(0, SPACE_ORIGINAL, L"空格提交原文 / Space: original", 94);
    check(0, SEGMENTATION, L"空格分词 / Phrase boundaries", 122);
    field(0, LANGUAGE, L"中英快捷键 / Language shortcut", 152, true, true);
    field(0, SCRIPT, L"繁简快捷键 / Script shortcut", 208, true, true);
    field(0, AI_SHORTCUT, L"AI 助手快捷键（Shift+F8 生成表情）", 264, true, true);
    column_ = 1;
    field(0, DEBOUNCE, L"停顿 / Debounce (50–2000 ms)", 8);
    field(0, TIMEOUT, L"总超时 / Timeout (1000–60000 ms)", 64);
    field(0, BUDGET, L"输出 Token 预算 / Budget (1–65536)", 120);
    check(0, CONTEXT, L"参考前后文 / Surrounding text", 178);
    field(0, BEFORE, L"前文字符 / Before (0–500)", 206);
    field(0, AFTER, L"后文字符 / After (0–500)", 262);
    column_ = 0;
    button(0,SERVICE_RESTART,L"重启服务（取消未上屏文字）",324);
    label(0,L"",360,40);controls_[SERVICE_STATUS]=pages_[0].items.back().window;
    column_ = 1;
    field(0, AI_PLACEMENT, L"AI 候选位置 / AI candidate position", 318, true, true);
    item(0, L"STATIC", L"", SS_LEFT | SS_ENDELLIPSIS, VERSION_INFO, 378, 22);
    part_ = 1;
    button(0, GITHUB_LINK, L"GitHub 主页", 402);
    part_ = 2;
    button(0, APP_UPDATE, L"检查更新 / Update", 402);
    part_ = 0;
    column_ = -1;
    column_ = 0;
    field(1, NAME, L"方案名称 / Policy name", 12);
    field(1, ENDPOINT, L"HTTPS 接口 / API endpoint", 82);
    field(1, MODEL, L"模型（可选或输入）/ Model", 152, true);
    button(1, MODELS_UPDATE, L"更新模型列表 / Update models", 216);
    field(1, PROVIDER, L"OpenRouter 提供商 / Provider", 264, true);
    button(1, PROVIDERS_UPDATE, L"更新提供商 / Update providers", 328);
    column_ = 1;
    field(1, REASONING, L"思考强度 / Reasoning (omit: 默认)", 12, true, true);
    field(1, SPEED, L"速度 / Speed (priority: 快速)", 82, true, true);
    field(1, KEY, L"API Key（留空保留已存 Key）", 152);
    SendMessageW(control(KEY), EM_SETPASSWORDCHAR, L'\x25cf', 0);
    label(1, L"", 216);
    controls_[KEY_STATE] = pages_[1].items.back().window;
    button(1, TEST_POLICY, L"测试此方案 / Test this policy", 264);
    multiline(1, TEST_RESULT, 306, 136, true);
    column_ = -1;
    label(2, L"勾选要测试的方案（最多 5 个），一次运行显示全部结果。", 12);
    item(2, WC_LISTVIEWW, L"", WS_TABSTOP | WS_BORDER | LVS_REPORT |
             LVS_NOCOLUMNHEADER | LVS_SHOWSELALWAYS,
         BENCH_LIST, 44, 144);
    ListView_SetExtendedListViewStyle(control(BENCH_LIST),
        LVS_EX_CHECKBOXES | LVS_EX_FULLROWSELECT | LVS_EX_DOUBLEBUFFER);
    LVCOLUMNW col{}; col.mask = LVCF_WIDTH; col.cx = px(800);
    ListView_InsertColumn(control(BENCH_LIST), 0, &col);
    column_ = 0;
    button(2, BENCH_RUN, L"一键测试勾选方案 / Run checked", 204);
    column_ = 1;
    button(2, BENCH_CANCEL, L"取消测速 / Cancel", 204);
    column_ = -1;
    label(2, L"使用已保存的参数与 Key；长句样例包含前后文。", 248);
    multiline(2, BENCH_RESULT, 280, 162, true);
    EnableWindow(control(BENCH_CANCEL), FALSE);
    column_ = -1;
    label(3, L"万象、雾凇词表已内置，可离线切换。407 MB 语法模型单独下载。", 12);
    column_ = 0;
    field(3, DICT_CHOICE, L"当前词库 / Dictionary", 52, true, true);
    check(3, GRAMMAR, L"万象语法模型 / Grammar model", 122);
    button(3, DICT_REDEPLOY, L"重新部署 / Redeploy", 174);
    button(3, WANXIANG_UPDATE, L"更新万象词表 / Update Wanxiang", 218);
    button(3, ICE_UPDATE, L"更新雾凇词表 / Update Rime Ice", 262);
    button(3, MODEL_UPDATE, L"下载 / 更新语法模型 / Grammar", 306);
    button(3, DICT_CANCEL, L"暂停下载 / Pause", 350);
    column_ = 1;
    label(3, L"词库状态 / Dictionary status", 52);
    multiline(3, DICT_STATUS, 84, 208, true);
    item(3, PROGRESS_CLASSW, L"", 0, DICT_PROGRESS, 308, 20);
    button(3, DICT_SOURCE, L"来源与许可 / Source and license", 350);
    column_ = -1;
    label(3, L"选择词库或模型开关后点击保存；下载支持续传及 SHA-256 校验。", 396);
    label(3, L"部署失败会恢复原配置；语法模型仅搭配万象词表使用。", 424);
    EnableWindow(control(DICT_CANCEL), FALSE);
    label(4, L"系统提示词自动生成；以下为所选方案的附加提示词，修改后保存。", 12);
    column_ = 0;
    label(4, L"中文附加提示词 / Chinese", 52);
    multiline(4, CHINESE_PROMPT, 84, 350);
    column_ = 1;
    label(4, L"英文附加提示词 / English", 52);
    multiline(4, ENGLISH_PROMPT, 84, 350);
    column_ = 0;
    field(5, LIGHT_ACCENT, L"浅色主题色 / Light accent", 12, true, true);
    column_ = 1;
    field(5, DARK_ACCENT, L"深色主题色 / Dark accent", 12, true, true);
    column_ = 0;
    check(6, LEARNING, L"自定义模型 / Custom model", 12);
    label(6, L"选了纠错候选或 AI 纠错结果后，记住这个词、您常按错的键，以及这串字母对应的文字。下次打出同样的错，不用等 AI。"
             L"\n\n全部保存在本机，不上传，也不发给 AI。上屏后马上按退格删除，就不会记住。"
             L"\n\n关闭时不记您的选择和错按，不使用已经记住的内容，也不自动备份。已有的内容和备份文件都保留。要从备份恢复，请先打开。"
             L"常用词仍会排到前面，那是词库自带的功能，不受这个开关影响。", 46, 250);
    button(6, LEARNING_FORGET, L"清空学到的错按和输入 / Forget", 304);
    label(6, L"清空不影响词库里已经学会的词。", 342, 44);
    column_ = 1;
    check(6, ENCRYPT_BACKUP, L"加密备份 / Encrypt backups", 12);
    check(6, WEEKLY_BACKUP, L"每周自动备份一次 / Weekly backup", 40);
    part_ = 1;
    button(6, BACKUP_NOW, L"立即备份 / Back up", 78);
    button(6, BACKUP_PASSWORD, L"备份密码 / Password", 114);
    part_ = 2;
    button(6, BACKUP_RESTORE, L"从备份恢复 / Restore", 78);
    button(6, BACKUP_FOLDER, L"打开文件夹 / Folder", 114);
    part_ = 0;
    label(6, L"", 156, 48);
    controls_[BACKUP_STATUS] = pages_[6].items.back().window;
    label(6, L"备份包含自学习词库和学到的习惯，不含 AI 密钥，保留最近 5 份。恢复是合并，不会覆盖现有的词。"
             L"\n\n在手机或其他电脑上恢复时需要备份密码，忘记后无法找回。", 212, 130);
    column_ = -1;
    loadGlobal();
    backupState();
    reload();
    dictionaryState();
    status(u8"修改后请保存 / Save to apply changes");
    EnableWindow(control(SAVE), FALSE);
    layout();
    serviceState();SetTimer(window_,10,2000,nullptr);
    versionText(u8"可检查更新");
    if (smoke_) SetTimer(window_, 9, 300, nullptr);
    else PostMessageW(window_, OPENED, 0, 0);
  }
  // The first opening introduces 自定义模型. The backup password is asked for only after it was agreed to.
  void opened() {
    if (!config_["learningAsked"].get<bool>()) {
      bool plain = false;
      Introduction page{[&](HWND owner) { return Backups(store_).ready() || askNewPassword(owner, &plain); }};
      const bool on = page.ask(instance_, window_);
      auto next = store_.load();
      next["learning"] = on;
      next["learningAsked"] = true;
      if (plain) next["encryptBackup"] = false;
      store_.save(next);
      for (auto key : {"learning", "learningAsked", "encryptBackup"}) config_[key] = saved_[key] = next[key];
      checkValue(LEARNING, on);
      checkValue(ENCRYPT_BACKUP, next["encryptBackup"]);
      modelState();
      backupState();
      status(on ? u8"自定义模型已打开 / Custom model is on" : u8"以后可以在「自定义模型」页打开 / You can turn it on later");
    }
    startUpdate(true);
  }
  // Backups belong to the model: they are offered while it is on.
  void modelState() {
    const bool on = checked(LEARNING);
    for (int id : {ENCRYPT_BACKUP, WEEKLY_BACKUP, BACKUP_PASSWORD}) EnableWindow(control(id), on);
    for (int id : {BACKUP_NOW, BACKUP_RESTORE}) EnableWindow(control(id), on && !backupBusy_);
    EnableWindow(control(LEARNING_FORGET), !backupBusy_);
  }
  // With `plain`, backups without a password can be chosen instead.
  bool askNewPassword(HWND owner = nullptr, bool* plain = nullptr) {
    PasswordPrompt prompt;
    prompt.offersPlain = plain != nullptr;
    prompt.message = L"用来加密自学习词库的备份，在手机或其他电脑上恢复时也需要它。请记好，忘记后无法找回。\n"
                     L"Encrypts the backups of your own words. It cannot be recovered.";
    if (plain) prompt.message += L"\n不加密时，拿到备份文件的人都能看到您常打的词。";
    if (!prompt.ask(instance_, owner ? owner : window_)) return false;
    if (prompt.plain) return *plain = true;
    try {
      Backups(store_).setPassword(prompt.result);
    } catch (...) {
      SecureZeroMemory(prompt.result.data(), prompt.result.size());
      throw;
    }
    SecureZeroMemory(prompt.result.data(), prompt.result.size());
    backupState(u8"备份密码已保存 / Password saved");
    return true;
  }
  void backupState(const std::string& message = {}) {
    const Backups backups(store_);
    auto value = message;
    if (value.empty()) {
      value = u8"还没有备份过 / No backup yet";
      for (const auto& file : backups.list()) {
        const auto name = file.filename().wstring();
        // OrangeCell-windows-20261231-235959.ocbackup
        if (name.size() != 43 || name.rfind(L"OrangeCell-windows-", 0) != 0) continue;
        value = u8"上次备份 / Last backup: " + utf8(name.substr(19, 4) + L"-" + name.substr(23, 2) + L"-" + name.substr(25, 2) +
                                                    L" " + name.substr(28, 2) + L":" + name.substr(30, 2));
        break;
      }
    }
    if (checked(LEARNING) && !backups.ready()) value += u8"\n请先设置备份密码 / Set a password first";
    text(control(BACKUP_STATUS), value);
  }
  void backupJob(int kind, std::function<std::string()> work) {
    if (backupBusy_) return;
    backupBusy_ = true;
    modelState();
    text(control(BACKUP_STATUS), L"处理中，输入服务会暂停片刻… / Working…");
    auto target = window_;
    workers_.emplace_back([target, kind, work = std::move(work)] {
      auto d = std::make_unique<Done>();
      d->kind = kind;
      try { d->output = work(); } catch (const std::exception& e) { d->error = errorText(e); }
      if (PostMessageW(target, JOB_DONE, 0, reinterpret_cast<LPARAM>(d.get()))) d.release();
    });
  }
  void backUp() {
    const Backups backups(store_);
    if (!backups.ready() && !askNewPassword()) return;
    backupJob(BACKUP_NOW, [backups] {
      const auto file = backups.create(appVersion());
      return u8"已备份：" + utf8(file.filename().wstring()) + u8"（" + std::to_string((fs::file_size(file) + 1023) / 1024) + " KB）";
    });
  }
  void restoreBackup() {
    const Backups backups(store_);
    wchar_t name[32768]{};
    const auto start = backups.folder().wstring();
    OPENFILENAMEW dialog{sizeof(dialog)};
    dialog.hwndOwner = window_;
    dialog.lpstrFilter = L"OrangeCell (*.ocbackup)\0*.ocbackup\0*.*\0*.*\0";
    dialog.lpstrFile = name;
    dialog.nMaxFile = DWORD(std::size(name));
    dialog.lpstrInitialDir = start.c_str();
    dialog.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_HIDEREADONLY | OFN_NOCHANGEDIR;
    if (!GetOpenFileNameW(&dialog)) return;
    const auto file = readFile(name, 64 * 1024 * 1024);
    // The saved password first, so restoring on the same computer asks nothing.
    BackupContents contents;
    PasswordPrompt prompt;
    prompt.fresh = false;
    prompt.message = L"这份备份有密码。请输入制作它时设置的备份密码。\nEnter the password this backup was made with.";
    bool encrypted = backupEncrypted(file), saved = encrypted && backups.hasPassword();
    for (;;) {
      try {
        SetCursor(LoadCursorW(nullptr, IDC_WAIT));
        if (saved || !encrypted || !prompt.result.empty()) {
          contents = readBackup(file, saved ? backups.password() : prompt.result);
          break;
        }
      } catch (const std::exception& e) {
        if (!encrypted) throw;
        if (!saved) prompt.problem = wide(errorText(e));
      }
      saved = false;
      if (!prompt.ask(instance_, window_)) return;
    }
    SecureZeroMemory(prompt.result.data(), prompt.result.size());
    size_t words = 0, inputs = 0;
    for (const auto& entry : contents.files) {
      std::istringstream lines(entry.second);
      for (std::string line; std::getline(lines, line);)
        if (entry.first == "personal.tsv") inputs += line.rfind("text\t", 0) == 0;
        else words += !line.empty() && line[0] != '#';
    }
    backupJob(BACKUP_RESTORE, [backups, contents, words, inputs] {
      backups.restore(contents);
      return u8"已合并 " + std::to_string(words) + u8" 个词、" + std::to_string(inputs) + u8" 条输入 / Restored";
    });
  }
  void learningCommand(int id, int notification) {
    if (notification != BN_CLICKED) return;
    if (id == LEARNING) {
      // The first time, how backups are protected is chosen before anything is learned.
      bool plain = false;
      if (checked(id) && checked(ENCRYPT_BACKUP) && !Backups(store_).hasPassword() && !askNewPassword(nullptr, &plain)) {
        checkValue(id, false);
        return;
      }
      if (plain) {
        checkValue(ENCRYPT_BACKUP, false);
        modified(ENCRYPT_BACKUP);
      }
      modified(id);
      modelState();
      if (!backupBusy_) backupState();
    }
    if (id == WEEKLY_BACKUP) modified(id);
    if (id == ENCRYPT_BACKUP) {
      if (!checked(id) &&
          MessageBoxW(window_, L"备份里有您常打的词，可能包括人名和地址。任何拿到文件的人都能看到内容。\n\n不加密备份？",
                      L"橘脑一颗 · 备份", MB_YESNO | MB_ICONWARNING | MB_DEFBUTTON2) != IDYES) {
        checkValue(id, true);
        return;
      }
      if (checked(id) && !Backups(store_).hasPassword() && !askNewPassword()) {
        checkValue(id, false);
        return;
      }
      modified(id);
    }
    if (id == BACKUP_PASSWORD && askNewPassword() && !checked(ENCRYPT_BACKUP)) {
      checkValue(ENCRYPT_BACKUP, true);
      modified(ENCRYPT_BACKUP);
    }
    if (id == BACKUP_FOLDER) {
      const auto folder = Backups(store_).folder();
      fs::create_directories(folder);
      ShellExecuteW(window_, L"open", folder.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
    }
    if (id != BACKUP_NOW && id != BACKUP_RESTORE && id != LEARNING_FORGET) return;
    if (dirty_) { status(u8"请先保存修改 / Save changes first"); return; }
    if (id == BACKUP_NOW) backUp();
    if (id == BACKUP_RESTORE) restoreBackup();
    if (id == LEARNING_FORGET &&
        MessageBoxW(window_, L"会删除常按错的键和记住的输入。词库里已经学会的词不受影响。\n\n清空学到的内容？",
                    L"橘脑一颗 · 学习", MB_YESNO | MB_ICONQUESTION | MB_DEFBUTTON2) == IDYES)
      backupJob(LEARNING_FORGET, [backups = Backups(store_)] {
        backups.forget();
        return std::string(u8"已清空 / Forgotten");
      });
  }
  void layout() {
    RECT rect; GetClientRect(window_, &rect);
    int width = rect.right, height = rect.bottom;
    MoveWindow(control(ACTIVE), px(12), px(10), width-px(220), px(26), FALSE);
    MoveWindow(control(SAVE), width-px(194), px(6), px(182), px(34), FALSE);
    MoveWindow(control(POLICIES), px(12), px(46), width-px(220), px(88), FALSE);
    for (int i=0; i<3; ++i)
      MoveWindow(control(NEW_POLICY+i), width-px(194), px(46+i*30), px(182), px(27), FALSE);
    MoveWindow(control(TABS), px(8), px(146), width-px(16), px(30), FALSE);
    MoveWindow(control(STATUS), px(12), height-px(30), width-px(24), px(26), FALSE);
    for (int i=0; i<PAGE_COUNT; ++i) {
      MoveWindow(pages_[i].window, px(8), px(182), width-px(16),
                 std::max(1,height-px(222)), FALSE);
      ShowWindow(pages_[i].window, i==tab_ ? SW_SHOW : SW_HIDE);
      layoutPage(i);
    }
    RedrawWindow(window_, nullptr, nullptr, RDW_INVALIDATE | RDW_ERASE | RDW_ALLCHILDREN);
  }
  void layoutPage(int i) {
    auto& p=pages_[i]; RECT r; GetClientRect(p.window,&r);
    int content=px(p.content);
    p.scroll=std::clamp(p.scroll,0,std::max(0,content-int(r.bottom)));
    SCROLLINFO si{sizeof(si),SIF_RANGE|SIF_PAGE|SIF_POS,0,content-1,UINT(r.bottom),p.scroll,0};
    SetScrollInfo(p.window,SB_VERT,&si,TRUE);
    GetClientRect(p.window,&r); // account for the scrollbar appearing/disappearing
    auto batch=BeginDeferWindowPos(int(p.items.size()));
    for (auto& item:p.items) {
      int colWidth=(int(r.right)-px(36))/2;
      int x=item.column<0 ? px(item.x) : px(12)+item.column*(colWidth+px(12));
      int w=item.column<0 ? (item.fill ? int(r.right)-px(item.x+16) : px(item.width)) : colWidth;
      if(item.column>=0 && item.part) { w=(colWidth-px(8))/2; if(item.part==2) x+=w+px(8); }
      wchar_t cls[32]{}; GetClassNameW(item.window,cls,32);
      int h=px(!wcscmp(cls,L"ComboBox")?250:item.height);
      batch=DeferWindowPos(batch,item.window,nullptr,x,px(item.y)-p.scroll,std::max(px(100),w),h,
                          SWP_NOZORDER|SWP_NOACTIVATE|SWP_NOREDRAW);
    }
    if(batch) EndDeferWindowPos(batch);
    if(i==2) ListView_SetColumnWidth(control(BENCH_LIST),0,LVSCW_AUTOSIZE_USEHEADER);
    RedrawWindow(p.window,nullptr,nullptr,RDW_INVALIDATE|RDW_ERASE|RDW_ALLCHILDREN);
  }
  void scroll(int i, UINT m, WPARAM w) {
    auto& p = pages_[i];
    if (m == WM_MOUSEWHEEL)
      p.scroll -= GET_WHEEL_DELTA_WPARAM(w) * px(48) / WHEEL_DELTA;
    else {
      SCROLLINFO si{sizeof(si), SIF_ALL};
      GetScrollInfo(p.window, SB_VERT, &si);
      switch (LOWORD(w)) {
        case SB_LINEUP:
          p.scroll -= px(28);
          break;
        case SB_LINEDOWN:
          p.scroll += px(28);
          break;
        case SB_PAGEUP:
          p.scroll -= int(si.nPage);
          break;
        case SB_PAGEDOWN:
          p.scroll += int(si.nPage);
          break;
        case SB_THUMBTRACK:
          p.scroll = si.nTrackPos;
          break;
        case SB_TOP:
          p.scroll = 0;
          break;
        case SB_BOTTOM:
          p.scroll = si.nMax;
          break;
      }
    }
    layoutPage(i);
  }
  void checkValue(int id, bool value) {
    SendMessageW(control(id), BM_SETCHECK, value ? BST_CHECKED : BST_UNCHECKED,
                 0);
  }
  bool checked(int id) {
    return SendMessageW(control(id), BM_GETCHECK, 0, 0) == BST_CHECKED;
  }
  void loadGlobal() {
    loading_ = true;
    const auto mode = aiMode(config_);
    choices(control(AI_MODE), aiModeValues, aiModeValues[mode]);
    for (auto pair : {std::pair<int, const char*>{ENTER_ORIGINAL, "enterOriginal"},
                      {SPACE_ORIGINAL, "spaceOriginal"},
                      {SEGMENTATION, "wordSegmentation"},
                      {CONTEXT, "contextEnabled"},
                      {LEARNING, "learning"},
                      {ENCRYPT_BACKUP, "encryptBackup"},
                      {WEEKLY_BACKUP, "weeklyBackup"}})
      checkValue(pair.first, config_[pair.second]);
    for (auto pair : {std::pair<int, const char*>{DEBOUNCE, "debounceMs"},
                      {TIMEOUT, "timeoutMs"},
                      {BEFORE, "beforeLength"},
                      {AFTER, "afterLength"},
                      {BUDGET, "outputTokenBudget"}})
      text(control(pair.first),
           std::to_string(config_[pair.second].get<int>()));
    choices(control(LANGUAGE), languageValues, config_["languageShortcut"]);
    choices(control(SCRIPT), scriptValues, config_["scriptShortcut"]);
    choices(control(AI_SHORTCUT), aiShortcutValues, config_["aiShortcut"]);
    {
      const auto at = std::find(aiPlacementValues.begin(), aiPlacementValues.end(), config_.value("aiPlacement", "shift"));
      choices(control(AI_PLACEMENT), aiPlacementLabels,
              aiPlacementLabels[at == aiPlacementValues.end() ? 0 : size_t(at - aiPlacementValues.begin())]);
    }
    const auto& colors = orangecell::accents(appDirectory() / L"data");
    std::vector<std::string> names;
    for (const auto& color : colors) names.push_back(color.label);
    auto loadAccent = [&](int id, const char* setting) {
      choices(control(id), names, orangecell::findAccent(colors, config_.value(setting, "tabby")).label);
    };
    loadAccent(LIGHT_ACCENT, "lightAccent");
    loadAccent(DARK_ACCENT, "darkAccent");
    loading_ = false;
    modelState();
  }
  std::string policyLabel(const J& p) {
    return (p["id"] == config_["selectedPolicy"] ? u8"● " : "  ") +
           p["name"].get<std::string>() + " · " +
           p["model"].get<std::string>() + " · " +
           p["reasoning"].get<std::string>() + " / " +
           p["speed"].get<std::string>() +
           (p["provider"].get<std::string>().empty()
                ? ""
                : " · " + p["provider"].get<std::string>());
  }
  void reload(bool form = true) {
    loading_ = true;
    auto oldSelection = benchmarkSelection();
    SendMessageW(control(POLICIES), LB_RESETCONTENT, 0, 0);
    ListView_DeleteAllItems(control(BENCH_LIST));
    benchmarkIds_.clear();
    int selected = 0;
    for (size_t i = 0; i < config_["policies"].size(); i++) {
      auto& p = config_["policies"][i];
      auto s = wide(policyLabel(p));
      SendMessageW(control(POLICIES), LB_ADDSTRING, 0,
                   reinterpret_cast<LPARAM>(s.c_str()));
      LVITEMW item{}; item.mask=LVIF_TEXT; item.iItem=int(i); item.pszText=s.data();
      ListView_InsertItem(control(BENCH_LIST),&item);
      benchmarkIds_.push_back(p["id"]);
      bool checked = !benchmarkInitialized_ ? i<5 :
          std::find(oldSelection.begin(),oldSelection.end(),p["id"])!=oldSelection.end();
      ListView_SetCheckState(control(BENCH_LIST),int(i),checked);
      if (p["id"] == config_["selectedPolicy"]) selected = int(i);
    }
    benchmarkInitialized_=true;
    SendMessageW(control(POLICIES), LB_SETCURSEL, selected, 0);
    EnableWindow(control(DELETE_POLICY), config_["policies"].size() > 1);
    text(control(ACTIVE),
         u8"正在使用 / Active: " +
             activePolicy(saved_)["name"].get<std::string>() +
             ((saved_["enabled"].get<bool>() || saved_["assistantEnabled"].get<bool>()) ? "" : u8" · AI 手动触发"));
    if (form) loadPolicy();
    loading_ = false;
  }
  void loadPolicy() {
    auto& p = activePolicy(config_);
    editing_ = p["id"];
    for (auto pair : {std::pair<int, const char*>{NAME, "name"},
                      {ENDPOINT, "endpoint"},
                      {CHINESE_PROMPT, "chinesePrompt"},
                      {ENGLISH_PROMPT, "englishPrompt"}})
      text(control(pair.first), p[pair.second].get<std::string>());
    std::vector<std::string> models = {p["model"]};
    auto cache = p.value("modelList", J());
    if (cache.is_object() && cache.value("endpoint", "") == p["endpoint"])
      for (auto& v : cache.value("ids", J::array()))
        if (v != p["model"]) models.push_back(v);
    choices(control(MODEL), models, p["model"]);
    choices(control(PROVIDER), {p["provider"]}, p["provider"]);
    choices(control(REASONING), reasoningOptions(p), p["reasoning"]);
    choices(control(SPEED), {"default", "priority"}, p["speed"]);
    bool router =
        core("routing", {{"endpoint", p["endpoint"]}})["api"] == "openrouter";
    EnableWindow(control(PROVIDER), router);
    EnableWindow(control(PROVIDERS_UPDATE), router && !apiBusy_);
    EnableWindow(
        control(SPEED),
        core("routing", {{"endpoint", p["endpoint"]}})["api"] != "gemini");
    text(control(KEY), pendingKeys_.count(editing_) ? pendingKeys_.at(editing_).first : "");
    text(control(KEY_STATE), pendingKeys_.count(editing_) ? u8"Key 待保存 / Key not saved" : store_.hasKey(editing_)
                                 ? u8"Key 已加密保存 / Encrypted key saved"
                                 : u8"尚未配置 Key / No key saved");
    text(control(TEST_RESULT), L"");

  }
  bool capture(bool quiet = true) {
    if (loading_) return true;
    KillTimer(window_, 2);
    try {
      refreshParameters(false);
      J next = config_;
      auto& p = activePolicy(next);
      require(p["id"] == editing_, "Policy changed");
      for (auto pair : {std::pair<int, const char*>{NAME, "name"},
                        {ENDPOINT, "endpoint"},
                        {MODEL, "model"},
                        {PROVIDER, "provider"},
                        {REASONING, "reasoning"},
                        {SPEED, "speed"},
                        {CHINESE_PROMPT, "chinesePrompt"},
                        {ENGLISH_PROMPT, "englishPrompt"}})
        p[pair.second] = utf8(text(control(pair.first)));
      auto mode = SendMessageW(control(AI_MODE), CB_GETCURSEL, 0, 0);
      require(mode >= NoAi && mode <= AssistantAndCorrection, "Choose an AI mode");
      next["enabled"] = mode != NoAi;
      next["assistantEnabled"] = mode == AssistantAndCorrection;
      for (auto pair : {std::pair<int, const char*>{ENTER_ORIGINAL, "enterOriginal"},
                        {SPACE_ORIGINAL, "spaceOriginal"},
                        {SEGMENTATION, "wordSegmentation"},
                        {CONTEXT, "contextEnabled"},
                        {LEARNING, "learning"},
                        {ENCRYPT_BACKUP, "encryptBackup"},
                        {WEEKLY_BACKUP, "weeklyBackup"}})
        next[pair.second] = checked(pair.first);
      for (auto pair : {std::pair<int, const char*>{DEBOUNCE, "debounceMs"},
                        {TIMEOUT, "timeoutMs"},
                        {BEFORE, "beforeLength"},
                        {AFTER, "afterLength"},
                        {BUDGET, "outputTokenBudget"}}) {
        auto s = text(control(pair.first));
        require(!s.empty() && s.find_first_not_of(L"0123456789") == s.npos &&
                    s.size() < 8,
                "Enter a valid numeric setting");
        next[pair.second] = std::stoi(s);
      }
      next["languageShortcut"] = utf8(text(control(LANGUAGE)));
      next["scriptShortcut"] = utf8(text(control(SCRIPT)));
      next["aiShortcut"] = utf8(text(control(AI_SHORTCUT)));
      {
        const auto index = SendMessageW(control(AI_PLACEMENT), CB_GETCURSEL, 0, 0);
        next["aiPlacement"] = index >= 0 && size_t(index) < aiPlacementValues.size() ? aiPlacementValues[size_t(index)] : "shift";
      }
      const auto& colors = orangecell::accents(appDirectory() / L"data");
      auto selectedAccent = [&](int id) -> std::string {
        const auto index = SendMessageW(control(id), CB_GETCURSEL, 0, 0);
        return index >= 0 && size_t(index) < colors.size() ? colors[size_t(index)].id : "tabby";
      };
      next["lightAccent"] = selectedAccent(LIGHT_ACCENT);
      next["darkAccent"] = selectedAccent(DARK_ACCENT);
      validateConfiguration(next);
      captureKey();
      config_ = std::move(next);
      return true;
    } catch (const std::exception& e) {
      status(u8"待完成设置 / Complete setting: " + errorText(e));
      if (!quiet)
        MessageBoxW(window_, wide(errorText(e)).c_str(), L"OrangeCell",
                    MB_OK | MB_ICONINFORMATION);
      return false;
    }
  }
  bool save(bool quiet = true) {
    if (!capture(quiet)) return false;
    try {
      for (auto& p : config_["policies"]) {
        auto id=p["id"].get<std::string>();
        auto key=pendingKeys_.find(id);
        if (key!=pendingKeys_.end())
          store_.saveKey(id,key->second.first,key->second.second);
      }
      store_.save(config_);
      for (auto& old : saved_["policies"]) {
        bool exists=false;
        for (auto& p:config_["policies"]) if(p["id"]==old["id"]) exists=true;
        if(!exists) store_.eraseKey(old["id"]);
      }
      saved_=config_;
      wipeKeys();
      loading_=true;
      text(control(KEY),L"");
      text(control(KEY_STATE),store_.hasKey(editing_)?u8"Key 已加密保存 / Key saved":u8"尚未配置 Key / No key");
      loading_=false;
      reload(false);
      if(!backupBusy_)backupState();
      savedFeedback();
      if(dictionaryDirty_) { dictionaryDirty_=false; startDictionary(DICT_REDEPLOY); }
      return true;
    } catch(const std::exception& e) {
      status(u8"保存失败 / Save failed: "+errorText(e));
      return false;
    }
  }
  void refreshParameters(bool notify = true) {
    if (loading_) return;
    loading_ = true;
    auto p = activePolicy(config_);
    p["endpoint"] = utf8(text(control(ENDPOINT)));
    p["model"] = utf8(text(control(MODEL)));
    auto levels = reasoningOptions(p);
    auto current = utf8(text(control(REASONING)));
    if (std::find(levels.begin(), levels.end(), current) == levels.end())
      current = "omit";
    choices(control(REASONING), levels, current);
    auto routing = core("routing", {{"endpoint", p["endpoint"]}});
    bool router = routing["api"] == "openrouter",
         gemini = routing["api"] == "gemini";
    EnableWindow(control(PROVIDER), router);
    EnableWindow(control(PROVIDERS_UPDATE), router && !apiBusy_);
    EnableWindow(control(SPEED), !gemini);
    if (gemini) choices(control(SPEED), {"default", "priority"}, "default");
    loading_ = false;
    if (notify) modified(MODEL);
  }
  std::vector<std::string> benchmarkSelection() {
    std::vector<std::string> result;
    if (!controls_.count(BENCH_LIST)) return result;
    for(size_t i=0;i<benchmarkIds_.size();++i)
      if(ListView_GetCheckState(control(BENCH_LIST),int(i)))
        result.push_back(benchmarkIds_[i]);
    return result;
  }
  void apiButtons(bool busy) {
    apiBusy_ = busy;
    for (int id : {MODELS_UPDATE, PROVIDERS_UPDATE, TEST_POLICY, BENCH_RUN})
      EnableWindow(
          control(id),
          !busy && (id != PROVIDERS_UPDATE ||
                    core("routing", {{"endpoint",
                                      utf8(text(control(ENDPOINT)))}})["api"] ==
                        "openrouter"));
    EnableWindow(control(BENCH_CANCEL), busy);
  }
  void startApi(int kind) {
    if (apiBusy_) return;
    if (dirty_) {
      if (kind != MODELS_UPDATE) {
        status(u8"请先保存修改，再测速或更新供应商 / Save changes first");
        return;
      }
      if (!capture(false)) return;
    }
    auto snapshot = config_, p = activePolicy(config_);
    auto selected = benchmarkSelection();
    if (kind == BENCH_RUN) {
      std::vector<std::string> available;
      for (auto& policy : config_["policies"])
        available.push_back(policy["id"]);
      core("benchmarkPolicies",
           {{"selected", selected}, {"available", available}});
    }
    apiCancel_ = std::make_shared<Cancel>();
    auto cancel = apiCancel_;
    apiButtons(true);
    auto target = window_;
    auto store = store_;
    status(u8"处理中 / Working…");
    workers_.emplace_back([target, kind, snapshot, p, selected, cancel, store] {
      auto done = std::make_unique<Done>();
      done->kind = kind;
      done->policy = p["id"];
      done->endpoint = p["endpoint"];
      done->model = p["model"];
      try {
        if (kind == MODELS_UPDATE)
          done->data =
              discoverModels(p, store.key(p["id"], p["endpoint"]), cancel);
        else if (kind == PROVIDERS_UPDATE)
          done->data = discoverProviders(p["model"], cancel);
        else {
          auto test = [&](const J& item, bool chinese) {
            auto begin = Clock::now();
            auto heading=item["name"].get<std::string>()+" · "+item["model"].get<std::string>()+
                " · "+item["reasoning"].get<std::string>()+" / "+item["speed"].get<std::string>()+
                (item["provider"].get<std::string>().empty()?"":" · "+item["provider"].get<std::string>());
            try {
              auto result = requestAi(store, snapshot, item,
                                      latencySample(chinese), cancel);
              std::string out = heading + "\r\n" +
                  std::to_string(
                      std::chrono::duration_cast<std::chrono::milliseconds>(
                          Clock::now() - begin)
                          .count()) +
                  " ms · ";
              for (auto& s : result["candidates"])
                out += s.get<std::string>() + " ";
              if (result.contains("usage"))
                out += "\r\n" + result["usage"].dump();
              return out;
            } catch (const Error& e) {
              if (e.code == "cancelled") throw;
              return heading + "\r\n" + errorText(e);
            } catch(const std::exception& e) {
              return heading + "\r\n" + errorText(e);
            }
          };
          if (kind == TEST_POLICY)
            done->output = test(p, true);
          else
            for (auto& id : selected) {
              cancel->check();
              for (auto& item : snapshot["policies"])
                if (item["id"] == id)
                  { done->output += test(item, false) + "\r\n\r\n";
                    auto partial=std::make_unique<Done>(*done); partial->partial=true;
                    if(PostMessageW(target,JOB_DONE,0,reinterpret_cast<LPARAM>(partial.get()))) partial.release(); }
            }
        }
      } catch (const std::exception& e) {
        done->error = errorText(e);
      }
      if (PostMessageW(target, JOB_DONE, 0,
                       reinterpret_cast<LPARAM>(done.get())))
        done.release();
    });
  }
  void done(std::unique_ptr<Done> d) {
    if (closing_) return;
    if(d->kind==SERVICE_RESTART) {EnableWindow(control(SERVICE_RESTART),TRUE);serviceState();status(d->error.empty()?u8"重启已发起 / Restart requested":d->error);return;}
    if(d->partial) { text(control(BENCH_RESULT),d->output); return; }
    if (d->kind == APP_UPDATE) { updateDone(*d); return; }
    if (d->kind >= LEARNING) {
      backupBusy_ = false;
      modelState();
      backupState(d->error.empty() ? d->output : d->error);
      return;
    }
    if (d->kind >= DICT_REDEPLOY) {
      dictBusy_ = false;
      dictCancelable_ = true;
      dictionaryButtons();
      dictionaryState();
      if (!d->error.empty())
        text(control(DICT_STATUS), d->error);
      else
        text(control(DICT_STATUS), d->output);
      return;
    }
    apiButtons(false);
    if (!d->error.empty()) {
      status(d->error);
      if (d->kind == TEST_POLICY) text(control(TEST_RESULT), d->error);
      if (d->kind == BENCH_RUN) text(control(BENCH_RESULT), d->output + d->error);
      return;
    }
    if (d->kind == TEST_POLICY) {
      if (editing_ == d->policy) text(control(TEST_RESULT), d->output);
    } else if (d->kind == BENCH_RUN)
      text(control(BENCH_RESULT), d->output);
    else if (d->policy == editing_ &&
             d->endpoint == utf8(text(control(ENDPOINT)))) {
      loading_ = true;
      if (d->kind == MODELS_UPDATE) {
        activePolicy(config_)["modelList"] = d->data;
        auto current = utf8(text(control(MODEL)));
        std::vector<std::string> ids = {current};
        for (auto& id : d->data["ids"])
          if (id != current) ids.push_back(id);
        choices(control(MODEL), ids, current);
      } else if (d->model == utf8(text(control(MODEL)))) {
        auto current = utf8(text(control(PROVIDER)));
        std::vector<std::string> ids = {""};
        if (!current.empty()) ids.push_back(current);
        for (auto& v : d->data)
          if (v["id"] != current) ids.push_back(v["id"]);
        choices(control(PROVIDER), ids, current);
      }
      loading_ = false;
      refreshParameters(false);
      if (d->kind == MODELS_UPDATE) modified(REASONING);
    }
    if (d->kind == MODELS_UPDATE && d->policy == editing_ &&
        d->endpoint == utf8(text(control(ENDPOINT))))
      status(u8"模型与思考选项已刷新，请保存 / Models and reasoning refreshed; save changes");
    else if(dirty_) status(u8"列表已更新，请保存 / List updated; save changes");
    else status(u8"已完成 / Finished");
  }
  void dictionaryState() {
    loading_ = true;
    try {
      Dictionary d;
      auto s = d.state();
      choices(
          control(DICT_CHOICE), {u8"万象 / Wanxiang", u8"雾凇 / Rime Ice"},
          s["enabled"].get<bool>() ? u8"万象 / Wanxiang" : u8"雾凇 / Rime Ice");
      checkValue(GRAMMAR, s["grammar"]);
      text(control(DICT_STATUS), d.summary());
    } catch (const std::exception& e) {
      text(control(DICT_STATUS), errorText(e));
    }
    loading_ = false;
    dictionaryButtons();
  }
  void dictionaryButtons() {
    for (int id : {DICT_CHOICE, GRAMMAR, DICT_REDEPLOY, WANXIANG_UPDATE,
                   ICE_UPDATE, MODEL_UPDATE})
      EnableWindow(control(id), !dictBusy_);
    bool wanxiang = SendMessageW(control(DICT_CHOICE), CB_GETCURSEL, 0, 0) == 0;
    EnableWindow(control(GRAMMAR), !dictBusy_ && wanxiang);
    EnableWindow(control(MODEL_UPDATE), !dictBusy_ && wanxiang);
    EnableWindow(control(DICT_CANCEL), dictBusy_ && dictCancelable_);
  }
  void startDictionary(int kind) {
    if (dictBusy_ || loading_) return;
    dictBusy_ = true;
    dictCancelable_ = true;
    dictCancel_ = std::make_shared<Cancel>();
    auto cancel = dictCancel_;
    bool wanxiang = SendMessageW(control(DICT_CHOICE), CB_GETCURSEL, 0, 0) == 0,
         grammar = checked(GRAMMAR);
    dictionaryButtons();
    auto target = window_;
    workers_.emplace_back([target, kind, cancel, wanxiang, grammar] {
      auto done = std::make_unique<Done>();
      done->kind = kind;
      try {
        Dictionary d(
            rimeDirectory(), appDirectory(),
            [target](const Progress& p) {
              auto info = std::make_unique<Progress>(p);
              if (PostMessageW(target, DICT_REPORT, 0,
                               reinterpret_cast<LPARAM>(info.get())))
                info.release();
            },
            cancel);
        if (kind == DICT_REDEPLOY)
          d.select(wanxiang, grammar);
        else
          d.update(kind == WANXIANG_UPDATE ? "wanxiang"
                   : kind == ICE_UPDATE    ? "ice"
                                           : "model");
        done->output = d.summary();
      } catch (const std::exception& e) {
        done->error = errorText(e);
      }
      if (PostMessageW(target, JOB_DONE, 0,
                       reinterpret_cast<LPARAM>(done.get())))
        done.release();
    });
  }
  void versionText(const std::string& state) {
    text(control(VERSION_INFO), u8"版本 / Version " + appVersion() + u8" · " + state);
  }
  fs::path declinedFile() const { return store_.directory() / L"update-declined.txt"; }
  // Opening the settings checks dist/SHA256SUMS; a newer installer is downloaded and verified
  // in the background, then installed only after the user agrees and approves UAC.
  void startUpdate(bool automatic) {
    if (updateBusy_) return;
    if (!updateFile_.empty() && fs::exists(updateFile_)) { promptInstall(false); return; }
    updateBusy_ = true;
    EnableWindow(control(APP_UPDATE), FALSE);
    versionText(u8"正在检查更新…");
    updateCancel_ = std::make_shared<Cancel>();
    auto cancel = updateCancel_;
    auto target = window_;
    auto current = appVersion();
    workers_.emplace_back([target, cancel, current, automatic] {
      auto d = std::make_unique<Done>();
      d->kind = APP_UPDATE;
      d->automatic = automatic;
      try {
        auto u = checkUpdate(current, cancel);
        d->data = {{"version", u.version}, {"newer", u.newer}};
        if (u.newer)
          d->output = utf8(downloadUpdate(u, [target](uint64_t bytes) {
            PostMessageW(target, UPDATE_REPORT, WPARAM(bytes), 0);
          }, cancel).wstring());
      } catch (const std::exception& e) {
        d->error = errorText(e);
      }
      if (PostMessageW(target, JOB_DONE, 0, reinterpret_cast<LPARAM>(d.get())))
        d.release();
    });
  }
  void updateDone(const Done& d) {
    updateBusy_ = false;
    EnableWindow(control(APP_UPDATE), TRUE);
    if (!d.error.empty()) {
      if (d.error != "cancelled") versionText(u8"检查更新失败：" + d.error);
      return;
    }
    if (!d.data["newer"].get<bool>()) {
      versionText(u8"已是最新版本");
      return;
    }
    updateVersion_ = d.data["version"];
    updateFile_ = fs::path(wide(d.output));
    versionText(u8"新版本 " + updateVersion_ + u8" 已下载");
    text(control(APP_UPDATE), u8"安装 " + updateVersion_);
    std::string declined;
    try { if (fs::exists(declinedFile())) declined = readFile(declinedFile(), 64); } catch (...) {}
    if (!d.automatic || declined != updateVersion_) promptInstall(d.automatic);
  }
  void promptInstall(bool automatic) {
    auto message = wide(u8"橘脑一颗 " + updateVersion_ +
        u8" 已下载，并已通过 SHA-256 校验。\n\n安装需要管理员授权（UAC）。安装时输入服务会重启，"
        u8"未上屏的文字会被取消，设置窗口会关闭。\n\n现在安装吗？");
    if (MessageBoxW(window_, message.c_str(), L"橘脑一颗 · 软件更新",
                    MB_YESNO | MB_ICONQUESTION) != IDYES) {
      if (automatic) try { atomicWrite(declinedFile(), updateVersion_); } catch (...) {}
      versionText(u8"新版本 " + updateVersion_ + u8" 已下载，点击右侧按钮安装");
      return;
    }
    SHELLEXECUTEINFOW info{sizeof(info)};
    info.fMask = SEE_MASK_NOASYNC;
    info.hwnd = window_;
    info.lpVerb = L"runas";  // the installer needs administrator rights: Windows shows UAC
    auto file = updateFile_.wstring();
    info.lpFile = file.c_str();
    info.nShow = SW_SHOWNORMAL;
    if (!ShellExecuteExW(&info)) {
      versionText(GetLastError() == ERROR_CANCELLED
                      ? u8"已取消管理员授权，更新未安装"
                      : u8"无法启动安装程序");
      return;
    }
    PostMessageW(window_, WM_CLOSE, 0, 0);
  }
  void command(int id, int notification) {
    if (loading_) return;
    if (id == GITHUB_LINK) {
      ShellExecuteW(window_, L"open", wide(kRepositoryUrl).c_str(), nullptr, nullptr,
                    SW_SHOWNORMAL);
      return;
    }
    if (id == APP_UPDATE) { startUpdate(false); return; }
    if (id >= LEARNING && id <= BACKUP_FOLDER) { learningCommand(id, notification); return; }
    if(id==SAVE) { save(false); return; }
    if(id==SERVICE_RESTART) {restartServices();return;}
    if (id == POLICIES && notification == LBN_SELCHANGE) {
      int i=int(SendMessageW(control(POLICIES),LB_GETCURSEL,0,0));
      if(i>=0 && size_t(i)<config_["policies"].size()) {
        auto selected=config_["policies"][i]["id"];
        if(capture(false)) {
          config_["selectedPolicy"]=selected;
          reload(); modified(POLICIES);
        } else reload(false);
      }
      return;
    }
    if(id==NEW_POLICY || id==COPY_POLICY || id==DELETE_POLICY) {
      if(!capture(false)) return;
      if(id==DELETE_POLICY) {
        if(config_["policies"].size()==1) return;
        if(MessageBoxW(window_,L"删除此方案？点击保存后生效。\nDelete this policy when saved?",
                       L"OrangeCell",MB_YESNO|MB_ICONQUESTION)!=IDYES) return;
        auto& list=config_["policies"];
        list.erase(std::remove_if(list.begin(),list.end(),[&](const J& p){return p["id"]==editing_;}),list.end());
        auto key=pendingKeys_.find(editing_);
        if(key!=pendingKeys_.end()) { SecureZeroMemory(key->second.first.data(),key->second.first.size()); pendingKeys_.erase(key); }
        config_["selectedPolicy"]=list[0]["id"];
      } else {
        require(config_["policies"].size()<32,"At most 32 policies");
        auto p=id==COPY_POLICY?activePolicy(config_):defaultPolicy();
        std::string idNew=uniqueId();
        if(id==COPY_POLICY) {
          auto secret=pendingKeys_.count(editing_)?pendingKeys_.at(editing_).first:store_.key(editing_,p["endpoint"]);
          if(!secret.empty()) pendingKeys_[idNew]={secret,p["endpoint"]};
          SecureZeroMemory(secret.data(),secret.size());
          p["name"]=p["name"].get<std::string>()+u8" 副本";
        } else p["name"]=u8"新方案 / New policy";
        p["id"]=idNew; config_["policies"].push_back(p); config_["selectedPolicy"]=idNew;
      }
      reload(); modified(POLICIES); return;
    }
    if (id == MODELS_UPDATE || id == PROVIDERS_UPDATE || id == TEST_POLICY ||
        id == BENCH_RUN) {
      startApi(id);
      return;
    }
    if (id == BENCH_CANCEL) {
      if (apiCancel_) apiCancel_->cancelled = true;
      return;
    }
    if (id == DICT_CANCEL) {
      if (dictCancel_ && dictCancelable_) dictCancel_->cancelled = true;
      return;
    }
    if (id == DICT_SOURCE) {
      ShellExecuteW(window_, L"open",
                    L"https://github.com/amzxyz/rime-wanxiang", nullptr,
                    nullptr, SW_SHOWNORMAL);
      return;
    }
    if (id >= DICT_REDEPLOY && id <= MODEL_UPDATE) {
      if(dirty_) { status(u8"请先保存修改 / Save changes first"); return; }
      startDictionary(id);
      return;
    }
    if (id == GRAMMAR || (id == DICT_CHOICE && notification == CBN_SELCHANGE)) {
      dictionaryDirty_=true; modified(id); dictionaryButtons();
      return;
    }
    if (id == KEY) {
      if(notification==EN_CHANGE) modified(id);
      return;
    }
    if (id == MODEL || id == ENDPOINT) {
      if (notification == CBN_SELCHANGE || notification == CBN_EDITCHANGE ||
          notification == EN_CHANGE) {
        modified(id);
        SetTimer(window_, 2, 300, nullptr);
        return;
      }
    }
    if ((id >= AI_MODE && id <= BUDGET) || (id >= NAME && id <= SPEED) ||
        id == CHINESE_PROMPT || id == ENGLISH_PROMPT || (id >= AI_SHORTCUT && id <= AI_PLACEMENT)) {
      if (notification == EN_CHANGE || notification == CBN_SELCHANGE ||
          notification == CBN_EDITCHANGE || notification == BN_CLICKED)
        modified(id);
    }
  }
  void smoke() {
    KillTimer(window_,9);
    try {
      auto original=store_.load();
      require(fs::absolute(store_.directory())!=fs::absolute(userDirectory()),"UI self-test requires an isolated data directory");
      for(auto& p:original["policies"]) require(!store_.hasKey(p["id"]),"UI self-test requires a directory without credentials");
      require(config_==original,"UI configuration mismatch");
      serviceState();
      require(IsWindow(control(SERVICE_RESTART)) && utf8(text(control(SERVICE_STATUS))).find(u8"AI 后台")!=std::string::npos,"Service indicator or restart button missing");
      require(SendMessageW(control(AI_MODE), CB_GETCOUNT, 0, 0) == 3, "AI modes missing");
      for (auto mode : {Correction, AssistantAndCorrection, NoAi}) {
        const auto previous = store_.load();
        SendMessageW(control(AI_MODE), CB_SETCURSEL, mode, 0);
        command(AI_MODE, CBN_SELCHANGE);
        require(dirty_ && store_.load() == previous, "AI mode saved before Save");
        require(save(false), "AI mode save failed");
        const auto saved = store_.load();
        require(saved["enabled"] == (mode != NoAi) &&
                saved["assistantEnabled"] == (mode == AssistantAndCorrection) && !saved.contains("forceAi"),
                "Wrong saved AI mode");
        loadGlobal();
        require(SendMessageW(control(AI_MODE), CB_GETCURSEL, 0, 0) == mode,
                "AI mode changed after reloading settings");
      }
      for (int id : {LIGHT_ACCENT, DARK_ACCENT}) {
        require(SendMessageW(control(id), CB_GETCOUNT, 0, 0) == 20 &&
                (GetWindowLongPtrW(control(id), GWL_STYLE) & CBS_OWNERDRAWFIXED),
                "Accent list must draw twenty swatches");
      }
      SendMessageW(control(DARK_ACCENT), CB_SETCURSEL, 1, 0);
      modified(DARK_ACCENT);
      require(save(false) && store_.load()["darkAccent"] == "indigo" &&
              store_.load()["lightAccent"] == "tabby", "Dark accent must save independently");
      require(text(control(AI_SHORTCUT))==L"f8","Default AI shortcut missing");
      choices(control(AI_SHORTCUT),aiShortcutValues,"f9");modified(AI_SHORTCUT);
      require(save(false) && store_.load()["aiShortcut"]=="f9","AI shortcut not persisted");
      require(SendMessageW(control(AI_PLACEMENT),CB_GETCURSEL,0,0)==0,"AI candidate position must default to shift");
      SendMessageW(control(AI_PLACEMENT),CB_SETCURSEL,2,0);modified(AI_PLACEMENT);
      require(save(false) && store_.load()["aiPlacement"]=="reserve","AI candidate position not persisted");
      require(!checked(LEARNING) && checked(ENCRYPT_BACKUP) && checked(WEEKLY_BACKUP),"The model must be off by default, its backups encrypted");
      for(int id:{ENCRYPT_BACKUP,WEEKLY_BACKUP,BACKUP_NOW,BACKUP_RESTORE,BACKUP_PASSWORD})
        require(!IsWindowEnabled(control(id)),"Backups offered while the model is off");
      for(auto pair:{std::pair<int,const char*>{LEARNING,"learning"},{ENCRYPT_BACKUP,"encryptBackup"},{WEEKLY_BACKUP,"weeklyBackup"}}) {
        const bool value=!checked(pair.first);
        checkValue(pair.first,value);modified(pair.first);
        require(save(false) && store_.load()[pair.second]==value,"Model or backup setting not persisted");
      }
      modelState();
      require(IsWindowEnabled(control(BACKUP_NOW)) && IsWindowEnabled(control(ENCRYPT_BACKUP)),"Backups not offered while the model is on");
      require(utf8(text(control(BACKUP_STATUS))).find(u8"备份")!=std::string::npos,"Backup status missing");
      config_=saved_=original;store_.save(original);reload();dirty_=false;
      require(GetClassLongPtrW(window_,GCLP_HICON)!=0,"Window logo missing");
      require(utf8(text(control(VERSION_INFO))).find(appVersion())!=std::string::npos &&
              IsWindow(control(GITHUB_LINK)) && IsWindow(control(APP_UPDATE)),
              "Version, GitHub link or update button missing");
      SetWindowPos(window_,nullptr,0,0,px(1000),px(740),SWP_NOMOVE|SWP_NOZORDER);
      layout();
      for(int i=0;i<PAGE_COUNT;++i) {
        RECT r;GetClientRect(pages_[i].window,&r);
        require(px(pages_[i].content)<=r.bottom,"Default window requires page scrolling");
      }
      text(control(NAME),L"Manual save regression");
      modified(NAME);
      require(dirty_ && store_.load()==original,"Settings changed before Save");
      require(capture(false),"Capture failed");
      require(store_.load()==original,"Capture persisted settings");
      SendMessageW(control(POLICIES),LB_SETCURSEL,1,0);
      command(POLICIES,LBN_SELCHANGE);
      require(store_.load()==original,"Switch persisted a draft");
      text(control(KEY),L"ui-test-key-never-sent"); modified(KEY);
      command(COPY_POLICY,BN_CLICKED);
      auto copiedId=config_["selectedPolicy"].get<std::string>();
      require(config_["policies"].size()==original["policies"].size()+1 &&
              !store_.hasKey(copiedId) && store_.load()==original,"Copy or key persisted before Save");
      require(save(false) && store_.key(copiedId,activePolicy(config_)["endpoint"])=="ui-test-key-never-sent",
              "Copy key not saved explicitly");
      store_.eraseKey(copiedId); store_.eraseKey(original["policies"][1]["id"]);
      config_=saved_=original; store_.save(original); wipeKeys(); reload();
      text(control(NAME),L"Manual save regression"); modified(NAME);

      for(int i=0;i<3;++i) ListView_SetCheckState(control(BENCH_LIST),i,TRUE);
      require(benchmarkSelection().size()==3,"Checkbox multi-policy selection failed");
      ListView_SetCheckState(control(BENCH_LIST),1,FALSE);
      reload(false);
      require(benchmarkSelection().size()==2,"Checkbox selection not preserved");
      require(save(false),"Explicit save failed");
      require(activePolicy(store_.load())["name"]=="Manual save regression","Save did not persist");
      require(!dirty_ && flash_>0,"Save feedback missing");
      auto& policy = activePolicy(config_);
      policy["endpoint"] = "https://openrouter.ai/api/v1/chat/completions";
      policy["model"] = "fixture/model";
      reload();
      auto refresh = [&](const char* metadata) {
        auto result = std::make_unique<Done>();
        result->kind = MODELS_UPDATE;
        result->policy = editing_;
        result->endpoint = utf8(text(control(ENDPOINT)));
        result->data = {{"endpoint", result->endpoint}, {"ids", {"fixture/model"}},
          {"catalog", {{"version", "models-api"},
            {"models", core("modelsReasoning", J::parse(metadata))}}}};
        done(std::move(result));
      };
      refresh(R"({"data":[{"id":"fixture/model","reasoning":{"supported_efforts":["low","high"]}}]})");
      require(dirty_ && SendMessageW(control(REASONING), CB_GETCOUNT, 0, 0) == 3,
              "Model refresh did not update reasoning options");
      choices(control(REASONING), {"omit", "low", "high"}, "high");
      refresh(R"({"data":[{"id":"fixture/model","reasoning":{"supported_efforts":["low"]}}]})");
      require(text(control(REASONING)) == L"omit" &&
              SendMessageW(control(REASONING), CB_GETCOUNT, 0, 0) == 2,
              "Model refresh retained an unsupported reasoning choice");
      auto modelBefore=text(control(MODEL));
      SetWindowPos(window_,nullptr,0,0,px(800),px(580),SWP_NOMOVE|SWP_NOZORDER);
      layout();
      pages_[1].scroll=0;layoutPage(1);
      SendMessageW(control(MODEL),WM_MOUSEWHEEL,MAKEWPARAM(0,-WHEEL_DELTA),0);
      require(text(control(MODEL))==modelBefore && pages_[1].scroll>0,"Wheel model protection failed");
      text(control(DICT_STATUS),L"line 1\nline 2\r\nline 3");
      require(text(control(DICT_STATUS))==L"line 1\r\nline 2\r\nline 3","Multiline normalization failed");
      config_=saved_=original;store_.save(original);reload();dirty_=false;wipeKeys();
      atomicWrite(store_.directory()/L"ui-smoke.json",J{{"passed",true},{"tabs",PAGE_COUNT},
        {"manualSave",true},{"saveFeedback",true},{"checkboxSelection",true},{"defaultNoScroll",true},
        {"comboWheelSafe",true},{"multiline",true},{"logo",true},{"nativeControls",controls_.size()}}.dump(2));
    } catch(const std::exception& e) {
      dirty_=false;
      atomicWrite(store_.directory()/L"ui-smoke.json",J{{"passed",false},{"error",errorText(e)}}.dump(2));
    }
    PostMessageW(window_,WM_CLOSE,0,0);
  }
  void close() {
    if (dictBusy_) {
      if (dictCancelable_ && dictCancel_) dictCancel_->cancelled = true;
      status(
          u8"正在完成词库操作，请稍后关闭 / Please wait for dictionary "
          u8"operation");
      return;
    }
    if (backupBusy_) {
      status(u8"正在处理备份，请稍后关闭 / Please wait for the backup");
      return;
    }
    if(dirty_) {
      int result=MessageBoxW(window_,L"保存修改后关闭？\nSave changes before closing?",L"OrangeCell",MB_YESNOCANCEL|MB_ICONQUESTION);
      if(result==IDCANCEL) return;
      if(result==IDYES && !save(false)) return;
      if(dictBusy_) return;
    }
    closing_ = true;
    if (apiCancel_) apiCancel_->cancelled = true;
    if (dictCancel_) dictCancel_->cancelled = true;
    if (updateCancel_) updateCancel_->cancelled = true;
    for (auto& worker : workers_)
      if (worker.joinable()) worker.join();
    MSG msg;
    while (PeekMessageW(&msg, window_, JOB_DONE, DICT_REPORT, PM_REMOVE)) {
      if (msg.message == JOB_DONE)
        delete reinterpret_cast<Done*>(msg.lParam);
      else if (msg.message == DICT_REPORT)
        delete reinterpret_cast<Progress*>(msg.lParam);
    }
    DestroyWindow(window_);
  }
  LRESULT message(UINT m, WPARAM w, LPARAM l) {
    switch (m) {
      case WM_CREATE:
        create();
        return 0;
      case WM_SIZE:
        if (controls_.count(STATUS)) layout();
        return 0;
      case WM_GETMINMAXINFO: {
        auto info = reinterpret_cast<MINMAXINFO*>(l);
        info->ptMinTrackSize = {px(800), px(580)};
        return 0;
      }
      case WM_DPICHANGED: {
        dpi_ = HIWORD(w);
        auto r = reinterpret_cast<RECT*>(l);
        fonts();
        SetWindowPos(window_, nullptr, r->left, r->top, r->right - r->left,
                     r->bottom - r->top, SWP_NOZORDER);
        SendMessageW(control(POLICIES), LB_SETITEMHEIGHT, 0, px(23));
        layout();
        return 0;
      }
      case WM_NOTIFY: {
        auto hdr = reinterpret_cast<NMHDR*>(l);
        if (hdr->idFrom == TABS && hdr->code == TCN_SELCHANGE) {
          tab_ = TabCtrl_GetCurSel(control(TABS));
          layout();
        }
        return 0;
      }
      case WM_COMMAND:
        command(LOWORD(w), HIWORD(w));
        return 0;
      case OPENED:
        opened();
        return 0;
      case UPDATE_REPORT:
        if (!closing_)
          versionText(u8"正在下载新版本… " + std::to_string(uint64_t(w) / (1024 * 1024)) + " MB");
        return 0;
      case WM_TIMER:
        KillTimer(window_, w);
        if(w==10){serviceState();SetTimer(window_,10,2000,nullptr);return 0;}
        if (w == 4) {
          if(flash_>0) --flash_;
          if(flash_) SetTimer(window_,4,40,nullptr);
          else {
            for(int id:highlighted_) if(controls_.count(id)) InvalidateRect(control(id),nullptr,TRUE);
            highlighted_.clear(); if(!dirty_) text(control(SAVE),L"保存并生效 / Save");
          }
          InvalidateRect(control(STATUS),nullptr,TRUE);
          for(int id:highlighted_) if(controls_.count(id)) InvalidateRect(control(id),nullptr,TRUE);
        }
        if (w == 2) refreshParameters();
        if (w == 9) smoke();
        return 0;
      case WM_CTLCOLOREDIT:
      case WM_CTLCOLORSTATIC:
        if(auto brush=colorControl(w,l)) return reinterpret_cast<LRESULT>(brush);
        break;
      case WM_DRAWITEM: {
        auto d = reinterpret_cast<DRAWITEMSTRUCT*>(l);
        if (d->CtlID != POLICIES || d->itemID >= config_["policies"].size())
          break;
        auto& p = config_["policies"][d->itemID];
        bool selected = d->itemState & ODS_SELECTED;
        HBRUSH brush = CreateSolidBrush(
            GetSysColor(selected ? COLOR_HIGHLIGHT : COLOR_WINDOW));
        FillRect(d->hDC, &d->rcItem, brush);
        DeleteObject(brush);
        SetBkMode(d->hDC, TRANSPARENT);
        SetTextColor(d->hDC, GetSysColor(selected ? COLOR_HIGHLIGHTTEXT
                                                  : COLOR_WINDOWTEXT));
        auto old = SelectObject(d->hDC, smallFont_);
        RECT r = d->rcItem;
        r.left += px(6);
        auto s = wide(policyLabel(p));
        DrawTextW(d->hDC, s.c_str(), -1, &r,
                  DT_SINGLELINE | DT_VCENTER | DT_END_ELLIPSIS);
        SelectObject(d->hDC, old);
        if (d->itemState & ODS_FOCUS) DrawFocusRect(d->hDC, &d->rcItem);
        return TRUE;
      }
      case JOB_DONE:
        done(std::unique_ptr<Done>(reinterpret_cast<Done*>(l)));
        return 0;
      case DICT_REPORT: {
        std::unique_ptr<Progress> p(reinterpret_cast<Progress*>(l));
        dictCancelable_ = p->cancelable;
        dictionaryButtons();
        text(
            control(DICT_STATUS),
            p->message +
                (p->total ? "\r\n" + std::to_string(p->done / 1000000) + " / " +
                                std::to_string(p->total / 1000000) + " MB"
                          : ""));
        SendMessageW(control(DICT_PROGRESS), PBM_SETPOS,
                     p->total ? WPARAM(p->done * 100 / p->total) : 0, 0);
        return 0;
      }
      case FOCUS_ENTER:
        reveal(reinterpret_cast<HWND>(l));
        return 0;
      case WM_MOUSEWHEEL:
        scroll(tab_, m, w);
        return 0;
      case WM_CLOSE:
        close();
        return 0;
      case WM_DESTROY:
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcW(window_, m, w, l);
  }

 public:
  App(HINSTANCE instance, const Store& store, bool smoke)
      : instance_(instance),
        store_(store),
        config_((Backups(store).adoptOldSettings(), store.load())),
        saved_(config_),
        smoke_(smoke) {}
  ~App() {
    wipeKeys();
    if(flashBrush_) DeleteObject(flashBrush_);
    if (font_) DeleteObject(font_);
    if (smallFont_) DeleteObject(smallFont_);
  }
  int run() {
    WNDCLASSW wc{};
    wc.lpfnWndProc = proc;
    wc.hInstance = instance_;
    wc.lpszClassName = L"OrangeCellNativeSettings";
    wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    wc.hIcon = LoadIconW(instance_, MAKEINTRESOURCEW(101));
    wc.hbrBackground = reinterpret_cast<HBRUSH>(COLOR_BTNFACE + 1);
    RegisterClassW(&wc);
    wc.lpfnWndProc = pageProc;
    wc.lpszClassName = L"OrangeCellNativePage";
    RegisterClassW(&wc);
    auto h = CreateWindowExW(WS_EX_CONTROLPARENT, L"OrangeCellNativeSettings",
                             L"橘脑一颗 OrangeCell", WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN,
                             CW_USEDEFAULT, CW_USEDEFAULT, px(1000), px(740), nullptr,
                             nullptr, instance_, this);
    require(h != nullptr, "Cannot open settings window");
    RECT work{}; SystemParametersInfoW(SPI_GETWORKAREA,0,&work,0);
    int width=std::min(px(1000),int(work.right-work.left));
    int height=std::min(px(740),int(work.bottom-work.top));
    SetWindowPos(h,nullptr,work.left+(work.right-work.left-width)/2,
                 work.top+(work.bottom-work.top-height)/2,width,height,SWP_NOZORDER);
    SendMessageW(h,WM_SETICON,ICON_BIG,reinterpret_cast<LPARAM>(LoadIconW(instance_,MAKEINTRESOURCEW(101))));
    SendMessageW(h,WM_SETICON,ICON_SMALL,reinterpret_cast<LPARAM>(LoadImageW(instance_,MAKEINTRESOURCEW(101),IMAGE_ICON,
                  GetSystemMetrics(SM_CXSMICON),GetSystemMetrics(SM_CYSMICON),LR_DEFAULTCOLOR|LR_SHARED)));
    ShowWindow(h, SW_SHOW);
    UpdateWindow(h);
    MSG m;
    while (GetMessageW(&m, nullptr, 0, 0) > 0) {
      if (!IsDialogMessageW(h, &m)) {
        TranslateMessage(&m);
        DispatchMessageW(&m);
      }
    }
    return 0;
  }
};
}  // namespace
int settings(HINSTANCE instance, const Store& store, bool smoke) {
  INITCOMMONCONTROLSEX controls{sizeof(controls), ICC_TAB_CLASSES |
                                                      ICC_PROGRESS_CLASS |
                                                      ICC_STANDARD_CLASSES | ICC_LISTVIEW_CLASSES};
  InitCommonControlsEx(&controls);
  App app(instance, store, smoke);
  return app.run();
}
}  // namespace zw
