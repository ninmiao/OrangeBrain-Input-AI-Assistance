<p align="center"><img src="docs/images/orangecell-logo.png" alt="橘脑一颗的图标：一只半睁着眼、露出一颗虎牙的像素橘猫" width="160"></p>

# 🐈 橘脑一颗 · OneOrangeBraincell

**尽量让单脑细胞橘猫也能用的输入法。**

*An input method simple enough for a cat with one orange braincell.*

[Windows 1.14.7 · Setup](dist/OrangeCell-Windows-1.14.7-Setup-x86-arm64.exe) · [Android 1.12.13 · ARM64 APK](dist/OrangeCell-1.12.13-arm64-v8a-demo.apk) · [x86_64 APK](dist/OrangeCell-1.12.13-x86_64-demo.apk) · [iOS 0.3.66 · IPA](dist/OrangeCell-iOS-0.3.66.ipa) · [SHA-256](dist/SHA256SUMS) · [隐私说明 / Privacy](PRIVACY.md) · [GPL-3.0-or-later](LICENSE)

---

## 这是什么？ · What is this?

我一直想要一个**打字顺手、隐私透明、还能看懂我手滑拼音**的输入法，找了一圈干脆自己写了一个，名叫**橘脑一颗（OrangeCell）**，支持 **Windows、Android 和 iPhone**。

I wanted a keyboard that types fast, keeps privacy boundaries crystal clear, and actually understands my fat-fingered pinyin—so I built **OrangeCell** for myself on **Windows, Android, and iPhone**.

简单来说，它是 **离线 Rime 输入法 + 可选的在线大模型外挂**：

In short, it's an **offline Rime keyboard + an optional online LLM boost**:

- **断网也能好好打字**：底层是开源的 **Rime**，内置**万象**（默认）和**雾凇**两套热门词库，全在本地跑，不联网、不收钱、不传数据。还可以单独下载万象的本地语法模型，让长句排序更准。
  - **Great offline typing out of the box**: Powered by **Rime** with both **Wanxiang** (default) and **Rime Ice** dictionaries bundled locally—no internet, no fees, no data sent. You can also download Wanxiang's local grammar model for better long-sentence ranking.
- **联网后专治各种手残**：接上你自己的大模型 API（支持 **OpenAI / OpenRouter / Google Gemini**），就算少打字母、多打字、字母打反、按错隔壁键、一长串不加空格、或者中英文混着敲，它都能在候选栏直接帮你纠成通顺的话。
  - **Clumsy-finger rescue (Online AI)**: Connect your own **OpenAI, OpenRouter, or Google Gemini** API key to fix missing/repeated/swapped letters, adjacent-key typos, unsegmented long pinyin, and mixed Chinese–English typing right in the candidate bar.
- **不用切窗口，打字时顺便问 AI**：除了纠错，还可以顺手让它在候选栏里帮你补全句子、中英互译、查专业词、给个简短回复，甚至一键生成应景的颜文字和表情贴在句尾。
  - **Built-in typing assistant without switching apps**: Beyond fixing typos, it can suggest a quick reply, translate between Chinese and English, look up a term, finish your thought, or drop a fitting kaomoji/emoji at the end of your sentence.
- **隐私边界清楚**：云端 AI **默认关闭**。开了之后，也只把你当前正在打的字（以及可自行开关的前后文）发给你自己选的 API 服务商；密码框和系统标记的敏感输入框绝不自动请求；API Key 加密存在你自己的设备上。
  - **Clear privacy boundaries**: Cloud AI is **off by default**. When enabled, only your current input and optional surrounding context are sent to the provider you chose. Password and sensitive fields never trigger automatic requests, and your API keys stay encrypted on your device.

