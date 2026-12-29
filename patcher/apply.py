#!/usr/bin/env python3
"""
LiveContainer Plus patcher.

Applies feature groups to a LiveContainer source tree through anchored edits (method names and unique
statements, never line numbers). Every group is transactional: if an anchor is missing because a LiveContainer
version changed that code, the whole group is rolled back and reported as skipped, and the remaining groups
are still applied.

usage: apply.py --lc <LiveContainer checkout> [--features windows,multi_instance,audio,appearance] [--strict] [--report report.md]
               [--app-name NAME] [--bundle-id ID]
"""
import argparse
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PAYLOAD = os.path.normpath(os.path.join(HERE, "..", "payload"))

ALL_FEATURES = ["windows", "multi_instance", "audio", "appearance"]
ALIASES = {"snapping": "windows", "scale": "windows", "dock": "windows"}   # names used by earlier versions

BOOT_M = "LiveContainer/LCBootstrap.m"
LPMAIN_M = "LiveProcess/main.m"
UTILS_M = "LiveContainerSwiftUI/Utilities/LCUtils.m"
BRIDGING_H = "LiveContainerSwiftUI/LiveContainerSwiftUI-Bridging-Header.h"
MODEL_SWIFT = "LiveContainerSwiftUI/Models/LCAppModel.swift"
VIEWS = "LiveContainerSwiftUI/Views/"
APP_LIST = VIEWS + "AppList/"
LIST_SWIFT = APP_LIST + "LCAppListView.swift"
SETTINGS_SWIFT = VIEWS + "Settings/LCSettingsView.swift"
MT_SETTINGS_SWIFT = VIEWS + "Settings/LCMultitaskSettingView.swift"
NEW_DIR = "LiveContainerSwiftUI/LCPlus"

STOCK_NAME = "LiveContainer"
STOCK_BUNDLE_ID = "com.kdt.livecontainer"
DEFAULT_NAME = "LiveContainer Plus"
DEFAULT_BUNDLE_ID = "com.kdt.livecontainer.plus"


class PatchError(Exception):
    pass


def payload(name, blocks=None):
    """Reads payload/{swift,objc,window}/<name>. With `blocks`, only the named // <x> ... // </x> parts are kept."""
    for sub in ("swift", "objc", "window"):
        path = os.path.join(PAYLOAD, sub, name)
        if os.path.isfile(path):
            with open(path, encoding="utf-8") as f:
                text = f.read()
            break
    else:
        raise PatchError("payload file missing: %s" % name)
    if blocks is not None:
        def keep(m):
            return m.group(2) if m.group(1) in blocks else ""
        text = re.sub(r"[ \t]*// <(\w+)>\n(.*?)[ \t]*// </\1>\n", keep, text, flags=re.S)
    return text


class Workspace:
    def __init__(self, root):
        self.root = root
        self.files = {}
        self.added = {}

    def snapshot(self):
        return dict(self.files), dict(self.added)

    def restore(self, snap):
        self.files, self.added = dict(snap[0]), dict(snap[1])

    def exists(self, rel):
        return rel in self.files or os.path.isfile(os.path.join(self.root, rel))

    def read(self, rel):
        if rel not in self.files:
            p = os.path.join(self.root, rel)
            if not os.path.isfile(p):
                raise PatchError("file not found: %s" % rel)
            with open(p, encoding="utf-8") as f:
                self.files[rel] = f.read()
        return self.files[rel]

    def literal(self, rel, old, new):
        text = self.read(rel)
        n = text.count(old)
        if n != 1:
            raise PatchError("%s: expected exactly 1 match of %r, found %d" % (rel, old[:70], n))
        self.files[rel] = text.replace(old, new, 1)

    def regex(self, rel, pattern, repl, flags=re.S):
        text = self.read(rel)
        ms = list(re.finditer(pattern, text, flags))
        if len(ms) != 1:
            raise PatchError("%s: expected exactly 1 match of /%s/, found %d" % (rel, pattern[:70], len(ms)))
        m = ms[0]
        out = repl(m) if callable(repl) else repl
        self.files[rel] = text[:m.start()] + out + text[m.end():]

    def regex_all(self, rel, pattern, repl, min_count=1, flags=re.S):
        text = self.read(rel)
        new, n = re.subn(pattern, repl, text, flags=flags)
        if n < min_count:
            raise PatchError("%s: expected at least %d match(es) of /%s/, found %d" % (rel, min_count, pattern[:70], n))
        self.files[rel] = new

    def has(self, rel, pattern, flags=re.S):
        return self.exists(rel) and re.search(pattern, self.read(rel), flags) is not None

    def replace_all(self, rel, old, new, min_count=1):
        text = self.read(rel)
        n = text.count(old)
        if n < min_count:
            raise PatchError("%s: expected at least %d match(es) of %r, found %d" % (rel, min_count, old[:70], n))
        self.files[rel] = text.replace(old, new)

    def insert_before(self, rel, anchor, text):
        self.literal(rel, anchor, text + anchor)

    def insert_after(self, rel, anchor, text):
        self.literal(rel, anchor, anchor + text)

    def add_file(self, rel, text):
        self.added[rel] = text

    def flush(self):
        for rel, text in list(self.files.items()) + list(self.added.items()):
            p = os.path.join(self.root, rel)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "w", encoding="utf-8") as f:
                f.write(text)


