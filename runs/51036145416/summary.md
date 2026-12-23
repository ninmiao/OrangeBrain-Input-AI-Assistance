# iOS CI — run 51036145416 (#82) — **failure**

- commit `88984beb2182272ecbce90b0cae2cedfc0874afc` on `main` (push)
- https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/actions/runs/51036145416

| job | conclusion | duration |
| --- | --- | --- |
| rime-data | success | 0m27s |
| core-linux | success | 2m47s |
| e2e | failure | 25m48s |
| memory-release | success | 5m48s |
| e2e-hosts | success | 16m52s |
| e2e-debug | success | 13m15s |
| build-test | success | 24m07s |
| ipa-device | success | 2m57s |
| e2e-ai | success | 23m29s |
| Simulator smoke | skipped | -1m59s |
| Publish tested IPA to dist | skipped | -1m59s |

**e2e** failed in step(s): End-to-end run (Release)

#### build-test (macos-26)
- toolchain: Xcode 26.6; Build version 17F113; swift-driver version: 1.148.6 Apple Swift version 6.3.3 (swiftlang-6.3.3.1.3 clang-2100.1.1.101)
- app unit tests (OrangeCellTests, simulator): 61 passed, 0 failed, 0 skipped of 61
- OCCore `swift test` on macOS: 124 tests, 0 failures
- UI tests `ui-embedded`: 19 tests, 0 failures
- unit-test observations (OCINFO lines):
  - `appgroup.source` = `nominalNoProfile container=/Users/runner/Library/Developer/CoreSimulator/Devices/61CAA0A4-26B7-44E3-B26F-5AFAB56BB201/data/Containers/Shared/AppGroup/9015F046-F8DA-4D09-9145-7E7C18F0A6CA`
  - `candidates.mingtian` = `明天|命题|明体|名|明|命`
  - `candidates.shijie` = `世界|时节|师姐|视界|食街|石阶`
  - `candidates.women` = `我们|我|握|沃|卧|窝`
  - `candidates.xiexie` = `谢谢|写写|歇歇|写些|斜斜|泄泻`
  - `candidates.zhongguo` = `中国|种过|重过|种果|中过|中果`
  - `comma.handled` = `true commit=， composing=false`
  - `data.builtWithLibrime` = `1.17.0 linked=1.17.0`
  - `f1.slowStart.inserted` = `你好 unhandled=0`
  - `learned.shijie.round1.picked` = `时节 order=时节|世界|师姐|视界`
  - `learned.shijie.round2.picked` = `世界 order=世界|时节|师姐|视界`
  - `learned.woyaochihuoguo.round1.picked` = `? order=火锅我要吃火锅|火锅|活过|火过`
  - `learned.woyaochihuoguo.round2.picked` = `? order=火锅我要吃火锅|火锅|活过|火过`
  - `learned.zhongguo.round1.picked` = `种过 order=种过|中国|重过|种果`
  - `learned.zhongguo.round2.picked` = `中国 order=中国|种过|重过|种果`
  - `learning.after` = `拟好|你好|你号|你|泥`
  - `learning.before` = `你好|你号|拟好|你|泥 learn=拟好`
  - `learning.orderAfterEachRound` = `拟好,你好,你号 | 拟好,你好,你号 | 拟好,你好,你号 | 拟好,你好,你号 | 拟好,你好,你号 | 拟好,你好,你号`
  - `learning.roundsToTop` = `1`
  - `learning.tapIndices` = `2,0,0,0,0,0`
  - `librime.missingRequired` = ``
  - `librime.modules.afterStart` = `default,core,dict,gears,levers,deployer,lua,octagram,grammar,predict,qjs`
  - `librime.modules.beforeStart` = `default,core,dict,gears,levers,deployer,lua,octagram,grammar,predict,qjs`
  - `librime.started` = `true`
  - `librime.version` = `1.17.0`
  - `lua.candidates` = `LUA-OK composing=true`
  - `lua.deployed` = `true`
  - `nihao.candidates` = `你好|不好|你是|你要|你还|拟邀|您好|记号`
  - `nihao.preedit` = `ni hao`
  - `oc_core.encode` = `["i": "nihao", "b": "previous"]`
  - `r1.contended.startSeconds` = `0.42`
  - `r1.openUserdbFiles.hidden` = `0`
  - `r1.openUserdbFiles.visible` = `4`
  - `test.footprintMB` = `44.8`
  - `woyaochihuoguo.candidates` = `我要吃火锅|我要吃|我要出|我掏出|我逃出`

Memory with the shipped dictionary (phys_footprint in MB, XCTest process, baseline included):

