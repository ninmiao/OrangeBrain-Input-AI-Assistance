<p align="center"><img src="docs/images/orangecell-logo.png" alt="橘脑一颗的图标：一只半睁着眼、露出一颗虎牙的像素橘猫" width="160"></p>

# 🐈 橘脑一颗 · OneOrangeBraincell

**尽量让单脑细胞橘猫也能用的输入法。**

*An input method simple enough for a cat with one orange braincell.*

[Windows 1.14.7 · Setup](dist/OrangeCell-Windows-1.14.7-Setup-x86-arm64.exe) · [Android 1.12.13 · ARM64 APK](dist/OrangeCell-1.12.13-arm64-v8a-demo.apk) · [x86_64 APK](dist/OrangeCell-1.12.13-x86_64-demo.apk) · [iOS 0.3.66 · IPA](dist/OrangeCell-iOS-0.3.66.ipa) · [SHA-256](dist/SHA256SUMS) · [隐私说明 / Privacy](PRIVACY.md) · [GPL-3.0-or-later](LICENSE)

---

## 项目简介 · About OrangeCell

我一直想找一款打字顺手、偶尔按错键也能猜到我想打什么的拼音输入法。我也在意隐私，希望能清楚地知道哪些内容留在本机，哪些会发往云端。找了一圈，最后干脆自己写了一个，取名**橘脑一颗（OrangeCell）**。现在，Windows、Android 和 iPhone 上都能用。

I wanted a pinyin keyboard that felt natural to use, could handle the occasional typo, and made it clear what stayed on my device and what went to the cloud. After trying a few options, I decided to build my own. **OrangeCell** is available on **Windows, Android, and iPhone**.

橘脑一颗用 **Rime** 在本地处理拼音输入。日常打字无需联网，需要润色、翻译或续写时，可以按需开启在线 AI。

OrangeCell uses **Rime** to process pinyin on your device. Everyday typing works offline. You can turn on cloud AI for editing, translation, or help finishing a sentence.

- **离线输入**。内置**万象**（默认）和**雾凇**两套词库。拼音转换和常见拼写纠错都在设备上完成。使用万象时，还可以下载本地语法模型，改善长句的选词和排序。
  - **Offline typing.** Both **Wanxiang** (the default) and **Rime Ice** are included. Pinyin conversion and common typo corrections run on your device. An optional local grammar model helps Wanxiang rank suggestions for longer sentences.
- **在线纠错**。使用自己的 **OpenAI、OpenRouter 或 Google Gemini** API 密钥，就可以让 AI 结合上下文处理整句拼音、中英文混输和拼写错误。修改建议直接显示在候选栏里。
  - **AI corrections.** With your own **OpenAI, OpenRouter, or Google Gemini** API key, you can get suggestions for full sentences in pinyin, mixed Chinese and English, and spelling mistakes. Suggestions appear in the candidate bar.
- **AI 助手**。写到一半想不起某个专业术语，或是想把一句话翻成英文，可以直接在键盘上请助手帮忙。它也能补全句子、拟一条简短回复，或生成合适的表情和颜文字。
  - **AI assistant.** Look up a term or translate a sentence without leaving the app you're typing in. The assistant can also finish a sentence, suggest a short reply, or generate emoji and kaomoji.
- **隐私设置**。云端 AI **默认关闭**。发起请求时，当前输入和你允许使用的前后文会发给所选服务商。你可以调整前后文长度，也可以完全关闭上下文。密码框和系统标记的敏感输入框不会自动请求 AI。API 密钥加密保存在设备上。
  - **Privacy controls.** Cloud AI is **off by default**. Each request sends your current input and any context you allow to your chosen provider. You can adjust how much context to include or turn it off. Password fields and fields marked sensitive by the system never trigger automatic requests. API keys are encrypted on your device.

> **使用说明 · Before you start**
>
> 我每天都在用橘脑一颗，也在根据实际使用体验不断改进这个原型。如果遇到问题，欢迎在 GitHub 上提交 Issue。
> 在线 AI 会消耗你自己的 API 额度。较长的输入和深度思考模式都可能增加用量。建议先从**响应快、费用低的小模型**开始。我自己试过的模型里，Luna 和 Qwen3.8 27B 的表现都不错。
>
> I use OrangeCell every day and keep refining the prototype as I go. If you run into a problem, please open an issue on GitHub.
> Cloud AI uses your own API quota. Longer inputs and extended reasoning can increase usage. I recommend starting with a **fast, inexpensive model**. Luna and Qwen3.8 27B have worked well for me.

