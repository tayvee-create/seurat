# Seurat

A free recreation of the Windows 10-era bitmap painter (ribbon interface) for Mac and iPad, with Apple Pencil support. Smooth drawing by default, with a pixel-sharp option for a retro look. Named after Georges Seurat, whose pointillism was pixel art a century early.

Coming to the Mac App Store as **Seurat Paint**. Support and privacy: [rowlands.wales/seurat](https://rowlands.wales/seurat/).

![Seurat on the Mac](appstore/mac-screenshots/1-paint.png)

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
10. Remaining shapes & extras — stars, callouts, heart, lightning; textured outline/fill; set as wallpaper; invert colours

## Credits

AI Enlarge (Resize and Skew) runs Real-ESRGAN's compact general model,
`realesr-general-x4v3` (© 2021 Xintao Wang, BSD 3-Clause), converted to Core ML
as `Seurat/Enlarge4x.mlpackage`. The licence ships in `Seurat/Credits.rtf`, which the
Mac About window shows.
