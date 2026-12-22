# 移动键盘误码率测试集

衡量手机键盘「按错了键，还能不能出对的字」。每条用例是一种在手机上打一句话的方式：打对了、按错了某一种已知的键、或者模拟拇指带着散布误差把整句点一遍。用例送进 App 里真实的 librime（和键盘用的是同一份方案与词库），记录前几个候选，统计命中率。

它和 `tests/corpus/` 的分工：

| | `tests/corpus/` | `tests/typing-eval/`（本目录） |
| --- | --- | --- |
| 用途 | 评测云端 AI 纠错 | 评测手机上本地解码（Rime）和触控判定 |
| 内容 | 雾凇词库抽样的词，46 万条自动变体 | 357 条人工编写的词、短句、长句，加上 415 个单音节和 225 条句子片段，共 6239 条用例 |
| 错误模型 | 通用错键、邻键、漏输、重复、换位 | 手机上实际常见的：漏 -ng 的 n/g、漏翘舌 h、同排/上下排邻键、换位、连击、多按邻键、复合，以及按真实键位几何模拟的触控散布 |
| 在哪跑 | Windows 设置程序调用真实 API | Android 模拟器或真机（adb），不联网、不花钱 |

## 目录

| 文件 | 说明 |
| --- | --- |
| `phrases.txt` | 人工编写的参考文本，按类别分段。新增条目写在这里。 |
| `phrases.tsv` | 每条参考文本的编号、类别、拼音和核对状态。拼音由万象词库推导，多音字逐条人工核对后 `review` 记为 `ok`。 |
| `fragments.tsv` | 单音节和句子片段，由 `--refresh-phrases` 从词库和 `phrases.tsv` 推导，不手改。 |
| `build.py` | 生成拼音和片段（`--refresh-phrases`）、用例（默认）。只用标准库，结果确定、可复现。 |
| `run_android.py` | 在模拟器或真机上运行解码层、触控层评测，生成报告。 |
| `test_typing_eval.py` | 生成器的单元测试。 |
| 生成物 | `tests/corpus/generated/typing-eval-v3/`（目录带用例格式版本，旧版 `typing-eval/` 原样保留）：`cases.jsonl`、`manifest.json`、`runs/`（每次评测的 JSON 与 Markdown 报告）。不进 Git，清理时保留。 |

App 一侧只有一个评测入口：`android/.../eval/TypingEvalReceiver.kt`（见「安全」）。

## 测试集

### 参考文本（357 条）

| 类别 | 条数 | 内容 |
| --- | --- | --- |
| `word2` | 60 | 高频二字词：我们、时间、手机、外卖、快递…… |
| `word34` | 40 | 三四字词和成语：不好意思、一路平安、守株待兔…… |
| `chat` | 72 | 日常聊天短句：我要吃火锅、我在地铁上、帮我带杯咖啡…… |
| `long` | 30 | 11～25 字的长句：会议通知、出行安排、点餐评价…… |
| `tech` | 30 | 科技与产品词：输入法、触控屏、蓝牙耳机、验证码…… |
| `place` | 25 | 地名与专名：北京、重庆、长沙、珠穆朗玛峰…… |
| `nasal` | 28 | 前后鼻音集中的词（-n / -ng 最容易漏键）：空调、上床、光明、风景…… |
| `retroflex` | 28 | 翘舌音集中的词（zh/ch/sh 最容易漏 h）：知识、出差、手术、创造…… |
| `vowel` | 20 | 复韵母和 ü：旅游、女儿、缺点、越来越、窗外…… |
| `colloquial` | 20 | 口语和网络用语：哈哈哈、真的假的、笑死我了…… |
| `report` | 4 | 用户反馈的真实误触：触控屏上、我在触控屏上打字…… |

各类别里重复的词只保留第一次出现（长城、声音、城市、深圳）。少数短输入不加分隔符本来就有歧义，例如 `xian`（西安 / 先）、`pingan`（平安 / 品感），保留它们，因为用户就是这样打的；报告里它们会排在未命中例子里，解读时要知道。

### 单音节和句子片段（640 条）

用户很少一口气打完整句再选词，中间会停在单字和半句上。这两类只看「打对了，首选有没有被纠错顶掉」和常速误触，2026-12-21 加入，原因见 `BASELINE.md`。