def first_of(ws, *attempts):
    """Run alternatives (for different LiveContainer versions); the first that fully applies wins."""
    errors = []
    for fn in attempts:
        snap = ws.snapshot()
        try:
            fn()
            return
        except PatchError as e:
            ws.restore(snap)
            errors.append(str(e))
    raise PatchError(" | ".join(errors))


# --------------------------------------------------------------------------- shared pieces

def mt(ws, name):
    """MultitaskSupport moved into LiveContainerSwiftUI/ after 3.8."""
    for folder in ("LiveContainerSwiftUI/MultitaskSupport/", "MultitaskSupport/"):
        if ws.exists(folder + name):
            return folder + name
    raise PatchError("%s not found" % name)


def add_swift(ws, *names):
    for name in names:
        ws.add_file(NEW_DIR + "/" + name, payload(name))


def ensure_guest(ws):
    """Options for the guest process: collected in the host, sent with the launch request, applied before the app starts."""
    scene = mt(ws, "AppSceneViewController.m")
    if "NSMutableDictionary *lcPlus = " in ws.read(scene):
        return
    ws.regex(
        scene,
        r"(NSMutableDictionary \*userInfo = @\{.*?\}\.mutableCopy;)",
        lambda m: m.group(1)
        + "\n    NSMutableDictionary *lcPlus = [NSMutableDictionary dictionary];\n"
        "    lcPlus[@\"log\"] = @([NSUserDefaults.lcSharedDefaults boolForKey:@\"LCPlusLog\"]);\n"
        "    userInfo[@\"lcPlus\"] = lcPlus;",
    )
    ws.insert_after(
        LPMAIN_M,
        '[lcUserDefaults setObject:appInfo[@"selectedContainer"] forKey:@"selectedContainer"];',
        '\n    [lcUserDefaults setObject:appInfo[@"lcPlus"] forKey:@"LCPlusGuest"];',
    )
    ws.insert_after(BOOT_M, "NSUserDefaults *lcUserDefaults;\n", payload("guest_boot.m"))
    # 3.8 calls this once; later versions call it a second time for helper extensions, which show no windows
    ws.regex(
        BOOT_M,
        r"(// hook NSUserDefault before running libraries' initializers\n)([ \t]*)(NUDGuestHooksInit\(\);)",
        lambda m: m.group(1) + m.group(2)
        + 'if (isLiveProcess) LCPlusGuestInstall([lcUserDefaults dictionaryForKey:@"LCPlusGuest"]);\n'
        + m.group(2) + m.group(3),
    )


def guest_option(ws, line):
    ensure_guest(ws)
    ws.insert_after(mt(ws, "AppSceneViewController.m"),
                    "NSMutableDictionary *lcPlus = [NSMutableDictionary dictionary];\n", "    " + line + "\n")


# --------------------------------------------------------------------------- groups

def g_core(ws):
    add_swift(ws, "LCPlusCore.swift")


