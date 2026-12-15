# iOS CI — run 47322049392 (#61) — **failure**

- commit `61bbb4cfa3097147720e21170e16e56ec5fad566` on `main` (push)
- https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/actions/runs/47322049392

| job | conclusion | duration |
| --- | --- | --- |
| core-linux | success | 1m32s |
| rime-data | success | 0m23s |
| Simulator smoke | failure | 2m39s |
| ipa-device | success | 2m44s |
| e2e | skipped | 0m00s |
| memory-release | skipped | 0m00s |
| e2e-ai | skipped | 0m00s |
| e2e-hosts | skipped | 0m00s |
| build-test | skipped | 0m00s |
| e2e-debug | skipped | -1m59s |
| Publish tested IPA to dist | skipped | 0m00s |

**Simulator smoke** failed in step(s): Prepare the simulator and compile once, Run actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9

#### core-linux
- native-core C++ test (CMake, with the C API cases): 780 cases passed
- OCCore `swift test` on Linux: 91 tests, 0 failures

| step | result | time |
| --- | --- | --- |
| apt | ok | 13s |
| native-core-test | ok | 13s |
| swift-test-linux | ok | 17s |


#### ipa-device
```
ipa: OrangeCell-iOS-0.3.61.ipa  59534847 bytes
sha256: 328af979bee9a40da1a8244120a547bf01e4ec430e71b6eb7e8b03cd5b4c032a

== Info.plist (app)
  "CFBundleDisplayName" => "橘脑一颗"
  "CFBundleIdentifier" => "io.github.ninmiao.orangecell"
  "CFBundleShortVersionString" => "0.3.61"
  "CFBundleVersion" => "61"
  "DTPlatformName" => "iphoneos"
  "DTSDKName" => "iphoneos26.5"
  "MinimumOSVersion" => "17.0"
== Info.plist (keyboard)
  "CFBundleDisplayName" => "橘脑一颗"
  "CFBundleIdentifier" => "io.github.ninmiao.orangecell.keyboard"
  "CFBundleShortVersionString" => "0.3.61"
  "CFBundleVersion" => "61"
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
 60663012  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/build/rime_ice.table.bin
    24124  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/build/rime_ice.prism.bin
     8892  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_lts_exact.schema.yaml
    57524  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/build/rime_ice.reverse.bin
     6271  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/build/rime_ai_simp.schema.yaml
     8665  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_exact.schema.yaml
     8652  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang.schema.yaml
     6284  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/build/rime_ai_simp_exact.schema.yaml
   275236  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_d_2a94c48aa51e.reverse.bin
 58714452  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_d_2a94c48aa51e.table.bin
   175732  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_d_2a94c48aa51e.prism.bin
     4929  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/build/default.yaml
     8879  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_lts.schema.yaml
    28356  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/symbols.yaml
     1227  12-04-2026 11:08   Payload/OrangeCell.app/rime-shared/default.yaml
  9770032  12-04-2026 11:08   Payload/OrangeCell.app/OrangeCell
        0  12-04-2026 11:08   Payload/OrangeCell.app/ZIPFoundation_ZIPFoundation.bundle/
      599  12-04-2026 11:08   Payload/OrangeCell.app/ZIPFoundation_ZIPFoundation.bundle/PrivacyInfo.xcprivacy
      769  12-04-2026 11:08   Payload/OrangeCell.app/ZIPFoundation_ZIPFoundation.bundle/Info.plist
    44536  12-04-2026 11:08   Payload/OrangeCell.app/Assets.car
    10592  12-04-2026 11:08   Payload/OrangeCell.app/AppIcon76x76@2x~ipad.png
     1320  12-04-2026 11:08   Payload/OrangeCell.app/Info.plist
        8  12-04-2026 11:08   Payload/OrangeCell.app/PkgInfo
---------                     -------
139551879                     137 files
```

| step | result | time |
| --- | --- | --- |
| toolchain | ok | 9s |
| fetch-deps | ok | 4s |
| xcodegen-install | ok | 0s |
| xcodegen | ok | 0s |
| build-device | ok | 97s |
| make-ipa | ok | 15s |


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
- bundle size: 116M	ios/.rime-data/rime-shared
