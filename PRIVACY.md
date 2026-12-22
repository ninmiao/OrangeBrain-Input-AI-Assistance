# OrangeCell 隐私说明 / Privacy

本地 Rime 输入不发送输入内容。万象、雾凇和已下载的万象语法模型都在设备上运行。点击词表或模型更新时，客户端连接对应项目的 GitHub 下载地址。

云端 AI 默认关闭。开启后，当前输入和已启用的前后文发送到所选 Policy 的 API 地址。上下文功能默认开启，前 50 / 后 0 个 Unicode 字符，可单独关闭或改为 0–500。请求不会接续先前的 API 会话；服务商对请求的保存与计费遵循其政策。密码和被平台标记为敏感的输入字段不自动请求 AI。

iOS 根据输入框属性判断隐私。普通聊天中出现数字、英文或型号不会触发隐私模式。带发送键的姓名电话混合框默认只允许手动请求。在「键盘与按键反馈 → 隐私」中开启「强制关闭自动隐私判断」后，这类混合框沿用普通聊天的 AI 设置，数字、电话和小数键盘允许手动请求 AI，仍不自动发送，也不保存输入草稿。键盘「⋯ → AI 设置」中的临时选项仅在本次打开键盘期间生效。安全输入框以及明确标记为密码、验证码或银行卡的字段始终阻止 AI。

「自定义模型」会从您的选择中学习，默认关闭。第一次打开设置时会介绍这项功能，您选「打开」之后才开始：选了纠错候选或 AI 纠错结果后，在本机记住这个词、您常按错的键，以及这串字母对应的文字。这些内容不上传，也不发给 AI。密码、验证码和要求不做个性化学习的输入框不学习。上屏后马上删掉，就不会记住。在设置的「自定义模型」中可以随时关闭或清空。关闭后不再记录，也不使用已经记住的内容，不再自动备份；已有的内容和备份文件会保留。词库自带的常用词排序不受这个开关影响，同样只存在本机。

备份文件存放在您自己的设备上，默认用您设置的密码加密。里面有自学习词库和学到的习惯，不含 API Key。选择不加密时，拿到文件的人都能看到您常打的词。密码经系统的安全存储保存在本机，供自动备份使用，忘记后无法找回。iOS 上，键盘只在您要求备份、恢复或清空时，以及每周自动备份时，把数据放进本应用的共享区，主应用取走后即删除。每周自动备份的数据会留到您下次打开主应用。

Key 保存在 Android Keystore 保护的凭据或 Windows DPAPI 加密文件中，不随安装包发布。诊断不记录输入正文、前后文、完整响应或 Key。测速会发送界面中的人工样例及按设置截取的样例上下文。

剪贴板在用户打开相应入口时读取；标记为敏感的剪贴板不加入历史。词库与设置存储在本机。系统语音输入按所选系统语音服务的规则工作。

Offline Rime typing, dictionaries and the downloaded grammar model run on your device. Explicit data updates connect to the upstream GitHub releases.

Cloud AI is off by default. When enabled, it sends current input and enabled surrounding context to the policy's API endpoint. Context defaults to 50 Unicode characters before and 0 after; it can be disabled or set to 0–500 independently. Requests do not chain previous API conversations. Provider retention and billing policies still apply. Password and platform-marked sensitive fields do not trigger automatic AI requests.

The custom model (自定义模型) learns from your choices and is off by default. The settings introduce it once, and it starts only after you turn it on. After you pick a correction or an AI correction, it remembers that word, the keys you tend to miss, and what those letters stood for. This stays on the device and is never uploaded or sent to AI. Password, verification code and no-personalized-learning fields are excluded. Deleting the text right away takes the lesson back. You can turn it off or clear it at any time under 自定义模型 in the settings. While it is off, nothing is recorded, nothing recorded is used and no automatic backup is made; existing data and backup files stay. The dictionary's own ordering of frequent words does not depend on this switch and also stays on the device.

Backups are files on your own device, encrypted with your password by default. They hold your learned words and habits, never API keys. An unencrypted backup is readable by anyone who has the file. The password is kept in the system's secure storage for automatic backups and cannot be recovered. On iOS the keyboard places this data in the app's shared container only for a backup, restore or clear you asked for and for the weekly backup. The app removes it once collected; a weekly copy waits there until you next open the app.

Keys are encrypted using Android Keystore-backed credentials or Windows DPAPI. Diagnostics exclude input, context, response bodies and keys. Benchmarks send synthetic sample text and its enabled context. Clipboard access follows the user-opened clipboard feature; sensitive clips are excluded from history.

On iOS, field attributes determine privacy. Mixed name and phone fields with a Send key allow manual requests by default. Disabling automatic privacy detection applies your chat settings to these mixed fields and lets you request AI manually on number, phone and decimal pads. Automatic requests and draft recovery remain disabled on those pads. The keyboard menu override lasts for the current session. Secure fields and fields explicitly marked as passwords, verification codes or payment card details always block AI.

Updated 2026-12-22. Upstream Trime copyright notices remain in source files.
