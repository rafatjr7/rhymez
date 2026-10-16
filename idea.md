# Idea — "Rhymez"

A two-sided personal music player: **iPhone = the player**, **laptop = the library manager**.
It exists because music you own (or want to own) can't easily get onto iOS through the normal
channels, and the stock apps throw away the two things that make a local library feel good:
**artwork** and **synced lyrics**.

Status: idea only. Nothing implemented. No commits yet.

---

## 1. Problem

- iOS has no good way to play an arbitrary local music library with real metadata control.
- Apple Music / Spotify won't carry files you already have or files with no distribution deal.
- Side-loading a library through Finder/iTunes gives you files, but no artwork pairing, no `.lrc`
  support, no library view, and a miserable manual workflow.

## 2. Goals

1. Get an arbitrary folder of audio onto an iPhone **without iTunes, without a cable, without cloud**.
2. Zero manual data entry: **every track gets artwork and lyrics automatically**.
3. Two-sided: the phone plays; the laptop imports, tags, repairs, and previews.
4. Fully offline. No account, no subscription, no telemetry.
5. Never modify the user's source files in place — copy, then index.

## 3. Non-goals

- Not a streaming client, not a downloader, not a transcoder.
- No DRM handling, no store ripping, no redistribution.
- Not trying to be Spotify. Local library, done well.

---

## 4. Device roles

### iPhone — "Rhymez" (the player)
- Owns the library: audio files, artwork cache, lyrics, index database.
- Playback, queue, Now Playing / lock screen / Control Center / AirPlay, CarPlay later.
- Folders auto-populated by the laptop; the app notices and imports on its own.

### Laptop (Windows first) — "Rhymez CLI" (the manager)
- Pick a folder of music. Watch it. Everything new gets indexed automatically.
- Write matched artwork + lyrics next to the audio as sidecars.
- Ship the whole set to the phone over the cable, then unplug.

---

## 5. The auto-add pipeline

This is the core of the product. Every step is best-effort and never blocks the next one.

```
drop audio file
   │
   ├─(1) PARSE TAGS        AVFoundation commonMetadata / ID3v2
   │        artist, title, album, year, track no, duration
   │        fallback: filename parsing "Artist - Title.ext"
   │
   ├─(2) PAIR LOCAL ASSETS (sidecars, same folder, case-insensitive)
   │        <stem>.lrc   <stem>.txt   <stem>.jpg   <stem>.png
   │        folder-wide: cover.jpg, folder.jpg, cover.png, album.jpg, <album>.jpg
   │
   ├─(3) FETCH MISSING ARTWORK
   │        iTunes Search API   (no key, no account, returns artworkUrl)
   │        https://itunes.apple.com/search?term=<artist>+<track>&entity=song&limit=1
   │        upscale: swap "100x100" -> "600x600" in the returned URL
   │        cache to Artwork/<cacheKey>.jpg
   │
   ├─(4) FETCH MISSING LYRICS
   │        sidecar .lrc already parsed in (2)
   │        LRCLIB  -> timestamped (.lrc) lyrics, free, no key, honours duration
   │                 https://lrclib.net/api/get?artist_name=&track_name=&album_name=&duration=
   │        lyrics.ovh -> plain text, fallback for unsynced
   │        trim plain text to ~4 lines for the "now playing" card, keep full in a scroll sheet
   │
   ├─(5) WRITE INDEX ROW + .lrc sidecar next to the audio (on the laptop)
   │
   └─(6) MATCH-SCORE sanity check
            filename/tags + local assets + online hits → confidence
            low confidence → surfaced in the laptop UI as "needs review", never auto-guessed silently
```

Cache keys are stable hashes so re-running is idempotent: `hash(artist|album|title)` for artwork,
`hash(artist|title|durationBucket)` for lyrics. A track already enriched is never re-fetched.

### File conventions the app writes and understands

```
Music/
  Pink Floyd/
    The Wall/
      01 The Thin Ice.mp3
      01 The Thin Ice.lrc          <- written back, synced format
      01 The Thin Ice.jpg          <- written back, cover
```

---

## 6. Getting files onto the iPhone

**Chosen: USB cable (MTP), primary. Local-network HTTP import, fallback.**

### Why cable works at all (the constraint that matters)

An iOS app cannot read the phone's whole filesystem. What it *can* own is its own sandbox:

- `UIFileSharingEnabled = YES` → the app's `Documents` shows up as a device folder.
- `LSSupportsOpeningDocumentsInPlace = YES` → it shows in Finder / "On My iPhone" with full
  drag-and-drop and the "New Folder" button.
- On Windows: File Explorer shows the device as **Apple iPhone (MTP)** → **Internal Shared Storage**
  → **On My iPhone** → **<App Name>**. Drop files into that folder and they land in the app's
  `Documents`, exactly like iTunes File Sharing. No Apple driver work needed if the user just
  drags folders in Explorer.
- Programmatic MTP push (the "Rhymez CLI" app writing hundreds of files without the user babysitting
  Explorer) is the hard part: needs `PortableDeviceApi` (C++) or `libmtp` (C), plus Apple Mobile
  Device Support + the trust pairing handshake. It works but it's slow and low-level.

### Therefore: two-tier design

**Tier 1 — "drop the folder" (v1, no code on the PC)**
User drags the library folder into `On My iPhone / Rhymez` in Explorer or Finder.
Phone imports on next launch or on folder-change notification. Zero desktop software.

**Tier 2 — "Rhymez CLI pushes" (v2)**
Desktop app writes straight into the device's Documents folder over MTP, with a transfer queue,
progress, retry, and free-space check. Plus a LAN side-channel (`NWListener` + a tiny HTTP
transfer endpoint) for when MTP is being difficult — the phone pulls instead of pushing, which
MTP cannot do.

