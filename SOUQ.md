# Souq — the real project

Inspected 2026-10-16 at `C:\apps\souq`.
(There is also a stale copy at `C:\Users\alaa\Documents\test v1\souq_app` — ignore that one; it has
no commits, an empty `ios/`, and a broken l10n key. Not the live project.)

---

## State: healthy, and further along than assumed

| | |
|---|---|
| Git | real history, branch `feat/souq-ui-redesign`, remote `rafatjr7/souq-flutter` |
| Last commit | 2026-10-13, `fix(android): bump compileSdk to 36` |
| `lib/` | 77 Dart files, clean layering (`screens` `providers` `models` `services` `router` `i18n` `widgets`) |
| Deps | 27 — Firebase (auth/firestore/storage/messaging), go_router, provider, google_fonts |
| iOS runner | **complete** — `Runner.xcodeproj`, `.xcworkspace`, `AppDelegate.swift`, `SceneDelegate.swift`, `Info.plist`, `GoogleService-Info.plist` |
| CI | `.github/workflows/build-ipa.yml` — iOS IPA + Android APK |
| Build artifact | **`souq-ipa.zip` → `souq-unsigned.ipa`, 19.9 MB** |

### The iOS pipeline already exists and works

`.github/workflows/build-ipa.yml` is, almost line for line, the workflow this project designed:

```yaml
runs-on: macos-15
subosito/flutter-action@v2  flutter-version: 3.44.4  cache: true
flutter build ios --release --no-codesign
mkdir Payload && cp -r Runner.app Payload/ && zip -qry souq-unsigned.ipa Payload
actions/upload-artifact
```

**Copy this file into the music player and change three lines** (Flutter path, artifact name, repo
triggers). That is the M0 workflow, already proven. Note the history: `fix(ci): free runner disk
space`, `fix(ci): skip Aliyun mirrors on CI` — the CI has been debugged already, so inherit the
disk-cleanup and mirror steps rather than rediscovering them.

---

## The actual gap: built but never installed

Nothing in `README.md`, `AGENTS.md`, `SESSION_A_CONTEXT.md`, `SESSION_B_CONTEXT.md` or
`COMMUNICATION_LOG.md` mentions Sideloadly, AltStore, Apple ID, or installing on a phone. An
unsigned IPA has been sitting in the repo root since at least 13 Oct.

**Building an IPA and getting it onto the phone are different problems, and only the first is
solved.** For Souq that's: Sideloadly on Windows → drop `souq-unsigned.ipa` → sign with a free Apple
ID → install. Plus the prerequisites — iTunes and iCloud from apple.com (**not** the Microsoft Store
builds) — and enabling Developer Mode once.

This is exactly the player's M0 step 4, so **do M0 for the player first** and Souq inherits the
answer plus the install ritual.

---

## Correction to the player's plan: `flutter upgrade` is **not** required

I claimed the player needed Flutter 3.47+ because it runs on iOS 27. Souq's workflow disproves
that as a blocker. The reasoning I got wrong:

- Flutter 3.47's iOS 27 support is about the **deployment target** you can *build for* (targeting
  27). It is not about *running on* iOS 27.
- iOS runs apps built against older SDKs indefinitely — that was always true, and it's why Souq's
  3.44.4 + Xcode 26 IPA installs on iOS 27 fine.
- The one genuine Xcode-27 constraint is on **build-time** deployment target, and only if you use
  the `xcode-27` preview image. `macos-15` ships Xcode 26 and has no such problem.

**So: don't upgrade.** 3.47 raises the iOS floor 13→15 and makes Impeller the desktop default,
both of which are pure downside for you right now, and it risks destabilising a working Souq build
for no gain. Revisit only if you specifically want Xcode 27 or new Flutter features.

---

## Cleanups worth doing

| Issue | Fix |
|---|---|
| `souq-ipa.zip` (19 MB) untracked in repo root | add `*.zip` to `.gitignore`; delete from working tree |
| `souq-apk.zip` is **0 bytes** | the Android artifact download failed — the APK CI job isn't producing anything usable |
| `android/build/reports/problems/problems-report.html` is **tracked** in git | `git rm --cached` it; it belongs under `android/build/` in `.gitignore` |
| `IPHONEOS_DEPLOYMENT_TARGET = 13.0` | fine on Xcode 26, **hard error on Xcode 27** (needs ≥15). Only matters if you move runners |
| duplicate project copy at `Documents\test v1\souq_app` | delete or clearly archive, to avoid editing the wrong one |

---

## Sequencing

1. **Do the player's M0.** Gets `flutter upgrade`-free, Sideloadly-proven install working.
2. Copy `build-ipa.yml` into the player, change the Flutter path + artifact names.
3. Back in Souq: Sideloadly the existing `souq-unsigned.ipa`. Confirm it launches on iOS 27. This is
   the single most valuable unblock available in that repo — it proves the whole chain.
4. Fix the repo hygiene items above.
5. Ignore the `test v1\souq_app` copy entirely.