# iOS CI — run 49472976513 (#70) — **success**

- commit `df16cb68c8172887c60fc66c1a4bb56f30374486` on `main` (push)
- https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/actions/runs/49472976513

| job | conclusion | duration |
| --- | --- | --- |
| rime-data | success | 0m24s |
| core-linux | skipped | -1m59s |
| Simulator smoke | success | 8m05s |
| ipa-device | success | 3m08s |
| e2e | skipped | 0m00s |
| memory-release | skipped | 0m00s |
| e2e-hosts | skipped | 0m00s |
| e2e-ai | skipped | 0m00s |
| build-test | skipped | -1m59s |
| e2e-debug | skipped | -1m59s |
| Publish tested IPA to dist | success | 0m25s |

#### ipa-device
```
ipa: OrangeCell-iOS-0.3.70.ipa  63563647 bytes
sha256: bc0d1b95d2c0206ba3db814bc881bb3ecd50351b3ef4140737bbde9ba6482978

== Info.plist (app)
  "CFBundleDisplayName" => "橘脑一颗"
  "CFBundleIdentifier" => "io.github.ninmiao.orangecell"
  "CFBundleShortVersionString" => "0.3.70"
  "CFBundleVersion" => "70"
  "DTPlatformName" => "iphoneos"
  "DTSDKName" => "iphoneos26.5"
  "MinimumOSVersion" => "17.0"
== Info.plist (keyboard)
  "CFBundleDisplayName" => "橘脑一颗"
  "CFBundleIdentifier" => "io.github.ninmiao.orangecell.keyboard"
  "CFBundleShortVersionString" => "0.3.70"
  "CFBundleVersion" => "70"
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
 60663012  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/build/rime_ice.table.bin
    24124  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/build/rime_ice.prism.bin
     8892  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_lts_exact.schema.yaml
    57524  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/build/rime_ice.reverse.bin
     6271  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/build/rime_ai_simp.schema.yaml
     8665  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_exact.schema.yaml
     8652  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang.schema.yaml
     6284  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/build/rime_ai_simp_exact.schema.yaml
   275236  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_d_2a94c48aa51e.reverse.bin
 58714452  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_d_2a94c48aa51e.table.bin
   175732  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_d_2a94c48aa51e.prism.bin
     4929  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/build/default.yaml
     8879  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/build/orangecell_wanxiang_lts.schema.yaml
    28356  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/symbols.yaml
     1227  12-15-2026 05:44   Payload/OrangeCell.app/rime-shared/default.yaml
  9843024  12-15-2026 05:44   Payload/OrangeCell.app/OrangeCell
        0  12-15-2026 05:44   Payload/OrangeCell.app/ZIPFoundation_ZIPFoundation.bundle/
      599  12-15-2026 05:44   Payload/OrangeCell.app/ZIPFoundation_ZIPFoundation.bundle/PrivacyInfo.xcprivacy
      769  12-15-2026 05:44   Payload/OrangeCell.app/ZIPFoundation_ZIPFoundation.bundle/Info.plist
    44536  12-15-2026 05:44   Payload/OrangeCell.app/Assets.car
    10592  12-15-2026 05:44   Payload/OrangeCell.app/AppIcon76x76@2x~ipad.png
     1320  12-15-2026 05:44   Payload/OrangeCell.app/Info.plist
        8  12-15-2026 05:44   Payload/OrangeCell.app/PkgInfo
---------                     -------
150187520                     139 files
```

| step | result | time |
| --- | --- | --- |
| toolchain | ok | 9s |
| fetch-deps | ok | 5s |
| xcodegen-install | ok | 1s |
| xcodegen | ok | 0s |
| build-device | ok | 116s |
| make-ipa | ok | 20s |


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
- bundle size: 126M	ios/.rime-data/rime-shared