def g_windows(ws):
    """Snapping, layouts, window style, dock and workspaces. The code is in payload/window; stock files only get calls into it."""
    dec = mt(ws, "DecoratedAppSceneViewController.m")
    host = mt(ws, "VirtualWindowsHostView.m")
    dock = mt(ws, "MultitaskDockView.swift")
    header = os.path.relpath(NEW_DIR + "/LCPlusWindow.h", os.path.dirname(dec))

    if re.search(r"-\s*\(void\)viewDidLayoutSubviews", ws.read(dec)):
        raise PatchError("%s: viewDidLayoutSubviews is taken" % dec)
    for name in ("layoutSubviews", "safeAreaInsetsDidChange"):
        if re.search(r"-\s*\(void\)%s" % name, ws.read(host)):
            raise PatchError("%s: %s is taken" % (host, name))

    # --- the window
    ws.insert_before(dec, "@interface DecoratedAppSceneViewController()\n", '#import "%s"\n\n' % header)
    ws.regex(dec, r"\n\n    return self;\n\}\n\n- \(void\)setupDecoratedView",
             "\n\n    [self lcPlusWindowDidLoad];\n    return self;\n}\n\n- (void)setupDecoratedView")
    ws.insert_after(dec, "- (void)moveWindow:(UIPanGestureRecognizer*)sender {\n", "    if([self lcPlusHandleMove:sender]) return;\n")
    ws.insert_after(dec, "- (void)resizeWindow:(UIPanGestureRecognizer*)sender {\n", "    if([self lcPlusHandleResize:sender]) return;\n")
    ws.insert_after(dec, "- (void)maximizeWindow {\n", "    if([self lcPlusHandleRestore]) return;\n")
    ws.regex(dec, r"(- \(void\)minimizeWindow \{\s*if \(self\.view\.hidden\) return;\n)",
             lambda m: m.group(1) + "    [self lcPlusWillMinimize];\n")
    ws.regex(dec, r"(- \(void\)touchesBegan:.*?)\[self\.view\.superview bringSubviewToFront:self\.view\];",
             lambda m: m.group(1) + "[self lcPlusActivate];")
    ws.literal(dec, "BOOL hideWindowBar = MultitaskDockManager.shared.isCollapsed && self.isMaximized;",
               "BOOL hideWindowBar = [self lcPlusHidesBar];")
    ws.literal(dec, "CGFloat navBarHeight = hideWindowBar ? 0 : 44;", "CGFloat navBarHeight = hideWindowBar ? 0 : LCPlusBarHeight();")
    ws.regex_all(
        dec,
        r"UIEdgeInsetsInsetRect\(self\.view\.window\.frame, (?:self\.view\.window\.safeAreaInsets|safeAreaInsets)\)",
        "LCPlusWorkArea(self.view.window)",
        min_count=4,
    )
    zero = r"settings\.peripheryInsets = UIEdgeInsetsZero;\s*settings\.safeAreaInsetsPortrait = UIEdgeInsetsZero;"
    ws.regex(dec, r"(- \(void\)updateWindowedFrameWithSettings:[^\n]*\{\n)\s*UIEdgeInsets safeAreaInsets = self\.view\.window\.safeAreaInsets;\n([^\n]*\n\s*)" + zero,
             lambda m: m.group(1) + m.group(2) + "[self lcPlusApplyInsets:settings];")
    ws.regex(dec, r"(// it seems some apps don't honor these settings[^\n]*\n\s*)" + zero,
             lambda m: m.group(1) + "[weakSelf lcPlusApplyInsets:settings];")
    ws.regex(dec, r"\[UIView animateWithDuration:0\.3 animations:\^\{\s*self\.view\.frame = frame;\s*\}\];",
             "[self lcPlusApplyStockFrame:frame];")
    ws.insert_after(dec, "self.pid = vc.pid;\n", "            [self lcPlusProcessStarted];\n")
    ws.insert_after(dec, "- (void)appSceneVCWillActivateScene:(AppSceneViewController *)vc {\n", "    [self lcPlusSceneWillActivate];\n")
    ws.insert_after(dec, "MultitaskDockManager *dock = [MultitaskDockManager shared];\n", "        [self lcPlusWindowDidClose];\n")
    ws.insert_after(dec, "[self.view insertSubview:label atIndex:0];\n", "        [self lcPlusShowStoppedView:label];\n")

    # --- edges can be grabbed from just outside a window
    ws.insert_before(host, "@implementation VirtualWindowsHostView\n", '#import "%s"\n\n' % header)
    ws.insert_after(
        host,
        "- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {\n",
        "    UIView *handle = LCPlusHandleForTouch(self, point);\n"
        "    if(handle) {\n        self.shouldForwardTapAction = YES;\n        return handle;\n    }\n",
    )

    # --- first position of a new window
    ws.insert_after(UTILS_M, '#import "LCAppInfo.h"\n', '#import "../LCPlus/LCPlusWindow.h"\n')
    ws.literal(UTILS_M, "launcherView.view.center = rootVC.view.center;", "[launcherView lcPlusPlaceNewWindowInView:rootVC.view];")

    ws.insert_before(BRIDGING_H, "\n#endif", '#include "LCPlus/LCPlusWindow.h"\n')

    # --- the dock
    ws.regex(
        dock,
        r"(@objc public func notifyDockCollapseChanged\(\) \{\s*self\.updateDockFrame\(\)).*?\n    \}\n",
        lambda m: m.group(1)
        + "\n        self.apps.forEach { app in\n"
        "            (app.view?._viewDelegate() as? DecoratedAppSceneViewController)?.updateVerticalConstraints()\n"
        "        }\n"
        "        LCPlusWindows.workAreaChanged()\n    }\n",
    )
    ws.regex(
        dock,
        r"(private func bringViewToFront\(_ view: UIView, in window: UIWindow\) \{.*?)\n    \}\n",
        lambda m: m.group(1) + "\n        LCPlusWindows.windowShown(view)\n    }\n",
    )
    ws.regex(
        dock,
        r"(MinimizeAllButtonView\(\)\s*\.onTapGesture \{\s*dockManager\.minimizeAllWindows\(\)\s*\})",
        lambda m: m.group(1) + "\n                        LCPlusDockTools()",
    )
    ws.regex(
        dock,
        r"\.onPressGesture\(\s*onPress: \{\s*isPressed = true\s*\},\s*onRelease: \{ location in.*?bringMultitaskViewToFront\(uuid: app\.appUUID, from: location\)\s*\}\s*\)\s*\.contentShape\(Rectangle\(\)\)",
        ".modifier(LCPlusDockIcon(app: app))",
    )
    ws.literal(dock, "max(self.apps.count + 1, 0)", "self.apps.count + 1 + LCPlus.dockToolCount")
    ws.literal(dock, "buttonSize * 2 + totalSpacingHeight", "buttonSize * CGFloat(2 + LCPlus.dockToolCount) + totalSpacingHeight")

    guest_option(ws, 'lcPlus[@"windowEvents"] = @YES;')
    for name in sorted(os.listdir(os.path.join(PAYLOAD, "window"))):
        ws.add_file(NEW_DIR + "/" + name, payload(name))
    add_swift(ws, "LCPlusBridge.swift", "LCPlusDock.swift", "LCPlusWorkspaces.swift", "LCPlusWindowSettings.swift")


