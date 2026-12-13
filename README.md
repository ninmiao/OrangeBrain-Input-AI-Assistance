<p align="center"><img src="docs/images/orangecell-logo.png" alt="橘脑一颗的橘猫图标" width="96"></p>

# 橘脑一颗 OrangeCell

一款能离线打字的中文拼音输入法，支持 Windows、Android 和 iPhone。**装好就能用，不用注册，也不用配 AI。**

打字手快，把 `xiangyu` 敲成了 `xiagnyu`？先看看候选栏，里面可能就有你想打的「相遇」「项羽」或「镶玉」。选哪个由你决定，原来的拼音也可以接着改。

## 下载和安装

| 设备 | 下载安装包 | 装好后怎么用 |
| --- | --- | --- |
| Windows 10 / 11 | [Windows 1.14.7 · Setup](dist/OrangeCell-Windows-1.14.7-Setup-x86-arm64.exe) | 运行安装程序，按 `Win + 空格` 切到「橘脑一颗」。设置在开始菜单里。 |
| Android 6.0 及以上 | [手机用 ARM64 · 1.12.13](dist/OrangeCell-1.12.13-arm64-v8a-demo.apk) · [x86_64 模拟器用](dist/OrangeCell-1.12.13-x86_64-demo.apk) | 打开应用，按提示启用键盘，选为当前输入法，等词库准备好。 |
| iPhone | [iOS 0.3.66 · IPA](dist/OrangeCell-iOS-0.3.66.ipa) | 需要[侧载安装](docs/IOS_SIDELOAD.md)。在「设置 → 通用 → 键盘 → 键盘 → 添加新键盘」里添加橘脑一颗，打字时长按 🌐 切换。 |

点开安装包后，如果看到的是 GitHub 文件页，点右上角的下载按钮。Windows 安装包暂未签名，ARM 版 Windows 支持仍在试验中。[核对文件校验值](dist/SHA256SUMS)

## 先试着打一句

切到中文，输入 `nihao`。电脑上按空格选第一个词，或按数字选词。手机上直接点「你好」，没找到想要的词就展开候选栏。

- **切换中英文**　电脑上轻按一次 `Shift`，手机上点「中 / EN」。
- **换词库**　默认用万象，习惯雾凇也可以在词库设置里切换。两套都已内置，离线可用。

<details>
<summary>看看键盘长什么样</summary>

**Windows**

<img src="docs/images/windows-input.png" alt="Windows 候选窗口" width="600">

**Android**

<img src="docs/images/android-keyboard.png" alt="Android 键盘和功能菜单" width="680">

**iPhone**

<img src="docs/images/ios-keyboard.png" alt="iPhone 键盘和功能菜单" width="680">

</details>

## 想让 AI 帮忙改句子？

比如输入 `wo jintian you meeting`，可以让 AI 帮你整理成「我今天有 meeting」，或在英文模式下翻成「I have a meeting today」。

1. 在电脑上打开「方案」，Android 打开「AI 辅助」，iPhone 打开主应用里的「AI 云端候选」。
2. 选择 OpenAI、OpenRouter 或 Google Gemini，填入自己的 API 密钥，选好模型并启用云端 AI。iPhone 还需给键盘开启「允许完全访问」。
3. 只想偶尔用，就关掉自动请求。需要时在电脑上按 `F8`，手机上点 ✨。想边打边改，可以开启「仅纠错」。

**云端 AI 默认关闭。** 请求时，所选服务商会收到当前输入，默认还会收到光标前最多 50 个字。可以在设置里关闭前后文。服务商可能按用量收费。[查看隐私说明](PRIVACY.md)

<details>
<summary>English quick start</summary>

OrangeCell is an offline Chinese pinyin keyboard. Pick the Windows installer, the ARM64 APK for most Android phones, or the [iPhone sideloading guide](docs/IOS_SIDELOAD.md) above. Enable the keyboard, switch to Chinese and type `nihao`. Press Space or tap 你好.

Cloud AI is optional and off by default. To use it, save your own API key and model in a policy, then enable cloud AI. On iPhone, also enable Full Access. Press `F8` on Windows or tap ✨ on mobile. Requests include your input and, by default, up to 50 preceding characters. You can disable context. Provider fees may apply.

</details>

---

感谢 [Rime](https://github.com/rime/librime)、[同文](https://github.com/osfans/trime)、[小狼毫](https://github.com/rime/weasel)、[万象](https://github.com/amzxyz/rime-wanxiang) 和[雾凇](https://github.com/iDvel/rime-ice) 等开源项目。

[反馈问题](https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/issues) · [开发指南](docs/DEVELOPMENT.md) · [GPL-3.0-or-later](LICENSE) · [第三方许可与署名](LICENSE-NOTICE.md)
