# Features

Window settings are in **Settings → Multitask** (section *LiveContainer Plus*), the home screen in
**Settings → Appearance**.

## Moving and snapping

| What | How it works |
|---|---|
| Magnet | Edges are held by the screen edges, other windows, the screen center, and halves, thirds and quarters. Fast moves pass through; a small pull releases the window. Strength 0–32 pt. |
| Screen edges | Drag to the left or right edge for a half, a corner for a quarter, the top for full screen, the bottom for the lower half. A preview shows the result. |
| Fill the free space | Next to a window that is already snapped, the new one takes what is left: beside a third it becomes two thirds. |
| Snap bar | Appears at the top while dragging. Drop the window on a cell of any layout. Each layout can be turned off. |
| Flick | Throw a window at an edge or corner to snap it there. |
| Swap | Dropping a snapped window on another snapped window's place exchanges the two. |
| Detach | A snapped or full-screen window gets its previous size back when it is dragged away. |
| Fixed grid | 2 × 1 to 4 × 4, or custom up to 8 × 8. Windows always settle on its cells. |

Layouts: halves, thirds, quarters, 2/3 + 1/3, main + stack, fourths, 3 × 3, 4 × 4 and the custom grid.

## Resizing

Every edge and corner resizes. Windows that share an edge resize together, so tiled layouts stay closed. A size close to a
half, third or quarter becomes exactly that on release. The app redraws while it is being resized.

## Windows

- **Window bar**: Plus or system style; glass, blur or solid; symbols, dots or plain buttons, left or right; height; app
  icon. Shown always, while the dock is open, or never (handle only).
- **Bar menu**: layouts, full screen, overview, keep on top, lock position, opacity, new window, restart app, and
  LiveContainer's own entries (PID, picture in picture, scale). Holding the zoom button offers the half-screen places.
- **Handle**: a window without a bar has a small handle at the top. Drag to move, tap to show the bar for a moment,
  double-tap for the action chosen in settings.
- **Style**: accent color, corner radius, border, gap, shadow, highlight of the active window, dimming of the others.
- **Focus**: touching an app brings its window to the front.
- **Keyboard**: a window that would be covered by its keyboard moves up while typing.
- **New windows** open at the app's last place, cascaded or centered. An occupied place is avoided.
- **Tiling**: automatic, columns, rows, main + stack or cascade, on demand or after every opened and closed window.
- **Stopped apps** show Reopen and Close.

## Overview, dock and workspaces

- **Overview** shows all open windows side by side. Tap one to switch, swipe up to close it.
- **Dock**: overview and layouts buttons, numbers on further windows of the same app, a mark on the active one. Tapping the
  active app minimizes it. Holding an app opens its menu.
- **Dock collapsed**: windows use the whole screen, with the device's own insets and square corners at the screen edges, like
  an app that was started full screen.
- **Workspaces** save the open windows with their places. Opening one arranges what is open and starts what is missing. Locked
  and hidden apps ask for authentication.

## Several windows of one app

Running an app that is already open starts another window, up to 16. All windows of an app share its data folder. Apps that
keep a database open can interfere with a second copy of themselves.

## Audio in several windows

Each window is its own process, and iOS pauses one when another starts to play. Windows ask to be mixed with others instead.

## Home screen

- **Background**: black, gradient, an image with blur and dim, or the system default, on all tabs
- **List**: glass bars with version, container and run button
- **Grid**: normal (4), large (3), XL (2) or 1–8 columns, with or without names

Liquid Glass follows the Clear/Tinted preference in the iOS settings and has its own tint slider. Before iOS 26 a blur is
used.

## Limits

- Virtual windows only, which is the default on iPhone. Native iPad windows are unchanged.
- An app decides itself how it draws at small sizes. The window scale helps with those that don't adapt.
