// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Dims a screen by laying a click-through black window over everything on
/// it. Sidecar streams the composited picture to the iPad and never applies
/// the Mac's gamma curve, so this is the only dimming that reaches it.
/// Main thread only. A screen at full brightness owns no window.
final class SoftwareDimOverlay {
    static let shared = SoftwareDimOverlay()

    private var windows: [CGDirectDisplayID: NSWindow] = [:]
    private var screenObserver: NSObjectProtocol?

    private init() {}

    func setAlpha(_ alpha: Double, for id: CGDirectDisplayID) {
        guard alpha > 0.001, let screen = Self.screen(for: id) else {
            remove(id)
            return
        }
        let window = windows[id] ?? makeWindow(for: id)
        window.setFrame(screen.frame, display: false)
        window.alphaValue = CGFloat(min(alpha, 1))
        if !window.isVisible { window.orderFrontRegardless() }
        observeScreens()
    }

    func removeAll() {
        for id in Array(windows.keys) { remove(id) }
    }

    private func remove(_ id: CGDirectDisplayID) {
        windows.removeValue(forKey: id)?.orderOut(nil)
        if windows.isEmpty, let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
    }

    private func makeWindow(for id: CGDirectDisplayID) -> NSWindow {
        let window = NSWindow(contentRect: .zero, styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .black
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.animationBehavior = .none
        windows[id] = window
        return window
    }

    /// Screens move, resize and disappear without the brightness routes
    /// being rebuilt yet: follow the frame, and drop a window whose screen
    /// is gone rather than leave it dimming whatever display takes its place.
    private func observeScreens() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            for (id, window) in self.windows {
                if let screen = Self.screen(for: id) {
                    window.setFrame(screen.frame, display: true)
                } else {
                    self.remove(id)
                }
            }
        }
    }

    private static func screen(for id: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }
    }
}
