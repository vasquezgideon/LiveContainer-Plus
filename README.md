# LiveContainer Plus

Multitasking and home screen enhancements for [LiveContainer](https://github.com/LiveContainer/LiveContainer), applied to
LiveContainer's own source and built with a single GitHub Actions workflow. When LiveContainer updates, run the workflow
again.

**Status:** beta. The patches fit LiveContainer 3.8.0 and the nightly source as of December 2026. See [Troubleshooting](docs/TROUBLESHOOTING.md) if a build or a feature misbehaves.

## Features

**Windows**

- Snap to edges, corners, other windows, halves, thirds, quarters or a grid, with a live preview and a snap bar of layouts
- Resize from every edge; neighboring windows resize together
- Overview of all windows, automatic tiling, and workspaces that reopen a saved set of apps in place
- Full-screen windows when the dock is collapsed, matching a full-screen launch
- Up to 16 windows of the same app, sharing its data, with audio and video playing side by side
- Window style: bar, buttons, glass, accent color, corners, border, gaps, shadow, dimming, animation

**Home screen**

- Background image with blur and dim, gradient, black or system default, on every tab
- List with Liquid Glass bars, or a grid from 1 to 8 columns, with or without names

All features and settings: [docs/FEATURES.md](docs/FEATURES.md).

## Getting started

1. Create a repository from this folder. A public repository is recommended; GitHub-hosted macOS runners are free for
   public repositories.
2. Open **Actions → Build LiveContainer Plus → Run workflow**, choose the options and start the build.
3. Download the IPA from **Releases** and install it with SideStore.

The default build is named **LiveContainer Plus** with bundle identifier `com.kdt.livecontainer.plus`, so it installs
next to stock LiveContainer as a separate app. To update stock LiveContainer in place, set `bundle_id` to
`com.kdt.livecontainer`.

## Build options

| Option | Values |
|---|---|
| `source` | `official`, `mirror`, `fork`, `release`, `url` |
| `channel` | `nightly` (latest commit) or `stable` (latest release); applies to `official`, `mirror` and `fork` |
| `package` | `both`, `LiveContainer`, `LiveContainer+SideStore` |
| `fork_repo` | `owner/name`, for `source = fork` |
| `release_tag` | release that holds your `.zip`, for `source = release` (empty = newest release with a `.zip`) |
| `source_url` | https link to a source `.zip`, for `source = url` |
| `ref` | optional branch, tag or commit; overrides `channel` |
| `app_name`, `bundle_id` | branding; extensions and libraries follow the bundle identifier |
| `f_windows`, `f_multi_instance`, `f_audio`, `f_appearance` | switch individual features off |
| `xcode` | Xcode version; empty = the version the chosen LiveContainer source is built with |
| `strict` | fail instead of skipping a feature that does not fit the chosen LiveContainer version |
| `dry_run` | apply the patches and publish the patched source without building |

### Using your own source

1. In your repository open **Releases → Draft a new release**, pick any tag (for example `source`), attach your
   LiveContainer or LiveContainer + SideStore source as **`source.zip`**, and publish (a pre-release or draft works too).
2. Run **Build LiveContainer Plus** with `source = release`.

The zip can be a plain GitHub "Download ZIP". Whatever it lacks is added automatically: missing submodules and the build
scripts are fetched at the versions pinned by the official LiveContainer repository. Folders that are present in your zip
are never replaced, so modified submodules are kept. Choose `package = LiveContainer+SideStore` (or `both`) to build the
SideStore variant.

Other ways to supply a source: `source = fork` with `fork_repo = owner/name` (your own GitHub repository), or
`source = url` with a link to a hosted `.zip`. More detail: [docs/BUILDING.md](docs/BUILDING.md).

## Compatibility

- Multitasking features use LiveContainer's virtual windows (the default on iPhone). Native iPad windows are unchanged.
- Window features need iOS 16. Liquid Glass needs iOS 26; earlier versions use a blur.
- A feature whose patch no longer fits a given LiveContainer version is skipped and listed in the release notes; the rest of
  the build proceeds.

## Documentation

- [Features](docs/FEATURES.md)
- [Building and sources](docs/BUILDING.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Troubleshooting](docs/TROUBLESHOOTING.md)
- [Changelog](CHANGELOG.md)

## License

Released under the GNU Affero General Public License v3.0, the same license as LiveContainer. See [LICENSE](LICENSE) and
[NOTICE](NOTICE).