def g_multi_instance(ws):
    manager = mt(ws, "MultitaskManager.swift")
    scene = mt(ws, "AppSceneViewController.m")
    dec = mt(ws, "DecoratedAppSceneViewController.m")
    dock = mt(ws, "MultitaskDockView.swift")

    # --- count windows per container instead of remembering a set
    ws.regex(
        manager,
        r"usingMultitaskContainers\.removeAll\(where: \{ c in\s*return c == container\s*\}\)",
        "if let i = usingMultitaskContainers.firstIndex(of: container) {\n            usingMultitaskContainers.remove(at: i)\n        }",
    )
    ws.insert_before(
        manager,
        "@objc class func isMultitasking() -> Bool {",
        "@objc(lcPlusInstanceCount:) class func instanceCount(container: String) -> Int {\n"
        "        return usingMultitaskContainers.filter { $0 == container }.count\n"
        "    }\n\n    ",
    )

    # --- host: tell the guest that its container is shared with another window
    ws.regex(
        scene,
        r"(NSMutableDictionary \*userInfo = @\{.*?\}\.mutableCopy;)",
        lambda m: m.group(1)
        + "\n    if([MultitaskManager lcPlusInstanceCount:_dataUUID] > 0) {\n"
        "        userInfo[@\"allowDuplicate\"] = @YES;\n    }",
    )
    unique = '[MultitaskManager lcPlusInstanceCount:self.dataUUID] > 1 ? [NSString stringWithFormat:@"%@-%@", self.dataUUID, self.identifier.UUIDString] : self.dataUUID'
    ws.literal(scene, "settings.persistenceIdentifier = self.dataUUID;", "settings.persistenceIdentifier = " + unique + ";")
    if ws.has(scene, r'self\.sceneID = \[NSString stringWithFormat:@"sceneID:%@-%@", @"LiveProcess", self\.dataUUID\];'):
        ws.literal(scene,
                   'self.sceneID = [NSString stringWithFormat:@"sceneID:%@-%@", @"LiveProcess", self.dataUUID];',
                   'self.sceneID = [NSString stringWithFormat:@"sceneID:%@-%@", @"LiveProcess", ' + unique + '];')

    # --- guest: skip the single-instance lock
    ws.insert_after(
        LPMAIN_M,
        '[lcUserDefaults setObject:appInfo[@"selectedContainer"] forKey:@"selectedContainer"];',
        '\n    [lcUserDefaults setObject:appInfo[@"allowDuplicate"] forKey:@"LCAllowDuplicate"];',
    )
    ws.regex(
        BOOT_M,
        r"\[LCSharedUtils setContainerUsingByLC:lcAppUrlScheme folderName:dataUUID auditToken:0\];",
        lambda m: 'if (![lcUserDefaults boolForKey:@"LCAllowDuplicate"]) {\n        ' + m.group(0) + "\n    }",
    )
    ws.literal(
        BOOT_M,
        "NSString* runningLC = [LCSharedUtils getContainerUsingLCSchemeWithFolderName:selectedContainer];",
        'NSString* runningLC = [lcUserDefaults boolForKey:@"LCAllowDuplicate"] ? nil : [LCSharedUtils getContainerUsingLCSchemeWithFolderName:selectedContainer];',
    )

    # --- every window gets its own id in the dock
    ws.insert_after(dec, "@property(nonatomic) NSString* dataUUID;", "\n@property(nonatomic) NSString* windowID;")
    ws.literal(
        dec,
        "[MultitaskDockManager.shared addRunningApp:windowName appUUID:dataUUID view:self.view];",
        "self.windowID = [MultitaskDockManager.shared lcPlusAllocateWindowID:dataUUID];\n"
        "    [MultitaskDockManager.shared addRunningApp:windowName appUUID:self.windowID view:self.view];",
    )
    ws.literal(
        dec,
        "[dock removeRunningApp:self.dataUUID];",
        "[dock removeRunningApp:self.windowID];\n        [dock lcPlusReleaseWindowID:self.windowID];",
    )
    ws.literal(dock, "findAppInfo(appName: appName, dataUUID: appUUID)",
               "findAppInfo(appName: appName, dataUUID: LCPlus.baseUUID(appUUID))")
    ws.literal(dock, "findAppInfo(appName: self.app.appName, dataUUID: self.app.appUUID)",
               "findAppInfo(appName: self.app.appName, dataUUID: LCPlus.baseUUID(self.app.appUUID))")

    # --- Run on a running app opens another window instead of focusing the first one
    for banner in (APP_LIST + "LCAppBanner/LCAppBannerViewController.swift", APP_LIST + "LCAppBanner.swift"):
        if ws.exists(banner):  # versions with an icon grid call runApp directly
            ws.regex(
                banner,
                r"\n([ \t]*)MultitaskManager\.isUsing\(container: currentDataFolder\)\s*\{",
                lambda m: "\n{0}MultitaskManager.isUsing(container: currentDataFolder),\n"
                          "{0}!LCPlus.canLaunchDuplicate(container: currentDataFolder) {{".format(m.group(1)),
            )
            break
    again = 'LCPlus.canLaunchDuplicate(container: currentDataFolder ?? "")'
    first_of(
        ws,
        lambda: ws.literal(
            MODEL_SWIFT,
            "let multitask = classicMode == 0 ? (multitask ?? shouldLaunchInMultitaskMode) : false",
            "let multitask = classicMode == 0 ? (multitask ?? (shouldLaunchInMultitaskMode || %s)) : false" % again),
        lambda: ws.regex(
            MODEL_SWIFT,
            r"let multitask = multitask \?\? shouldLaunchInMultitaskMode;?",
            "let multitask = multitask ?? (shouldLaunchInMultitaskMode || %s)" % again),
    )
    ws.regex(
        MODEL_SWIFT,
        r"(var found = false\n)(\s*if #available\(iOS 16\.1, \*\) \{\s*found = MultitaskWindowManager\.openExistingAppWindow\(dataUUID: dataUUID\))",
        lambda m: m.group(1)
        + "            if urlScheme == nil, LCPlus.canLaunchDuplicate(container: dataUUID) {\n"
        "                return false\n            }\n"
        + m.group(2),
    )
    ws.regex(
        MODEL_SWIFT,
        r"(,\s*)(var runningLC = LCSharedUtils\.getContainerUsingLCScheme\(withFolderName: fn\))",
        lambda m: m.group(1) + "!(multitask && LCPlus.canLaunchDuplicate(container: fn)),\n            " + m.group(2),
    )
    add_swift(ws, "LCPlusMultiInstance.swift")