| 类别 | 条数 | 内容 | 错误类型 |
| --- | --- | --- | --- |
| `char` | 415 | 每个合法音节一条。期望是这个音节最常用的 30 个同音字中的任意一个，首选变成词就算错（`shou` → 死后）。 | `clean` |
| `fragment` | 225 | 从 `chat`、`long`、`report` 的句子里按词切出的 2～6 字片段（一个房间、下午开会），每句最多 3 条，拼音沿用原句已核对的读音，划分也跟随原句。 | `clean`、`touch_normal` 各一条 |

片段的用例排在最后，前 5374 条和第 2 版逐字节相同，可以直接和旧结果比较。

### 拼音怎么来

`build.py --refresh-phrases` 用随 App 打包的万象词库（`orangecell_wanxiang_d_…_data/dicts` 的 zi、jichu、diming、mingren、duoyin）给每条文本切词：先求词数最少，再求词频对数和最大；声调去掉，ü 写作 v。一个单字落单、且第二读音也常见时，标记为 `check` 等人工核对。核对后把 `review` 改成 `ok`；`build.py` 拒绝在还有 `check` 的情况下生成用例。已核对的行再次刷新时保持不变。

当前 357 条都已逐条核对（多音字：觉得 jue de、银行 yin hang、便宜 pian yi、开心地 de、一会儿 yi hui er、重庆 chong、长沙 chang、处长 chu zhang 等）。

### 错误类型

每条参考文本生成一条干净输入，加上每种适用的单一错误各一条（位置由文本的哈希值决定，可复现），再加三档触控模拟各两次采样。

| 错误类型 | 定义 | 例（干净 → 输入） | 为什么测 |
| --- | --- | --- | --- |
| `clean` | 原样 | `shangchuang` | 基线：打对了首选是不是它 |
| `drop_ng_n` | 某个 -ng 音节漏掉 n | `kong` → `kog` | 用户反馈最多的漏键；底排右侧的 n |
| `drop_ng_g` | 某个 -ng 音节漏掉 g | `kong` → `kon` | 同上，另一种漏法 |
| `drop_n` | 某个 -n 音节漏掉 n | `fan` → `fa` | 漏完往往还是合法音节，最难救 |
| `drop_h` | zh/ch/sh 漏掉 h | `shang` → `sang` | 翘舌音漏键 |
| `drop_any` | 任意位置漏一个键（首字母除外） | `women` → `wmen` | 一般漏键 |
| `sub_row` | 换成同一排左右相邻的键 | `m` → `n` | librime「邻键纠错」覆盖的范围 |
| `sub_vertical` | 换成上下排相邻的键 | `m` → `k` | librime 邻键纠错不覆盖 |
| `transpose` | 两个相邻字母换位 | `rengong` → `rengogn` | 双拇指交替时常见；万象方案已有部分换位规则 |
| `double` | 某个键连按两次 | `nihao` → `nihaoo` | 手抖连击 |
| `insert_neighbor` | 多按到一个同排邻键 | `pengyou` → `pebngyou` | 一次点到两个键 |
| `compound` | 漏一个键 + 一个同排邻键 | | 长句里常见的两处错误 |
| `touch_careful` / `touch_normal` / `touch_hurried` | 按键位几何模拟拇指点击（见下） | | 自然分布的错误，可能 0 处、1 处或多处 |

每条用例都带编辑操作 `ops`（`delete` / `replace` / `insert` / `swap` / `lose`，位置对应干净输入），可以重放核对；单元测试会逐条重放。

### 触控模拟

键位按两端字母面板建模，以「一个键宽加缝隙」为 1：第一排 q～p，第二排 a～l 缩进半个键，第三排左边 Shift、右边删除，中间 z～m；最下排 123、中/EN、空格、回车。键宽 0.86、键高 1.05、行距 1.45（手机上键比宽高）。

每个字母的落点取键中心加二维高斯散布：横向标准差 σ，纵向 1.2σ。落点归属和两端键盘的实际规则一致：落在键上就是那个键，落在缝里或边缘就归边缘距离最近的键。落到 Shift、删除、空格等功能键上记为「这个字母丢了」（操作 `lose`）。

| 档位 | σ（键宽） | 实测每键出错率 |
| --- | --- | --- |
| `touch_careful` | 0.20 | 1.5% |
| `touch_normal` | 0.28 | 9.2% |
| `touch_hurried` | 0.36 | 21.5% |

`touch_normal` 接近文献里手机键盘未经解码的逐键错误率（8%～9%）。实测值写在 `manifest.json` 里，改了几何或档位要看这个数是否还合理。

### 规模与划分