---

## 输入示例 · Examples

### 离线拼音纠错 · Offline pinyin correction

想输入 `xiangyu` 时，即使把 `n` 和 `g` 的顺序敲反，打成了 `xiagnyu`，候选栏里仍可能出现「相遇」「项羽」「镶玉」等词。纠错候选旁会标出建议拼法，你也可以继续编辑原来的拼音。

If you type `xiagnyu` instead of `xiangyu`, you may still see 相遇, 项羽, and 镶玉 in the candidate bar. Each correction shows the suggested spelling, and you can keep editing the original input.

### 在线纠错与翻译 · AI correction and translation

| 输入 / Input | 模式 / Mode | AI 候选示例 / Example candidate |
| --- | --- | --- |
| `wo yao chi huo gu` | 中文 / CN | 我要吃火锅 |
| `nihoa shijie` | 中文 / CN | 你好世界 |
| `I wnated to recieve teh package` | 英文 / EN | I wanted to receive the package |
| `wo jintian you meeting` | 中文 / CN | 我今天有 meeting |
| `wo jintian you meeting` | 英文 / EN | I have a meeting today |
| `hanbaowang haochi` | 中文 / CN | 汉堡王好吃 |

同一句 `wo jintian you meeting`，在中文模式下可以保留英文单词，在英文模式下则会译成完整的英文句子。中文输出遵循你的简繁设置。实际结果和响应速度取决于所选模型。

With `wo jintian you meeting`, Chinese mode can keep the English word “meeting”, while English mode translates the whole sentence. Chinese output follows your Simplified or Traditional Chinese setting. Results and response times vary by model.

### AI 助手 · AI assistant

AI 助手可以结合前文补全句子，也能根据简短的描述查找术语或生成表情。

The assistant can complete a sentence using the preceding text. It can also suggest a term or emoticon from a short description.

| 输入 / Input | 前文 / Context | AI 助手候选示例 / Assistant example |
| --- | --- | --- |
| `zhejiushi` | `1 1 2 3 5 8 13 21 34 55 89 144…` | 斐波那契数列 |
| `o kaitoude 骨科医生相关专业词汇` | — | Orthopedist |
| `颜表情 笑死`（按表情键 / emoji key） | — | `(„ಡωಡ„)` |

---

## 界面预览 · Screenshots

三组截图都以「我要吃火锅」为例。输入的拼音 `woyaochihuogu` 末尾少了一个 `o`。Windows 截图展示了 AI 的纠错建议和助手回复，手机截图展示了离线输入时的候选栏和功能菜单。

All three platforms show `woyaochihuogu`, missing the final `o` in the pinyin for 我要吃火锅 (“I want hotpot”). The Windows example shows an AI correction and reply. The mobile examples show the offline candidate bar and keyboard menus.

### Windows
<img src="docs/images/windows-input.png" alt="Windows 输入 woyaochihuogu：状态栏显示中/简/AI状态，候选 1 为 AI 纠错“我要吃火锅”，候选 2 为 AI 助手回复，下方为 Rime 本地候选" width="645">

状态栏显示当前输入语言、简繁设置和 AI 请求状态。每条候选右侧都会注明来源，方便区分 **AI 纠错**、**AI 助手**和 **Rime** 本地候选。

Badges show language, script, and AI status at a glance; every candidate is clearly tagged as **AI correction**, **AI assistant**, or local **Rime**.

<img src="docs/images/windows-settings.png" alt="Windows 设置窗口的「输入」页：AI 增强、回车/空格提交原文、快捷键、停顿与超时、前后文长度、AI 候选位置，默认窗口大小下无需滚动" width="645">

「AI 候选位置」默认把 AI 结果放在最前，本地词顺延。已有设置保持原样。选择替换模式时，被替换的本地词仍可翻页选取。

**AI candidate position** defaults to placing AI results before local candidates. Existing preferences are preserved. In replacement mode, displaced local words remain available further down the list.