| stage | all | minimal |
| --- | --- | --- |
| 0-baseline | 22.8 | 22.8 |
| 1-engine-and-session | 23.3 | 23.1 |
| 2-first-sentence-typed | 23.5 | 23.3 |
| 3-committed | 24.1 | 23.9 |
| 4-five-more-phrases | 24.2 | 23.9 |
| 5-stopped | 23.6 | 23.7 |

- screenshots: `embedded-embedded-dark-1-zh-idle.png`, `embedded-embedded-dark-2-zh-candidates.png`, `embedded-embedded-dark-3-en.png`, `embedded-embedded-dark-4-123.png`, `embedded-embedded-dark-5-symbols.png`, `embedded-embedded-delete-hold.png`, `embedded-embedded-english-light.png`, `embedded-embedded-grid-light.png`, `embedded-embedded-landscape-1-zh-candidates.png`, `embedded-embedded-landscape-2-en.png`, `embedded-embedded-light-1-zh-idle.png`, `embedded-embedded-light-2-zh-candidates.png`, `embedded-embedded-light-3-en.png`, `embedded-embedded-light-4-123.png`, `embedded-embedded-light-5-symbols.png`, `embedded-embedded-nihao-light.png`, `embedded-embedded-number-row-light.png`, `embedded-embedded-numbers-light.png`, `embedded-embedded-sentence-light.png`, `embedded-readme-dark-tools.png`, `embedded-readme-dark-typing.png`, `embedded-readme-light-tools.png`, `embedded-readme-light-typing.png`

| step | result | time |
| --- | --- | --- |
| toolchain | ok | 10s |
| fetch-deps | ok | 9s |
| xcodegen-install | ok | 0s |
| xcodegen | ok | 0s |
| simulator-create | ok | 1s |
| build-sim | ok | 69s |
| unit-tests | ok | 123s |
| build-ui-tests | ok | 38s |
| uitests-embedded | ok | 757s |
| memory-debug-minimal | ok | 168s |
| memory-debug-all | ok | 151s |
| swift-test-macos | ok | 73s |


#### core-linux
- native-core C++ test (CMake, with the C API cases): 782 cases passed
- OCCore `swift test` on Linux: 101 tests, 0 failures

| step | result | time |
| --- | --- | --- |
| apt | ok | 24s |
| native-core-test | ok | 17s |
| swift-test-linux | ok | 24s |


#### e2e (macos-26)
- toolchain: Xcode 26.6; Build version 17F113; swift-driver version: 1.148.6 Apple Swift version 6.3.3 (swiftlang-6.3.3.1.3 clang-2100.1.1.101)
- UI tests `ui-fullaccess-off`: 1 tests, 0 failures
- UI tests `ui-fullaccess`: 1 tests, 0 failures
- UI tests `ui-learn`: 1 tests, 0 failures
- UI tests `ui-settings-fullaccess-off`: 1 tests, 0 failures
- UI tests `ui-settings-fullaccess`: 1 tests, 0 failures
- UI tests `ui-typing`: 1 tests, 1 failures

### Simulator end-to-end (Release, full)

| step | result |
| --- | --- |
| install | ok (app with keyboard extension, test host) |
| phase A: typing through the real keyboard extension (nihao, sentence, backspace, 中/EN) | **FAIL** (see ui-typing logs and screenshots) |
| keyboard report (A) | fullAccess=false userDataShared=false rimeRunning=true dictionary=wanxiang v18.1.13 |
| keyboard start-up after it appeared (A, simulator) | engine ready 92.06295013427734 ms, first candidates 11202.346920967102 ms, user dictionary learning |
| phase A: engine running inside the extension | PASS  |
| phase A: without Full Access the user dictionary is private | PASS (userDataShared=false) |
| keyboard process footprint after learned (Release, pid 10901) | 50.0 MB |
| no letter fell through to plain text in 中 mode (until learned) | PASS (unhandledLetters=0) |
| phase A: learn 种过 without Full Access | PASS  |
| Settings UI: Allow Full Access | PASS  |
| keyboard process footprint after fullaccess (Release, pid 30077) | 46.0 MB |
| no letter fell through to plain text in 中 mode (until fullaccess) | PASS (unhandledLetters=0) |
| app deployment while the keyboard runs | PASS (1s) |
| deploy stamp changed | PASS (before: none, after: 2026-12-22T10:58:00Z-4D8CC6AB) |
| kill keyboard process | killed pid 30077 |
| keyboard process footprint after restarted (Release, pid 35163) | 47.0 MB |
| no letter fell through to plain text in 中 mode (until restarted) | PASS (unhandledLetters=0) |
| phase B: with Full Access 种过 is still first, the app deploys, the keyboard restarts, 种过 is still first | PASS  |
| keyboard report (B) | fullAccess=true userDataShared=false rimeRunning=true deployStamp=2026-12-22T10:58:00Z-4D8CC6AB staging=set |
| phase B: the keyboard runs with Full Access | PASS  |
| phase B: the live user dictionary is the same private folder as without Full Access | PASS (userDataShared=false) |
| phase B: with Full Access the keyboard reads the app deployments from the App Group | PASS  |
| phase B: oc_core round trip inside the extension | PASS  |
| phase B: librime modules registered (lua, octagram, predict, qjs) | PASS  |
| phase B: Rime data stamp readable and built by the linked librime | PASS  |
| phase B: the extension sees the app probe file (App Group shared) | PASS  |
| phase B: encrypted-file key store readable across processes | PASS  |
| phase B: the user dictionary files are in the keyboard private folder | PASS  |
| phase B: no readable copy of the user dictionary in the App Group | PASS  |
| Settings UI: Full Access off again | PASS  |
| phase C: Full Access off again, 种过 is still first | PASS  |
| phase C: Full Access off and the same private user dictionary folder | PASS (fullAccess=false) |
| memory budget: the highest keyboard footprint of 3 samples <= 55 MB | PASS (highest 50 MB; after typing n/a MB) |
| failed checks | 1 |

