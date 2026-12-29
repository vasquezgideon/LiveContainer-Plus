//
//  LCPlusMultiInstance.swift — LiveContainer Plus
//  Several windows of the same app, sharing one container.
//
import SwiftUI
import UIKit

extension LCPlus {
    static let maxInstances = 16

    static var multiInstanceEnabled: Bool { bool("LCPlusMultiInstance", true) }

    /// True when the container already has a window and one more is allowed
    static func canLaunchDuplicate(container: String) -> Bool {
        guard multiInstanceEnabled else { return false }
        // native iPad windows are keyed by container in SwiftUI's openWindow
        guard defaults.integer(forKey: "LCMultitaskMode") == 0 else { return false }
        let n = MultitaskManager.instanceCount(container: container)
        return n > 0 && n < maxInstances
    }

    private static var usedWindowIDs = Set<String>()

    static func allocateWindowID(for dataUUID: String) -> String {
        var candidate = dataUUID
        var n = 1
        while usedWindowIDs.contains(candidate) {
            n += 1
            candidate = "\(dataUUID)#\(n)"
        }
        usedWindowIDs.insert(candidate)
        return candidate
    }

    static func releaseWindowID(_ id: String) {
        usedWindowIDs.remove(id)
    }
}

@available(iOS 16.0, *)
extension MultitaskDockManager {
    @objc(lcPlusAllocateWindowID:)
    func lcPlusAllocateWindowID(_ dataUUID: String) -> String {
        LCPlus.allocateWindowID(for: dataUUID)
    }

    @objc(lcPlusReleaseWindowID:)
    func lcPlusReleaseWindowID(_ windowID: String) {
        LCPlus.releaseWindowID(windowID)
    }
}
