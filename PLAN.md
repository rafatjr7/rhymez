# Build Plan — Rhymez

Companion to `idea.md`. Where they disagree, **this file wins**.
Machine facts verified locally, toolchain facts checked against primary sources — 2026-10-16.

---

## 0. Your setup, and the one version problem

| Thing | Status | Consequence |
|---|---|---|
| iPhone | **iOS 27** | TrollStore impossible. 7-day signing (auto-handled, see §2). |
| Flutter | **3.44.4** at `C:\flutter` | **fine — see §0. `flutter upgrade` not required** |
| WSL2 Ubuntu | present, stopped | unused; the xtool route is dead |
| Swift / xtool | absent | native-Swift path needs a full WSL toolchain build |
| Visual Studio | absent | no `flutter build windows` → Rhymez CLI must be a Dart **CLI** |
| Repo | private | ~200 real macOS CI min/month ≈ 15–20 builds |
| .NET / Node | present | unused under this plan |

### iOS 27: what actually matters (nothing is blocked)

An earlier draft of this plan claimed Flutter 3.44.4 was "too old for iOS 27" and that
`flutter upgrade` was the one thing blocking a build. **That was wrong**, and Souq's own working
CI is the proof. Corrected:

1. **Running on iOS 27 ≠ targeting iOS 27.** Flutter 3.47 added support for *building with
   deployment target 27*. It has never been about *running on* iOS 27. iOS has always run apps
   built against older SDKs, so a 3.44.4 + Xcode 26 IPA installs and runs on iOS 27 fine —
   `C:\apps\souq` already builds exactly that way.
2. **Don't build with Xcode 27 anyway.** The "must use the iOS 26 SDK" rule is an **App Store
   submission** requirement (since 28 Apr 2026) and we sideload. Xcode 27 exists on GitHub Actions
   only as a flaky **preview** image (`runs-on: xcode-27`) — avoid it. Use `macos-15` (Xcode 26).
3. **Keep `IPHONEOS_DEPLOYMENT_TARGET` low** (13.0 is fine). It only becomes a hard build error on
   Xcode 27, which demands ≥15.

**So: do not upgrade Flutter.** 3.47 raises the iOS floor 13→15 and makes Impeller the desktop
default — pure downside now, and it risks destabilising a working Souq build. Revisit only if you
want Xcode 27 or specific new features.

---

## 1. Stack decision: Flutter

**Chosen: Flutter/Dart for both sides, GitHub Actions macOS for the phone build.**

**Why not native Swift + xtool:** xtool does support Linux/WSL, but on *this* machine that means a
Swift-for-Linux toolchain (~2GB) + `Xcode.xip` from Apple (~7GB, Apple-ID-gated, just for the SDK)
+ `usbipd-win` USB passthrough + `usbmuxd`. Hours, with documented failure points
(`AFCClient.Error.muxError` is the classic). Flutter is already installed, and 3.47 is required
anyway — the decision was made for us.

**Why it wins beyond the build story — one language, zero duplicated rules.** The product is a set
of *rules*: LRC parsing, filename heuristics, sidecar pairing, artwork lookup, lyrics lookup, the
transfer-stability rule. In Dart they're written **once**:

```
alaa_core/   the rules + tests    -> `dart test` on Windows in ~1 second
rhymez/      the iOS Flutter app  -> depends on alaa_core
rhymez_cli/        the Windows Dart CLI -> depends on alaa_core   (now optional — see §3)
```

`rhymez/` and `rhymez_cli/` cannot drift because they call the same functions. `dart test` is also your
sub-second feedback loop with no phone, no signing, no CI — which matters most when you're new to
the codebase.

**What it costs:** ~8–15 min per phone build vs ~30s local (mitigated in §2); security-scoped
bookmarks need a platform channel (§3 removes the need); no first-class iOS folder watch in Dart
(polling is fine); background audio via `just_audio` + `just_audio_background` (mature, not a risk).

**Flutter CI entitlements trap we sidestep:** flutter/flutter#153980 — `flutter build ipa
--no-codesign` silently drops entitlements in CI. Every capability we use is an **Info.plist key,
not an entitlement** (§5), so it doesn't apply. Don't let anyone "fix" it by adding entitlements.

---

## 2. Build & install pipeline

```
  Dart on Windows
       │ git push
       ▼
  GitHub Actions · macos-15 · Xcode 26 · Flutter 3.47 (pinned)
       │   flutter build ios --release --no-codesign   → Runner.app
       │   mv Runner.app Payload/ && zip → app.ipa      (unsigned)
       ▼
  artifact → download → unzip once → app.ipa
       │
       ▼
  Sideloadly on Windows  ── signs with free Apple ID, installs ──► iPhone 27
