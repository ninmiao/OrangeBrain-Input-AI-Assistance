<p align="center"><img src="docs/images/orangecell-logo.png" alt="橘脑一颗的图标：一只半睁着眼、露出一颗虎牙的像素橘猫" width="160"></p>

# 🐈 橘脑一颗 · OneOrangeBraincell

**尽量让单脑细胞橘猫也能用的输入法。**

*An input method simple enough for a cat with one orange braincell.*

[Windows 1.14.4 · Setup](dist/OrangeCell-Windows-1.14.4-Setup-x86-arm64.exe) · [Android 1.12.5 ARM64](dist/OrangeCell-1.12.5-arm64-v8a-demo.apk) · [iOS 0.3.41 · IPA](https://raw.githubusercontent.com/ninmiao/OrangeBrain-Input-AI-Assistance/ios/dist/OrangeCell-iOS-0.3.41.ipa) · [Windows / Android SHA-256](https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/blob/main/dist/SHA256SUMS) · [iOS SHA-256](https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/blob/ios/dist/SHA256SUMS) · [GPL-3.0-or-later](LICENSE)

从 Windows 1.14.3 / Android 1.12.3 起，打开设置会自动检查这里的新版本，下载并校验后再问你是否安装（Windows 需要管理员授权，Android 需要允许安装）。 / From these versions on, the settings check for new releases here, download and verify them, then ask before installing.

我想要一个打字快、隐私设置清楚、也能看懂手滑拼音的输入法，于是做了橘脑一颗（OrangeCell），自己日常用。欢迎来当小白鼠，遇到问题提个 Issue 就好。

**目前还是原型，请谨慎使用。** 虽然我已经在日常使用，但还有不少地方要打磨。已精简提示词和候选输出，但长输入和模型思考的 token 消耗仍可能比较大，建议先用小型模型试试。我用 Luna 和 Qwen3.8 27B 测下来效果还不错。

橘脑一颗是基于 **Rime** 的中文拼音输入法，支持 **Windows、Android 和 iOS**。自带万象和雾凇两套离线词表，默认使用万象，支持从 GitHub 一键更新及单独下载万象语法模型；联网后调用 **在线 LLM API**，通过提示词补足词库匹配：修正漏输、重复、错序和邻键误触，处理长拼音和中英文混输，还能在候选栏里给出简短答案、建议、续写、术语和颜表情。

在线 AI 的中文模式将拼音转为汉字，英语保留并纠错；英文模式优先纠正英语，把中文、拼音或混输转成英文。自动纠错给出一个候选，助手模式还会给出第二个候选。你也可以只在需要时手动召唤助手。

云端支持 **OpenAI、OpenRouter 和 Google Gemini**。可以把接口、Key、模型和参数保存成多个 Policy 随时切换；OpenRouter 支持供应商路由。纠错能有多强、等待有多短，取决于模型的能力，以及你的钱包（笑）。

**LLM 功能需要联网，模型在 OpenAI、OpenRouter 或 Google Gemini 的远程服务端运行，不在手机或电脑本地运行。** 离线输入使用 Rime 和本地词库。开启云端 AI 后，当前输入及已启用的前后文会发送给所选 API 服务，Key 加密保存在设备上。

### English

I built OrangeCell for my own daily typing: fast pinyin input, clear privacy controls, and some tolerance for clumsy fingers. You're welcome to be a guinea pig too—open an issue when something feels off.

**This is still a prototype; please use it with care.** I use it daily, but there is plenty left to improve. Prompts and output are now shorter, but long input and model reasoning can still use plenty of tokens. Start with a smaller model; Luna and Qwen3.8 27B have worked fairly well in my own testing.

**OrangeCell** is a **Rime-based pinyin keyboard for Windows, Android and iOS**. It bundles Wanxiang (the default) and Rime Ice dictionaries for offline typing, updates them from GitHub, offers a separate grammar-model download, and calls **online LLM APIs** for missing letters, repeated characters, swapped letters, nearby-key mistakes, long pinyin, and mixed Chinese–English input. Its assistant can also suggest a brief answer, advice, a continuation, a term, or a kaomoji directly in the candidate bar.

For online AI, Chinese mode converts pinyin to Chinese while keeping and correcting English. English mode corrects English and translates Chinese, pinyin, or mixed input into English. Auto correction offers one candidate. Assistant mode adds a second candidate, and you can also invoke it on demand.

Cloud assistance supports **OpenAI, OpenRouter, and Google Gemini**, with separate policies for keys, models, and parameters. OpenRouter also supports provider routing. The quality depends on the model—and your wallet. **LLM features require an internet connection: models run on remote services accessed through OpenAI, OpenRouter, or Google Gemini, not locally on your phone or computer.** Offline typing uses Rime and local dictionaries. Cloud AI sends your current input and enabled surrounding context to your chosen API service. Keys are encrypted on your device.


## Quickstart · 快速开始

1. **Windows**：下载安装器，运行并允许 UAC。在输入法列表里选择 **橘脑一颗**，从开始菜单打开 **橘脑一颗 OrangeCell** 设置。
2. **Android**：下载 ARM64 APK，先按引导授予存储权限，再启用键盘，等待首次词库部署。
3. **iPhone（iOS 17+）**：测试请见 [iloader](https://iloader.app/)，暂不考虑上架 App Store。
4. **在线 AI**：在 Policy 中填 API Key 并选模型，在 **AI 增强（自动）** 里选模式。Windows 点 **保存并生效**。Android 和 iPhone 需在应用内允许云端 AI，iPhone 联网还需为键盘开启「允许完全访问」。手动请求用 Windows 的 **F8** 或手机键盘上的 **星光**。

Run Setup and approve UAC on **Windows**, or install the ARM64 APK, grant storage access, and enable the keyboard on **Android**. For **iPhone testing (iOS 17+)**, see [iloader](https://iloader.app/). An App Store release is currently unplanned. For online AI, add a key and model to your policy and choose a mode under **Automatic AI**. Save on Windows. On Android and iPhone, enable cloud AI in the app. On iPhone, also grant the keyboard Full Access for network requests. While composing, press **F8** or tap the **sparkle** for help on demand.

## 词表、本地模型与在线 AI · Local data and online AI

三者分别配置，可以配合使用。**不填 API Key 也能离线打字；下载后的万象语法模型同样离线工作。**

| 功能 / Feature | 用途 / Role | 获取与运行 / Installation and runtime |
| --- | --- | --- |
| **万象 / 雾凇词表 · Dictionaries** | 字词、拼音、词频，生成本地候选 / Words, readings and frequencies for local candidates | 两套内置，本机运行，各有 GitHub 更新按钮；无 Key、无 API token / Both bundled, local, independently updated; no API key or tokens |
| **万象语法模型 · Grammar model** | 用词语搭配统计改善万象候选排序 / Collocation statistics improve Wanxiang ranking | 约 **407 MB**，单独下载，本机运行；下载后离线、无 API token / Separate download, local and offline; no API tokens |
| **在线 AI · Online AI** | 纠错、中英混输、回答与续写 / Correction, mixed input, answers and continuation | 远程 LLM，配置 Key 与在线模型；需联网，按服务商规则计费 / Remote LLM; requires a key, internet and provider usage charges |

**万象语法模型是本地 n-gram 统计模型，不是本地 LLM。** 它只搭配万象词表；在线 AI 可搭配任一词表，也可单独关闭。本地词库不会因为关闭云端 AI 而停用。

**The Wanxiang grammar model is a local n-gram model, not a local LLM.** It works with Wanxiang only. Online AI runs on a remote service and can complement either dictionary; turning it off leaves local typing available.

## 输入预览 · Typing preview

Windows 和 Android 的截图使用同一句输入 `woyaochihuogu`（我要吃火锅），本地 Rime 词库给不出正确整句，在线 AI 同时给出 **纠错** 和 **助手** 两个候选。 / The Windows and Android screenshots show the same input. For `woyaochihuogu` (“I want hotpot”), local Rime misses the sentence while the online AI returns a correction and an assistant reply.

### Windows

<img src="docs/images/windows-input.png" alt="Windows 实际输入 woyaochihuogu：状态行显示中、简和已返回徽章；候选 1 为 AI 纠错“我要吃火锅”，候选 2 为 AI 助手“点个鸳鸯锅吧，辣汤涮牛肉，清汤煮蔬菜。”，下面是 Rime 本地候选" width="645">

状态行用徽章显示 **中 / 简 / AI 状态**；候选右侧标明来源：**AI 纠错**、**AI 助手**、**Rime**。

Badges show language, script and AI state; each candidate is labelled AI correction, AI assistant or local Rime.

### Android

<img src="docs/images/android-keyboard.png" alt="Android 模拟器实际输入 woyaochihuogu：上排是 Rime 本地候选“我要吃或古”，下排是 AI 候选“纠错：我要吃火锅”和“助手：好啊，一起…”，右端是剪贴板、简繁、AI 表情、AI 助手功能键" width="360">

上排是 Rime 本地候选，下排是 AI 的 **纠错 / 助手** 候选，右端是功能键区（剪贴板、简繁、AI 表情、AI 助手）。点击候选上屏。

Local Rime candidates on top; AI correction and assistant below, with the function keys (clipboard, script, AI emoji, AI assistant) on the right. Tap to commit.

### iPhone

<img src="docs/images/ios-keyboard.png" alt="iPhone 模拟器中，键盘的 AI 表情栏给出四个颜文字和一个笑脸 emoji，右侧表情按钮亮起" width="420">

「我要吃火锅」已经上屏。点键盘上的笑脸，AI 给出五个表情候选，挑一个接在句末就行。图中截取了同一张模拟器截图的输入框和键盘，表情来自固定测试回复。

After typing “I want hotpot,” tap the smiley to get four kaomoji and an emoji. Tap one to append it to the message. The field and keyboard are cropped from the same simulator capture, using a fixed response.

## 输入示例 · Examples

候选示例，措辞随模型变化。 / Example suggestions; wording varies by model.

| 输入 / Input | 模式 / Mode | 候选示例 / Example candidate |
| --- | --- | --- |
| `wo yao chi huo gu` | 中文 / Chinese | 我要吃火锅 |
| `nihoa shijie` | 中文 / Chinese | 你好世界 |
| `I wnated to recieve teh package` | EN | I wanted to receive the package |
| `wo jintian you meeting` | 中文 / Chinese | 我今天有 meeting |
| `wo jintian you meeting` | EN | I have a meeting today |
| `hanbaowang haochi` | 中文，空格分词 / Chinese, phrase boundaries | 汉堡王好吃 |

### AI 助手 · Assistant

**自动模式**有三档：无、仅纠错、AI 助手＋纠错。助手模式用一次流式请求，先显示修正，再补上助手回复。关闭自动请求后，仍可手动调用已获授权的云端服务。

**Windows** 默认按 **F8** 请求助手，按 **Shift+F8** 请求五个表情候选。候选窗显示请求状态，输入设置可以改助手快捷键。**Android 和 iPhone** 点星光请求助手，点笑脸请求表情。手机上的候选栏功能键可以在各自的键盘设置里调整。

**Automatic AI** has three modes: off, correction only, and assistant with correction. In assistant mode one streamed request returns the correction first. For help on demand, press **F8** on Windows or tap the sparkle on mobile. For five emoticon suggestions, press **Shift+F8** or tap the smiley.

| 当前输入 / Input | 前文 / Context | 助手候选示例 / Assistant example |
| --- | --- | --- |
| `zhejiushi` | `1 1 2 3 5 8 13 21 34 55 89 144…` | 斐波那契数列 |
| `o kaitoude 骨科医生相关专业词汇` | — | Orthopedist |
| `颜表情 笑死` | — | („ಡωಡ„) |

示例展示用途，具体答案和长度取决于模型。只有请求表情时才引导生成颜表情。中文模式允许中英混输；英文模式将两项都输出为英文（表情请求可生成颜表情）。模型未完整返回第二项时，仍保留完整的纠错候选。

Examples illustrate the feature; answers and length depend on the model. Kaomoji are requested only for emoticon requests. Chinese mode allows mixed Chinese–English output; English mode uses English, with kaomoji for emoticon requests. A complete correction remains available if the second item is truncated.

## 安装与更新 · Installation and updates

| 平台 / Platform | 要求与更新 / Requirements and updates |
| --- | --- |
| Windows | Windows 10/11 x64。Setup 安装到 Program Files，可覆盖升级；通过系统设置卸载。Windows on ARM 为实验支持：随包提供 ARM64 输入法模块，后台服务使用 x64 仿真。 / Windows 10/11 x64. Run Setup to upgrade. Windows on ARM is experimental: the TSF module is native and the service runs under x64 emulation. |
| Android | Android 6.0+（API 23），本页提供 ARM64 APK。安装后启用键盘，等待首次词库部署。 / Android 6.0+ on ARM64. Enable the keyboard and let the initial dictionary deployment finish. |
| iPhone | iOS 17+，IPA 位于 `ios` 分支的 `dist/`。侧载试用见上方 Quickstart。 / iOS 17+. The sideloadable IPA is in the iOS branch’s dist folder. |

## 更新词表和本地模型 · Updating local data

入口分别是 Windows **词库 / Dictionary**、Android **词库与语法模型**、iPhone 主应用 **词库与输入方案**。选择万象或雾凇即可离线输入。要更新词表，点对应词表的更新按钮；要改善万象长句排序，另外下载并启用万象语法模型。切换到雾凇后使用雾凇自己的方案。Windows 修改选择后保存，iPhone 更改后重新打开键盘。

Open **Dictionary** on Windows, **词库与语法模型** on Android, or **词库与输入方案** in the iPhone app. Each dictionary has its own GitHub update. The optional grammar download improves Wanxiang phrase ranking; both dictionaries work offline without it. Save the selection on Windows or reopen the keyboard on iPhone. [词表与模型来源 / Data sources](docs/rime/wanxiang-updates.md)

## 配置在线 AI · Online AI setup

一个 **方案 / Policy** 保存接口、Key、模型、参数和附加提示词；可复制（含 Key）或删除。三家服务各用自己的 Key。**更新模型列表会刷新可选型号及客户端能识别的模型参数。**

A **policy** holds an endpoint, key, model, parameters and extra instructions; it can be copied with its key or deleted. Each service needs its own key. **Refresh models to update the available IDs and supported parameters the client can identify.**

| 配置 / Setting | OpenAI | OpenRouter | Google Gemini |
| --- | --- | --- | --- |
| 创建 Key / Get a key | [OpenAI](https://platform.openai.com/api-keys) | [OpenRouter](https://openrouter.ai/settings/keys) | [Google AI Studio](https://aistudio.google.com/apikey) |
| 完整接口 / Full endpoint | `https://api.openai.com/v1/responses` | `https://openrouter.ai/api/v1/chat/completions` | `https://generativelanguage.googleapis.com/v1beta/interactions` |
| 初始模型 / Initial model | `gpt-6.1-terra` | `deepseek/deepseek-v4-flash-0731` | `gemini-4-hydrogen` |
| 思考 / Thinking | `low` | `none` | `low` |
| 速度 / Speed | `priority`（快速 / Fast） | `default` | `default` |
| 供应商 / Provider | — | `wafer/us`，留空自动 / blank for Auto | — |

表中列的是内置方案的初始值。可在模型设置中换成自己的 Key 有权使用的型号；能选的思考档位随模型而变。OpenRouter 可指定供应商或留空自动路由。

These are the built-in policy defaults. Choose a model available to your key; reasoning options depend on the selected model. On OpenRouter, choose a provider or leave it blank for automatic routing.

### Windows

在 **方案 / Policy** 页填写接口与 Key，选择模型和参数，点击 **保存并生效**。在 **输入 / Input** 页可设置自动模式和手动快捷键，修改后也需保存。Key 字段留空会保留原凭据。附加提示词在 **提示词 / Prompts** 页。

Under **Policy**, enter the endpoint and key, choose the model and parameters, then click **Save**. Configure automatic modes and the manual shortcut under **Input** and save. Leaving the key field blank keeps the saved key. Add extra instructions in the **Prompts** tab.

### Android

在 **AI 辅助 → 编辑 Policy → 验证身份并配置连接 / 密钥** 保存接口和 Key，在 **模型与参数** 选择或填写模型并设置参数。回到列表选中方案，允许使用云端 AI，并在 **AI 增强（自动）** 里选模式。Android 选择后立即保存。

Open **AI assistance → Edit policy**, authenticate, and save the endpoint and key. Choose a model and its parameters under **Model and parameters**. Select the policy, allow cloud AI, and choose an **Automatic AI** mode. Android saves the selection immediately.

### iPhone

打开主应用的 **AI 云端候选**，选择 Policy，保存服务对应的 Key 和模型，然后选择自动模式并允许云端 AI。离线拼音可直接使用；键盘发出联网请求需要 iOS 的「允许完全访问」。

Open **AI 云端候选** in the iPhone app, select a policy, save its key and model, and choose an automatic mode. Enable cloud AI in the app and Full Access for the keyboard to make network requests. Offline pinyin works without Full Access.

### LLM 提示词 · Prompts

每次请求发送当前提示词与输入；`i` 是输入，`b` / `a` 是前后文，空字段省略。例如：

Each request sends the current prompt and input. `i` is input, with optional `b` / `a` context:

```json
{"i":"woxianghekafe","b":"午饭后我有点困，"}
```

助手提示词的第一项保持原意并修正输入，第二项根据意图给出简短答案、建议、续写、术语或颜表情。纠错提示词只修正输入。

The assistant prompt returns a faithful correction first, followed by a brief answer, suggestion, continuation, term or kaomoji. The separate correction prompt only edits the input.

**中文模式 / Chinese (Simplified)**

```text
i is input; b/a context. Return only JSON ["correction","assistant"]. First fix missing/repeated/swapped letters and nearby-key errors; convert pinyin to Simplified Chinese, preserving and correcting English; preserve meaning, negation, numbers and names, without answering or continuing. Second infer intent for a brief insertable answer, suggestion, continuation or term. No requests for more info; Give your best result directly. When asked for an emoticon, output a kaomoji, e.g. („ಡωಡ„). Allow mixed Chinese and English; use Simplified Chinese for Chinese text.
```

**英文模式 / English**

```text
i is input; b/a context. Return only JSON ["correction","assistant"]. First correct and polish English; translate Chinese, pinyin or mixed input into English; preserve meaning, negation, numbers and names, without answering or continuing. Second infer intent for a brief insertable answer, suggestion, continuation or term. No requests for more info; Give your best result directly. When asked for an emoticon, output a kaomoji, e.g. („ಡωಡ„). Both candidates use English only.
```

输出 **`["纠错","助手"]`**，候选标明角色。仅纠错模式输出 **`["结果"]`**。上下文默认前 50 / 后 0 个字符，可关闭或调整。默认 256 token 软预算会按输入长度预留空间，Gemini 思考模型另有思考额度。第二项截断时保留完整第一项，失败时本地候选仍可用。

Output is **`["correction","assistant"]`**, with labelled roles, or **`["result"]`** in correction-only mode. Context defaults to 50 characters before and 0 after. The default 256-token soft budget reserves space based on input length and adds room for Gemini thinking models. A complete correction remains available if the second item is truncated. Local candidates remain available on errors.

[C++ 协议 / Protocol](shared/native-core/README.md) · [提示词源码 / Prompt source](shared/native-core/src/core.cpp)

## 日常使用 · Typing

Windows 单按 **Shift** 切中英，**Ctrl+Shift+T** 切繁简，数字选词，**Enter** 默认提交原文。选择 Rime 前缀词后可继续分段选词。Android 的中英文模式都在键盘顶部用小字显示尚未上屏的输入，退格同步更新，提交后收起。

On Windows, tap **Shift** for Chinese/English, **Ctrl+Shift+T** for script, numbers for candidates, and **Enter** to commit raw input by default. Selecting a Rime prefix keeps the remaining pinyin for continued selection. Android shows uncommitted Chinese and English input in a small line above the keyboard that updates as you edit and clears after commit.

iPhone 中文模式下按 **123 → #+= → ASCII** 可输入半角标点。长按空格左右拖动，有未上屏的拼音时移动拼音光标，否则移动正文光标。

On iPhone, open **123 → #+= → ASCII** for English punctuation in Chinese mode. Hold Space and drag to move within the current pinyin or, when nothing is being composed, within the document.

## 技术与开发 · Architecture and development

三端都用 librime 生成本地候选，也都调用 `shared/native-core` 中的 C++17 代码生成提示词、构造请求和解析流式回复。系统键盘、网络和凭据存储分别使用各平台的接口。

All three clients use librime for offline candidates and the same C++17 AI protocol core for prompts, requests and streamed replies. Each platform supplies its own keyboard UI, network transport and credential storage.

| 平台 / Platform | 实现 / Implementation |
| --- | --- |
| [Windows](windows/) | Weasel TSF 输入法、Win32 设置窗口；独立 C++ Broker 通过命名管道接收请求，用 WinHTTP 联网、DPAPI 保护 Key。 / Weasel TSF, native Win32 settings and a C++ broker using named pipes, WinHTTP and DPAPI. |
| [Android](android/) | 基于 Trime，Kotlin 负责键盘、设置与系统适配，经 JNI 调用共享核心。 / Trime-based keyboard and settings in Kotlin, connected to the core through JNI. |
| [iOS](https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/tree/ios/ios) | SwiftUI 主应用、UIKit 键盘扩展；OCKeyboardUI 管键盘，OCRime 封装 librime，OCCore 连接共享 C++ 核心及 URLSession。 / SwiftUI host app and UIKit keyboard extension, with Swift packages for keyboard UI, librime and the AI client. |

**从哪里开始 / Where to start**

- Windows 和 Android 在 [main 分支](https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/tree/main)，开发环境见 [构建说明](docs/DEVELOPMENT.md)。 / Build Windows and Android from main.
- iPhone 源码在 [ios 分支](https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/tree/ios/ios)。XcodeGen 根据 [project.yml](https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/blob/ios/ios/project.yml) 生成工程，macOS runner 编译键盘扩展和主应用。 / The [iOS workflow](https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/blob/ios/.github/workflows/ios-ci.yml) builds the XcodeGen project and packages the IPA.
- [共享 AI 核心](shared/native-core/) · [Android 适配和共享资源](shared/ai-core/) · [中英文纠错语料](tests/corpus/) · [Windows / Android 安装包](https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/tree/main/dist) · [iOS IPA 和校验值](https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/tree/ios/dist)

## 开源致谢 · Acknowledgements

感谢 Rime、同文、小狼毫和各个词库及依赖项目的作者。橘脑一颗的输入引擎、平台接入和离线词库来自这些项目。

Thanks to the authors and maintainers of Rime, Trime, Weasel, and the dictionaries and libraries below.

| 项目 / Project | 在橘脑一颗中的作用 / Role | 许可证及本地说明 / License & local notices |
| --- | --- | --- |
| [Rime / librime](https://github.com/rime/librime) | 三端离线输入引擎 / Offline engine on all three platforms | BSD-3-Clause · [LICENSE](android/app/src/main/jni/librime/LICENSE) |
| [同文 / Trime](https://github.com/osfans/trime) | Android 输入法前端与项目基础 / Android IME foundation | GPL-3.0-or-later · 保留原始源码署名 / Original source headers retained · [LICENSE](LICENSE) |
| [小狼毫 / Weasel](https://github.com/rime/weasel) | Windows TSF 前端与输入服务 / Windows TSF frontend and service | GPL-3.0-or-later · [LICENSE](windows/native/LICENSE.txt) · 上游快照 / Snapshot: `f96ed24a8a535961b6ffc7160d98851a69cee4f8` |
| [万象拼音 / Wanxiang](https://github.com/amzxyz/rime-wanxiang) · [语法模型 / Grammar](https://github.com/amzxyz/rime-wanxiang-data) | 内置字词表与全拼规则，可下载的本地语法模型 / Bundled dictionaries and pinyin rules; downloadable local grammar | CC BY 4.0 · [完整许可 / License](shared/ai-core/src/main/resources/rime/wanxiang-CC-BY-4.0.txt) · [接入说明 / Integration](docs/rime/wanxiang-updates.md) |
| [雾凇拼音 / Rime Ice](https://github.com/iDvel/rime-ice) | 简体拼音词库与方案规则 / Simplified Chinese dictionaries and spelling rules | GPL-3.0-only（上游声明 / upstream declaration）· [LICENSE](android/app/src/main/assets/shared/licenses/rime-ice/LICENSE.txt) · [来源与快照 / NOTICE](android/app/src/main/assets/shared/licenses/rime-ice/NOTICE.txt) |
| [OpenCC](https://github.com/BYVoid/OpenCC) | 简繁转换 / Simplified–traditional conversion | Apache-2.0 · [LICENSE](android/app/src/main/jni/OpenCC/LICENSE) |
| [Boost](https://www.boost.org/) | 原生 C++ 依赖 / Native C++ dependencies | BSL-1.0 · [LICENSE](windows/licenses/Boost-BSL-1.0.txt) |
| [Kotlin](https://github.com/JetBrains/kotlin), [Coroutines](https://github.com/Kotlin/kotlinx.coroutines), [Serialization](https://github.com/Kotlin/kotlinx.serialization) | Android 界面、系统适配、异步任务与配置 / Android UI, system adapters, asynchronous work and configuration | Apache-2.0 · [共享模块依赖 / Shared dependencies](shared/ai-core/build.gradle.kts) |
| [nlohmann/json](https://github.com/nlohmann/json) | C++ 协议解析 / Native protocol parsing | MIT · [LICENSE](shared/native-core/third_party/nlohmann/LICENSE.MIT) |
| [OkHttp](https://github.com/square/okhttp) / [Okio](https://github.com/square/okio) | Android HTTPS 与 I/O / Android HTTPS and I/O | Apache-2.0 · [组件说明 / Component notes](windows/THIRD-PARTY.md) |
| [miniz 3.0.2](https://github.com/richgel999/miniz/tree/3.0.2) | Windows 词库 ZIP 解压 / Native Windows dictionary ZIP decompression | MIT · [License](windows/app/third_party/miniz/LICENSE) |

雾凇内置词表来自官方 `nightly` 的 `cn_dicts.zip`（SHA-256 `2e682bf965577b113eebf69ab6f5a936d16e8b4a9ca2117e212ad34361cbc453`），词表来源署名保留在各文件头中。接入范围和修改见 [NOTICE](android/app/src/main/assets/shared/licenses/rime-ice/NOTICE.txt)。其他组件及依赖详见 [Windows 组件说明](windows/THIRD-PARTY.md)、[Android 依赖](gradle/libs.versions.toml)、[iOS 第三方声明](https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/blob/ios/ios/ThirdPartyNotices.md) 和各组件的 LICENSE 文件。

The bundled Rime Ice tables come from the official `nightly` release’s `cn_dicts.zip` (SHA-256 `2e682bf965577b113eebf69ab6f5a936d16e8b4a9ca2117e212ad34361cbc453`); dictionary headers retain their original source credits. See the [integration notice](android/app/src/main/assets/shared/licenses/rime-ice/NOTICE.txt), [Windows component notes](windows/THIRD-PARTY.md), [Android dependencies](gradle/libs.versions.toml), and [iOS notices](https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/blob/ios/ios/ThirdPartyNotices.md) for details.

## 许可证 · License

橘脑一颗（OrangeCell）原创代码与文档采用 **GPL-3.0-or-later**，允许使用、修改、商用和分发。分发受 GPL 覆盖的版本时，须按许可证提供对应源码并保留声明。第三方组件按各自许可证提供，雾凇词库为 **GPL-3.0-only**。

OrangeCell's original code and documentation use **GPL-3.0-or-later**, permitting use, modification, commercial use, and redistribution. Distribution of GPL-covered works carries corresponding-source and notice obligations. Third-party components retain their own licenses; Rime Ice dictionaries use **GPL-3.0-only**.

[许可证正文 / License text](LICENSE) · [授权范围 / Licensing details](LICENSE-NOTICE.md)

## Windows 安全提示 · SmartScreen

Windows 安装包暂未做代码签名，首次运行时 SmartScreen 可能提示“Windows 已保护你的电脑”。点击“更多信息”，再点“仍要运行”即可继续安装，安装、更新和卸载不受影响。可对照 main 分支 dist/SHA256SUMS 核对安装包。

The Windows installer is not code-signed, so SmartScreen may show "Windows protected your PC" on first run. Choose "More info", then "Run anyway". Installing, updating, and uninstalling work normally. Compare the file with `SHA256SUMS` in the main branch’s dist directory.

## 声明 · Notice

本项目原名 Zephyr Input（微风输入法）。 / OrangeCell was previously called Zephyr Input.
