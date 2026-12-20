# Seurat

A free recreation of the Windows 10-era ribbon bitmap painter for Mac (and later iPad), in SwiftUI. Bundle ID `wales.rowlands.seurat`; website files in `website/seurat/` (served at rowlands.wales).

## Current focus

**Mac first, iPad alongside.** The Mac app is the priority; keep the iPad build (`Seurat/Canvas/CanvasScrollView+iOS.swift` and the `#if os(iOS)` branches) working with each change, and check it on the iPad simulator when a change touches the shared UI.

## Layout

- `Packages/SeuratEngine/` — UI-free drawing engine: `Bitmap` (premultiplied 0xAARRGGBB pixels), tools, `ShapeSession`, `SelectionSession`, brushes, transforms, file formats. Has the unit tests.
- `Seurat/` — the SwiftUI document app. `CanvasEditor` turns pointer input into engine calls and owns undo; `Seurat/Canvas/` holds the platform canvas views; `Seurat/Ribbon/` the toolbar (`Toolbar.swift`, one row of captioned groups, with Undo, Redo and Share first, that fits the window by taking the first of its regular, compact, tight and narrow layouts that fits, then scrolling; the Mac window has no toolbar of its own, as one hid the window buttons in full screen) and the dialogs.
- `project.yml` — xcodegen spec. The `.xcodeproj` is generated: edit `project.yml`, then run `xcodegen generate`. Never hand-edit `project.pbxproj`.

## Commands

```bash
# Engine tests (fast, no app needed)
cd Packages/SeuratEngine && swift test

# Mac build
xcodegen generate
xcodebuild -scheme Seurat -destination 'platform=macOS' -derivedDataPath build CODE_SIGN_IDENTITY=- build

# iPad build (then delete build-ios)
xcodebuild -scheme Seurat -destination 'generic/platform=iOS Simulator' -derivedDataPath build-ios CODE_SIGNING_ALLOWED=NO build
```

Run `swift test` after any engine change and the Mac build after any app change, before saying a change is done.

## Conventions

- British English in UI text and comments (colour, Colour 1/Colour 2, centre, grey).
- Comments explain *why*, in plain sentences; match the existing style.
- Engine code stays free of SwiftUI/AppKit/UIKit; CoreGraphics, ImageIO and CoreText are fine.
- Pixel loops: work on `pixels` directly and keep them allocation-free; the engine is always built `-O`.
- Bitmaps are premultiplied. Use `Bitmap.composite(_:over:)` when laying partly see-through pixels over the picture, never `| 0xFF00_0000`.
- Every edit to the picture goes through `SeuratDocument.edit` plus `registerUndo`, so undo, autosave and redraw stay correct. Live shapes and selections use one uncompacted undo record, compacted on commit.
- The canvas size limit is `CanvasEditor.maximumSide` (20,000px). Anything that can grow the picture (resize, skew, paste, open) must respect it.
- Add or extend XCTest cases in `Packages/SeuratEngine/Tests` for engine behaviour changes.
- Commit in small steps with short imperative messages, as in the existing history.

## Roadmap

See README.md: milestones 1–8 are done. Next are 9 (beta and App Store launch) and 10 (more shapes, textured outlines, wallpaper, invert colours).

## Known issues

- Brushes (other than the airbrush) redraw the whole stroke on every movement (`BrushStroke.render`), so very long strokes can lag on big pictures.