```

### The 7-day signing problem is mostly handled

Sideloadly (v0.70.1, Windows, standalone) supports **iOS 7 → 26+ and future versions**, and ships
two features that matter:

- **Automatic App Refreshing** — background daemon re-signs every few days so apps don't expire.
- **Wi-Fi Sideloading** — install without USB.

So leave the daemon running with the phone paired and there's no weekly manual chore.

**SideStore** (v0.7.0) is the alternative that removes the computer entirely — refreshes on-device
over a local VPN. Both SideStore and AltStore had iOS-27 sign-in breakage in Sept 2026, since
fixed. Sideloadly is the lower-risk first move from Windows; consider SideStore later.

**Prerequisites:** iTunes **and** iCloud from apple.com — the **non-Microsoft-Store** builds (the
Store versions omit USB drivers). Expect to enable Developer Mode once
(`Settings → Privacy & Security`), which reboots.

### CI budget

Private + free = 2,000 Linux-equivalent min/month at **10× for macOS** → **~200 real macOS minutes**
→ ~**15–20 builds**. So: `workflow_dispatch` only, cached Flutter + Pods, `cancel-in-progress`.
Nothing in the workflow is secret, so going public makes it effectively unlimited if needed.

---

## 3. Import: standalone, no laptop, no cable

**Decided: Files-app picker → multi-select → copy into app storage → auto-enrich.**

Rejected: auto-scanning iCloud Drive (§3 note below makes this cost nothing), and pulling media out
of other apps' sandboxes (impossible on iOS, jailbroken or not).

### Why this is better than the original cable-first design

The iOS document picker already reaches **everything** the cable was for:

- iCloud Drive
- Third-party providers — Google Drive, Dropbox, OneDrive, Box (if installed)
- "On My iPhone" folders, including ones other apps share
- External storage and **SMB servers** the user connected in Files (`Connect to Server`)

So rejecting auto-scan loses nothing — the user just navigates manually to the same places. The app
is genuinely standalone: pick files → app owns them forever.

### The trick that keeps it simple

**Pick the file, then copy it into the app's own storage.** Then the app owns it permanently and
never needs permission again. That eliminates security-scoped bookmarks — the single most fragile
mechanism in the original design, and a platform channel in Flutter.

Cost: **files are duplicated** into app storage, so phone disk usage grows. Ship `copy into app` as
the only v1 mode and revisit with bookmarks + in-place references later.

### Known limitation: folders

`UIDocumentPicker` *can* select folders, but persistent folder access requires security-scoped
bookmarks — exactly what we're avoiding. So:

- **Multi-select individual files** → clean, no bookmark.
- **Bulk** → select-all in Files, or keep the cable path (§3b) for very large libraries.

### 3b. Keep the cable path as a secondary route

`UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace` still make `On My iPhone / Rhymez` appear
in Explorer and Finder. That's a zero-effort bulk route that costs two Info.plist lines. Keep it;
it's not the primary flow but it's what you'd use for a 500-track drop.

---

## 4. Content sources (all three are legal and buildable)

### 4a. Files — local (M1)
Covered in §3. Auto-detect pipeline enriches every imported file.

### 4b. Files — online (M2/M5)
`just_audio` streams URLs natively, so online sources are nearly free once the player exists.

| Source | What | Key |
|---|---|---|
| **Audius** | free streaming music API, purpose-built for third-party apps | no |
| **Jamendo** | CC-licensed full tracks, albums + artwork | no |
| **Free Music Archive** | CC-licensed, large catalogue | sometimes |
| **Internet Archive** | public domain audio | no |
| **Icecast / SomaFM** | live radio streams | no |
| **Podcast RSS** | audio feeds, huge free catalogue | no |

Same artwork/lyrics pipeline applies where a track has a real title + artist.

### 4c. Not doing: Spotify / DRM streaming
Extracting Spotify audio means breaking DRM. That's a ToS violation that terminates accounts, it's
what DMCA §1201 addresses, and the community tools break every few weeks when Spotify patches them.
§4b covers "online music" without any of that.

---

## 5. Auto-detect pipeline (the actual product)

```
import a file
  1. PARSE TAGS        ID3 / MP4 atoms, in Dart
  2. LOCAL ASSETS      <stem>.lrc / .txt / .jpg / .png, then cover.jpg / folder.jpg / <album>.jpg
  3. ARTWORK           iTunes Search API (no key) — rewrite "100x100" → "600x600" in the URL
  4. LYRICS            LRCLIB /api/get (artist+track+album+duration) → lyrics.ovv fallback
  5. INDEX             one row + written-back .lrc + cached artwork
  6. CONFIDENCE        < 0.55 → Needs Review, never silently guessed
