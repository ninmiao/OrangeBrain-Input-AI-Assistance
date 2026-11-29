# iPhone 键盘体验对照

2026-11-29。竞品行为取自各厂商的 iPhone 使用说明及商店介绍。OrangeCell 一栏依据 `ios` 分支代码。模拟器覆盖的场景与需要实机判断的手感分开记录在下方。

| 输入场景 | iPhone 用户熟悉的操作 | OrangeCell 的处理 |
| --- | --- | --- |
| 临时让出屏幕 | SwiftKey 的向下滑动收起只在 Android 提供。iOS 键盘扩展可以主动调用系统的 `dismissKeyboard()`。[微软说明](https://support.microsoft.com/en-us/swiftkey-keyboard/how-do-i-hide-or-minimize-my-microsoft-swiftkey-keyboard) · [Apple API](https://developer.apple.com/documentation/uikit/uiinputviewcontroller/dismisskeyboard%28%29) | 键区左缘右滑、右缘左滑，或点右上方收起键。点回原输入框可继续。设置中可关闭侧滑，留下按钮。 |
| 调整光标 | Apple 键盘长按空格进入触控板，Gboard 允许横滑空格。搜狗提供整板横滑移光标，并说明它会和滑行输入互斥。[Apple](https://support.apple.com/zh-cn/guide/iphone/iph3c50f96e/ios) · [Gboard](https://support.google.com/gboard/answer/2842292?co=GENIE.Platform%3DiOS&hl=en) · [搜狗](https://apps.apple.com/cn/app/id917670924) | 长按空格后左右移光标，候选栏横滑浏览。收起手势只从两侧约 30 pt 的键区开始，避开空格、候选和删除键。 |
| 数字与符号 | 搜狗允许在字母上向上划出数字、符号。Gboard 长按可访问更多字符。[搜狗](https://apps.apple.com/cn/app/id917670924) · [Gboard](https://support.google.com/gboard/answer/2842292?co=GENIE.Platform%3DiOS&hl=en) | 可选常驻数字行。字母、数字和符号面板共享相同的行数及底栏位置。快速输入重音字母和次要符号仍值得补。 |
| 大屏单手输入 | 搜狗提供单手键盘。固定全宽时，拇指较难够到对侧的删除、换行和候选。[搜狗](https://apps.apple.com/cn/app/id917670924) | 已能调整高度。建议下一步增加靠左、靠右和一键恢复全宽，先覆盖小屏和大屏 iPhone。 |
| 本地输入与 AI | 微信输入法把拼写、问 AI 与剪贴板、常用语、手写找字分开，并提供多种键盘布局。[微信输入法](https://apps.apple.com/cn/app/id1618175312) | 本地 Rime 候选和在线 AI 候选各有入口。频繁遮挡正文时，折叠空闲 AI 栏比继续缩小字母键更有价值。剪贴板历史、固定常用语、中文九宫格可作为后续独立选项。 |
| 非拼音输入 | 搜狗支持笔画和手写，Gboard 的滑行输入依语种提供。[搜狗](https://apps.apple.com/cn/app/id917670924) · [Gboard](https://support.google.com/gboard/answer/2811346?co=GENIE.Platform%3DiOS&hl=en) | 目前主输入路径是全键盘拼音和英文。九宫格需要自己的按键映射、消歧和候选测试。连续划词还要定义它与侧滑收起的优先级。 |

## Android 设置对照

| 项目 | iPhone 操作 |
| --- | --- |
| 开始输入 | 主应用首页进入 AI 云端候选、键盘与按键反馈、词库与输入方案或一键测速。第三方键盘仍需在 iOS 系统设置中启用。 |
| 模型与参数 | 在单个 Policy 中更新模型列表与可发现的推理参数、选择或手输模型、更新 OpenRouter 供应商，检查当前请求参数。OpenAI 模型列表没有逐模型思考档位，使用项目的能力表及可导入的模型目录。 |
| 网络测速 | 选择已有的 1–5 个 Policy，设置中文或英文样例和前后文，可停止并分别查看结果。 |
| 离线数据 | IPA 附带万象、雾凇编译词表。可分别下载更新、校验并部署词表。可选下载万象 LTS 语法模型，只对万象生效。这三个下载均从项目上游 GitHub 取得，独立于在线 AI 的 API Key。 |
| 外观与反馈 | 数字行、键盘高度、明暗外观、按键音、震动、字符弹出及侧滑收起均可设置。候选栏功能键可选择，收起键固定可达。 |
| 完全访问 | 键盘在无完全访问时使用内置默认词表。共享设置和下载后的资源需要键盘可访问 App Group。在线 AI 还需要启用对应模式、同意发送并配置 API。 |

## 当前验证

0.3.29 的 iPhone 模拟器通过 25 个逻辑测试和 4 个界面用例，覆盖实际扩展拼音选词上屏、边缘收起、拼音数字混输、英文输入回显和面板切换。离线更新用例用压缩词表生成新候选，并验证损坏包不会替换已激活词库。另已从上游下载并核验万象 v18.2.1、雾凇 nightly、万象 LTS 的实际发布文件。语法模型启用后的实体 iPhone 内存以及长时间输入手感仍待实机验证。[CI #29](https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/actions/runs/46237746705)

## 下轮优先级与验收

1. **优先实机测侧滑误触和键盘占高。** 在聊天输入框和多行编辑器分别输入一半拼音，收起去读上文，再返回原字段。候选横滑、拖空格、快速敲两侧按键、跨字段及隐私字段都要单独测。模拟器可证实键盘关闭，单手边缘触发的舒适度和震感要在 iPhone 上判断。
2. **按需压缩候选区。** 空闲且没有 AI 内容时减少占高；收到第一条 AI 候选时保持字母区和底栏稳定。用小屏、横屏、大字号各检查一次。
3. **单手布局、常用符号、常用语。** 这三项能直接减少换手和切页。九宫格、滑行和手写涉及新的输入引擎或映射，建议分别设计与测试。
