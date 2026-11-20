# Rhymez UI implementation review — 2026-11-21

Final result: passed

Scope: combined original Immersive Player and Quick Library concepts, adapted to the existing Flutter iOS app. The user's latest instruction explicitly defers Liquid Glass. This is a native Flutter source change, not a website or a browser prototype.

## Visual truth and captured state

- Library reference: `C:\Users\alaa\.codex\generated_images\01a1fa9e-55a2-7a12-98b0-afb914575bdf\exec-4447f875-f4be-43e3-8d97-1d4d6f2c0eb1.png` (853 × 1844 pixels).
- Player reference: `C:\Users\alaa\.codex\generated_images\01a1fa9e-55a2-7a12-98b0-afb914575bdf\exec-0ed90a07-033e-43c1-b3ba-1a7123717fa2.png` (852 × 1846 pixels).
- Real Flutter implementation renders: `C:\Users\alaa\Desktop\STUDIO\Rhymez-ui-20261121\ui-review\library-390.png` and `player-390.png` (each 780 × 1688 pixels).
- Small-screen renders in the same folder: `library-320.png` and `player-320.png` (each 640 × 1136 pixels).
- Logical viewports: 390 × 844 and 320 × 568. Flutter capture scale is 2 physical pixels per logical pixel. Reference densities normalize to approximately 2.18 pixels per logical pixel at 390 wide; comparison used layout proportions and logical sizes, not raw pixel positions. CSS sizes do not apply to this Flutter app.
- Captured state: populated library, active song, mini-player visible; expanded player at 1:24 of 4:20, active synchronized lyric. Test artwork deliberately uses the supplied Rhymez icon; production artwork comes from imported tracks. Fixture songs and artwork are not added to the user's library or bundled as demo music.
- Full-view evidence: opened both selected references and both final implementation renders together, after separately inspecting small-screen renders. Focused checks covered the header/search/list, persistent bottom controls, player buttons, timer actions and lyrics. No image approximation was used for actual controls; Flutter's existing Material icon font supplies the UI glyphs.

## Required visual surfaces

- Typography: strong library/title hierarchy, readable metadata, restrained tracking, and explicit control-label font inheritance. Captures use the SDK's Roboto font; final iOS system typography still needs a device check. This expected platform difference is not a claim of pixel-identical reproduction.
- Layout: compact, scrollable song list; existing Artists browsing retained alongside Songs/Albums/Playlists. Navigation and mini-player remain available on detail pages. Expanded player stays scrollable on smaller displays; action sheets scroll when space is limited. All three player secondary actions fit at 390 wide.
- Colors: near-black library surface, pink `#FF2D55` accents, solid dark-wine player background and muted secondary text. No glass, refraction, blur dependency or generated gradient imitation was introduced.
- Images: real file artwork pipeline verified using an existing raster asset; missing artwork retains a standard music-note fallback. Generated sample album photographs are conceptual data, not required application assets. Live imported covers remain the source of truth.
- Copy: product labels stay concise. Imports, empty states and playback errors communicate actual supported actions. UI no longer claims every indexed file is necessarily available offline. Full lyrics are not truncated to eight lines.

## Iterations and findings

1. Fixed the original Playing/YouTube mismatch by making Library, Search and Imports the main destinations and presenting Now Playing as its own route.
2. Initial capture harness omitted the icon font and left file images pending. Corrected font loading and preloaded the exact file-image cache key before rendering. Final renders show real glyphs and raster artwork.
3. Fixed player action-label font inheritance and the secondary-action wrap so Lyrics, Queue and Sleep timer fit on one row at the main viewport.
4. Kept the mini-player outside a nested content navigator so artist/album/playlist browsing does not hide playback access. A regression test covers opening the player from an artist page.
5. Playlist creation flow exposed a small-screen action-sheet overflow. Converted song-options and timer sheets to scrollable lists; the end-to-end test now passes.
6. Reduced song-row density toward the compact selected library concept. A partially visible last row is ordinary scrollable list content; it does not cover or displace persistent controls.

No remaining actionable P0/P1/P2 visual findings in the checked states. Exact artwork, record ordering, the retained Artists tab, and platform typography are intentional data/product adaptations.

## Functional validation

- `flutter analyze --no-pub`: no issues.
- `flutter test --no-pub --dart-define=RHYMEZ_CAPTURE_UI=true`: 13 tests passed, including the optional render-capture check. The render harness stays in the staging workspace; the original app receives 12 ordinary regression tests.
- Covered: library filtering/clear, artist browsing, Imports destination, player open/close with previous tab retained, persistent mini-player on artist pages, playlist creation/addition through the UI, favorite/playlist persistence across controller reload and metadata replacement, duplicate playlist prevention, removal persistence, player control wiring, sleep timer selection/cancel, full lyrics, and schema 2 → 3 migration without losing existing songs.
- Audio controls call the installed `just_audio` 0.10.6 APIs. Tests substitute playback for deterministic UI checks; real iOS playback, queue mutation, background audio and timer behavior still need device validation.
- Context7 was not available. Used installed SDK/package source and official versioned package documentation as the API fallback; no dependency versions changed.

## Remaining device checks

- Build and install an iOS IPA on the current CI toolchain, then exercise real audio, lock-screen metadata, shuffle/repeat, queue edits and background sleep timer behavior.
- Check iOS system fonts, safe areas, VoiceOver and large Dynamic Type on a real phone. No claim of full accessibility compliance is made from offscreen renders.
- The SDK remains Flutter 3.44.4. Dark Home Screen icon configuration and Liquid Glass are separate deferred work.