当前 6239 条用例：clean 997（其中单音节 415、片段 225）、drop_ng_n 185、drop_ng_g 185、drop_n 187、drop_h 168、drop_any 357、sub_row 357、sub_vertical 357、transpose 357、double 357、insert_neighbor 357、compound 329、touch_careful 464、touch_normal 879（其中片段 225）、touch_hurried 703。同一条参考文本的所有用例属于同一个划分（约 30% `dev`、70% `test`），调参只看 `dev`，结论看 `test`，避免拿测试集调参。

## 生成

```bash
python tests/typing-eval/build.py --refresh-phrases   # 改了 phrases.txt 之后：推导新条目的拼音
# 打开 phrases.tsv，核对 review=check 的行，改对拼音后把 review 改成 ok
python tests/typing-eval/build.py                     # 生成 tests/corpus/generated/typing-eval-v3/cases.jsonl
python tests/typing-eval/build.py --output 新目录      # 已有生成物时另存；明确要覆盖才加 --overwrite
python -m unittest discover -s tests/typing-eval -p test_typing_eval.py
```

用例文件的每一行：

```json
{"id":"word2-001-03","family":"d947fe3762199a35","split":"test","category":"word2","error":"sub_row",
 "input":"wonen","clean_input":"women","syllables":["wo","men"],"expected":["我们"],
 "ops":[["replace",2,"m","n"]],"reviewed":true}
```

## 在 Android 模拟器上运行

### 一次性准备

1. 模拟器：仓库本地的 AVD `RimeAI_Test`（Android 35，google_apis，x86_64）。无界面启动：

   ```powershell
   $env:ANDROID_HOME = ".tools\android-sdk"; $env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
   & "$env:ANDROID_HOME\emulator\emulator.exe" -avd RimeAI_Test -no-window -no-audio -no-boot-anim -no-snapshot-save
   ```

   等 `adb shell getprop sys.boot_completed` 返回 1。其它 AVD 也可以，ABI 要和下面装的 APK 对上。

2. 安装 x86_64 的 APK（`:app:assembleDemo` 会同时产出各个 ABI），选为输入法：

   ```bash
   adb install -r android/app/build/outputs/apk/demo/OrangeCell-<版本>-x86_64-demo.apk
   adb shell ime enable io.github.ninmiao.orangecell.demo/com.osfans.trime.ime.core.TrimeInputMethodService
   adb shell ime set    io.github.ninmiao.orangecell.demo/com.osfans.trime.ime.core.TrimeInputMethodService
   adb shell appops set io.github.ninmiao.orangecell.demo MANAGE_EXTERNAL_STORAGE allow          # 全新安装时必须，否则停在引导页
   adb shell pm grant io.github.ninmiao.orangecell.demo android.permission.POST_NOTIFICATIONS
   adb shell monkey -p io.github.ninmiao.orangecell.demo -c android.intent.category.LAUNCHER 1   # 首次打开，完成部署
   ```

   全新安装时，等 `/sdcard/OrangeCell/user.yaml` 出现再开始评测。第一次打开应用会介绍「自定义模型」，评测用不到，选「暂不打开」即可。存储权限没给，Rime 不会启动，评测会一直停在 0 条直到超时。

3. 打开飞行模式：`adb shell cmd connectivity airplane-mode enable`。触控层会在真实输入框里打字，如果 AI 已开启并授权，断网才能保证不发出 AI 请求。解码层不经过 AI。

`run_android.py` 自己找 adb（`ADB` 环境变量 → `.tools/android-sdk/platform-tools/` → PATH）。多台设备时用 `--serial`。

### 解码层（推荐先跑）

```bash
python tests/typing-eval/run_android.py decoder                    # 全部 6239 条，用当前设置
python tests/typing-eval/run_android.py decoder --serial <设备> --shard 1/2         # 两台模拟器各跑一半，另一台用 2/2
python tests/typing-eval/run_android.py decoder --errors touch_normal --no-taps    # 触控用例只送字母，不送落点
python tests/typing-eval/run_android.py decoder --correction both  # 邻键纠错开、关各跑一遍并出对比表
python tests/typing-eval/run_android.py decoder --split dev --errors drop_ng_n,drop_ng_g --limit 200
```

改了纠错、方案或词库后跑全量，不要只跑某几个类别：1.12.13 当时只测了短词，单字被纠错词顶掉的问题因此没有发现。报告里「打对的输入，按内容类别」一节应当不低于上一版。

做了什么：