def g_audio(ws):
    """Apps in different windows can play audio and video at the same time."""
    guest_option(ws, 'lcPlus[@"mixAudio"] = [NSUserDefaults.lcSharedDefaults objectForKey:@"LCPlusMixAudio"] ?: @YES;')


# ---- appearance

def home_grid(ws):
    """App list is a UIKit icon grid (after 3.8)."""
    layout, grid, cell = (APP_LIST + n for n in ("LCAppGridLayout.swift", "LCAppGridView.swift", "LCAppIconCell.swift"))
    # sizes
    ws.literal(layout, "var rowHeight: CGFloat { iconSide + Self.captionAndSpacing }",
               "var rowHeight: CGFloat { LCPlusHome.rowHeight(iconSide: iconSide, caption: Self.captionAndSpacing) }")
    ws.literal(layout, "self.columns = max(1, min(columns, Int(available / 48)))",
               "self.columns = LCPlusHome.columns(stock: max(1, min(columns, Int(available / 48))), width: available)")
    ws.regex(layout, r"iconSide = (floor\(min\(isPad \? \d+ : \d+, cellWidth \* [\d.]+\)\))",
             lambda m: "iconSide = LCPlusHome.iconSide(stock: %s, cellWidth: cellWidth, columns: self.columns)" % m.group(1))
    # cells
    ws.regex(cell, r"(private func iconFrame\(in bounds: CGRect\) -> CGRect \{\n)",
             lambda m: m.group(1) + "    if let frame = LCPlusHome.iconFrame(in: bounds) { return frame }\n")
    ws.regex(cell, r"(final class LCAppIconCell: UICollectionViewCell \{\n)    private (let icon = UIImageView\(\)\n)    private (let name = UILabel\(\)\n)",
             lambda m: m.group(1) + "    " + m.group(2) + "    " + m.group(3) + "    let lcPlusRow = LCPlusRowView()\n")
    ws.regex(cell, r"(\n        name\.frame = CGRect\([^\n]*\n)", lambda m: m.group(1) + "        lcPlusLayout()\n")
    ws.regex(cell, r"(\n        caption\.frame = CGRect\([^\n]*\n)",
             lambda m: m.group(1) + "        LCPlusHome.placeCaption(of: self, caption: caption, icon: icon.frame)\n")
    ws.regex(cell, r"(\n        accessibilityLabel = model\.displayName\n)", lambda m: m.group(1) + "        lcPlusConfigure(model)\n")
    ws.literal(cell, "UIBezierPath(roundedRect: icon.frame, cornerRadius: icon.layer.cornerRadius)",
               "lcPlusPreviewPath ?? UIBezierPath(roundedRect: icon.frame, cornerRadius: icon.layer.cornerRadius)")
    # background and live updates
    ws.literal(grid, "collection.backgroundColor = .systemBackground", "collection.backgroundColor = .clear")
    ws.literal(LIST_SWIFT, "    private let grid = LCAppGrid()\n", "    private let grid = LCAppGrid()\n    var lcPlusLook = \"\"\n")
    ws.literal(LIST_SWIFT, "        view.addSubview(collection)\n", "        view.addSubview(collection)\n        lcPlusInstallBackground()\n")
    ws.literal(LIST_SWIFT, "    private func refresh(animateChanges: Bool = false) {", "    func refresh(animateChanges: Bool = false) {")
    ws.regex(
        LIST_SWIFT,
        r"(struct LCAppListView: UIViewControllerRepresentable \{.*?)(\n    func makeUIViewController)",
        lambda m: m.group(1) + "".join(
            '    @AppStorage("%s", store: LCUtils.appGroupUserDefault) private var %s = %s\n' % row for row in (
                ("LCPlusBackgroundMode", "lcPlusBackground", "0"),
                ("LCPlusLayout", "lcPlusLayout", "LCPlusHome.defaultLayout"),
                ("LCPlusGridShowNames", "lcPlusNames", "true"),
                ("LCPlusGlassEnabled", "lcPlusGlass", "true"),
                ("LCPlusGlassStrength", "lcPlusTint", "0.15"))) + m.group(2),
    )
    ws.regex(LIST_SWIFT, r"(\n        home\.update\(columns: [^\n]*\n)",
             lambda m: m.group(1) + '        home.lcPlusUpdate(background: lcPlusBackground, look: "\\(lcPlusLayout) \\(lcPlusNames) \\(lcPlusGlass) \\(lcPlusTint)")\n')
    add_swift(ws, "LCPlusHomeGrid.swift")


