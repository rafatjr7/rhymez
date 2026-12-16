# Rhymez

A personal iOS media player built with Flutter, cuz I hate online media players. Import audio from
anywhere on your phone, and it works out the name, artist, album, artwork and lyrics on its own.

Built and installed entirely from Windows — no Mac, no paid Apple Developer account.

> **Note from the developer:** I'm a Muslim. Rhymez is only a media-playing tool — it plays files
> you already have on your phone. I'm not responsible for any media you choose to play with it.

## Features

- Import audio from anywhere on your phone; name, artist, album, artwork and lyrics are filled in
  automatically
- Music videos dropped in are converted to MP3 automatically (192 kbps, poster embedded)
- Edit tags and covers — written into the file itself, so edits survive in any player
- Cut songs, multi-select, playlists, and per-artist pages (featured artists included)
- The full-screen player takes its colour from the album cover
- Offline-first: your library lives on your phone, no account, no streaming service

---

## Layout

| Directory | What it is | Depends on Flutter? |
|---|---|---|
| `alaa_core/` | The rules: parsing, matching, lookup. **Pure Dart.** | no |
| `rhymez/` | The iOS app | yes |
| `deck/` | Optional desktop CLI for bulk enrichment | no |
| `.github/workflows/ios.yml` | Builds the unsigned `.ipa` | — |

`alaa_core` must never import Flutter or `dart:io`. That rule is what keeps its test suite running in
about a second on any machine, with no phone and no signing. Platform adapters do the I/O and hand
plain data in.

---

## The fast loop

```bash
# rules only — under a second, no device needed
cd alaa_core && dart test

# whole app
cd rhymez && flutter analyze && flutter test
```

Most of your work should happen in `alaa_core`, where the feedback is instant.

---

## Building an .ipa

You have never built an iOS app on Windows before and cannot: iOS apps compile only on macOS. So we
build on a free GitHub Actions macOS runner and ship an **unsigned** `.ipa`.

1. Push your commits.
2. GitHub → **Actions** → **Build iOS IPA (unsigned)** → **Run workflow**.
   (Manual trigger only — see *CI budget* below.)
3. When it finishes, download the `rhymez-ipa` artifact. GitHub wraps artifacts in a zip, so unzip
   once to reveal `rhymez-unsigned.ipa`.

The workflow pins Flutter `3.44.4` and runs on `macos-15` (Xcode 26).

**Why unsigned?** You cannot code-sign in CI without an Apple Developer certificate. So we skip
signing and let Sideloadly do it on Windows with your free Apple ID.