### Android
<img src="docs/images/android-keyboard.png" alt="左：Android 输入 woyaochihuogu，上排 Rime 本地候选，AI 栏右侧为剪贴板、简繁、AI 表情、AI 助手按键，中文模式字母键显示为大写；右：点左上角 ⋯ 打开的功能页，剪贴板、简繁、AI 表情、AI 助手、AI 设置、收起键盘和 Rime 开关都是带图标的按钮" width="720">

左图中，上排显示 Rime 本地候选，下排用于显示 AI 纠错建议和助手回复。点选即可输入。右侧依次是剪贴板、简繁切换、AI 表情和 AI 助手。中文模式下，键帽显示大写字母，输入的拼音仍为小写。点左上角的「⋯」可打开右图中的功能菜单。截图时模拟器处于离线状态，因此助手图标上有红色提示。

The top row shows local Rime suggestions. AI corrections and replies appear below. Tap a suggestion to insert it. The controls on the right open the clipboard, switch scripts, or request emoji and AI assistance. In Chinese mode, the key labels are uppercase but pinyin is entered in lowercase. Tap ⋯ to open the menu shown on the right. The red indicator appears because the emulator was offline.

### iPhone
<img src="docs/images/ios-keyboard.png" alt="左：iPhone 键盘输入 woyaochihuogu，上排 Rime 候选，AI 栏右侧为剪贴板、简繁、AI 表情、AI 助手按键，大小一致；右：深色模式下点 ⋯ 打开的功能页，顶部是橘脑一颗 Logo 和返回键盘，下面是六个带图标的功能按钮" width="720">

左图上方是 Rime 候选栏。剪贴板、简繁切换、AI 表情和 AI 助手沿用 Android 版的图标。点左上角的「⋯」可打开功能菜单，右图展示了它在深色模式下的样式。进入「AI 设置」可以切换增强模式和方案（Policy）。截图时模拟器尚未配置 AI，因此表情和助手按钮显示为灰色。

The left screenshot shows the Rime candidate bar and the same clipboard, script, emoji, and assistant icons used on Android. Tap ⋯ to open the menu, shown here in dark mode. Under **AI 设置**, you can switch AI modes and policies. The emoji and assistant buttons are grey because AI was not configured on the simulator.

---

## 快速上手 · Quick start

### 安装并启用输入法 · Install and enable the keyboard

- **Windows（Win 10/11 x64）**　运行上方的 `Setup` 安装程序。安装后切换到 **橘脑一颗**，从开始菜单打开 **橘脑一颗 OrangeCell** 调整设置。升级时可直接覆盖安装，卸载可在系统设置中完成。
  *注：安装包目前没有代码签名，首次运行如果 SmartScreen 提示“Windows 已保护你的电脑”，点 **更多信息 → 仍要运行** 即可（也可对照 `dist/SHA256SUMS` 核对）。Windows on ARM 为实验性支持（输入法模块原生 ARM64，后台服务走 x64 仿真）。*
  - **Windows (10/11 x64)**: Run `Setup` and approve UAC (re-run to upgrade; uninstall via Windows Settings). Pick **橘脑一颗** from your input methods and open **橘脑一颗 OrangeCell** from the Start menu. *The installer is unsigned, so if SmartScreen warns you, click **More info → Run anyway** (verify via `dist/SHA256SUMS`). Windows on ARM is experimental (native ARM64 TSF module, x64-emulated service).*
- **Android（6.0+）**　多数手机请选择 ARM64 安装包，x86_64 模拟器请选择对应的 APK。安装后按提示授予所需权限并启用键盘，首次加载词库后即可输入。
  - **Android (6.0+)** Choose the ARM64 APK for most phones or the x86_64 APK for an x86_64 emulator. Follow the prompts to grant the required permissions and enable the keyboard. Once the dictionaries load, you can start typing.