def home_list(ws):
    """App list is a SwiftUI list of banners (3.8 and earlier)."""
    pat = (r"LazyVStack \{\s*ForEach\(filteredApps, id: \\\.self\) \{ app in\s*(LCAppBanner\(appModel: app[^\n]*\))\s*\}"
           r"\s*\.transition\(\.scale\)\s*\}")
    m = re.search(pat, ws.read(LIST_SWIFT), re.S)
    if not m:
        raise PatchError("%s: app list not found" % LIST_SWIFT)
    banner_call = m.group(1)
    bind = re.search(r"appDataFolders: (\$\w+), tweakFolders: (\$\w+)", banner_call)
    if bind:
        settings_call = "LCAppSettingsView(model: app, appDataFolders: %s, tweakFolders: %s)" % bind.groups()
        forget_call = "%s.removeAll(where: { $0 == id })" % bind.group(1).lstrip("$")
    else:
        settings_call = "LCAppSettingsView(model: app)"
        forget_call = "DataManager.shared.model.appDataFolderNames.removeAll(where: { $0 == id })"
    ws.regex(
        LIST_SWIFT,
        pat,
        "LCPlusAppsLayout(apps: filteredApps, delegate: self, openSettings: { app in\n"
        "                    openNavigationView(view: AnyView(%s))\n"
        "                }, forgetDataFolder: { id in\n"
        "                    %s\n"
        "                }, banner: { app in\n"
        "                    %s\n"
        "                })" % (settings_call, forget_call, banner_call),
    )
    ws.literal(
        LIST_SWIFT,
        '.coordinateSpace(name: "scroll")',
        '.coordinateSpace(name: "scroll")\n            .background(LCPlusBackground())\n            .modifier(LCPlusThemeModifier())',
    )
    uikit, swiftui = APP_LIST + "LCAppBanner/LCAppBannerView.swift", APP_LIST + "LCAppBanner.swift"
    if ws.exists(uikit):
        ws.literal(uikit, "addSubview(visualBackgroundView)",
                   "addSubview(visualBackgroundView)\n        lcPlusInstallGlass(below: visualBackgroundView)")
        ws.regex(
            uikit,
            r'visualBackgroundView\.backgroundColor = dynamicColors\s*\?\s*mainColor\.withAlphaComponent\(0\.5\)\s*:\s*\(UIColor\(named: "AppBannerBG"\) \?\? \.secondarySystemBackground\)',
            lambda m: m.group(0) + "\n        lcPlusApplyGlass(on: visualBackgroundView, tint: dynamicColors ? mainColor : .systemGray)",
        )
        wrapper = APP_LIST + "LCAppBanner/LCAppBanner.swift"
        if ws.exists(wrapper):  # refreshes the banners when the glass settings change
            ws.regex(
                wrapper,
                r'(@AppStorage\("darkModeIcon", store: LCUtils\.appGroupUserDefault\) private var darkModeIcon = false)',
                lambda m: m.group(1)
                + '\n    @AppStorage("LCPlusGlassEnabled", store: LCUtils.appGroupUserDefault) private var lcPlusGlassEnabled = true'
                + '\n    @AppStorage("LCPlusGlassStrength", store: LCUtils.appGroupUserDefault) private var lcPlusGlassStrength = 0.15',
            )
        add_swift(ws, "LCPlusBannerUIKit.swift")
    elif ws.exists(swiftui):
        ws.regex(
            swiftui,
            r'RoundedRectangle\(cornerSize: CGSize\(width:\s*22, height:\s*22\)\)\.fill\(dynamicColors \? mainColor\.opacity\(0\.5\) : Color\("AppBannerBG"\)\)',
            'LCPlusBannerBackground(fallback: dynamicColors ? mainColor.opacity(0.5) : Color("AppBannerBG"), tint: dynamicColors ? mainColor : .gray)',
        )
        add_swift(ws, "LCPlusBannerSwiftUI.swift")
    else:
        raise PatchError("banner source file not found")
    add_swift(ws, "LCPlusHomeList.swift")


