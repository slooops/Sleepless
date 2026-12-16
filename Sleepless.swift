import AppKit
import Foundation
import IOKit.pwr_mgt
import ServiceManagement

// MARK: - Sleepless Menu Bar App
// A lightweight menu bar utility that prevents your Mac from sleeping.
// Uses IOPMAssertion (the native macOS power management API) — no subprocess needed.
// App Store compatible: works fully within the app sandbox.

// MARK: - Icon
// The app icon's crescent, drawn as a menu bar template: outlined while the Mac
// can sleep, filled with a sparkle while Sleepless is keeping it awake.

enum SleeplessIcon {
    static func image(awake: Bool) -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            draw(awake: awake)
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = awake ? "Sleepless active" : "Sleepless inactive"
        return img
    }

    static func draw(awake: Bool) {
        NSColor.black.set()
        let moon = crescent(center: NSPoint(x: 8.5, y: 8.5), radius: 6.75,
                            cutCenter: NSPoint(x: 12.25, y: 11.75), cutRadius: 5.5)
        if awake {
            moon.fill()
            // A four-pointed star: each side curves in toward the center.
            let s = NSPoint(x: 14.5, y: 14.25), arm: CGFloat = 3.25, waist: CGFloat = 0.9
            let tips = [NSPoint(x: s.x, y: s.y + arm), NSPoint(x: s.x + arm, y: s.y),
                        NSPoint(x: s.x, y: s.y - arm), NSPoint(x: s.x - arm, y: s.y)]
            let sparkle = NSBezierPath()
            sparkle.move(to: tips[0])
            for (from, to) in zip(tips, tips.dropFirst() + [tips[0]]) {
                // Pull each side toward a point just off center, between its two tips.
                let bend = NSPoint(x: s.x + (from.x + to.x - 2 * s.x) / arm * waist,
                                   y: s.y + (from.y + to.y - 2 * s.y) / arm * waist)
                sparkle.curve(to: to, controlPoint1: bend, controlPoint2: bend)
            }
            sparkle.fill()
        } else {
            moon.lineWidth = 1.5
            moon.lineJoinStyle = .round
            moon.stroke()
        }
    }

    // A circle with a bite taken out by a second, overlapping circle.
    private static func crescent(center c1: NSPoint, radius r1: CGFloat,
                                 cutCenter c2: NSPoint, cutRadius r2: CGFloat) -> NSBezierPath {
        let dx = c2.x - c1.x, dy = c2.y - c1.y
        let d = hypot(dx, dy)
        let toCut = atan2(dy, dx)
        let a = (r1 * r1 - r2 * r2 + d * d) / (2 * d)   // distance from c1 to the chord between the tips
        let spread = acos(a / r1)
        let tip1 = toCut + spread, tip2 = toCut - spread
        let p1 = NSPoint(x: c1.x + r1 * cos(tip1), y: c1.y + r1 * sin(tip1))
        let p2 = NSPoint(x: c1.x + r1 * cos(tip2), y: c1.y + r1 * sin(tip2))
        func degrees(_ p: NSPoint, from c: NSPoint) -> CGFloat { atan2(p.y - c.y, p.x - c.x) * 180 / .pi }

        let path = NSBezierPath()
        path.move(to: p1)
        // The outer edge, the long way round away from the bite...
        path.appendArc(withCenter: c1, radius: r1, startAngle: tip1 * 180 / .pi,
                       endAngle: tip2 * 180 / .pi + 360, clockwise: false)
        // ...then back along the inside of the bite.
        path.appendArc(withCenter: c2, radius: r2, startAngle: degrees(p2, from: c2),
                       endAngle: degrees(p1, from: c2), clockwise: true)
        path.close()
        return path
    }
}