- **iPhone（iOS 17+）**：目前暂不打算上架 App Store，可下载上方 IPA 侧载体验（参考 [iloader](https://iloader.app/)）。离线拼音开箱即用；如果想用云端 AI，需要在系统设置里给键盘打开「**允许完全访问**」。
  - **iPhone (iOS 17+)**: Sideload the IPA above (see [iloader](https://iloader.app/); no App Store release planned). Offline pinyin works right away; enable **Full Access** in iOS Settings if you want online AI.

### 配置在线 AI（可选） · Set up cloud AI (optional)

1. 去 [OpenAI](https://platform.openai.com/api-keys)、[OpenRouter](https://openrouter.ai/settings/keys) 或 [Google AI Studio](https://aistudio.google.com/apikey) 申请一个 API Key。
   Get an API key from [OpenAI](https://platform.openai.com/api-keys), [OpenRouter](https://openrouter.ai/settings/keys), or [Google AI Studio](https://aistudio.google.com/apikey).
2. 在设置里选一个 **方案（Policy）**，填入你的 Key 和想用的模型（可以建多套方案随时切换，OpenRouter 还能指定供应商路由）：
   Open a **Policy**, add your key and model (you can save multiple policies and switch anytime; OpenRouter also supports provider routing):
   - **Windows**：打开 **方案 / Policy** 页填好后点 **保存并生效**；再到 **输入 / Input** 页选自动模式和快捷键。
     In **Policy**, enter your endpoint/key/model and click **Save**; set automatic mode and shortcuts under **Input**.
   - **Android**：打开 **AI 辅助 → 编辑 Policy → 验证身份并配置连接 / 密钥**，选好模型与参数后回到列表勾选方案，打开云端 AI 开关，并在 **AI 增强（自动）** 中选择模式，设置会自动保存。
     Go to **AI assistance → Edit policy**, authenticate, save your key and model, select the policy, allow cloud AI, and pick an **Automatic AI** mode (saves immediately).
   - **iPhone**：打开主应用的 **AI 云端候选**，选好 Policy 填 Key 和模型，打开云端 AI 开关，并确认系统键盘已开启「允许完全访问」。
     Open **AI 云端候选** in the app, choose a policy, save your key and model, enable cloud AI, and ensure **Full Access** is on for the keyboard.
3. 自动模式可选**关闭**、**仅纠错**或 **AI 助手＋纠错**。仅纠错时返回一条建议。选择助手模式后，候选栏会先显示纠错建议，再显示助手回复。关闭自动请求后，仍可手动调用助手。
   Choose **Off**, **Correction only** for one suggestion, or **Assistant + Correction** to see the correction first and the reply as it arrives. You can still use the assistant manually when automatic requests are off.
   - **Windows**　按 `F8` 打开助手，按 `Shift+F8` 生成 5 个表情。快捷键可在设置中修改。
     Press `F8` for the assistant or `Shift+F8` for five emoticons. Both shortcuts are customizable.
   - **Android / iPhone**　点候选栏的**星光**图标打开助手，点**笑脸**图标生成表情。
     Tap the **sparkle** for assistant, or the **smiley** for 5 emoticons.

---

## 词库、语法模型与在线 AI · Dictionaries, grammar models, and cloud AI

日常输入只需内置词库。使用万象输入长句时，可以选装语法模型。需要整句润色或翻译时，再按需开启在线 AI。

The bundled dictionaries cover everyday typing. Wanxiang users can download a grammar model for longer sentences. Cloud AI is optional and can help with editing and translation.

| 组件 / Component | 用途 / Purpose | 运行方式与费用 / Where it runs and what it costs |
| --- | --- | --- |
| **万象 / 雾凇词表**<br>Dictionaries | 提供拼音、字词和词频<br>Pinyin, words, and word frequencies | 两套均已内置，离线免费使用。可在设置中分别从 GitHub 更新。<br>Both are included and free to use offline. Update either one from GitHub in Settings. |
| **万象语法模型**<br>Grammar model | 根据词语搭配改善长句排序<br>Ranks suggestions using common word combinations | 仅适用于万象。需单独下载（约 407 MB），下载后在本地运行，不消耗 API 额度。<br>Optional download for Wanxiang only (about 407 MB). Runs locally without using API credits. |
| **在线 AI**<br>Cloud AI | 整句纠错、中英混输、问答、续写和表情<br>Editing, mixed-language input, answers, completions, and emoji | 需要联网和自己的 API 密钥，费用由服务商决定。<br>Requires internet access and your own API key. Provider rates apply. |

两套词库都可以搭配在线 AI。更新词库时，Windows 用户可打开「词库」，Android 用户可打开「词库与语法模型」，iPhone 用户可打开「词库与输入方案」。[词表与模型来源 / Data sources](docs/rime/wanxiang-updates.md)

Cloud AI works with either dictionary. To update a dictionary, open **Dictionary** on Windows, **词库与语法模型** on Android, or **词库与输入方案** on iPhone.

---

## 常用操作 · Keyboard shortcuts and gestures

- **Windows**：单按 `Shift` 切中英文，`Ctrl+Shift+T` 切繁简，数字键选词，`Enter` 默认提交原样字母；选完前半段词可以继续分段选剩下的拼音。
  - Tap `Shift` for CN/EN, `Ctrl+Shift+T` for Simplified/Traditional, numbers to pick candidates, `Enter` to commit raw text by default. Picking a Rime prefix lets you keep selecting the rest of the pinyin.
- **Android**：中英文未上屏的字母都会在键盘上方小字区实时显示；长按回车键可连续删字。
  - Uncommitted Chinese and English input appears in a compact strip above the keyboard; hold Enter to delete continuously.
- **iPhone**：中文模式下点 `123 → #+= → ASCII` 可输半角标点；**长按空格左右拖动**可以直接移动拼音光标（没在打拼音时就移动正文光标）；长按回车键可连续删字。
  - Open `123 → #+= → ASCII` for half-width punctuation in Chinese mode; **hold Space and drag** to move the cursor inside your pinyin (or inside the text field when not composing); hold Enter to delete continuously.

---

## 进阶设置与开发文档 · Advanced settings and development

以下各节列出了内置方案的默认参数、发送给模型的提示词，以及各平台的架构和构建方法。

Expand a section to see the default settings, the prompts sent to each model, or instructions for building OrangeCell.

<details>
<summary><strong>三家 API 内置默认配置 · Built-in API defaults</strong></summary>

内置方案提供以下初始值，随时可在模型设置里换成自己 Key 有权限用的任何型号（点「更新模型列表」可刷新可选型号与参数）。
These are the built-in policy defaults; switch to any model your key supports and refresh the model list to update available options.

| 配置 / Setting | OpenAI | OpenRouter | Google Gemini |
| --- | --- | --- | --- |
| 获取 Key / Get a key | [OpenAI](https://platform.openai.com/api-keys) | [OpenRouter](https://openrouter.ai/settings/keys) | [Google AI Studio](https://aistudio.google.com/apikey) |
| 接口地址 / Endpoint | `https://api.openai.com/v1/responses` | `https://openrouter.ai/api/v1/chat/completions` | `https://generativelanguage.googleapis.com/v1beta/interactions` |
| 初始模型 / Initial model | `gpt-6.1-terra` | `deepseek/deepseek-v4-flash-0731` | `gemini-4-hydrogen` |
| 思考档位 / Thinking | `low` | `none` | `low` |
| 速度 / Speed | `priority`（快速 / Fast） | `default` | `default` |
| 供应商路由 / Provider | — | `wafer/us`（留空自动 / blank for Auto） | — |

</details>

<details>
<summary><strong>发送格式与内置提示词 · Payload & Prompts</strong></summary>

每次请求会把当前输入 `i` 及可选前后文 `b` / `a`（默认前 50 / 后 0 字，可关闭或调整，空字段省略）打包成极简 JSON 发送：
Each request sends your current input `i` and optional `b` / `a` context (defaults to 50 chars before, 0 after; empty fields omitted):

```json
{"i":"woxianghekafe","b":"午饭后我有点困，"}
```

助手模式输出 `["纠错","助手"]`；仅纠错模式输出 `["结果"]`。默认 256 token 软预算会按输入长度动态预留空间（Gemini 思考模型另有思考额度）；第二项被截断时仍保留完整第一项纠错，网络失败时本地候选照常可用。
Assistant mode returns `["correction","assistant"]`; correction-only returns `["result"]`. The default 256-token soft budget scales with input length (plus thinking room for Gemini). If the second item is truncated, a complete correction is still kept, and local Rime candidates remain available on network errors.

**中文模式 / Chinese (Simplified)**

```text
i is input; b/a context. Return only JSON ["correction","assistant"]. First fix missing/repeated/swapped letters and nearby-key errors; convert pinyin to Simplified Chinese, preserving and correcting English; preserve meaning, negation, numbers and names, without answering or continuing. Second infer intent for a brief insertable answer, suggestion, continuation or term. No requests for more info; Give your best result directly. When asked for an emoticon, output a kaomoji, e.g. („ಡωಡ„). Allow mixed Chinese and English; use Simplified Chinese for Chinese text.
```

**英文模式 / English**

```text
i is input; b/a context. Return only JSON ["correction","assistant"]. First correct and polish English; translate Chinese, pinyin or mixed input into English; preserve meaning, negation, numbers and names, without answering or continuing. Second infer intent for a brief insertable answer, suggestion, continuation or term. No requests for more info; Give your best result directly. When asked for an emoticon, output a kaomoji, e.g. („ಡωಡ„). Both candidates use English only.
```

[C++ 协议文档 / Protocol](shared/native-core/README.md) · [提示词源码 / Prompt source](shared/native-core/src/core.cpp)

</details>

<details>
<summary><strong>三端技术架构与开发构建 · Architecture & Building</strong></summary>

三端共用两套核心：离线候选全部走 **librime**，AI 提示词拼装、请求构造和流式解析全部走 [`shared/native-core`](shared/native-core/) 里的同一份 C++17 代码；键盘界面、网络请求和密钥加密各自调用系统原生能力。
All three clients share **librime** for offline candidates and the same C++17 protocol core in [`shared/native-core`](shared/native-core/) for prompts, requests, and streamed replies, while using native platform APIs for keyboard UI, networking, and credential storage.

| 平台 / Platform | 实现方式 / Implementation |
| --- | --- |
| [Windows](windows/) | 基于小狼毫（Weasel）TSF 输入法 + Win32 原生设置页；独立 C++ Broker 走命名管道通信、WinHTTP 联网、DPAPI 加密 Key。<br>Weasel TSF, native Win32 settings, and a C++ broker using named pipes, WinHTTP, and DPAPI. |
| [Android](android/) | 基于同文（Trime），Kotlin 负责键盘界面、设置与系统适配，通过 JNI 调用共享 C++ 核心。<br>Trime-based keyboard and settings in Kotlin, connected to the shared core via JNI. |
| [iOS](ios/) | SwiftUI 主应用 + UIKit 键盘扩展；拆分 OCKeyboardUI、OCRime（封装 librime）与 OCCore（桥接 C++ 核心与 URLSession）。<br>SwiftUI host app + UIKit keyboard extension, with Swift packages for keyboard UI, librime, and the AI client. |

- Windows & Android 编译指南 / Build guide：[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)
- iPhone 工程 / iOS project：[ios/](ios/)（XcodeGen [project.yml](ios/project.yml) + [iOS CI](.github/workflows/ios-ci.yml)）
- 其他目录 / More：[共享 AI 核心](shared/native-core/) · [Android 适配与共享资源](shared/ai-core/) · [中英文纠错语料](tests/corpus/) · [三端安装包与校验值](dist/)

</details>

---

## 开源致谢与许可证 · Acknowledgements & License

橘脑一颗站在很多优秀开源项目的肩膀上，特别感谢 Rime、同文（Trime）、小狼毫（Weasel）、万象拼音、雾凇拼音以及所有上游依赖的作者和维护者。

OrangeCell stands on the shoulders of many great open-source projects—huge thanks to the authors and maintainers of Rime, Trime, Weasel, Wanxiang, Rime Ice, and all upstream dependencies.

<details>
<summary><strong>第三方组件与许可证清单 · Third-party components & licenses</strong></summary>

| 项目 / Project | 作用 / Role | 许可证及本地说明 / License & notices |
| --- | --- | --- |
| [Rime / librime](https://github.com/rime/librime) | 三端离线输入引擎 / Offline engine | BSD-3-Clause · [LICENSE](android/app/src/main/jni/librime/LICENSE) |
| [同文 / Trime](https://github.com/osfans/trime) | Android 输入法前端与基础 / Android IME foundation | GPL-3.0-or-later · 保留原始源码署名 / Original headers retained · [LICENSE](LICENSE) |
| [小狼毫 / Weasel](https://github.com/rime/weasel) | Windows TSF 前端与服务 / Windows TSF frontend & service | GPL-3.0-or-later · [LICENSE](windows/native/LICENSE.txt) · Snapshot `f96ed24a8a535961b6ffc7160d98851a69cee4f8` |
| [万象拼音 / Wanxiang](https://github.com/amzxyz/rime-wanxiang) · [语法模型 / Grammar](https://github.com/amzxyz/rime-wanxiang-data) | 内置字词表与全拼规则、可下载的本地语法模型 / Bundled dictionaries, rules & optional grammar | CC BY 4.0 · [License](shared/ai-core/src/main/resources/rime/wanxiang-CC-BY-4.0.txt) · [Integration](docs/rime/wanxiang-updates.md) |
| [雾凇拼音 / Rime Ice](https://github.com/iDvel/rime-ice) | 简体拼音词库与方案规则 / Simplified Chinese dictionaries & rules | GPL-3.0-only（上游声明 / upstream）· [LICENSE](android/app/src/main/assets/shared/licenses/rime-ice/LICENSE.txt) · [NOTICE](android/app/src/main/assets/shared/licenses/rime-ice/NOTICE.txt) |
| [OpenCC](https://github.com/BYVoid/OpenCC) | 简繁转换 / Simplified–Traditional conversion | Apache-2.0 · [LICENSE](android/app/src/main/jni/OpenCC/LICENSE) |
| [Boost](https://www.boost.org/) | 原生 C++ 依赖 / Native C++ dependencies | BSL-1.0 · [LICENSE](windows/licenses/Boost-BSL-1.0.txt) |
| [Kotlin](https://github.com/JetBrains/kotlin) / Coroutines / Serialization | Android 界面、异步任务与配置 / Android UI, async & config | Apache-2.0 · [Shared dependencies](shared/ai-core/build.gradle.kts) |
| [nlohmann/json](https://github.com/nlohmann/json) | C++ 协议解析 / Native JSON parsing | MIT · [LICENSE](shared/native-core/third_party/nlohmann/LICENSE.MIT) |
| [OkHttp](https://github.com/square/okhttp) / [Okio](https://github.com/square/okio) | Android HTTPS 与 I/O / Android networking & I/O | Apache-2.0 · [Component notes](windows/THIRD-PARTY.md) |
| [miniz 3.0.2](https://github.com/richgel999/miniz/tree/3.0.2) | Windows 词库 ZIP 解压 / Windows ZIP decompression | MIT · [License](windows/app/third_party/miniz/LICENSE) |

雾凇内置词表来自官方 `nightly` 的 `cn_dicts.zip`（SHA-256 `2e682bf965577b113eebf69ab6f5a936d16e8b4a9ca2117e212ad34361cbc453`），各文件头保留原始署名，接入与修改范围见 [NOTICE](android/app/src/main/assets/shared/licenses/rime-ice/NOTICE.txt)。其余依赖见 [Windows 组件说明](windows/THIRD-PARTY.md)、[Android 依赖](gradle/libs.versions.toml) 与 [iOS 第三方声明](ios/ThirdPartyNotices.md)。

The bundled Rime Ice tables come from the official `nightly` `cn_dicts.zip` (SHA-256 `2e682bf965577b113eebf69ab6f5a936d16e8b4a9ca2117e212ad34361cbc453`), retaining original source headers. See [NOTICE](android/app/src/main/assets/shared/licenses/rime-ice/NOTICE.txt), [Windows component notes](windows/THIRD-PARTY.md), [Android dependencies](gradle/libs.versions.toml), and [iOS notices](ios/ThirdPartyNotices.md) for details.

</details>

- **许可证 / License**：橘脑一颗（OrangeCell）原创代码与文档采用 **GPL-3.0-or-later**（允许使用、修改、商用和分发；对外分发受 GPL 覆盖的版本时须提供对应源码并保留声明）。第三方组件沿用各自许可证，其中雾凇词库为 **GPL-3.0-only**。详见 [LICENSE](LICENSE) 与 [授权范围 / Licensing details](LICENSE-NOTICE.md)。
  *Original code and docs use **GPL-3.0-or-later** (free to use, modify, commercialize, and redistribute under GPL terms). Third-party components keep their own licenses; Rime Ice dictionaries are **GPL-3.0-only**.*
- **更名说明 / Notice**：本项目原名 Zephyr Input（微风输入法）。 / *OrangeCell was previously called Zephyr Input.*
