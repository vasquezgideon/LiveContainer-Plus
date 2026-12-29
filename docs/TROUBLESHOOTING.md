# Troubleshooting

## The build fails

If the *prepare* job fails, its last lines name the anchors that no longer fit; choose another version. If *build* fails, open
the run summary: it lists the first compiler errors. The full log is the `build-log` artifact. A feature that does
not compile on a given LiveContainer version can be switched off with its `f_*` option while the rest still builds.
Include the log when reporting an issue.

## A feature is missing from the build

The release notes list every feature as *Applied* or *Skipped*. A skipped feature means LiveContainer changed the code the
patch relies on. Build another version (`channel`, `ref`) or open an issue with the notes.

## SideStore reports `VerificationError`

The cause is not confirmed. A changed bundle identifier is the first thing to rule out: build with
`bundle_id = com.kdt.livecontainer` and install again. When reporting it, include the build options, whether the error
appeared while installing or refreshing, and the variant (`LiveContainer` or `LiveContainer+SideStore`).

## Windows pause each other's audio

Check Settings → Multitask → *Audio in multiple windows*. To find out what an app asks for, turn on *Diagnostic log*, open the
app again and reproduce the problem. `Documents/LCPlus.log` in the app's data folder then lists its audio requests and the
interruptions sent by iOS. Apps that look for other copies of themselves can still conflict.

## Windows of one app disturb each other

They share the app's data. Close the extra windows or turn off *Multiple windows per app*.

## A window doesn't come to the front, or ignores the keyboard

Both rely on code inside the app's process. They work for apps opened after the update; close and reopen the app.

## A window is lost or has an odd size

Dock → Layouts → **Tile** arranges all windows. *Reset Settings* restores the defaults and keeps workspaces and the background.

## The lite IPA workflow fails

The workflow prints the Xcode version and the full compiler command. If the compile step fails, the error lines in that
step show the cause. If the injection step fails with "not enough free space", the app's binary has no room for another
load command and cannot be patched this way; use the source build instead.