class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var assertionID: IOPMAssertionID = IOPMAssertionID(0)
    private var hasAssertion = false
    private var timer: Timer?
    private var remainingSeconds: Int = 0
    private var isActive = false

    // Menu items we need to update
    private var toggleItem: NSMenuItem!
    private var timerDisplayItem: NSMenuItem!
    private var loginItem: NSMenuItem!
    private var durationItems: [NSMenuItem] = []
    private var selectedDuration: Int? = nil // nil = infinite

    private let durations: [(label: String, seconds: Int?)] = [
        ("Infinite", nil),
        ("30 minutes", 1800),
        ("1 hour", 3600),
        ("2 hours", 7200),
        ("4 hours", 14400),
        ("8 hours", 28800),
    ]

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateIcon()
        buildMenu()
    }

    func applicationWillTerminate(_ notification: Notification) {
        deactivate()
    }

    // MARK: - Menu

    private func buildMenu() {
        let menu = NSMenu()

        // Status / toggle
        toggleItem = NSMenuItem(title: "Start Keeping Awake", action: #selector(toggle), keyEquivalent: "s")
        toggleItem.target = self
        menu.addItem(toggleItem)

        // Timer display (hidden when inactive)
        timerDisplayItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        timerDisplayItem.isHidden = true
        menu.addItem(timerDisplayItem)

        menu.addItem(NSMenuItem.separator())

        // Duration picker
        let durationHeader = NSMenuItem(title: "Keep Awake For:", action: nil, keyEquivalent: "")
        durationHeader.isEnabled = false
        menu.addItem(durationHeader)

        for (index, duration) in durations.enumerated() {
            let item = NSMenuItem(title: duration.label, action: #selector(selectDuration(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.state = (index == 0) ? .on : .off
            durationItems.append(item)
            menu.addItem(item)
        }

        menu.addItem(NSMenuItem.separator())

        loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
        loginItem.target = self
        menu.addItem(loginItem)

        let quitItem = NSMenuItem(title: "Quit Sleepless", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.delegate = self
        statusItem.menu = menu
    }

    // The login item can also be switched off in System Settings, so check each time the menu opens.
    func menuWillOpen(_ menu: NSMenu) {
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    // MARK: - Actions

    @objc private func toggle() {
        if isActive {
            deactivate()
        } else {
            activate()
        }
    }

    @objc private func selectDuration(_ sender: NSMenuItem) {
        let index = sender.tag
        selectedDuration = durations[index].seconds

        for item in durationItems {
            item.state = .off
        }
        sender.state = .on

        // Selecting a duration starts keeping awake right away
        // (restarting the countdown if already active)
        deactivate()
        activate()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSSound.beep()
        }
    }

    @objc private func quitApp() {
        deactivate()
        NSApplication.shared.terminate(nil)
    }

    // MARK: - Power Assertion (IOPMAssertion API)
    //
    // This is the same API that `caffeinate` uses internally.
    // It tells macOS "don't sleep" without needing to spawn a subprocess,
    // which means it works inside the App Store sandbox.

    private func activate() {
        guard !hasAssertion else { return }

        let reason = "Sleepless: User requested keep-awake" as CFString

        // PreventUserIdleDisplaySleep also prevents idle system sleep.
        // This is equivalent to `caffeinate -di`.
        let status = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &assertionID
        )

        guard status == kIOReturnSuccess else {
            print("Failed to create power assertion: \(status)")
            return
        }

        hasAssertion = true
        isActive = true

        if let seconds = selectedDuration {
            remainingSeconds = seconds
            startCountdownTimer()
        }

        updateIcon()
        updateMenuState()
    }

    private func deactivate() {
        timer?.invalidate()
        timer = nil

        if hasAssertion {
            IOPMAssertionRelease(assertionID)
            hasAssertion = false
        }

        isActive = false
        remainingSeconds = 0
        updateIcon()
        updateMenuState()
    }

    // MARK: - Timer

    private func startCountdownTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.remainingSeconds -= 1
            self.updateTimerDisplay()
            self.updateIcon()

            if self.remainingSeconds <= 0 {
                self.deactivate()
            }
        }
    }

    // MARK: - UI Updates

    private func updateIcon() {
        guard let button = statusItem.button else { return }

        if isActive {
            button.image = SleeplessIcon.image(awake: true)

            if selectedDuration != nil && remainingSeconds > 0 {
                button.title = " \(formatTime(remainingSeconds))"
                button.imagePosition = .imageLeading
            } else {
                button.title = ""
                button.imagePosition = .imageOnly
            }
        } else {
            button.image = SleeplessIcon.image(awake: false)
            button.title = ""
            button.imagePosition = .imageOnly
        }
    }

    private func updateMenuState() {
        if isActive {
            toggleItem.title = "Stop Keeping Awake"
            if selectedDuration == nil {
                timerDisplayItem.title = "Running indefinitely"
                timerDisplayItem.isHidden = false
            } else {
                updateTimerDisplay()
                timerDisplayItem.isHidden = false
            }
        } else {
            toggleItem.title = "Start Keeping Awake"
            timerDisplayItem.isHidden = true
        }
    }

    private func updateTimerDisplay() {
        if remainingSeconds > 0 {
            timerDisplayItem.title = "\(formatTime(remainingSeconds)) remaining"
        } else {
            timerDisplayItem.title = "Finished"
        }
    }

    private func formatTime(_ totalSeconds: Int) -> String {
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%d:%02d", minutes, seconds)
        }
    }
}

// MARK: - Entry Point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