- keyboard process footprint (`footprint`, MB): learned **50.0**, fullaccess **46.0**, restarted **47.0**
- keyboard report (A): librime `1.17.0`, full access `False`, engine running `True`, user dictionary shared `False` (`/Users/runner/Library/Developer/CoreSimulator/Devices/DAC98DD1-CDFD-4060-87BA-571D8B523649/data/Containers/Data/PluginKitPlugin/E4E0B0E6-85F8-4F56-9632-4CA2F17221DC/Library/Application Support/rime-user`), deploy stamp `None`, data `wanxiang v18.1.13` / schema `orangecell_wanxiang`, in-process phys_footprint 48.3 MB, start-up (after the keyboard appeared) engine ready 92.06295013427734 ms / first candidates 11202.346920967102 ms, user dictionary `learning`, user build `None`, letters through to plain text 0
  - key storage `keychain-default`: cross-process read `False` sample not found
  - key storage `encrypted-file`: cross-process read `True` 
- keyboard report (A2): librime `1.17.0`, full access `False`, engine running `True`, user dictionary shared `False` (`/Users/runner/Library/Developer/CoreSimulator/Devices/DAC98DD1-CDFD-4060-87BA-571D8B523649/data/Containers/Data/PluginKitPlugin/E4E0B0E6-85F8-4F56-9632-4CA2F17221DC/Library/Application Support/rime-user`), deploy stamp `None`, data `wanxiang v18.1.13` / schema `orangecell_wanxiang`, in-process phys_footprint 49.8 MB, start-up (after the keyboard appeared) engine ready 74.64897632598877 ms / first candidates 9000.614047050476 ms, user dictionary `learning`, user build `None`, letters through to plain text 0
  - key storage `keychain-default`: cross-process read `False` sample not found
  - key storage `encrypted-file`: cross-process read `True` 
- keyboard report (B): librime `1.17.0`, full access `True`, engine running `True`, user dictionary shared `False` (`/Users/runner/Library/Developer/CoreSimulator/Devices/DAC98DD1-CDFD-4060-87BA-571D8B523649/data/Containers/Data/PluginKitPlugin/E4E0B0E6-85F8-4F56-9632-4CA2F17221DC/Library/Application Support/rime-user`), deploy stamp `2026-12-22T10:58:00Z-4D8CC6AB`, data `wanxiang v18.1.13` / schema `orangecell_wanxiang`, in-process phys_footprint 47 MB, start-up (after the keyboard appeared) engine ready 68.50802898406982 ms / first candidates 7122.101068496704 ms, user dictionary `learning`, user build `valid`, letters through to plain text 0
  - key storage `keychain-default`: cross-process read `False` sample not found
  - key storage `encrypted-file`: cross-process read `True` 