```

Steps 3 and 4 are skipped when step 2 already found a sidecar. Cache by content hash so a rescan
makes **zero** network requests.

**Manual override is the same feature as Needs Review.** Anything the pipeline isn't confident about
lands in a review sheet with editable title / artist / album / artwork / lyrics fields. Save there →
it becomes the authoritative value, cached, and the pipeline stops retrying it.

### Info.plist keys

```xml
<key>UIFileSharingEnabled</key>              <true/>
<key>LSSupportsOpeningDocumentsInPlace</key> <true/>
<key>UIBackgroundModes</key>                <array><string>audio</string></array>
<key>CFBundleDocumentTypes</key>             mp3 m4a flac ogg opus wav aac lrc txt jpg png
<key>NSLocalNetworkUsageDescription</key>    "Send your library to this device."   (M4 only)
```

All Info.plist keys → all survive `--no-codesign` → all work on a free Apple ID. Note `m4a` (AAC in
an MP4 container) is what people usually mean by "mp4".

---

## 6. UI direction

**Aim for Apple Music's patterns, not a pixel clone.** The things that make it feel like Apple Music:
dark by default, oversized artwork, persistent mini-player above a bottom tab bar, Now Playing as a
full-screen expandable sheet, blur/glass surfaces. All cheap in Flutter. A pixel-exact clone is a
maintenance treadmill (Apple restyles yearly) and unwise if you ever distribute the app.

Structure: **Library / Search / Now Playing** tabs, plus a settings screen with an **Upload**
section (import files, add online source, sync status). On iPhone, "sidebar" = a list inside
Settings; on iPad, a real `NavigationSplitView` sidebar is fine.

---

## 7. Repo layout

```
rhymez/                      <- repo root; rename the folder from "alaa media player"
├─ idea.md   PLAN.md   SOUQ.md   README.md
├─ alaa_core/                 pure Dart. no Flutter import. this is the product.
│   ├─ lib/src/track.dart
│   ├─ lib/src/lrc_parser.dart
│   ├─ lib/src/filename_parser.dart
│   ├─ lib/src/sidecar_matcher.dart
│   ├─ lib/src/artwork_client.dart      iTunes Search API
│   ├─ lib/src/lyrics_client.dart       LRCLIB -> lyrics.ovh
│   ├─ lib/src/stability.dart           the transfer-stability rule
│   ├─ lib/src/cache_key.dart
│   └─ test/                   <- `dart test`, ~1s. your fast loop.
├─ rhymez/                    the iOS app (Flutter), display name "Rhymez"
│   ├─ lib/library/            picker import, index, poll Documents
│   ├─ lib/player/             just_audio + just_audio_background
│   ├─ lib/settings/           Upload section
│   ├─ ios/Runner/Info.plist
│   └─ test/
├─ rhymez_cli/                      optional Dart CLI (bulk enrich + transfer)
└─ .github/workflows/ios.yml
```

`alaa_core` never imports `flutter`. Clock, HTTP client and randomness are injected, so it's testable
on Windows in a second.

---

## 8. Locked dependencies

| Package | Why | Layer |
|---|---|---|
| `audiotags ^1.4.5` | tag read/write. Wraps Rust `lofty` → MP3/M4A/FLAC/Vorbis all covered. Also does embedded cover art | **platform adapter** |
| `just_audio` + `just_audio_background` | playback, lock screen, Now Playing, remote commands, audio session | app |
| `file_selector` | iOS `UIDocumentPickerViewController`, multi-select. *(note: `flutter_file_selector` is not a real package)* | app |
| `path_provider` | locate the app's Documents dir | app |
| `sqflite` | the library index | app |
| `http` | iTunes Search API, LRCLIB, lyrics.ovh | core |
| `crypto` | content-hash cache keys | core |
| dev: `test`, `lints` | — | core |

`http`, `crypto`, `sqflite`, `path_provider` and the `file_selector` platform packages are **already in
your pub cache**, so resolution will be fast.

### The architecture rule that follows from `audiotags`

`audiotags` is a Flutter plugin over FFI, so it **cannot** live in pure-Dart `alaa_core`. That's fine —
tag reading is *I/O*, not *rules*. So:

```
alaa_core/   pure Dart.  rules + parsing + API clients.  NO flutter, NO audiotags.
             takes plain data in (a TrackMetadata DTO), returns plain data out.
