# Changelog

## 2.0.0

Windows

- New snap engine: magnet with adjustable strength, edges and corners with preview, snap bar with layouts, flick, swap, fill
  the free space, detach to the previous size
- Resize from every edge, linked resizing of neighbors, live redraw, size display
- New window bar with menu, handle for windows without a bar, window style settings with preview
- Overview, automatic tiling, workspaces, last position per app
- Touching an app brings its window to the front; windows move above the keyboard
- Dock: overview and layouts buttons, menu on every app, status marks
- Fixed: windows jumping back while they are moved or resized; free windows being pulled into a fraction everywhere

Home screen

- Background blur, dim and gradient
- Settings and Appearance use the same column setting as LiveContainer

Build

- Fits the restructured nightly source (December 2026) and 3.8.0. The previous version skipped nearly every feature on nightly
- Fixed: stable builds contained code for a banner that 3.8.0 does not have
- Xcode and runner follow the LiveContainer version
- Skipped features are shown as warnings; a run in which nothing fits fails
- Fixed: `channel = stable` for repositories without a release

Changed options: `f_snapping`, `f_scale` and `f_dock` are now `f_windows`.

## 1.0.2

- Grid layout: the long-press menu now matches the list layout (containers, open data folder, run or multitask,
  add to Home Screen with copy launch URL / save icon / create app clip, settings, uninstall)

## 1.0.1

- Use your own source by attaching `source.zip` to a release (`source = release`); missing submodules and build scripts
  are completed automatically from the official repository's pins
- Source fetching moved to `scripts/fetch-source.sh`
- Lite workflow: built-in Mach-O injector replaces the third-party `insert_dylib` build, Xcode selection and compiler
  diagnostics added

## 1.0.0

Initial release.

- Multiple instances per app (up to 16) with shared data
- Concurrent audio and video across windows
- Window snapping: edges, center, neighboring windows, smart fractions, configurable grids, presets, Tile all
- Full-screen windows when the dock is collapsed
- Dock controls and default window scale
- Custom background, Liquid Glass banners and grid home screen
- Branded build (LiveContainer Plus, `com.kdt.livecontainer.plus`)
- Build workflow with stable/nightly channels, LiveContainer and LiveContainer+SideStore packages, and official, mirror,
  fork, release asset or URL sources
- Lite workflow that adds a window menu to an existing IPA