- keyboard report (C): librime `1.17.0`, full access `False`, engine running `True`, user dictionary shared `False` (`/Users/runner/Library/Developer/CoreSimulator/Devices/DAC98DD1-CDFD-4060-87BA-571D8B523649/data/Containers/Data/PluginKitPlugin/E4E0B0E6-85F8-4F56-9632-4CA2F17221DC/Library/Application Support/rime-user`), deploy stamp `2026-12-22T10:58:00Z-4D8CC6AB`, data `wanxiang v18.1.13` / schema `orangecell_wanxiang`, in-process phys_footprint 45.9 MB, start-up (after the keyboard appeared) engine ready 144.46306228637695 ms / first candidates 8194.905042648315 ms, user dictionary `learning`, user build `None`, letters through to plain text 0
  - key storage `keychain-default`: cross-process read `False` sample not found
  - key storage `encrypted-file`: cross-process read `True` 
- screenshots: `e2e-00-springboard.png`, `e2e-app-diagnostics.png`, `e2e-app-first-launch.png`, `e2e-app-home.png`, `e2e-app-learning.png`, `e2e-app-licenses.png`, `fullaccess-off-system-learned-candidates.png`, `fullaccess-system-learn-3-after-deploy.png`, `fullaccess-system-learned-candidates.png`, `fullaccess-system-restart-1-keyboard.png`, `fullaccess-system-restart-2-candidates.png`, `learn-system-learn-1-before.png`, `learn-system-learn-2-learned.png`, `settings-fullaccess-off-settings-01-launch.png`, `settings-fullaccess-off-settings-02-keyboard-page.png`, `settings-fullaccess-off-settings-03-keyboards-list.png`, `settings-fullaccess-off-settings-04-our-keyboard-page.png`, `settings-fullaccess-off-settings-05-full-access-off.png`, `settings-fullaccess-off-settings-06-full-access-done.png`, `settings-fullaccess-settings-01-launch.png`, `settings-fullaccess-settings-02-keyboard-page.png`, `settings-fullaccess-settings-03-keyboards-list.png`, `settings-fullaccess-settings-04-our-keyboard-page.png`, `settings-fullaccess-settings-05-full-access-alert.png`, `settings-fullaccess-settings-06-full-access-done.png`, `typing-system-1-keyboard.png`, `typing-system-2-nihao.png`

| step | result | time |
| --- | --- | --- |
| toolchain | ok | 9s |
| fetch-deps | ok | 9s |
| xcodegen-install | ok | 0s |
| xcodegen | ok | 0s |
| simulator-create | ok | 1s |
| build-e2e | ok | 101s |
| e2e-run | FAILED (1) | 1379s |


#### e2e-ai (macos-26)
- toolchain: Xcode 26.6; Build version 17F113; swift-driver version: 1.148.6 Apple Swift version 6.3.3 (swiftlang-6.3.3.1.3 clang-2100.1.1.101)
- UI tests `ui-ai-off`: 1 tests, 0 failures
- UI tests `ui-ai-secure`: 1 tests, 0 failures
- UI tests `ui-ai`: 1 tests, 0 failures
- UI tests `ui-settings-fullaccess-off`: 1 tests, 0 failures
- UI tests `ui-settings-fullaccess`: 1 tests, 0 failures

### Simulator end-to-end (Release, ai)

| step | result |
| --- | --- |
| install | ok (app with keyboard extension, test host) |
| ai: the mock service listens on 127.0.0.1:18765 (no real network, no real key) | PASS  |
| Settings UI: Allow Full Access | PASS  |
| ai: the app wrote the configuration and the loopback routes into the App Group | PASS (/Users/runner/Library/Developer/CoreSimulator/Devices/024928F3-156B-48C4-8C04-A8AE112972AF/data/Containers/Shared/AppGroup/C46D7B8B-A0D3-4B30-A4D6-4F1D9A2A14D1) |
| ai: the configuration file holds no key | PASS  |
| keyboard process footprint after ai (Release, pid 18077) | 49.0 MB |
| no letter fell through to plain text in 中 mode (until ai) | PASS (unhandledLetters=0) |
| ai: typo corrected and adopted, assistant then emoji key mid-stream (emoji wins), memory after the requests | PASS  |
| ai (ai): every request carried the stored key in its header | PASS  |
| ai (ai): the key is never inside a request body | PASS  |
| ai (ai): the shared core built bodies the service could read | PASS  |
| ai (ai): typing the pinyin of a typo sent an automatic request (correction + assistant) with that pinyin | PASS  |
| ai (ai): the assistant key and then the emoji key each sent a request, the emoji one last | PASS  |
| ai (ai): the assistant request was dropped by the keyboard when the emoji key took over (the service saw the connection close) | PASS  |
| ai (ai): at least one running request was cancelled by a newer one | PASS  |
| mock service stats | {"requests": 17, "unauthorized": 0, "aborted": 5, "complete": 12} |
| keyboard process footprint after ai-secure (Release, pid 18077) | 49.0 MB |
| no letter fell through to plain text in 中 mode (until ai-secure) | PASS (unhandledLetters=0) |
| ai: nothing is sent from a password field | PASS  |
| ai (secure): every request carried the stored key in its header | PASS  |
| ai (secure): the key is never inside a request body | PASS  |
| ai (secure): the shared core built bodies the service could read | PASS  |
| ai (secure): nothing typed in the password field was sent | PASS  |
| Settings UI: Full Access off again | PASS  |
| ai: without Full Access the AI row shows its hint and the keys do nothing | PASS  |
| ai: no request reached the service without Full Access | PASS (before 17, after 17) |
| memory budget: the highest keyboard footprint of 2 samples <= 55 MB | PASS (highest 49 MB; after typing n/a MB) |
| failed checks | 0 |