def g_appearance(ws):
    if ws.exists(APP_LIST + "LCAppGridView.swift"):
        home_grid(ws)
    else:
        home_list(ws)

    # --- the background follows through the other tabs and their sub-pages; a page that changed only loses its background
    skipped = []

    def page(rel, title, modifier=".lcPlusPageBackground()"):
        if not ws.exists(rel):
            return
        try:
            ws.regex(rel, r"(\n[ \t]*)(\.navigation(?:Bar)?Title\(" + title + ")",
                     lambda m: m.group(1) + modifier + m.group(1) + m.group(2))
        except PatchError:
            skipped.append(os.path.basename(rel))

    page(VIEWS + "LCAltStoreSourcesView.swift", r'"lc\.tabView\.sources"\.loc\)')
    page(VIEWS + "LCTweaksView.swift", r'isRoot \? "lc\.tabView\.tweaks"\.loc')
    page(SETTINGS_SWIFT, r'"lc\.tabView\.settings"\.loc\)')
    page(MT_SETTINGS_SWIFT, r'"lc\.appBanner\.multitask"\.loc\)')
    page(VIEWS + "Settings/LCMultiLCManagementView.swift", r'"lc\.settings\.multiLC"\.loc\)')
    page(VIEWS + "Settings/LCJITLessDiagnoseView.swift", r'"lc\.settings\.jitlessDiagnose"\.loc\)')
    page(VIEWS + "Settings/LCAddOnsView.swift", r'"lc\.addOns\.title"\.loc\)')
    page(VIEWS + "Settings/LCAddOnsView.swift", r'"lc\.addOns\.tabs"\.loc\)')
    page(VIEWS + "Settings/DataManagement/LCDataManagementView.swift", r'"lc\.settings\.dataManagement"\.loc\)')
    page(VIEWS + "Settings/DataManagement/LCStorageManagementView.swift", r'"lc\.settings\.storageManagement"\.loc\)')
    page(APP_LIST + "AppSettings/LCAppSettingsView.swift", r"appInfo\.displayName\(\)\)")
    page(APP_LIST + "AppSettings/LCContainerView.swift", r"container\.name\)")

    # Sources is an add-on with its own binary after 3.8
    addon = "AddOns/LCSourceManagerAddOn/"
    if ws.exists(addon + "LCAltStoreSourcesView.swift"):
        snap = ws.snapshot()
        try:
            page(addon + "LCAltStoreSourcesView.swift", r'"lc\.tabView\.sources"\.loc\)', ".modifier(LCPlusHostPage())")
            ws.insert_after(addon + "LCSourceManagerAddOnMain.m", "@import ObjectiveC;\n", "@import UIKit;\n")
            ws.files[addon + "LCSourceManagerAddOnMain.m"] += payload("addon_page.m")
            ws.files[addon + "Extensions.swift"] = ws.read(addon + "Extensions.swift") + payload("LCPlusAddOnPage.swift")
            ws.insert_before(
                addon + "LCSourceManagerAddOn-Bridging-Header.h",
                "#endif /* LCSourceManagerAddOn_Bridging_Header_h */",
                "#import <UIKit/UIKit.h>\n"
                "NSUserDefaults * _Nullable LCPlusSharedDefaults(void);\n"
                "UIView * _Nonnull LCPlusMakeHostBackground(void);\n",
            )
        except PatchError:
            ws.restore(snap)
            skipped.append("LCSourceManagerAddOn")
    # the version footer paints its own background
    opaque = ".background(Color(UIColor.systemGroupedBackground))"
    if ws.read(SETTINGS_SWIFT).count(opaque) == 1:
        ws.literal(SETTINGS_SWIFT, opaque,
                   '.background(Color(UIColor.systemGroupedBackground).opacity(LCPlus.int("LCPlusBackgroundMode", 0) == 2 ? 1 : 0))')

    # --- Settings -> Appearance
    ws.regex(
        SETTINGS_SWIFT,
        r'(NavigationLink \{\s*LCMultitaskSettingView\(\)\s*\} label: \{\s*Text\("lc\.appBanner\.multitask"\.loc\)\s*\})',
        lambda m: m.group(1)
        + "\n                    NavigationLink {\n                        LCPlusAppearanceSettingsView()\n"
        '                    } label: {\n                        Text("Appearance")\n                    }',
    )
    add_swift(ws, "LCPlusAppearance.swift")
    ws.added[NEW_DIR + "/LCPlusCore.swift"] = ws.added[NEW_DIR + "/LCPlusCore.swift"].replace(
        "// LCPLUS_PAGE_BACKGROUND", ".lcPlusPageBackground()")
    return ("background not applied on: " + ", ".join(skipped)) if skipped else ""


def g_settings(ws, applied):
    """Section in Settings -> Multitask with an entry for everything that was applied."""
    ws.regex(
        MT_SETTINGS_SWIFT,
        r'(Text\("lc\.settings\.hideCollapsedDock"\.loc\)\s*\}\s*\}\s*)(\}\s*(?:\.lcPlusPageBackground\(\)\s*)?\.navigationTitle\("lc\.appBanner\.multitask"\.loc\))',
        lambda m: m.group(1).rstrip() + "\n            LCPlusMultitaskSection()\n        " + m.group(2),
    )
    ws.add_file(NEW_DIR + "/LCPlusMultitaskSettings.swift", payload("LCPlusMultitaskSettings.swift", blocks=applied))


def g_branding(ws, app_name, bundle_id):
    """LiveContainer Plus: display name + a consistent bundle id for the app, its extensions and the SideStore variant."""
    from xml.sax.saxutils import escape

    # display name lives in the main target's Info.plist (path differs between releases)
    plist = None
    for cand in ("LiveContainer/Info.plist", "Resources/Info.plist"):
        if ws.has(cand, r"<key>CFBundleDisplayName</key>\s*<string>LiveContainer</string>"):
            plist = cand
            break
    if not plist:
        raise PatchError("main Info.plist with CFBundleDisplayName not found")
    ws.regex(plist, r"(<key>CFBundleDisplayName</key>\s*<string>)LiveContainer(</string>)",
             lambda m: m.group(1) + escape(app_name) + m.group(2))

    if bundle_id == STOCK_BUNDLE_ID:
        return
    # one switch: app, LiveProcess, ShareExtension and LaunchAppExtension ids all derive from it
    ws.literal("xcconfigs/Global.xcconfig",
               "LIVECONTAINER_BUNDLE_IDENTIFIER = %s$(DEVELOPMENT_TEAM_SUFFIX)" % STOCK_BUNDLE_ID,
               "LIVECONTAINER_BUNDLE_IDENTIFIER = %s$(DEVELOPMENT_TEAM_SUFFIX)" % bundle_id)
    # frameworks / libraries (SideStoreSupport, LiveContainerShared, LiveContainerSwiftUI) carry hard-coded ids too
    pbx = "LiveContainer.xcodeproj/project.pbxproj"
    text = ws.read(pbx)
    text, n_libs = re.subn(
        r'(PRODUCT_BUNDLE_IDENTIFIER = "?)%s\.(\w+)' % re.escape(STOCK_BUNDLE_ID),
        lambda m: m.group(1) + bundle_id + "." + m.group(2), text)
    text, n_swiftui = re.subn(
        r'(PRODUCT_BUNDLE_IDENTIFIER = "?)com\.kdtLiveContainerSwiftUI',
        lambda m: m.group(1) + bundle_id + ".LiveContainerSwiftUI", text)
    ws.files[pbx] = text
    # places that spell out the app's own id (keychain group names like ...livecontainer.shared stay as they are)
    hooks = "SideStoreSupport/SideStoreHooks.m"
    if ws.exists(hooks):
        ws.replace_all(hooks, '@"%s";' % STOCK_BUNDLE_ID, '@"%s";' % bundle_id, min_count=1)
    spelled = ("Apps/%s/App.app", '@"%s.%%@.LiveProcess"', '@"%s" stringByAppendingPathExtension:LCSharedUtils.teamIdentifier')
    for rel in (UTILS_M, "LiveContainer/LivePlugInSupport/NSExtension+GuestHooks.m"):
        for form in spelled if ws.exists(rel) else ():
            old = form.replace("%s", STOCK_BUNDLE_ID).replace("%%", "%")
            if old in ws.read(rel):
                ws.replace_all(rel, old, form.replace("%s", bundle_id).replace("%%", "%"))
    if ws.has(plist, r"<string>%s\.bgtask\.\*</string>" % re.escape(STOCK_BUNDLE_ID)):  # must start with the app's own id
        ws.literal(plist, "<string>%s.bgtask.*</string>" % STOCK_BUNDLE_ID, "<string>%s.bgtask.*</string>" % bundle_id)
    for rel in (".github/build_github.sh", ".github/sidelc/LiveWidgetExtension_adhoc.xml"):
        if ws.exists(rel) and STOCK_BUNDLE_ID in ws.read(rel):
            ws.replace_all(rel, STOCK_BUNDLE_ID, bundle_id)


