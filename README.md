# Seurat

A free, pixel-exact recreation of the classic (Windows 98/XP-era) bitmap painter for Mac and iPad, with Apple Pencil support. Named after Georges Seurat, whose pointillism was pixel art a century early.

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
4. Look & feel — retro tool box, colour box, status bar, original icons (Mac + iPad layouts)
5. Selection & clipboard
6. Text, brushes & Image menu
7. Pencil & iPad polish — pressure option, double-tap/squeeze, hover, gestures
8. Beta & App Store launch
9. The full 16 tools
10. Beyond classic — skins, wallpaper, optional extras
