<p align="center"><img src="docs/images/orangecell-logo.png" alt="橘脑一颗的图标：一只半睁着眼、露出一颗虎牙的像素橘猫" width="160"></p>

# 🐈 橘脑一颗 · OneOrangeBraincell

**尽量让单脑细胞橘猫也能用的输入法。**

*An input method simple enough for a cat with one orange braincell.*

[下载 Windows 1.14.4](dist/OrangeCell-Windows-1.14.4-Setup-x86-arm64.exe) · [下载 Android 1.12.5 (ARM64)](dist/OrangeCell-1.12.5-arm64-v8a-demo.apk) · [下载 iOS 0.3.41 (IPA)](dist/OrangeCell-iOS-0.3.41.ipa) · [SHA-256 校验](dist/SHA256SUMS) · [隐私说明](PRIVACY.md) · [GPL-3.0-or-later](LICENSE) · [English](#english)

---

## 这是什么？

我一直想要一个**打字顺手、隐私透明、还能看懂我手滑拼音**的输入法，找了一圈干脆自己写了一个，名叫**橘脑一颗（OrangeCell）**，支持 **Windows、Android 和 iPhone**。

简单来说，它是 **离线 Rime 输入法 + 可选的在线大模型外挂**：

- **断网也能好好打字**：底层是开源的 **Rime**，内置**万象**（默认）和**雾凇**两套热门词库，全在本地跑，不联网、不收钱、不传数据。还可以单独下载万象的本地语法模型，让长句排序更准。
- **联网后专治各种手残**：接上你自己的大模型 API（支持 **OpenAI / OpenRouter / Google Gemini**），就算少打字母、多打字、字母打反、按错隔壁键、一长串不加空格、或者中英文混着敲，它都能在候选栏直接帮你纠成通顺的话。
- **不用切窗口，打字时顺便问 AI**：除了纠错，还可以顺手让它在候选栏里帮你补全句子、中英互译、查专业词、给个简短回复，甚至一键生成应景的颜文字和表情贴在句尾。
- **隐私边界清楚**：云端 AI **默认关闭**。开了之后，也只把你当前正在打的字（以及可自行开关的前后文）发给你自己选的 API 服务商；密码框和系统标记的敏感输入框绝不自动请求；API Key 加密存在你自己的设备上。

> ⚠️ **先说在前头（原型提示）**
> 虽然我自己已经在日常主力使用，但它目前还是个持续打磨中的原型，遇到 Bug 欢迎直接提 Issue 来当小白鼠。
> 另外，**在线 AI 是在远程大模型服务器上跑的，不是在你手机或电脑本地跑大模型**，会消耗你对应 API 账号的额度。虽然已经尽量精简了提示词和输出长度，但输入特别长或者开了深度思考时，token 消耗依然可能不小——建议先拿**便宜、响应快的小模型**试水（我自己测下来 Luna 和 Qwen3.8 27B 效果挺不错）。

---

## 长什么样？

下面三张图都拿同一句手滑输入 `woyaochihuogu`（少打了一个 `o`，想打“我要吃火锅”）做例子：本地 Rime 词库拼不出整句，在线 AI 在候选栏里直接给出**纠错**和**助手接话**。

### Windows
<img src="docs/images/windows-input.png" alt="Windows 输入 woyaochihuogu：状态栏显示中/简/AI状态，候选 1 为 AI 纠错“我要吃火锅”，候选 2 为 AI 助手回复，下方为 Rime 本地候选" width="645">

状态行用徽章显示当前中英文、简繁和 AI 请求状态；每条候选右侧都会标明来源（**AI 纠错** / **AI 助手** / **Rime**），一眼分清谁生成的。

### Android
<img src="docs/images/android-keyboard.png" alt="Android 输入 woyaochihuogu：上排 Rime 本地候选，下排 AI 纠错与助手候选，右侧为剪贴板、简繁、AI 表情、AI 助手按键" width="360">

上排是 Rime 本地候选，下排是 AI 纠错和助手候选，点一下就上屏。右侧一排是常用工具键：剪贴板、简繁切换、AI 表情、AI 助手。

### iPhone
<img src="docs/images/ios-keyboard.png" alt="iPhone 键盘：已输入“我要吃火锅”，点击笑脸后 AI 给出四个颜文字和一个表情候选" width="420">

打完「我要吃火锅」后点一下键盘上的笑脸，AI 会根据语境给出 5 个颜文字/表情候选，点一个直接接在句尾。（图中为模拟器截取的输入框与键盘，表情为固定测试回复。）

---

## 它能帮你做什么？

| 你敲进去的 | 模式 | AI 给你的候选示例 |
| --- | --- | --- |
| `wo yao chi huo gu` | 中文 | 我要吃火锅 |
| `nihoa shijie` | 中文 | 你好世界 |
| `I wnated to recieve teh package` | 英文 | I wanted to receive the package |
| `wo jintian you meeting` | 中文 | 我今天有 meeting |
| `wo jintian you meeting` | 英文 | I have a meeting today |
| `hanbaowang haochi` | 中文 | 汉堡王好吃 |

开启 **AI 助手** 或手动呼出时，它还能结合前文直接帮你“想词”：

| 你敲进去的 | 前面的字（上下文） | AI 助手候选示例 |
| --- | --- | --- |
| `zhejiushi` | `1 1 2 3 5 8 13 21 34 55 89 144…` | 斐波那契数列 |
| `o kaitoude 骨科医生相关专业词汇` | — | Orthopedist |
| `颜表情 笑死`（按表情键） | — | `(„ಡωಡ„)` |

> 实际回复内容和速度取决于你选的模型，以及你的钱包（笑）。中文模式下会自动把拼音转成简体中文并保留/修正英文；英文模式下会把英文改顺，并把中文、拼音或混输翻译成英文。

---

## 3 分钟上手

### 第一步：安装

- **Windows（Win 10/11 x64）**：下载上方的 `Setup` 安装包直接运行（覆盖安装即可升级，卸载走系统设置）。装完在系统输入法里切到 **橘脑一颗**，从开始菜单打开 **橘脑一颗 OrangeCell** 进行设置。
  - *注：安装包目前没有代码签名，首次运行如果 Windows SmartScreen 弹出“已保护你的电脑”，点 **更多信息 → 仍要运行** 即可（也可对照 `dist/SHA256SUMS` 核对文件）。Windows on ARM 为实验性支持（输入法模块原生 ARM64，后台服务走 x64 仿真）。*
- **Android（6.0+，ARM64）**：下载 APK 安装，按引导授予存储权限后启用键盘，等首次词库部署完成就能开打。
- **iPhone（iOS 17+）**：目前暂不打算上架 App Store，可下载上方 IPA 侧载体验（参考 [iloader](https://iloader.app/)）。离线拼音开箱即用；如果想用云端 AI，需要在系统设置里给键盘打开「**允许完全访问**」。

### 第二步：接入在线 AI（可选，不配也能离线打字）

1. 去 [OpenAI](https://platform.openai.com/api-keys)、[OpenRouter](https://openrouter.ai/settings/keys) 或 [Google AI Studio](https://aistudio.google.com/apikey) 申请一个 API Key。
2. 在设置里选一个 **方案（Policy）**，填入你的 Key 和想用的模型（可以建多套方案随时切换，OpenRouter 还能指定供应商路由）：
   - **Windows**：打开 **方案 / Policy** 页填好后点 **保存并生效**；再到 **输入 / Input** 页选自动模式和快捷键。
   - **Android**：打开 **AI 辅助 → 编辑 Policy → 验证身份并配置连接 / 密钥**，选好模型与参数后回到列表勾选方案，打开云端 AI 开关，并在 **AI 增强（自动）** 里挑模式（即选即存）。
   - **iPhone**：打开主应用的 **AI 云端候选**，选好 Policy 填 Key 和模型，打开云端 AI 开关，并确认系统键盘已开启「允许完全访问」。
3. 自动模式有三档：**关闭** / **仅纠错**（1 个候选） / **AI 助手＋纠错**（流式返回，先出纠错，再出助手）。哪怕关掉自动请求，也可以随时手动叫 AI 救急：
   - **Windows**：按 `F8` 叫助手，按 `Shift+F8` 生成 5 个表情（可在设置里改键）。
   - **Android / iPhone**：点候选栏的 **星光** 叫助手，点 **笑脸** 生成表情。

---

## 搞懂这三样东西：词表、语法模型、在线 AI

很多人第一次用 Rime 类输入法会混淆它们，其实非常简单：

| 组件 | 干嘛用的 | 在哪跑 / 要不要钱 |
| --- | --- | --- |
| **万象 / 雾凇词表** | 离线字词库，负责日常拼音打字 | **本机离线运行**，两套都已内置，设置里各有 GitHub 一键更新按钮，不要 Key、不花钱 |
| **万象语法模型** | 给万象加“语感”，让长句选词更准 | **本机离线运行**（约 407 MB，需在词库页单独下载）。它是**本地 n-gram 统计模型，不是本地大模型**，只配合万象生效，不花 API 费用 |
| **在线 AI** | 强力纠错、中英混输、问答续写、颜文字 | **远程云端运行**，需联网并填写自己的 API Key，按所选服务商规则计费 |

三者互不绑架：关掉在线 AI，本地词库照常流畅打字；换用雾凇词库，照样可以搭配在线 AI。
词库更新入口：Windows **词库 / Dictionary** · Android **词库与语法模型** · iPhone **词库与输入方案**（[词表与模型来源说明](docs/rime/wanxiang-updates.md)）。

---

## 日常顺手小技巧

- **Windows**：单按 `Shift` 切中英文，`Ctrl+Shift+T` 切繁简，数字键选词，`Enter` 默认提交原样字母；选完前半段词可以继续分段选剩下的拼音。
- **Android**：中英文未上屏的字母都会在键盘上方小字区实时显示；长按回车键可连续删字。
- **iPhone**：中文模式下点 `123 → #+= → ASCII` 可输半角标点；**长按空格左右拖动**可以直接移动拼音光标（没在打拼音时就移动正文光标）；长按回车键可连续删字。

---

## 进阶说明：默认参数、提示词与架构

下面这些内容平时用不到，如果你关心具体 API 默认参数、Prompt 怎么写的，或者想自己编译源码，可以点开看：

<details>
<summary><strong>展开查看：三家 API 内置默认配置</strong></summary>

内置方案提供以下初始值，你随时可以在模型设置里换成自己 Key 有权限用的任何型号（点「更新模型列表」可刷新可选型号与参数）：

| 配置 | OpenAI | OpenRouter | Google Gemini |
| --- | --- | --- | --- |
| 获取 Key | [OpenAI](https://platform.openai.com/api-keys) | [OpenRouter](https://openrouter.ai/settings/keys) | [Google AI Studio](https://aistudio.google.com/apikey) |
| 接口地址 | `https://api.openai.com/v1/responses` | `https://openrouter.ai/api/v1/chat/completions` | `https://generativelanguage.googleapis.com/v1beta/interactions` |
| 初始模型 | `gpt-6.1-terra` | `deepseek/deepseek-v4-flash-0731` | `gemini-4-hydrogen` |
| 思考档位 | `low` | `none` | `low` |
| 速度 | `priority`（快速） | `default` | `default` |
| 供应商路由 | — | `wafer/us`（留空则自动） | — |

</details>

<details>
<summary><strong>展开查看：发送格式与内置提示词（Prompts）</strong></summary>

每次请求会把当前输入 `i` 以及可选的前后文 `b` / `a`（默认前 50 / 后 0 字，可在设置里关闭或调整，空字段省略）打包成极简 JSON 发送：

```json
{"i":"woxianghekafe","b":"午饭后我有点困，"}
```

- 助手模式输出 `["纠错","助手"]`；仅纠错模式输出 `["结果"]`。
- 默认 256 token 软预算会随输入长度动态预留空间（Gemini 思考模型另有思考额度）。即使第二项被截断，也会保留完整的第一项纠错；网络报错时本地 Rime 候选不受影响。

**中文模式提示词**

```text
i is input; b/a context. Return only JSON ["correction","assistant"]. First fix missing/repeated/swapped letters and nearby-key errors; convert pinyin to Simplified Chinese, preserving and correcting English; preserve meaning, negation, numbers and names, without answering or continuing. Second infer intent for a brief insertable answer, suggestion, continuation or term. No requests for more info; Give your best result directly. When asked for an emoticon, output a kaomoji, e.g. („ಡωಡ„). Allow mixed Chinese and English; use Simplified Chinese for Chinese text.
```

**英文模式提示词**

```text
i is input; b/a context. Return only JSON ["correction","assistant"]. First correct and polish English; translate Chinese, pinyin or mixed input into English; preserve meaning, negation, numbers and names, without answering or continuing. Second infer intent for a brief insertable answer, suggestion, continuation or term. No requests for more info; Give your best result directly. When asked for an emoticon, output a kaomoji, e.g. („ಡωಡ„). Both candidates use English only.
```

更多协议细节见 [C++ 协议文档](shared/native-core/README.md) 与 [提示词源码](shared/native-core/src/core.cpp)。

</details>

<details>
<summary><strong>展开查看：三端技术架构与开发构建</strong></summary>

三端共用两套核心：离线候选全部走 **librime**，AI 提示词拼装、请求构造和流式解析全部走 [`shared/native-core`](shared/native-core/) 里的同一份 C++17 代码；键盘界面、网络请求和密钥加密则各自调用系统原生能力：

| 平台 | 实现方式 |
| --- | --- |
| [Windows](windows/) | 基于小狼毫（Weasel）TSF 输入法 + Win32 原生设置页；独立 C++ Broker 走命名管道通信、WinHTTP 联网、DPAPI 加密 Key。 |
| [Android](android/) | 基于同文（Trime），Kotlin 负责键盘界面、设置与系统适配，通过 JNI 调用共享 C++ 核心。 |
| [iOS](ios/) | SwiftUI 主应用 + UIKit 键盘扩展；拆分 OCKeyboardUI、OCRime（封装 librime）与 OCCore（桥接 C++ 核心与 URLSession）。 |

**开发者入口**

- Windows / Android 编译指南：[构建说明](docs/DEVELOPMENT.md)
- iPhone 工程：位于 [ios/](ios/)，使用 XcodeGen 根据 [project.yml](ios/project.yml) 生成工程，由 [iOS CI](.github/workflows/ios-ci.yml) 自动编译打包
- 其他目录：[共享 AI 核心](shared/native-core/) · [Android 适配与共享资源](shared/ai-core/) · [中英文纠错语料](tests/corpus/) · [三端安装包与校验值](dist/)

</details>

---

## 开源致谢与许可证

橘脑一颗站在很多优秀开源项目的肩膀上，特别感谢 Rime、同文（Trime）、小狼毫（Weasel）、万象拼音、雾凇拼音以及所有上游依赖的作者和维护者。

<details>
<summary><strong>展开查看：第三方组件与许可证清单</strong></summary>

| 项目 | 在橘脑一颗中的作用 | 许可证与本地说明 |
| --- | --- | --- |
| [Rime / librime](https://github.com/rime/librime) | 三端离线输入引擎 | BSD-3-Clause · [LICENSE](android/app/src/main/jni/librime/LICENSE) |
| [同文 / Trime](https://github.com/osfans/trime) | Android 输入法前端与基础 | GPL-3.0-or-later · 保留原始源码署名 · [LICENSE](LICENSE) |
| [小狼毫 / Weasel](https://github.com/rime/weasel) | Windows TSF 前端与服务 | GPL-3.0-or-later · [LICENSE](windows/native/LICENSE.txt) · 上游快照 `f96ed24a8a535961b6ffc7160d98851a69cee4f8` |
| [万象拼音 / Wanxiang](https://github.com/amzxyz/rime-wanxiang) · [语法模型](https://github.com/amzxyz/rime-wanxiang-data) | 内置字词表与全拼规则、可下载的本地语法模型 | CC BY 4.0 · [完整许可](shared/ai-core/src/main/resources/rime/wanxiang-CC-BY-4.0.txt) · [接入说明](docs/rime/wanxiang-updates.md) |
| [雾凇拼音 / Rime Ice](https://github.com/iDvel/rime-ice) | 简体拼音词库与方案规则 | GPL-3.0-only（上游声明）· [LICENSE](android/app/src/main/assets/shared/licenses/rime-ice/LICENSE.txt) · [来源与快照](android/app/src/main/assets/shared/licenses/rime-ice/NOTICE.txt) |
| [OpenCC](https://github.com/BYVoid/OpenCC) | 简繁转换 | Apache-2.0 · [LICENSE](android/app/src/main/jni/OpenCC/LICENSE) |
| [Boost](https://www.boost.org/) | 原生 C++ 依赖 | BSL-1.0 · [LICENSE](windows/licenses/Boost-BSL-1.0.txt) |
| [Kotlin](https://github.com/JetBrains/kotlin) / Coroutines / Serialization | Android 界面、异步任务与配置 | Apache-2.0 · [共享模块依赖](shared/ai-core/build.gradle.kts) |
| [nlohmann/json](https://github.com/nlohmann/json) | C++ 协议解析 | MIT · [LICENSE](shared/native-core/third_party/nlohmann/LICENSE.MIT) |
| [OkHttp](https://github.com/square/okhttp) / [Okio](https://github.com/square/okio) | Android HTTPS 与 I/O | Apache-2.0 · [组件说明](windows/THIRD-PARTY.md) |
| [miniz 3.0.2](https://github.com/richgel999/miniz/tree/3.0.2) | Windows 词库 ZIP 解压 | MIT · [License](windows/app/third_party/miniz/LICENSE) |

雾凇内置词表来自官方 `nightly` 的 `cn_dicts.zip`（SHA-256 `2e682bf965577b113eebf69ab6f5a936d16e8b4a9ca2117e212ad34361cbc453`），各文件头保留原始署名，接入与修改范围见 [NOTICE](android/app/src/main/assets/shared/licenses/rime-ice/NOTICE.txt)。其余依赖见 [Windows 组件说明](windows/THIRD-PARTY.md)、[Android 依赖](gradle/libs.versions.toml) 与 [iOS 第三方声明](ios/ThirdPartyNotices.md)。

</details>

- **许可证**：橘脑一颗（OrangeCell）原创代码与文档采用 **GPL-3.0-or-later**（允许使用、修改、商用和分发；对外分发受 GPL 覆盖的版本时须提供对应源码并保留声明）。第三方组件沿用各自许可证，其中雾凇词库为 **GPL-3.0-only**。详见 [LICENSE](LICENSE) 与 [授权范围说明](LICENSE-NOTICE.md)。
- **更名说明**：本项目原名 Zephyr Input（微风输入法）。

---

## English

**OrangeCell (OneOrangeBraincell)** is a cross-platform Chinese pinyin keyboard for **Windows, Android, and iOS**, built on **Rime** with optional **online LLM assistance**.

I built it for my own daily typing—fast offline pinyin, clear privacy boundaries, and forgiveness for clumsy fingers. It is still a **prototype**, so feel free to try it out and open an issue if something breaks.

### Highlights

- **Fully usable offline**: Powered by **librime** with both **Wanxiang** (default) and **Rime Ice** dictionaries bundled out of the box, independently updatable from GitHub. You can also download the optional **Wanxiang grammar model** (~407 MB, a local n-gram model—not a local LLM) for better sentence ranking without internet or API costs.
- **Clumsy-finger friendly (Online AI)**: Bring your own API key (**OpenAI, OpenRouter, or Google Gemini**) to fix missing/repeated/swapped letters, nearby-key typos, unsegmented long pinyin, and mixed Chinese–English input.
- **Built-in typing assistant & kaomoji**: Get a correction plus an optional brief answer, translation, continuation, or term directly in the candidate bar—or request 5 context-aware kaomoji/emoji with one shortcut (`F8` / `Shift+F8` on Windows; sparkle / smiley keys on mobile).
- **Clear privacy**: Cloud AI is **off by default** and runs on your chosen remote API provider (not locally). When enabled, only your current input and optional surrounding context (default 50 chars before, 0 after) are sent; password and sensitive fields never trigger automatic requests. API keys are encrypted on your device. See [PRIVACY.md](PRIVACY.md).

### Quickstart

1. **Windows (10/11 x64; experimental ARM64)**: Run [Setup](dist/OrangeCell-Windows-1.14.4-Setup-x86-arm64.exe) (if SmartScreen warns because it is unsigned, click **More info → Run anyway**), switch to **橘脑一颗**, and open settings from the Start menu.
2. **Android (6.0+, ARM64)**: Install the [APK](dist/OrangeCell-1.12.5-arm64-v8a-demo.apk), grant storage access, enable the keyboard, and wait for initial dictionary deployment.
3. **iPhone (iOS 17+)**: Sideload the [IPA](dist/OrangeCell-iOS-0.3.41.ipa) (see [iloader](https://iloader.app/); no App Store release planned). Offline pinyin works immediately; enabling cloud AI also requires granting the keyboard **Full Access**.
4. **Online AI (optional)**: Add your API key and model under a **Policy**, pick an **Automatic AI** mode (off / correction only / assistant + correction), and save. Start with a fast, inexpensive model to keep latency and token costs low.

### License & Credits

Original code and docs are licensed under **GPL-3.0-or-later** ([LICENSE](LICENSE), [LICENSE-NOTICE.md](LICENSE-NOTICE.md)). Built on [Rime / librime](https://github.com/rime/librime), [Trime](https://github.com/osfans/trime), [Weasel](https://github.com/rime/weasel), [Wanxiang](https://github.com/amzxyz/rime-wanxiang) (CC BY 4.0), and [Rime Ice](https://github.com/iDvel/rime-ice) (GPL-3.0-only). Formerly known as *Zephyr Input*.
