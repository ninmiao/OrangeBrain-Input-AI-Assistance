# iOS CI — run 51170651861 (#89) — **failure**

- commit `0b0181c59bca3da755d452066525eb78cc666827` on `ci/ios-upgrade` (push)
- https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/actions/runs/51170651861

| job | conclusion | duration |
| --- | --- | --- |
| build-new | success | 2m39s |
| build-old | success | 3m20s |
| upgrade-app-first | failure | 11m03s |
| upgrade-keyboard-first | success | 12m35s |

**upgrade-app-first** failed in step(s): Upgrade

### iOS upgrade, app-first

| step | result |
| --- | --- |
| versions | 0.3.72 -> 0.3.88 |
| old version: opens, a setting is changed | PASS  |
| after the first UI test: version 0.3.72 is installed | PASS (found 0.3.72) |
| old version: Allow Full Access | PASS  |
| app deployment while the keyboard runs | PASS (0s) |
| deploy stamp changed | PASS (before: none, after: 2026-12-22T21:19:19Z-7D67130E) |
| keyboard process footprint after learned (Release, pid 12490) | 51.0 MB |
| no letter fell through to plain text in 中 mode (until learned) | PASS (unhandledLetters=0) |
| old version: the keyboard learns 种过 | PASS  |
| before the upgrade: version 0.3.72 is installed | PASS (found 0.3.72) |
| before the upgrade: a deployment of the old version is there | PASS  |
| after the upgrade: version 0.3.88 is installed | PASS (found 0.3.88) |
| the shared folder is still the same | PASS  |
| first opening: the app is still running after 8 s | PASS  |
| first opening: the old deployment is cleared away | PASS  |
| first opening: password asked for once, checked, saved; backup page and first backup | PASS  |
| keyboard process footprint after upgraded (Release, pid 19064) | 48.0 MB |
| no letter fell through to plain text in 中 mode (until upgraded) | PASS (unhandledLetters=0) |
| keyboard after the upgrade: 种过 still first, a sentence, a new word, English | PASS  |
| at the end: version 0.3.88 is installed | PASS (found 0.3.88) |
| the old version saved the changed setting | PASS  |
| keyboard settings kept (14 old values, added ['backupReady', 'encryptBackup', 'learning', 'weeklyBackup'], changed {}) | PASS  |
| AI settings kept (31 old values, changed []) | PASS  |
| the stored key is still there | PASS  |
| the user dictionary was not repaired or renamed | PASS  |
| no readable copy of the learned words in the shared folder | PASS  |
| left in the shared folder | exchange/exported-at rime-app rime-sync  |
| backups | OrangeCell-ios-20261222-212230.ocbackup  |
| keyboard report (old) | fullAccess=true userDictionaryMode=learning unhandledLetters=0 engineReadyMs=104.85100746154785 firstCandidatesMs=8365.272998809814 |
| keyboard report (new) | fullAccess=true userDictionaryMode=learning unhandledLetters=0 engineReadyMs=84.64694023132324 firstCandidatesMs=9335.713982582092 |
| no crash report of the app or the keyboard | **FAIL** OrangeCell-2026-12-22-211940.ips  |
| failed checks | 1 |

### iOS upgrade, keyboard-first

| step | result |
| --- | --- |
| versions | 0.3.72 -> 0.3.88 |
| old version: opens, a setting is changed | PASS  |
| after the first UI test: version 0.3.72 is installed | PASS (found 0.3.72) |
| old version: Allow Full Access | PASS  |
| app deployment while the keyboard runs | PASS (0s) |
| deploy stamp changed | PASS (before: none, after: 2026-12-22T21:20:33Z-DCE51C3D) |
| keyboard process footprint after learned (Release, pid 14312) | 52.0 MB |
| no letter fell through to plain text in 中 mode (until learned) | PASS (unhandledLetters=0) |
| old version: the keyboard learns 种过 | PASS  |
| before the upgrade: version 0.3.72 is installed | PASS (found 0.3.72) |
| before the upgrade: a deployment of the old version is there | PASS  |
| after the upgrade: version 0.3.88 is installed | PASS (found 0.3.88) |
| the shared folder is still the same | PASS  |
| keyboard process footprint after upgraded (Release, pid 19540) | 49.0 MB |
| no letter fell through to plain text in 中 mode (until upgraded) | PASS (unhandledLetters=0) |
| keyboard used before the app is opened, a password field first: 种过 still first, a sentence, a new word, English | PASS  |
| keyboard first: the old deployment was still there (and ignored) | PASS  |
| first opening: the app is still running after 8 s | PASS  |
| first opening: the old deployment is cleared away | PASS  |
| first opening: 以后再说 closes it for good; the backup asks again and works without a password | PASS  |
| at the end: version 0.3.88 is installed | PASS (found 0.3.88) |
| the old version saved the changed setting | PASS  |
| keyboard settings kept (14 old values, added ['backupReady', 'encryptBackup', 'learning', 'weeklyBackup'], changed {}) | PASS  |
| AI settings kept (31 old values, changed []) | PASS  |
| the stored key is still there | PASS  |
| the user dictionary was not repaired or renamed | PASS  |
| no readable copy of the learned words in the shared folder | PASS  |
| left in the shared folder | exchange/exported-at rime-app rime-sync  |
| backups | OrangeCell-ios-20261222-212556.ocbackup  |
| keyboard report (old) | fullAccess=true userDictionaryMode=learning unhandledLetters=0 engineReadyMs=149.55997467041016 firstCandidatesMs=7349.435925483704 |
| keyboard report (new) | fullAccess=true userDictionaryMode=learning unhandledLetters=0 engineReadyMs=102.55992412567139 firstCandidatesMs=9281.41701221466 |
| no crash report of the app or the keyboard | PASS  |
| failed checks | 0 |
