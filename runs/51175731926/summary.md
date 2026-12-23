# iOS CI — run 51175731926 (#90) — **success**

- commit `7bd1a7b5da99fafd77e891f53ffbec504d74bf22` on `ci/ios-upgrade` (push)
- https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/actions/runs/51175731926

| job | conclusion | duration |
| --- | --- | --- |
| build-old | success | 2m47s |
| build-new | success | 2m16s |
| upgrade-agreed | success | 9m18s |
| upgrade-put-off | success | 11m30s |
| upgrade-not-now | success | 8m09s |

### iOS custom model, agreed

| step | result |
| --- | --- |
| versions | 0.3.88 -> 0.3.89 |
| Allow Full Access | PASS  |
| keyboard process footprint after learned (Release, pid 11445) | 47.0 MB |
| no letter fell through to plain text in 中 mode (until learned) | PASS (unhandledLetters=0) |
| the keyboard learns 种过 (in 0.3.88) | PASS  |
| old version: a backup password is set | PASS  |
| before the upgrade: learning, backupReady, encryptBackup = true true true | PASS (found true true true) |
| before the upgrade: version 0.3.88 is installed | PASS (found 0.3.88) |
| now: version 0.3.89 is installed | PASS (found 0.3.89) |
| agreed before: nothing is asked, the model stays on, the old password still makes backups | PASS  |
| at the end: learning, backupReady, encryptBackup = true true true | PASS (found true true true) |
| no readable copy of the learned words in the shared folder | PASS  |
| backups | OrangeCell-ios-20261222-214610.ocbackup  |
| no crash report of the app or the keyboard | PASS  |
| failed checks | 0 |

### iOS custom model, not-now

| step | result |
| --- | --- |
| versions | 0.3.88 -> 0.3.89 |
| Allow Full Access | PASS  |
| keyboard process footprint after learned (Release, pid 11277) | 47.0 MB |
| no letter fell through to plain text in 中 mode (until learned) | PASS (unhandledLetters=0) |
| the keyboard learns 种过 (in 0.3.89) | PASS  |
| now: version 0.3.89 is installed | PASS (found 0.3.89) |
| 暂不打开 is final; the switch asks, can be cancelled, and works without a password | PASS  |
| after the switch: learning, backupReady, encryptBackup = true true false | PASS (found true true false) |
| backup without a password | PASS  |
| no readable copy of the learned words in the shared folder | PASS  |
| backups | OrangeCell-ios-20261222-214511.ocbackup  |
| no crash report of the app or the keyboard | PASS  |
| failed checks | 0 |

### iOS custom model, put-off

| step | result |
| --- | --- |
| versions | 0.3.88 -> 0.3.89 |
| Allow Full Access | PASS  |
| keyboard process footprint after learned (Release, pid 12428) | 48.0 MB |
| no letter fell through to plain text in 中 mode (until learned) | PASS (unhandledLetters=0) |
| the keyboard learns 种过 (in 0.3.88) | PASS  |
| old version: the password is put off | PASS  |
| before the upgrade: learning, backupReady, encryptBackup | absent absent absent |
| before the upgrade: version 0.3.88 is installed | PASS (found 0.3.88) |
| now: version 0.3.89 is installed | PASS (found 0.3.89) |
| introduced, not answered: the model is off | PASS (absent absent absent) |
| introduction, password only after 打开, back leads to it again, the switch | PASS  |
| after agreeing: learning, backupReady, encryptBackup = true true true | PASS (found true true true) |
| backup with the new password | PASS  |
| no readable copy of the learned words in the shared folder | PASS  |
| backups | OrangeCell-ios-20261222-214820.ocbackup  |
| no crash report of the app or the keyboard | PASS  |
| failed checks | 0 |