rhymez/, rhymez_cli/  platform adapters.  read tags via audiotags → hand a DTO to alaa_core.
             copy files. touch the filesystem. run the UI.
```

This is why `dart test` stays instant: none of the core ever waits on a plugin.

*(If `rhymez_cli/` is ever built, it needs a pure-Dart reader instead of `audiotags` — `music_metadata` is
the candidate. Deferred; the CLI is droppable now that import is standalone.)*

---

## 9. Milestones — concrete tasks

Legend: **[me]** = I write it, you don't run anything. **[you]** = only your machine can do it.

---

### M0 — An unsigned IPA on your phone

| # | Who | Task |
|---|---|---|
| M0.1 | me | `.gitignore` (Dart/Flutter/`.ipa`/`*.zip`/`build/`) + root `README.md` stub |
| M0.2 | me | `flutter create --template=package alaa_core` — pure Dart, then trim to `lib/src/` |
| M0.3 | me | `flutter create --org com.alaa --project-name rhymez --platforms=ios rhymez`, `CFBundleDisplayName` = **Rhymez** |
| M0.4 | me | Copy `C:\apps\souq\.github\workflows\build-ipa.yml` → `.github/workflows/ios.yml`. Change only: Flutter path, artifact name, add `timeout-minutes` + `concurrency: cancel-in-progress`. **Keep** its disk-cleanup and skip-Aliyun-mirrors steps. Drop the Android job. |
| M0.5 | me | `Info.plist`: the four keys from §5. Bundle id `com.alaa.rhymez` |
| M0.6 | me | Wire `rhymez` → `alaa_core` via path dep. Verify `dart test` + `flutter analyze` pass locally |
| M0.7 | you | Rename the repo folder `alaa media player` → `rhymez`, then create a **private** GitHub repo, push, run the workflow manually |
| M0.8 | you | Download artifact → unzip once → Sideloadly → install. Enable Developer Mode if prompted |
| M0.9 | you | Confirm the app launches, survives reboot, and `On My iPhone / Rhymez` appears in Explorer |

**DoD (M0):** app launches on the iPhone; its folder is visible in Explorer; `README.md` documents
the whole chain so you can repeat it from scratch. Then do the same for Souq's existing
`souq-unsigned.ipa` — that unblocks that repo too.

---

### M1 — Standalone import + playback

**Layer 1 — pure Dart, testable on Windows in ~1s. Do this first; it's the bulk of the value.**

| # | Who | Task | Test |
|---|---|---|---|
| M1.1 | me | `lrc_parser.dart` — `[mm:ss.xx]` → `(time, text)`; unsorted, multi-tag, metadata tags | unit |
| M1.2 | me | `filename_parser.dart` — `01 - Artist - Title`, `NN Title`, `Artist - Title`, track-number extraction, leading-zero strip | unit |
| M1.3 | me | `sidecar_matcher.dart` — `<stem>.lrc/.txt/.jpg/.png`, then `cover.jpg`/`folder.jpg`/`cover.png`/`<album>.jpg`, case-insensitive | unit |
| M1.4 | me | `stability.dart` — the §3 rule as a pure function: `(prevSize, curSize, ticks) → stable?` | unit |
| M1.5 | me | `cache_key.dart` — `hash(artist\|album\|title)`, `hash(artist\|title\|durationBucket)` | unit |
| M1.6 | me | `track.dart` + `track_metadata.dart` DTOs | unit |

**Layer 2 — the app.**

| # | Who | Task |
|---|---|---|
| M1.7 | me | Document picker, multi-select, **copy into app Documents** (explicit, with dedupe by content hash) |
| M1.8 | me | `sqflite` index: `track` table per the §7 schema, transactional writes |
| M1.9 | me | `audiotags` adapter → `TrackMetadata` → `filename_parser` fallback → **Needs Review** if still empty |
| M1.10 | me | Library grid, album/artist grouping, search |
| M1.11 | me | `just_audio` queue + `just_audio_background` Now Playing + mini player + lock screen controls |
| M1.12 | me | Poll app `Documents` every 5s while foregrounded, apply `stability.dart`, import; full reconcile on launch |

**DoD (M1):** import 5 songs from iCloud Drive with no laptop and no cable → they appear with
correct titles and play → force-quit → relaunch → library intact. `dart test` green.

---

### M2 — Auto-detect (the actual product)

| # | Who | Task |
|---|---|---|
| M2.1 | me | `artwork_client.dart` — iTunes Search API, `artworkUrl100` → `600x600`, disk cache |
| M2.2 | me | `lyrics_client.dart` — LRCLIB `/api/get` with artist+track+album+duration → `lyrics.ovh` fallback |
| M2.3 | me | Pipeline orchestrator + confidence scoring + 429 back-off |
| M2.4 | me | Review sheet: editable title/artist/album/artwork/lyrics; saving becomes authoritative + cached |
| M2.5 | me | Write `.lrc` back beside the audio; artwork beside it too |

**DoD (M2):** a folder with no art and no lyrics ends up fully enriched, and **a second scan makes
zero network requests.** Show me the request log.

---

### M3 — Online sources
One `OnlineSource` interface; **Audius** + one radio directory. `just_audio` streams URLs natively.

### M4 — Rhymez CLI CLI *(optional — droppable)*
Bulk enrich-in-place + LAN transfer, reusing `alaa_core`.

### M5 — Polish
Queue/shuffle/repeat, gapless, sleep timer, artwork editor, backup/export, folder bookmarks if
wanted. CarPlay needs the $99 — skip.

---

## 10. Working rhythm

```bash
# the fast loop — no phone, no signing, no CI
cd alaa_core && dart test

