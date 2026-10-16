# Rhymez

A personal music player for iOS. Import audio from anywhere on your phone, and it works out the
name, artist, album, artwork and lyrics on its own.

Built and installed entirely from Windows — no Mac, no paid Apple Developer account.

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

Two routes, both working without a laptop:

1. **Files app picker** (primary). The iOS picker reaches iCloud Drive, Google Drive / Dropbox /
   OneDrive, "On My iPhone", external storage, and SMB servers you connected. Pick files, and Rhymez
   copies them into its own storage so it owns them permanently. No permission prompts ever again.
2. **`On My iPhone / Rhymez`** in Windows Explorer or Finder (`Info.plist` already enables this). The
   bulk route — drop a whole library in, no selecting files one by one.

---

## Platform notes

- **Deployment target is iOS 13.** Fine on Xcode 26. It would be a hard error on Xcode 27, which
  requires iOS 15+ — so stay on the `macos-15` runner.
- **Flutter stays at 3.44.4.** Newer versions support *building for* iOS 27 as a deployment target,
  which is not what is needed here: iOS has always run apps built against older SDKs.