- keyboard process footprint (`footprint`, MB): ai **49.0**, ai-secure **49.0**
- screenshots: `ai-ai-0-idle.png`, `ai-ai-1-correction-streamed.png`, `ai-ai-2-adopted.png`, `ai-ai-3-assistant-streaming.png`, `ai-ai-4-emoji-wins.png`, `ai-ai-5-late-assistant-data-dropped.png`, `ai-ai-6-emoticon-adopted.png`, `ai-off-ai-nofullaccess-1-no-ai-row.png`, `ai-secure-ai-secure-0.png`, `ai-secure-ai-secure-1-typed.png`, `ai-secure-ai-secure-2-keys-pressed.png`, `ai-secure-system-keyboard-not-found.png`, `e2e-00-springboard.png`, `e2e-ai-policy.png`, `e2e-ai-settings.png`, `e2e-app-diagnostics.png`, `e2e-app-first-launch.png`, `e2e-app-home.png`, `e2e-app-learning.png`, `e2e-app-licenses.png`, `settings-fullaccess-off-settings-01-launch.png`, `settings-fullaccess-off-settings-02-keyboard-page.png`, `settings-fullaccess-off-settings-03-keyboards-list.png`, `settings-fullaccess-off-settings-04-our-keyboard-page.png`, `settings-fullaccess-off-settings-05-full-access-off.png`, `settings-fullaccess-off-settings-06-full-access-done.png`, `settings-fullaccess-settings-01-launch.png`, `settings-fullaccess-settings-02-keyboard-page.png`, `settings-fullaccess-settings-03-keyboards-list.png`, `settings-fullaccess-settings-04-our-keyboard-page.png`, `settings-fullaccess-settings-05-full-access-alert.png`, `settings-fullaccess-settings-06-full-access-done.png`

| step | result | time |
| --- | --- | --- |
| toolchain | ok | 11s |
| fetch-deps | ok | 12s |
| xcodegen-install | ok | 0s |
| xcodegen | ok | 1s |
| simulator-create | ok | 1s |
| build-e2e | ok | 116s |
| e2e-run | ok | 1221s |


#### e2e-debug (macos-26)
- toolchain: Xcode 26.6; Build version 17F113; swift-driver version: 1.148.6 Apple Swift version 6.3.3 (swiftlang-6.3.3.1.3 clang-2100.1.1.101)
- UI tests `ui-typing`: 1 tests, 0 failures

### Simulator end-to-end (Debug, typing)

| step | result |
| --- | --- |
| install | ok (app with keyboard extension, test host) |
| keyboard process footprint after typing (Debug, pid 10026) | 48.0 MB |
| no letter fell through to plain text in 中 mode (until typing) | PASS (unhandledLetters=0) |
| phase A: typing through the real keyboard extension (nihao, sentence, backspace, 中/EN) | PASS  |
| keyboard report (A) | fullAccess=false userDataShared=false rimeRunning=true dictionary=wanxiang v18.1.13 |
| keyboard start-up after it appeared (A, simulator) | engine ready 162.26506233215332 ms, first candidates 10722.580075263977 ms, user dictionary learning |
| phase A: engine running inside the extension | PASS  |
| phase A: without Full Access the user dictionary is private | PASS (userDataShared=false) |
| memory (Debug, information only) | after typing 48.0 MB, highest 48 MB |
| failed checks | 0 |