# full local check before you spend a CI build
cd rhymez && flutter analyze && flutter test
```

Only push and run the workflow when the UI actually needs to look at. With `workflow_dispatch` and
~15–20 builds/month, **batching is the discipline that keeps this project free.**

---

## 9. Risks

| # | Risk | Response |
|---|---|---|
| R1 | ~15–20 CI builds/month runs out | `workflow_dispatch` only; batch; cache; go public if desperate |
| R2 | 7-day signing on iOS 27 | Sideloadly's daemon auto-refreshes every few days; SideStore as escape hatch |
| R3 | Files duplicated into app storage fills the phone | show storage used; document it; defer bookmarks+in-place refs to M5 |
| R4 | LRCLIB / iTunes rate limits | content-hash cache, back off on 429, never block import on enrichment |
| R5 | Dart ID3 parsing is weak | fall back to sidecar metadata written by `rhymez_cli` |
| R6 | Flutter upgrade would destabilise Souq | **not upgrading** — 3.44.4 + Xcode 26 already builds an iOS-27-runnable IPA |
| R7 | Xcode 27 preview image flaky | don't use it; Xcode 26 output runs on iOS 27 |

---

## 12. Needed from you

1. Confirm **Flutter/Dart** over native Swift.
2. Ready to start M0? It needs no Mac, no upgrade, no paid account.
3. **Rhymez CLI CLI** — still want it, or drop it? Import is standalone now, so it buys you bulk
   enrichment only. *My recommendation: drop it until the phone side proves itself.*
4. Does the laptop also *play*, or only manage? (assumed: manage + enrich)

**Settled, no action needed:** Flutter 3.44.4 stays. `macos-15` runner stays. Private repo stays.
Sideloadly is the installer.

---

## 11. Souq (see separate `SOUQ.md`)

Souq at `C:\apps\souq` already has `.github/workflows/build-ipa.yml` — this exact pipeline, already
debugged — and has produced a working `souq-unsigned.ipa`. **M0 copies that workflow and changes
three lines.** Same Flutter version, same `macos-15` + Xcode 26 runner, same 7-day signing story.

Its real gap is not building, it's **installing**: no mention of Sideloadly/AltStore anywhere in its
docs, so the unsigned IPA has never been put on the phone. M0 here answers that for both projects.