### Auto-import triggers on the phone

1. **Launch / foreground** — full reconcile scan (cheap: compare filename + size + mtime against
   the index, skip unchanged).
2. **Folder watcher** — `DispatchSource.makeFileSystemObjectSource` on an `O_EVTONLY` fd of
   `Documents`, `.write` + `.rename` + `.delete`. Fires while the app runs.
3. **`BGAppRefreshTask`** — nightly catch-up for transfers that happened while it was closed.
4. **Pull-to-refresh** in the library.

**Transfer stability rule (do not skip this).** MTP and Finder copy via temp-then-rename, so a
watcher will see half-written files. Never import on first sight: require the file's size to be
unchanged across two polls ~1.5 s apart and require a supported extension. Ignore dotfiles
(`._*`, `.DS_Store`) outright.

---

## 7. Tech stack (proposed)

### iPhone — SwiftUI
| Concern | Choice | Why |
|---|---|---|
| Language / UI | Swift 5.9+, SwiftUI, iOS 16+ target | file-picker + background-audio APIs are mature |
| Import | `UIDocumentPickerViewController` (`.import` / `.open`, **allowsMultipleSelection**, folders too) | only sanctioned way to read user-chosen files |
| Persistence of access | security-scoped **bookmarks** (`.withSecurityScope`) | the only way a picked folder stays readable next launch |
| Tag reading | `AVURLAsset.commonMetadata` + `AVAsset` async load | no third-party dep needed for MP3/M4A/FLAC basics |
| Playback | `AVPlayer` per queue item, `AVQueuePlayer` | gapless-ish, background-safe |
| Audio session | `.playback`, `UIBackgroundModes: ["audio"]` | keeps playing locked/switched |
| Now Playing | `MPNowPlayingInfoCenter` + `MPRemoteCommandCenter` | lock screen, Control Center, CarPlay |
| AirPlay | `AVRoutePickerView` | free casting |
| Index | SQLite (GRDB) or SwiftData | 10k+ tracks, fast fuzzy search |
| Artwork cache | disk, downscaled thumbnails in an `NSCache` | memory discipline |
| Folder watch | `DispatchSource` FS object source | standard on iOS |

### Laptop (Windows) — Rhymez CLI
Options, in preference order:
1. **Tauri 2 + Rust + a small MTP layer** — small binary, native file picking, easy.
2. **.NET 8 + WinUI 3 / WPF** — best Windows integration, best PortableDeviceApi access.
3. **Rust/Go CLI + tiny tray app** — if Rhymez CLI is only ever a transfer queue.

Rhymez CLI is deliberately *not* required for v1 playback. v1 = phone + Finder/Explorer drag.

---

## 8. Data model (phone)

```
Track
  id              TEXT PK            hash(relativePath)
  relPath         TEXT
  ext             TEXT              mp3 m4a flac ogg opus wav aac
  sizeBytes       INTEGER
  mtime           REAL
  durationMs      INTEGER
  artist, album, title, year, trackNo, genre, bitrate, sampleRate
  artworkPath     TEXT NULL         -> Artwork/<cacheKey>.jpg
  lyricsSource    TEXT              sidecar_lrc | sidecar_txt | lrclib | lyrics_ovh | none
  lyricsSynced    INTEGER 0/1
  lyricsPath      TEXT NULL         -> Lyrics/<cacheKey>.lrc
  matchConfidence REAL              0..1, anything < 0.55 flags for review
  addedAt         REAL
  lastPlayedAt    REAL NULL
  playCount       INTEGER DEFAULT 0

PendingTransfer      -- laptop -> phone queue: relPath, bytes, state, error
ImportConflict       -- duplicate detected: existingId, incomingRelPath, rule applied
```

Nothing derived is trusted blindly: if tags are empty, the filename parser runs; if that fails,
the track lands in "Needs Review" rather than being named `Unknown 3`.

---

## 9. MVP plan

- **M0 — import loop.** iOS app, pick folder, bookmark it, scan, parse tags, play. No artwork, no
  lyrics, no desktop app. Proves the folder-watch + security-scope plumbing.
- **M1 — the auto-add magic.** Sidecar pairing, iTunes artwork fetch, LRCLIB lyrics fetch, `.lrc`
  write-back, cache keys. Now it *feels* like a real music player.
- **M2 — cable transfer.** `On My iPhone` folder, debounced import, stability rule, progress UI,
  duplicate handling.
- **M3 — Rhymez CLI v1.** Watch a folder on the laptop, enrich it in place, drag-to-device queue over
  Explorer-friendly folder layout. MTP push only if M0–M2 feel right.
- **M4 — polish.** queue + shuffle logic, crossfade/gapless, sleep timer, lyrics card + tap-to-
  seek by line, artwork editor, "Needs Review" sheet, CarPlay, export/backup.

---

## 10. Open questions

- Does "two-sided" mean the laptop also *plays* (second screen / control surface), or only manages?
  → assumed: manages + previews only. Confirm.
- Windows-only for Rhymez CLI, or macOS too? → assumed Windows first (this repo is Windows).
- MTP programmatic push is weeks of low-level work. Is manual folder-drag in Explorer acceptable
  as the primary UX, with push as a power-user extra?
- Should the phone ever be the *source* (export back to the laptop)?
- Offline licence/ownership record, or stay purely "files you have are files you own"?

## 11. Legal / platform boundary

Personal-use playback of files you own. No DRM circumvention, no store-ripping, no sharing or
redistribution of tracks, and the artwork/lyrics fetches use public APIs that permit it. Ship it as
an offline personal player and it stays clean.