> ⚠️ **先说在前头（原型提示） / Heads-up (Prototype)**
>
> 虽然我自己已经在日常主力使用，但它目前还是个持续打磨中的原型，遇到 Bug 欢迎直接提 Issue 来当小白鼠。
> 另外，**在线 AI 是在远程大模型服务器上跑的，不是在你手机或电脑本地跑大模型**，会消耗你对应 API 账号的额度。虽然已经尽量精简了提示词和输出长度，但输入特别长或者开了深度思考时，token 消耗依然可能不小——建议先拿**便宜、响应快的小模型**试水（我自己测下来 Luna 和 Qwen3.8 27B 效果挺不错）。
>
> I use OrangeCell daily, but it's still an evolving prototype—feel free to be a guinea pig and open an issue when something feels off.
> Also, **online AI runs on remote servers (OpenAI / OpenRouter / Gemini), not locally on your phone or PC**, so it uses your own API quota. Prompts and outputs are already trimmed down, but long inputs or reasoning modes can still eat tokens—start with a **fast, inexpensive model** (Luna and Qwen3.8 27B have worked well in my own testing).

---

## 长什么样？ · Preview

拼音错位、邻键误触、多敲或漏敲一个字母时，键盘可以从内置词库补充候选。例如输入 `xiagnyu` 可以选“相遇”“项羽”或“镶玉”。纠错选项标出建议拼法，原拼音仍可编辑。此功能离线运行。

Local suggestions cover swapped, nearby, extra and missing letters. The keyboard keeps your original spelling editable and shows possible corrections from the bundled dictionaries.

下面的图都拿同一句手滑输入 `woyaochihuogu`（少打了一个 `o`，想打“我要吃火锅”）做例子：Windows 截图里能看到在线 AI 给出的**纠错**和**助手接话**，手机截图展示了离线打字时的候选栏和功能菜单。

All three previews use the same typo `woyaochihuogu` (missing the final `o` for “我要吃火锅” / “I want hotpot”). The Windows screenshot shows an AI **correction** and an **assistant follow-up**. The phone screenshots show the offline candidate bar and keyboard menus.

### Windows
<img src="docs/images/windows-input.png" alt="Windows 输入 woyaochihuogu：状态栏显示中/简/AI状态，候选 1 为 AI 纠错“我要吃火锅”，候选 2 为 AI 助手回复，下方为 Rime 本地候选" width="645">

状态行用徽章显示当前中英文、简繁和 AI 请求状态；每条候选右侧都会标明来源（**AI 纠错** / **AI 助手** / **Rime**），一眼分清谁生成的。

Badges show language, script, and AI status at a glance; every candidate is clearly tagged as **AI correction**, **AI assistant**, or local **Rime**.

<img src="docs/images/windows-settings.png" alt="Windows 设置窗口的「输入」页：AI 增强、回车/空格提交原文、快捷键、停顿与超时、前后文长度、AI 候选位置，默认窗口大小下无需滚动" width="645">

「AI 候选位置」默认把 AI 结果放在最前，本地词顺延。已有设置保持原样。选择替换模式时，被替换的本地词仍可翻页选取。

**AI candidate position** defaults to placing AI results before local candidates. Existing preferences are preserved. In replacement mode, displaced local words remain available further down the list.

### Android
<img src="docs/images/android-keyboard.png" alt="左：Android 输入 woyaochihuogu，上排 Rime 本地候选，AI 栏右侧为剪贴板、简繁、AI 表情、AI 助手按键，中文模式字母键显示为大写；右：点左上角 ⋯ 打开的功能页，剪贴板、简繁、AI 表情、AI 助手、AI 设置、收起键盘和 Rime 开关都是带图标的按钮" width="720">

左图：上排是 Rime 本地候选，AI 纠错和助手候选出现在下面一排，点一下就上屏；右侧是常用工具键：剪贴板、简繁切换、AI 表情、AI 助手。中文模式下字母键显示大写（比小写略小，跟微信输入法一样），打出来的拼音仍是小写。右图：点左上角 ⋯ 打开功能页，所有功能都是带图标的按钮。（模拟器离线截图，所以 AI 助手键上是红色失败标记。）

