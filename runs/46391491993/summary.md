# iOS CI — run 46391491993 (#51) — **failure**

- commit `8e8ac9072adf8fe5c06ee4fe7a66818a2a86e20b` on `main` (push)
- https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/actions/runs/46391491993

| job | conclusion | duration |
| --- | --- | --- |
| core-linux | success | 1m42s |
| rime-data | success | 0m25s |
| Simulator smoke | failure | 1m44s |
| ipa-device | success | 2m19s |
| build-test | skipped | 0m00s |
| e2e-hosts | skipped | 0m00s |
| e2e | skipped | -1m59s |
| memory-release | skipped | -1m59s |
| e2e-debug | skipped | -1m59s |
| e2e-ai | skipped | -1m59s |
| Publish tested IPA to dist | skipped | 0m00s |

**Simulator smoke** failed in step(s): Prepare the simulator and compile once

#### core-linux
- native-core C++ test (CMake, with the C API cases): 780 cases passed
- OCCore `swift test` on Linux: 91 tests, 0 failures

| step | result | time |
| --- | --- | --- |
| apt | ok | 18s |
| native-core-test | ok | 13s |
| swift-test-linux | ok | 20s |


#### ipa-device
```
ipa: OrangeCell-iOS-0.3.51.ipa  59522607 bytes
sha256: fbfaaf63f50afbd231afdbbcd3664b556e3218b01ec6ef0a11c551b8a53bc6c7

== Info.plist (app)
  "CFBundleDisplayName" => "橘脑一颗"
  "CFBundleIdentifier" => "io.github.ninmiao.orangecell"
  "CFBundleShortVersionString" => "0.3.51"
  "CFBundleVersion" => "51"
  "DTPlatformName" => "iphoneos"
  "DTSDKName" => "iphoneos26.5"
  "MinimumOSVersion" => "17.0"
== Info.plist (keyboard)
  "CFBundleDisplayName" => "橘脑一颗"
  "CFBundleIdentifier" => "io.github.ninmiao.orangecell.keyboard"
  "CFBundleShortVersionString" => "0.3.51"
  "CFBundleVersion" => "51"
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
     1840  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/oc-data.json
     2107  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/punctuation.yaml
        0  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/build/
 60663012  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/build/rime_ice.table.bin
    24124  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/build/rime_ice.prism.bin
    57524  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/build/rime_ice.reverse.bin
     6219  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/build/rime_ai_simp.schema.yaml
     8600  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang.schema.yaml
   275236  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_d_2a94c48aa51e.reverse.bin
 58714452  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_d_2a94c48aa51e.table.bin
   175732  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_d_2a94c48aa51e.prism.bin
     4818  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/build/default.yaml
     8827  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_lts.schema.yaml
    28356  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/symbols.yaml
     1227  11-30-2026 09:34   Payload/OrangeCell.app/rime-shared/default.yaml
  9770048  11-30-2026 09:34   Payload/OrangeCell.app/OrangeCell
        0  11-30-2026 09:34   Payload/OrangeCell.app/ZIPFoundation_ZIPFoundation.bundle/
      599  11-30-2026 09:34   Payload/OrangeCell.app/ZIPFoundation_ZIPFoundation.bundle/PrivacyInfo.xcprivacy
      769  11-30-2026 09:34   Payload/OrangeCell.app/ZIPFoundation_ZIPFoundation.bundle/Info.plist
    44536  11-30-2026 09:34   Payload/OrangeCell.app/Assets.car
    10592  11-30-2026 09:34   Payload/OrangeCell.app/AppIcon76x76@2x~ipad.png
     1320  11-30-2026 09:34   Payload/OrangeCell.app/Info.plist
        8  11-30-2026 09:34   Payload/OrangeCell.app/PkgInfo
---------                     -------
139525739                     134 files
```

| step | result | time |
| --- | --- | --- |
| toolchain | ok | 7s |
| fetch-deps | ok | 5s |
| xcodegen-install | ok | 0s |
| xcodegen | ok | 0s |
| build-device | ok | 79s |
| make-ipa | ok | 26s |


#### rime-data
- cache hit: true
- compiled with librime 1.17.0, 10 files, 114.4 MiB; dictionary wanxiang v18.1.13
  - 57.85 MiB build/rime_ice.table.bin
  - 55.99 MiB build/orangecell_wanxiang_d_2a94c48aa51e.table.bin
  - 0.26 MiB build/orangecell_wanxiang_d_2a94c48aa51e.reverse.bin
  - 0.17 MiB build/orangecell_wanxiang_d_2a94c48aa51e.prism.bin
  - 0.05 MiB build/rime_ice.reverse.bin
  - 0.02 MiB build/rime_ice.prism.bin
  - 0.01 MiB build/orangecell_wanxiang_lts.schema.yaml
  - 0.01 MiB build/orangecell_wanxiang.schema.yaml
- bundle size: 116M	ios/.rime-data/rime-shared
