# Seurat

A free recreation of the Windows 10-era bitmap painter (ribbon interface) for Mac and iPad, with Apple Pencil support. Smooth drawing by default, with a pixel-sharp option for a retro look. Named after Georges Seurat, whose pointillism was pixel art a century early.

- **The classic ribbon painter**: pencil, fill, text, eraser, brushes, 22 shapes that stay editable after drawing, selections, crop, resize, skew and rotate
- **Smooth or pixel-sharp**: anti-aliased drawing by default, or crisp pixels for a retro look
- **Erase object**: click something in a photo, or brush over it, and Seurat takes it out and fills in behind it
- **Clone**: click a spot, then brush a copy of it in somewhere else
- **Accessible colours**: check a primary and a background colour are easy to read together, and fix either one with a click
- **Hide** part of a screenshot: blur, pixelate or black it out
- **Smart tools on the device**: lift a subject out or remove its background, copy the text in a picture, and AI Enlarge to make pictures bigger without blurring
- **Opens and saves** PNG, JPEG, GIF, BMP, TIFF and HEIC, with photos turned the right way up
- **A toolbar that fits the window**, from a big display down to a small one

**[⬇ Download Seurat for Mac](https://github.com/tayvee-create/seurat/releases/latest/download/Seurat.dmg)**: free, signed and notarised, for macOS 14 or later.

Coming to the Mac App Store as **Seurat Paint**. [Support](https://docs.google.com/document/d/1LDsKNXh4JjGJxg2unxQJo2ls_w-S7n0IkK455lpy7OM/edit) · [Privacy policy](https://docs.google.com/document/d/1_jrV98tFZ_yAEJDKXY6u3t7E1S2n29OyNvF1pr-fj8Y/edit)

![Erase object: a seagull marked for erasing, and the photo after it's gone](appstore/mac-screenshots/1-erase.png)

| | |
|---|---|
| ![Clone: a second seagull brushed in beside the first](appstore/mac-screenshots/2-clone.png) | ![Remove background: a puppy on a plain yellow background](appstore/mac-screenshots/3-subject.png) |
| ![Accessible colours: checking a primary and a background colour](appstore/mac-screenshots/4-colours.png) | ![Hide: private details in a booking pixelated, blurred and blacked out](appstore/mac-screenshots/5-hide.png) |

![Drawing in Seurat: a house on a hillside](appstore/mac-screenshots/6-paint.png)

## Download

**[⬇ Download Seurat for Mac](https://github.com/tayvee-create/seurat/releases/latest/download/Seurat.dmg)** (always the latest version). It runs on macOS 14 Sonoma or later, on Apple silicon and Intel Macs. Release notes and older versions are on the [Releases page](https://github.com/tayvee-create/seurat/releases).

1. Open the `.dmg` and drag Seurat onto the Applications folder.
2. Open Seurat. It's signed and notarised by Apple, so it opens straight away with no security warning.

## Layout

- `Packages/SeuratEngine` — UI-free drawing engine (pixel buffer, tools, file formats). `swift test` runs its tests.
- `Seurat/` — the SwiftUI document app shared by Mac and iPad, plus a platform canvas view each (`Seurat/Canvas`).
- `project.yml` — xcodegen spec; the `.xcodeproj` is generated, so edit this and run `xcodegen generate`.

## Build

```bash
xcodegen generate
xcodebuild -scheme Seurat -destination 'platform=macOS' -derivedDataPath build CODE_SIGN_IDENTITY=- build
xcodebuild -scheme Seurat -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -derivedDataPath build build
```

`scripts/build-dmg.sh` makes the signed, notarised download (`build/Seurat-<version>.dmg` and `build/Seurat.dmg`).

## Milestones

1. **Foundations** — multiplatform document app, shared engine, crisp pixel zoom, PNG open/save ✅
2. **Core drawing** — pencil, line, eraser, fill, pick colour, undo/redo; unified mouse/touch/Pencil input ✅
3. **Shapes** — rectangle, ellipse, rounded rectangle; fill modes, line widths ✅
4. **Ribbon interface** — Home/View tabs, Size, Colour 1/2, 20-colour palette + custom, Edit colours, status bar with zoom slider ✅
5. **Smooth drawing** — anti-aliased shapes and brush, with a pixel-sharp setting ✅
6. **Core shapes, editable after drawing** — curve, polygon, triangles, diamond, pentagon, hexagon, arrows; outline/fill solid or none ✅
7. **Selection & Image** — rectangle/free-form select, transparent selection, clipboard, crop, resize/skew, rotate/flip, text ✅
8. **Brushes & Apple Pencil** — brush types, magnifier, pressure, double-tap/squeeze, hover, gestures ✅
- **Pre-launch extras** — BMP/JPEG/GIF/TIFF/HEIC, big-picture performance, app icon, brush gallery, print, share, Image Properties and canvas handles, drag and drop, rulers, gridlines, full screen, zoom to 2000% ✅
9. Beta & App Store launch
- **1.1** — stars, speech bubbles, heart, lightning; Erase object; hide part of a picture; New from Clipboard; Include canvas in Resize and Skew ✅
- **1.2** — Clone tool ✅
- **1.3** — Accessible colours as a pair, with fixes; basic colours join Better colours ✅
- **1.3.1** — Create image makes drawings only, and Seurat no longer hands it your picture ✅
10. Extras — textured outline/fill; invert colours

## Credits

AI Enlarge (Resize and Skew) runs Real-ESRGAN's compact general model,
`realesr-general-x4v3` (© 2021 Xintao Wang, BSD 3-Clause), converted to Core ML
as `Seurat/Enlarge4x.mlpackage`. Erase object runs MI-GAN (© 2024 Picsart AI Research,
MIT), converted to Core ML as `Seurat/EraseFill.mlpackage`. Both licences ship in
`Seurat/Credits.rtf`, which the Mac About window shows.