**A trap to know about:** an unsigned build silently drops iOS *entitlements*
([flutter#153980](https://github.com/flutter/flutter/issues/153980)). Every capability Rhymez needs
is an **Info.plist key**, not an entitlement, so nothing is lost — but do not add entitlements to
work around it, they will not survive the build.

---

## Installing on your phone (iOS 27)

**Sideloadly** — <https://sideloadly.io> — signs the `.ipa` with your free Apple ID and installs it.

First-time setup, on Windows:

1. Install **iTunes** and **iCloud** from **apple.com**, *not* the Microsoft Store. The Store versions
   ship without the USB drivers and Sideloadly will not see the phone.
2. Install Sideloadly, plug the phone in, tap **Trust** when prompted.
3. Drag `rhymez-unsigned.ipa` onto Sideloadly, enter your Apple ID, **Start**.
4. If asked, enable **Settings → Privacy & Security → Developer Mode**. This reboots the phone.

### The 7-day expiry

A free Apple ID issues a certificate that expires after 7 days. You do not have to manage this
manually: Sideloadly's **Automatic App Refreshing** daemon re-signs your apps in the background every
few days. Leave it running with the phone paired.

Your library is untouched by re-signing — app data survives.

### Why not TrollStore?

TrollStore installs apps permanently with no signing and no expiry, but it depends on a CoreTrust bug
that Apple patched in **iOS 17.0.1**. The maintainer's own README says 17.0.1+ "will NEVER be
supported". On iOS 27 it is not an option.

---

## CI budget

GitHub bills macOS runners at **10×** the Linux-equivalent allowance. A free private repo gets 2,000
Linux-equivalent minutes/month → roughly **200 real macOS minutes** → about **15–20 builds**.

Hence `workflow_dispatch` only, and `cancel-in-progress`. If you need more, making the repo public
makes standard runners free — nothing in the workflow is secret.

---

## Importing music

One route, working without a laptop:

**`On My iPhone / Rhymez`** in Windows Explorer or Finder (`Info.plist` already enables this). Drop a
whole library in — Rhymez notices the new files on its own, reads the tags, and fills in artwork and
lyrics for them.

**Music videos** dropped in are turned into MP3s automatically (192 kbps, poster embedded, video
removed). The song is what matters, and it is a fraction of the size.

## Artists with more than one name

A tag that names several artists — `Jazeek, Luciano, Miksu & Macloud` — is split. The track is filed
under the first artist, the others are listed as featured, and each of them gets a page of their own.
`Miksu & Macloud` stays one artist: `&` is part of the name, a comma is not.

Artwork and lyrics are looked up under the first artist, which is how the song is known everywhere.

## Editing a track

Tap the ⋯ on any song → **Edit details**. You can change:

- **the name**, the **artist**, the **album** and the **year**
- **the artists** — write them separated by commas and they are split the same
  way the importer splits them, so every artist gets their page
- **the cover** — search online and pick one of the covers that come back, or
  choose a photo from your phone, or take the cover away

The edit is written **into the file itself**, not just into the app's index. It
survives a re-read, and the song carries it to any other player.

## Choosing, deleting and cutting songs

- **Choose several songs** — press and hold a song in the library. A bar
  appears at the bottom: send them to a playlist, or delete them all at once.
- **Delete a song** — the ⋯ menu → **Delete song** takes the file with it;
  **Remove from library** leaves the music on the phone.
- **A file you delete in the Files app leaves the library by itself.** The
  scanner notices that the file is gone and lets the song go, so the same song
  never shows up twice.
- **Cut a song** — the edit page → **Cut this song**. Pick where the song
  starts and where it ends, and the piece is saved as a new MP3 next to the
  original, with the same tags and cover. The original stays as it is.

## The player wears the colour of the cover

The full-screen player reads the colour out of the cover and plays the song
in it — a deep, quiet version of it, so the text still reads well. No cover,
no colour: the player keeps its dark wine background.

## Freeing space

**Imports → Storage → Clear cover cache** empties the covers Rhymez fetched,
and the songs look theirs up again — fresh covers instead of no covers.

## Where artwork and lyrics come from

For every imported track, in order, first hit wins:

| What | Where it comes from |
|---|---|
| Poster | the cover inside the file → `Song.jpg` beside it → `cover.jpg` in the folder → `<Album>.jpg` → iTunes Search API (upscaled to 600×600, cached on disk) |
| Lyrics | the lyrics inside the file's tags → `Song.lrc` beside it → `Song.txt` beside it → LRCLIB (timed, matched on artist + title + album + duration) → lyrics.ovh (plain text) |

Lyrics found online are written back next to the audio as a `.lrc`, so the match is permanent and
other players benefit too. Nothing in this chain can stop an import: a track with no artwork and no
lyrics is still a track.

---

## Platform notes

- **Deployment target is iOS 14.** ffmpeg-kit — the engine behind the MP3 converter — requires it.
  Fine on Xcode 26. It would be a hard error on Xcode 27, which requires iOS 15+ — so stay on the
  `macos-15` runner.
- **Flutter stays at 3.44.4.** Newer versions support *building for* iOS 27 as a deployment target,
  which is not what is needed here: iOS has always run apps built against older SDKs.