- keyboard process footprint (`footprint`, MB): typing **48.0**
- keyboard report (A): librime `1.17.0`, full access `False`, engine running `True`, user dictionary shared `False` (`/Users/runner/Library/Developer/CoreSimulator/Devices/3AA83A76-D5D3-4679-8FCF-1A75AB6EA520/data/Containers/Data/PluginKitPlugin/81F985D7-CC09-4966-BB29-C2D4BECA3CEF/Library/Application Support/rime-user`), deploy stamp `None`, data `wanxiang v18.1.13` / schema `orangecell_wanxiang`, in-process phys_footprint 47.7 MB, start-up (after the keyboard appeared) engine ready 162.26506233215332 ms / first candidates 10722.580075263977 ms, user dictionary `learning`, user build `None`, letters through to plain text 0
  - key storage `keychain-default`: cross-process read `False` sample not found
  - key storage `encrypted-file`: cross-process read `True` 
  - biggest dirty categories after typing: dyld private memory 16 MB dirty, MALLOC_SMALL 14 MB dirty, __DATA 7267 KB dirty, __DATA_CONST 6176 KB dirty, page table 1638 KB dirty, CoreAnimation 1280 KB dirty
- screenshots: `e2e-00-springboard.png`, `e2e-app-diagnostics.png`, `e2e-app-first-launch.png`, `e2e-app-home.png`, `e2e-app-learning.png`, `e2e-app-licenses.png`, `typing-system-1-keyboard.png`, `typing-system-2-nihao.png`, `typing-system-3-sentence.png`, `typing-system-4-committed.png`, `typing-system-5-english.png`

| step | result | time |
| --- | --- | --- |
| toolchain | ok | 9s |
| fetch-deps | ok | 6s |
| xcodegen-install | ok | 0s |
| xcodegen | ok | 0s |
| simulator-create | ok | 2s |
| build-e2e | ok | 73s |
| e2e-run | ok | 649s |


#### e2e-hosts (macos-26)
- toolchain: Xcode 26.6; Build version 17F113; swift-driver version: 1.148.6 Apple Swift version 6.3.3 (swiftlang-6.3.3.1.3 clang-2100.1.1.101)
- UI tests `ui-hosts`: 1 tests, 0 failures
- UI tests `ui-kill`: 1 tests, 0 failures

### Simulator end-to-end (Release, hosts)

| step | result |
| --- | --- |
| install | ok (app with keyboard extension, test host) |
| keyboard process footprint after host2 (Release, pid 11941) | 50.0 MB |
| no letter fell through to plain text in 中 mode (until host2) | PASS (unhandledLetters=0) |
| keyboard process footprint after hosts-done (Release, pid 11941) | 52.0 MB |
| no letter fell through to plain text in 中 mode (until hosts-done) | PASS (unhandledLetters=0) |
| two host apps take turns typing and learning (one dictionary, both phrases) | PASS  |
| after the two hosts: the user dictionary folder exists with a CURRENT file | PASS (/Users/runner/Library/Developer/CoreSimulator/Devices/2D24617A-57BD-4BF6-80F2-3C3DDA5AAB25/data/Containers/Data/PluginKitPlugin/7B6B3009-DCF1-4C60-A304-5B51995AA49E/Library/Application Support/rime-user) |
| after the two hosts: no *.userdb.old (librime did not repair or rename the dictionary) | PASS (0 found) |
| after the two hosts: user dictionary folders | 1 |
| keyboard report (two hosts) | userDictionaryMode=learning unhandledLetters=0 engineReadyMs=8.064985275268555 firstCandidatesMs=7751.726031303406 |
| two hosts: no letter fell through to plain text | PASS (unhandledLetters=0) |
| kill keyboard process | killed pid 11941 |
| kill -9 right after a commit (no hide, no deployment): the last word and the earlier one are both learned | PASS  |
| after the kill: the user dictionary folder exists with a CURRENT file | PASS (/Users/runner/Library/Developer/CoreSimulator/Devices/2D24617A-57BD-4BF6-80F2-3C3DDA5AAB25/data/Containers/Data/PluginKitPlugin/7B6B3009-DCF1-4C60-A304-5B51995AA49E/Library/Application Support/rime-user) |
| after the kill: no *.userdb.old (librime did not repair or rename the dictionary) | PASS (0 found) |
| after the kill: user dictionary folders | 1 |
| memory budget: the highest keyboard footprint of 2 samples <= 55 MB | PASS (highest 52 MB; after typing n/a MB) |
| failed checks | 0 |

- keyboard process footprint (`footprint`, MB): host2 **50.0**, hosts-done **52.0**
- keyboard report (H): librime `1.17.0`, full access `False`, engine running `True`, user dictionary shared `False` (`/Users/runner/Library/Developer/CoreSimulator/Devices/2D24617A-57BD-4BF6-80F2-3C3DDA5AAB25/data/Containers/Data/PluginKitPlugin/7B6B3009-DCF1-4C60-A304-5B51995AA49E/Library/Application Support/rime-user`), deploy stamp `None`, data `wanxiang v18.1.13` / schema `orangecell_wanxiang`, in-process phys_footprint 51.8 MB, start-up (after the keyboard appeared) engine ready 8.064985275268555 ms / first candidates 7751.726031303406 ms, user dictionary `learning`, user build `None`, letters through to plain text 0
  - key storage `keychain-default`: cross-process read `False` sample not found
  - key storage `encrypted-file`: cross-process read `True` 
