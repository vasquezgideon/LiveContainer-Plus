# Architecture

LiveContainer Plus does not fork LiveContainer. `patcher/apply.py` modifies a checkout of LiveContainer's source and adds
new files, so the same patches can be applied to different LiveContainer versions.

## Layout

```
.github/workflows/   build.yml (source build), patch-ipa.yml (lite IPA patch)
scripts/             fetch-source.sh, pick-xcode.sh and apply.sh, the steps of build.yml
patcher/apply.py     the patch engine and the feature groups
payload/window/      window management: C and Objective-C, copied into LiveContainerSwiftUI/LCPlus/
payload/swift/       settings, dock, workspaces and home screen, copied to the same folder
payload/objc/        code appended to LCBootstrap.m (runs inside guest apps) and to the Sources add-on
lite/                window-menu library and Mach-O injector for the IPA-only workflow
tests/               tests of the snap engine
tools/               selftest.sh and syntax_check.py
```

## Patch engine

Edits are anchored on method names and unique statements, never on line numbers. Each feature group is applied as a unit:
if one anchor is missing because LiveContainer changed that code, the group is rolled back, listed as skipped in the release
notes and shown as a warning on the run, and the other groups are still applied. `--strict` turns a skipped group into a
failure. If no feature fits, the run always fails.

`LiveContainerSwiftUI/LCPlus/` is compiled by the Xcode project automatically, so the project file needs no new entries.

## Feature groups

| Group | Stock files it touches |
|---|---|
| `branding` | `Global.xcconfig`, display name, SideStore references, library identifiers |
| `windows` | `DecoratedAppSceneViewController`, `VirtualWindowsHostView`, `MultitaskDockView`, `LCUtils`, bridging header |
| `multi_instance` | `MultitaskManager`, `AppSceneViewController`, `LCBootstrap`, `LiveProcess/main.m`, `LCAppModel`, dock identities |
| `audio` | guest options only |
| `appearance` | app list, Settings, Sources, Tweaks and their sub-pages |

`windows` and `audio` both pass options to the guest process: the host puts them into the launch request, `LiveProcess`
stores them, and `LCBootstrap` applies them before the app starts.

## Window management

- `LCPlusSnapEngine` is plain C without any UI: rectangles in, rectangles out. Places are stored as fractions of the work area,
  so a window keeps its place when the dock collapses or the device rotates. It is covered by `tests/snap_engine_test.c`.
- `LCPlusWindow` is a category on the stock window controller. The patched stock methods call into it and fall back to their
  original behavior when it returns `NO`.
- `LCPlusWindowUI` draws the bar, handles, guides, previews, snap bar and layout picker; `LCPlusOverview` is the overview.
- `LCPlusConfig` is the only place that reads window settings and holds their defaults.
- Touches on an app go straight to its process. The guest code reports touches and its keyboard to the host with Darwin
  notifications named after the process id.

## LiveContainer versions

- After 3.8.0 the multitasking files moved into `LiveContainerSwiftUI/`, the app list became a UIKit grid, and Sources
  became an add-on with its own binary. The patcher looks for either layout.
- The home screen has one variant per app list: `LCPlusHomeGrid` for the grid, `LCPlusHomeList` for the older list, plus
  `LCPlusBannerSwiftUI` or `LCPlusBannerUIKit` for its rows. Only the matching files are copied.

## Adding a patch

Add the new source to `payload/`, then add the anchored edits to a group in `patcher/apply.py` using the `Workspace` helpers
(`literal`, `regex`, `insert_before`, `insert_after`, `add_file`). Run `tools/selftest.sh` before building.