GROUPS = {
    "windows": g_windows,
    "multi_instance": g_multi_instance,
    "audio": g_audio,
    "appearance": g_appearance,
}

LABELS = {
    "branding": "Name and bundle identifier",
    "windows": "Windows: snapping, layouts, dock, workspaces",
    "multi_instance": "Multiple windows per app",
    "audio": "Audio in multiple windows",
    "appearance": "Appearance: background, glass, home screen",
    "settings": "Settings",
}


def annotate(level, message):
    """Shows up at the top of a GitHub Actions run."""
    if os.environ.get("GITHUB_ACTIONS"):
        print("::%s::%s" % (level, message.replace("%", "%25").replace("\n", " ")))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--lc", required=True, help="LiveContainer checkout")
    ap.add_argument("--features", default=",".join(ALL_FEATURES))
    ap.add_argument("--strict", action="store_true", help="fail if any selected feature can't be applied")
    ap.add_argument("--report", default=None)
    ap.add_argument("--app-name", default=DEFAULT_NAME)
    ap.add_argument("--bundle-id", default=DEFAULT_BUNDLE_ID)
    args = ap.parse_args()

    if not re.match(r"^[A-Za-z0-9 +._-]{1,30}$", args.app_name):
        sys.exit("invalid --app-name (letters, digits, space, + . _ - ; max 30)")
    if not re.match(r"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$", args.bundle_id):
        sys.exit("invalid --bundle-id (reverse-DNS style, e.g. com.kdt.livecontainer.plus)")

    wanted = set()
    for f in (f.strip() for f in args.features.split(",")):
        f = ALIASES.get(f, f)
        if f and f not in GROUPS:
            sys.exit("unknown feature: %s" % f)
        wanted.add(f)

    ws = Workspace(args.lc)
    results = []   # (feature, ok, detail)

    # core (always)
    try:
        g_core(ws)
    except PatchError as e:
        sys.exit("core failed: %s" % e)

    # branding first (so a failure there can't leave other groups half-renamed)
    if args.app_name != STOCK_NAME or args.bundle_id != STOCK_BUNDLE_ID:
        snap = ws.snapshot()
        try:
            g_branding(ws, args.app_name, args.bundle_id)
            results.append(("branding", True, ""))
        except PatchError as e:
            ws.restore(snap)
            results.append(("branding", False, str(e)))

    ordered = [f for f in ALL_FEATURES if f in wanted]
    for feat in ordered:
        snap = ws.snapshot()
        try:
            note = GROUPS[feat](ws) or ""
            results.append((feat, True, note))
        except PatchError as e:
            ws.restore(snap)
            results.append((feat, False, str(e)))
    applied = {feat for feat, ok, _ in results if ok} & set(GROUPS)
    if applied - {"appearance"}:
        snap = ws.snapshot()
        try:
            g_settings(ws, applied)
            results.append(("settings", True, ""))
        except PatchError as e:
            ws.restore(snap)
            results.append(("settings", False, str(e)))

    if wanted & set(GROUPS) and not applied:
        for feat, ok, detail in results:
            print("%s: %s" % (LABELS[feat], "ok" if ok else detail), file=sys.stderr)
        annotate("error", "None of the LiveContainer Plus features fit this LiveContainer version")
        sys.exit(1)

    ws.flush()

    lines = ["| Feature | Status |", "|---|---|"]
    failed = False
    for feat, ok, detail in results:
        label = LABELS[feat]
        if ok:
            lines.append("| %s | Applied%s |" % (label, (" (" + detail + ")") if detail else ""))
        else:
            failed = True
            annotate("warning", "%s was skipped: %s" % (label, detail))
            lines.append("| %s | **Skipped**: %s |" % (label, detail.replace("|", "/")[:300]))
    report = "\n".join(lines)
    print(report)
    if args.report:
        with open(args.report, "w", encoding="utf-8") as f:
            f.write(report + "\n")
    if failed and args.strict:
        sys.exit(1)


if __name__ == "__main__":
    main()