- keyboard report (K): librime `1.17.0`, full access `False`, engine running `True`, user dictionary shared `False` (`/Users/runner/Library/Developer/CoreSimulator/Devices/2D24617A-57BD-4BF6-80F2-3C3DDA5AAB25/data/Containers/Data/PluginKitPlugin/7B6B3009-DCF1-4C60-A304-5B51995AA49E/Library/Application Support/rime-user`), deploy stamp `None`, data `wanxiang v18.1.13` / schema `orangecell_wanxiang`, in-process phys_footprint 47.7 MB, start-up (after the keyboard appeared) engine ready 102.0350456237793 ms / first candidates 7377.26902961731 ms, user dictionary `learning`, user build `None`, letters through to plain text 0
  - key storage `keychain-default`: cross-process read `False` sample not found
  - key storage `encrypted-file`: cross-process read `True` 
- screenshots: `e2e-00-springboard.png`, `e2e-app-diagnostics.png`, `e2e-app-first-launch.png`, `e2e-app-home.png`, `e2e-app-learning.png`, `e2e-app-licenses.png`, `hosts-system-hosts-1-back.png`, `hosts-system-hosts-2-learned.png`, `kill-system-kill-1-last-word.png`, `kill-system-kill-2-earlier-word.png`

| step | result | time |
| --- | --- | --- |
| toolchain | ok | 9s |
| fetch-deps | ok | 8s |
| xcodegen-install | ok | 0s |
| xcodegen | ok | 0s |
| simulator-create | ok | 1s |
| build-e2e | ok | 104s |
| e2e-run | ok | 841s |


#### ipa-device
```
ipa: OrangeCell-iOS-0.3.82.ipa  64187644 bytes
sha256: fefd3f93561870ecae056a55e385afd2e4a1321be707b304aa6ce6ac3d9204f1

== Info.plist (app)
  "CFBundleDisplayName" => "橘脑一颗"
  "CFBundleIdentifier" => "io.github.ninmiao.orangecell"
  "CFBundleShortVersionString" => "0.3.82"
  "CFBundleVersion" => "82"
  "DTPlatformName" => "iphoneos"
  "DTSDKName" => "iphoneos26.5"
  "MinimumOSVersion" => "17.0"
== Info.plist (keyboard)
  "CFBundleDisplayName" => "橘脑一颗"
  "CFBundleIdentifier" => "io.github.ninmiao.orangecell.keyboard"
  "CFBundleShortVersionString" => "0.3.82"
  "CFBundleVersion" => "82"
  "MinimumOSVersion" => "17.0"
      "IsASCIICapable" => true
      "PrimaryLanguage" => "zh-Hans"
      "RequestsOpenAccess" => true
    "NSExtensionPointIdentifier" => "com.apple.keyboard-service"
    "NSExtensionPrincipalClass" => "OrangeCellKeyboard.KeyboardViewController"
== architectures
Non-fat file: /Users/runner/work/OrangeBrain-Input-AI-Assistance/OrangeBrain-Input-AI-Assistance/build/dd-device/Build/Products/Release-iphoneos/OrangeCell.app/OrangeCell is architecture: arm64
Non-fat file: /Users/runner/work/OrangeBrain-Input-AI-Assistance/OrangeBrain-Input-AI-Assistance/build/dd-device/Build/Products/Release-iphoneos/OrangeCell.app/PlugIns/OrangeCellKeyboard.appex/OrangeCellKeyboard is architecture: arm64
== platform
/Users/runner/work/OrangeBrain-Input-AI-Assistance/OrangeBrain-Input-AI-Assistance/build/dd-device/Build/Products/Release-iphoneos/OrangeCell.app/OrangeCell:
Load command 11
      cmd LC_BUILD_VERSION
  cmdsize 32
 platform IOS
    minos 17.0
      sdk 26.5
   ntools 1
== entitlements (app)
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>com.apple.security.application-groups</key><array><string>group.io.github.ninmiao.orangecell</string></array></dict></plist>
== entitlements (keyboard)
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>com.apple.security.application-groups</key><array><string>group.io.github.ninmiao.orangecell</string></array></dict></plist>
== signature
Identifier=io.github.ninmiao.orangecell
Format=app bundle with Mach-O thin (arm64)
Signature=adhoc
TeamIdentifier=not set
== librime linked in (symbol present)
1
== payload
 60663012  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/build/rime_ice.table.bin
    24124  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/build/rime_ice.prism.bin
     8892  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_lts_exact.schema.yaml
    57524  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/build/rime_ice.reverse.bin
     6271  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/build/rime_ai_simp.schema.yaml
     8665  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_exact.schema.yaml
     8652  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang.schema.yaml
     6284  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/build/rime_ai_simp_exact.schema.yaml
   275236  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_d_2a94c48aa51e.reverse.bin
 58714452  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_d_2a94c48aa51e.table.bin
   175732  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_d_2a94c48aa51e.prism.bin
     4929  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/build/default.yaml
     8879  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_lts.schema.yaml
    28356  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/symbols.yaml
     1227  12-22-2026 10:41   Payload/OrangeCell.app/rime-shared/default.yaml
 10494640  12-22-2026 10:41   Payload/OrangeCell.app/OrangeCell
        0  12-22-2026 10:41   Payload/OrangeCell.app/ZIPFoundation_ZIPFoundation.bundle/
      599  12-22-2026 10:41   Payload/OrangeCell.app/ZIPFoundation_ZIPFoundation.bundle/PrivacyInfo.xcprivacy
      769  12-22-2026 10:41   Payload/OrangeCell.app/ZIPFoundation_ZIPFoundation.bundle/Info.plist
    44536  12-22-2026 10:41   Payload/OrangeCell.app/Assets.car
    10592  12-22-2026 10:41   Payload/OrangeCell.app/AppIcon76x76@2x~ipad.png
     1393  12-22-2026 10:41   Payload/OrangeCell.app/Info.plist
        8  12-22-2026 10:41   Payload/OrangeCell.app/PkgInfo
---------                     -------
152013510                     141 files
```