Left: local Rime candidates on top, AI correction and assistant on the row below—tap to commit; the keys on the right are clipboard, script toggle, AI emoji and AI assistant. Chinese mode labels the letters in capitals (drawn a bit smaller, like WeChat's keyboard). Right: the ⋯ key opens the function page, every function as an icon button. *(Captured offline on the emulator, hence the red failure mark on the assistant key.)*

### iPhone
<img src="docs/images/ios-keyboard.png" alt="左：iPhone 键盘输入 woyaochihuogu，上排 Rime 候选，AI 栏右侧为剪贴板、简繁、AI 表情、AI 助手按键，大小一致；右：深色模式下点 ⋯ 打开的功能页，顶部是橘脑一颗 Logo 和返回键盘，下面是六个带图标的功能按钮" width="720">

左图：打字时上排是 Rime 候选，AI 栏右侧的剪贴板、简繁、AI 表情、AI 助手用同一套图标，和 Android 一致。右图（深色模式）：点左上角 ⋯ 打开功能页，所有功能都是带图标的按钮，「AI 设置」里可切换 AI 增强和 Policy。（模拟器测试宿主截图，未配置 AI，所以表情和助手键是灰色。）

Left: Rime candidates on top; the clipboard, script, AI emoji and AI assistant keys share one icon set with Android. Right (dark mode): the ⋯ key opens the function page with icon buttons; **AI 设置** switches the AI mode and policy. *(Simulator test host without AI configured, hence the greyed emoji and assistant keys.)*

---

## 它能帮你做什么？ · Examples

| 输入 / Input | 模式 / Mode | AI 候选示例 / Example candidate |
| --- | --- | --- |
| `wo yao chi huo gu` | 中文 / CN | 我要吃火锅 |
| `nihoa shijie` | 中文 / CN | 你好世界 |
| `I wnated to recieve teh package` | 英文 / EN | I wanted to receive the package |
| `wo jintian you meeting` | 中文 / CN | 我今天有 meeting |
| `wo jintian you meeting` | 英文 / EN | I have a meeting today |
| `hanbaowang haochi` | 中文 / CN | 汉堡王好吃 |

开启 **AI 助手** 或手动呼出时，它还能结合前文直接帮你“想词”：

With **AI Assistant** enabled (or triggered on demand), it can also read surrounding context to finish your thought:

| 你敲进去的 / Input | 前面的字 / Context | AI 助手候选示例 / Assistant example |
| --- | --- | --- |
| `zhejiushi` | `1 1 2 3 5 8 13 21 34 55 89 144…` | 斐波那契数列 |
| `o kaitoude 骨科医生相关专业词汇` | — | Orthopedist |
| `颜表情 笑死`（按表情键 / emoji key） | — | `(„ಡωಡ„)` |

实际回复内容和速度取决于你选的模型，以及你的钱包（笑）。中文模式下会按你的简繁设置把拼音转成汉字并保留/修正英文；英文模式下会把英文改顺，并把中文、拼音或混输翻译成英文。

Quality and latency depend on your model—and your wallet. Chinese mode follows your Simplified or Traditional Chinese setting when converting pinyin, while keeping and fixing English; English mode polishes English and translates Chinese, pinyin, or mixed input into English.

---

## 3 分钟上手 · Quickstart

### 第一步：安装 · Step 1: Install

- **Windows（Win 10/11 x64）**：下载上方的 `Setup` 安装包直接运行（覆盖安装即可升级，卸载走系统设置）。装完在系统输入法里切到 **橘脑一颗**，从开始菜单打开 **橘脑一颗 OrangeCell** 进行设置。
  *注：安装包目前没有代码签名，首次运行如果 SmartScreen 提示“Windows 已保护你的电脑”，点 **更多信息 → 仍要运行** 即可（也可对照 `dist/SHA256SUMS` 核对）。Windows on ARM 为实验性支持（输入法模块原生 ARM64，后台服务走 x64 仿真）。*
  - **Windows (10/11 x64)**: Run `Setup` and approve UAC (re-run to upgrade; uninstall via Windows Settings). Pick **橘脑一颗** from your input methods and open **橘脑一颗 OrangeCell** from the Start menu. *The installer is unsigned, so if SmartScreen warns you, click **More info → Run anyway** (verify via `dist/SHA256SUMS`). Windows on ARM is experimental (native ARM64 TSF module, x64-emulated service).*
- **Android（6.0+，ARM64）**：下载 APK 安装，按引导授予存储权限后启用键盘，等首次词库部署完成就能开打。
  - **Android (6.0+, ARM64)**: Install the APK, grant storage permission as guided, enable the keyboard, and wait for the initial dictionary deployment to finish.
- **iPhone（iOS 17+）**：目前暂不打算上架 App Store，可下载上方 IPA 侧载体验（参考 [iloader](https://iloader.app/)）。离线拼音开箱即用；如果想用云端 AI，需要在系统设置里给键盘打开「**允许完全访问**」。
  - **iPhone (iOS 17+)**: Sideload the IPA above (see [iloader](https://iloader.app/); no App Store release planned). Offline pinyin works right away; enable **Full Access** in iOS Settings if you want online AI.

### 第二步：接入在线 AI（可选，不配也能离线打字） · Step 2: Online AI (Optional)

1. 去 [OpenAI](https://platform.openai.com/api-keys)、[OpenRouter](https://openrouter.ai/settings/keys) 或 [Google AI Studio](https://aistudio.google.com/apikey) 申请一个 API Key。
   Get an API key from [OpenAI](https://platform.openai.com/api-keys), [OpenRouter](https://openrouter.ai/settings/keys), or [Google AI Studio](https://aistudio.google.com/apikey).
2. 在设置里选一个 **方案（Policy）**，填入你的 Key 和想用的模型（可以建多套方案随时切换，OpenRouter 还能指定供应商路由）：
   Open a **Policy**, add your key and model (you can save multiple policies and switch anytime; OpenRouter also supports provider routing):
   - **Windows**：打开 **方案 / Policy** 页填好后点 **保存并生效**；再到 **输入 / Input** 页选自动模式和快捷键。
     In **Policy**, enter your endpoint/key/model and click **Save**; set automatic mode and shortcuts under **Input**.
   - **Android**：打开 **AI 辅助 → 编辑 Policy → 验证身份并配置连接 / 密钥**，选好模型与参数后回到列表勾选方案，打开云端 AI 开关，并在 **AI 增强（自动）** 里挑模式（即选即存）。
     Go to **AI assistance → Edit policy**, authenticate, save your key and model, select the policy, allow cloud AI, and pick an **Automatic AI** mode (saves immediately).
   - **iPhone**：打开主应用的 **AI 云端候选**，选好 Policy 填 Key 和模型，打开云端 AI 开关，并确认系统键盘已开启「允许完全访问」。
     Open **AI 云端候选** in the app, choose a policy, save your key and model, enable cloud AI, and ensure **Full Access** is on for the keyboard.
3. 自动模式有三档：**关闭** / **仅纠错**（1 个候选） / **AI 助手＋纠错**（流式返回，先出纠错，再出助手）。哪怕关掉自动请求，也可以随时手动叫 AI 救急：
   **Automatic AI** has three modes: **Off**, **Correction only** (1 candidate), and **Assistant + Correction** (streamed—correction shows first, then assistant). Even with auto mode off, you can summon AI on demand:
   - **Windows**：按 `F8` 叫助手，按 `Shift+F8` 生成 5 个表情（可在设置里改键）。
     Press `F8` for assistant, `Shift+F8` for 5 emoticons (customizable in settings).
   - **Android / iPhone**：点候选栏的 **星光** 叫助手，点 **笑脸** 生成表情。
     Tap the **sparkle** for assistant, or the **smiley** for 5 emoticons.

---

## 搞懂这三样东西：词表、语法模型、在线 AI · Local Data vs. Online AI

很多人第一次用 Rime 类输入法会混淆它们，其实非常简单：

It's easy to mix these three up at first—here's the plain difference:

| 组件 / Component | 干嘛用的 / What it does | 在哪跑、要不要钱 / Where it runs & cost |
| --- | --- | --- |
| **万象 / 雾凇词表**<br>Dictionaries | 离线字词库，负责日常拼音打字<br>Words, pinyin & frequencies for daily typing | **本机离线运行**，两套都已内置，设置里各有 GitHub 一键更新按钮，不要 Key、不花钱<br>**100% local & offline**, both bundled, independently updated from GitHub; no key, no fees |
| **万象语法模型**<br>Grammar model | 给万象加“语感”，让长句选词更准<br>Collocation stats for better Wanxiang sentence ranking | **本机离线运行**（约 407 MB，需在词库页单独下载）。它是**本地 n-gram 统计模型，不是本地大模型**，只配合万象生效，不花 API 费用<br>**Local & offline** (~407 MB separate download). It's a **local n-gram model, not a local LLM**—works with Wanxiang only, no API tokens |
| **在线 AI**<br>Online AI | 强力纠错、中英混输、问答续写、颜文字<br>Typo rescue, mixed input, assistant & kaomoji | **远程云端运行**，需联网并填写自己的 API Key，按所选服务商规则计费<br>**Remote cloud LLM**; requires internet, your own key, and provider usage fees |

三者互不绑架：关掉在线 AI，本地词库照常流畅打字；换用雾凇词库，照样可以搭配在线 AI。词库更新入口：Windows **词库 / Dictionary** · Android **词库与语法模型** · iPhone **词库与输入方案**（[词表与模型来源 / Data sources](docs/rime/wanxiang-updates.md)）。

None of these lock you in: turning off online AI leaves offline typing untouched, and online AI works with either dictionary. Update dictionaries under **Dictionary** (Windows), **词库与语法模型** (Android), or **词库与输入方案** (iPhone).

---

## 日常顺手小技巧 · Everyday Tips

- **Windows**：单按 `Shift` 切中英文，`Ctrl+Shift+T` 切繁简，数字键选词，`Enter` 默认提交原样字母；选完前半段词可以继续分段选剩下的拼音。
  - Tap `Shift` for CN/EN, `Ctrl+Shift+T` for Simplified/Traditional, numbers to pick candidates, `Enter` to commit raw text by default. Picking a Rime prefix lets you keep selecting the rest of the pinyin.
- **Android**：中英文未上屏的字母都会在键盘上方小字区实时显示；长按回车键可连续删字。
  - Uncommitted Chinese and English input appears in a compact strip above the keyboard; hold Enter to delete continuously.
- **iPhone**：中文模式下点 `123 → #+= → ASCII` 可输半角标点；**长按空格左右拖动**可以直接移动拼音光标（没在打拼音时就移动正文光标）；长按回车键可连续删字。
  - Open `123 → #+= → ASCII` for half-width punctuation in Chinese mode; **hold Space and drag** to move the cursor inside your pinyin (or inside the text field when not composing); hold Enter to delete continuously.

---

## 进阶说明：默认参数、提示词与架构 · Advanced & Developers

下面这些内容平时用不到；如果你关心内置 API 默认参数、Prompt 怎么写的，或者想自己编译源码，点开看就行：

You don't need any of this for daily typing—expand below if you want default API settings, exact prompts, or build instructions:

<details>
<summary><strong>展开查看 / Expand：三家 API 内置默认配置 · Built-in API defaults</strong></summary>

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
<summary><strong>展开查看 / Expand：发送格式与内置提示词 · Payload & Prompts</strong></summary>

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
<summary><strong>展开查看 / Expand：三端技术架构与开发构建 · Architecture & Building</strong></summary>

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
<summary><strong>展开查看 / Expand：第三方组件与许可证清单 · Third-party components & licenses</strong></summary>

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