1. 把选中的用例（只有编号和输入串）推到 `/sdcard/Android/data/<包名>/files/eval/cases.jsonl`。
2. `am broadcast` 让 `TypingEvalReceiver` 执行 `run`：给了 `--correction` 就先写入或删除 `orangecell_options.yaml` 并重新部署（和设置页的开关是同一段代码），然后在一个独立的 Rime 会话里逐条清空、送入字母、取前 K 个候选、记录耗时。触控用例还会送入每个字母的模拟落点，和键盘传给纠错的数据相同。只取候选不上屏，并且关掉个性化学习，所以词库和个人数据不会改变，也不影响结果。
3. 拉回结果，和期望文本比对，写报告。`--correction both` 跑完会把设置恢复为开启。

全部 6239 条在 x86_64 模拟器上一遍约 16 分钟（2026-12-21 实测，大部分时间花在 `long` 长句上），切换纠错开关时多一次部署（几秒到几十秒）。有多台模拟器时用 `--serial` 和 `--shard i/n` 分开跑，几份结果合起来就是全量。

### 触控层

```bash
python tests/typing-eval/run_android.py touch --open-field --phrases 40 --levels touch_normal
python tests/typing-eval/run_android.py touch --phrases 0 --levels touch_careful,touch_normal,touch_hurried
```

做了什么：

1. `--open-field` 打开「通讯录 → 新建联系人」并点第一个输入框，让键盘弹出；也可以自己先打开任意输入框，不加这个参数。
2. `geometry`：读取屏幕上字母面板每个键的实际像素位置，用第一排相邻键中心距的中位数作为键宽。
3. 每条短语：按同样的高斯模型（σ 乘以实际键宽）为每个字母算一个落点，用一次 `adb shell input tap …; input tap …` 依次点下去；然后 `read` 取回 Rime 的原始输入（触控实际产生的字母）和前 K 个候选，并清空输入。
4. 报告除了命中率，还给出实测每键出错率、触控没出错和出过错的短语各自的首选命中率，可以把「点错了」和「解码救不回来」分开看。

每条短语约 3～6 秒（主要花在 `input tap` 上），40 条一档约 3 分钟。

### 对比与重出报告

```bash
python tests/typing-eval/run_android.py report runs/A.json runs/B.json   # 两次同用例的结果并排
```

### 真机

同样的命令，手机打开 USB 调试并连接，用 `--serial` 指定。用 arm64 APK。真机上已有的用户词库会影响结果，要和模拟器结果比较时注意。

## 指标

| 指标 | 定义 |
| --- | --- |
| top1 / top3 / top5 命中 | 期望文本出现在前 1 / 3 / 5 个候选里的用例比例。top1 是「直接按空格就对了」，top3/top5 是「看一眼能点到」。 |
| 期望排名 | 期望文本在候选里的位置；`>5` 表示前 5 个里没有。 |
| 首选字错误率 CER | 首选和期望文本的编辑距离除以期望长度，看「错得多离谱」。 |
| 解码耗时 | 从送入第一个字母到取回候选，单位毫秒，给中位数和 p95。 |
| 每键出错率（触控层） | 实际产生的字母串和应打字母串的编辑距离之和 ÷ 应打字母数。 |

报告按错误类型、内容类别、音节数分组，另有一节只看打对的输入，列出首选未命中的例子（最多 40 条）。

## 解读与限制

- 期望文本只有一个。短输入或同音词可能有别的合理结果，长句的首选偶尔只差一个同音字，看 CER 和例子再下结论。
- 结果取决于设备上的用户词库。模拟器是干净的，真机会有学过的词。
- 模拟器上没装万象语法模型（要另外下载），真机开了语法模型，长句结果会更好。
- 只测本地解码，不含云端 AI。
- 触控模拟没有建模拇指的系统性偏移、打字节奏和左右手差异；触控层用真实点击，但点击仍是算出来的落点，不是人手。
- 第一排往上散布的点会落到数字行打出数字，和真实情况一样。
- 改了键盘高度或布局，触控层会自动用新几何；解码层的模拟用例需要重新生成才反映新几何。

## 安全

`TypingEvalReceiver` 要求 `android.permission.DUMP`。这个权限只有 adb shell 和系统有，普通 App 拿不到，所以只有连着的电脑能调用它。它只读写 App 自己的 `Android/data/<包名>/files/eval/`，只处理测试输入，不碰用户打的字，也不联网。

## 首轮结果

见同目录 `BASELINE.md`。