| step | result | time |
| --- | --- | --- |
| toolchain | ok | 23s |
| fetch-deps | ok | 4s |
| xcodegen-install | ok | 0s |
| xcodegen | ok | 0s |
| build-device | ok | 101s |
| make-ipa | ok | 16s |


#### memory-release (macos-26)
- toolchain: Xcode 26.6; Build version 17F113; swift-driver version: 1.148.6 Apple Swift version 6.3.3 (swiftlang-6.3.3.1.3 clang-2100.1.1.101)

Release, simulator, phys_footprint in MB (the XCTest process itself is in the baseline):

| stage | all | minimal |
| --- | --- | --- |
| 0-baseline | 22.5 | 22.5 |
| 1-engine-and-session | 23.1 | 22.8 |
| 2-first-sentence-typed | 23.3 | 22.9 |
| 3-committed | 23.9 | 23.6 |
| 4-five-more-phrases | 24.0 | 23.6 |
| 5-stopped | 23.5 | 23.4 |

- minimal modules: engine + dictionary + first sentence cost **1.1 MB** over the baseline
- all modules: engine + dictionary + first sentence cost **1.4 MB** over the baseline
- mature user dictionary, `memory.mature.baseline` = `23.5 afterStart=25.7 afterLongInput=25.7 afterGrid=25.7 candidates=30`
- mature user dictionary, `memory.mature.commits` = `3015 userdbBytes=204557`

| step | result | time |
| --- | --- | --- |
| toolchain | ok | 8s |
| fetch-deps | ok | 9s |
| xcodegen-install | ok | 0s |
| xcodegen | ok | 0s |
| simulator-create | ok | 1s |
| build-sim-release | ok | 89s |
| memory-release-minimal | ok | 100s |
| memory-release-all | ok | 112s |


#### rime-data
- cache hit: true
- compiled with librime 1.17.0, 13 files, 114.4 MiB; dictionary wanxiang v18.1.13
  - 57.85 MiB build/rime_ice.table.bin
  - 55.99 MiB build/orangecell_wanxiang_d_2a94c48aa51e.table.bin
  - 0.26 MiB build/orangecell_wanxiang_d_2a94c48aa51e.reverse.bin
  - 0.17 MiB build/orangecell_wanxiang_d_2a94c48aa51e.prism.bin
  - 0.05 MiB build/rime_ice.reverse.bin
  - 0.02 MiB build/rime_ice.prism.bin
  - 0.01 MiB build/orangecell_wanxiang_lts_exact.schema.yaml
  - 0.01 MiB build/orangecell_wanxiang_lts.schema.yaml
- bundle size: 127M	ios/.rime-data/rime-shared
