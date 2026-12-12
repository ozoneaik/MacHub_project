import AppKit
import Combine
import SwiftUI

/// ศูนย์กลางของแอป: สร้าง status bar และเชื่อมทุกส่วนเข้าด้วยกัน
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    // ส่วนประกอบหลัก
    private let monitor = SystemMonitor()
    private let clipboard = ClipboardManager()
    private lazy var clipboardPanel = ClipboardPanelController(manager: clipboard)
    private let keyboard = KeyboardInterceptor()
    private lazy var cleaningLock = CleaningLock(keyboard: keyboard)
    private let colorPicker = ColorPickerController()
    private let shortcuts = ShortcutsWindowController()
    private let battery = BatteryManager()
    private let about = AboutWindowController()
    private lazy var cleaner = CleanerWindowController()
    private let settings = AppSettings.shared
    private lazy var settingsWindow = SettingsWindowController(context: SettingsContext(
        clipboard: clipboard,
        colorPicker: colorPicker,
        battery: battery,
        keyboard: keyboard,
        pickColor: { [unowned self] in pickColor() },
        startCleaningLock: { [unowned self] in startCleaningLock() },
        showAbout: { [unowned self] in about.show() },
        sensors: { [unowned self] in monitor.sensorCatalog },
        openClipboard: { [unowned self] in clipboardPanel.show() },
        openCleaner: { [unowned self] in cleaner.show() }
    ))

    // status bar + dashboard
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private lazy var dashboard = DashboardModel(battery: battery, keyboard: keyboard)
    /// ค่าที่อ่านล่าสุด (ส่งต่อให้ทั้ง status bar และ dashboard)
    private var snapshot: SystemMonitor.Snapshot?
    /// สิ่งที่วาดบน status bar รอบล่าสุด — เหมือนเดิมก็ไม่ต้องวาดใหม่
    private var barContent: StatusBarRenderer.Content?

    private var permissionTimer: Timer?
    /// timer อ่านเซ็นเซอร์ + รอบปัจจุบัน (วินาที) — ตั้งใหม่เมื่อผู้ใช้เปลี่ยนรอบการอ่าน
    private var statsTimer: Timer?
    private var statsTimerSeconds = 0
    /// แบต + กราฟย้อนหลัง อัปเดตทุก 2 วินาทีเท่าเดิม ไม่ว่า timer จะเดินถี่แค่ไหน
    private var lastSlowRefresh: Date?
    private var settingsObserver: AnyCancellable?

    // MARK: - วงจรชีวิตแอป

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        startStatsTimer()
        if settings.clipboardEnabled { clipboard.start() }
        setupKeyboard()
        observeSettings()
    }

    /// ค่าตั้งเปลี่ยน (จากหน้าตั้งค่า) → ปรับการทำงานทันที
    private func observeSettings() {
        // objectWillChange ยิงก่อนค่าเปลี่ยน → รอรอบถัดไปของ run loop แล้วค่อยอ่านค่าใหม่
        settingsObserver = settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.applySettings() }
            }
    }

    private func applySettings() {
        if settings.clipboardEnabled {
            clipboard.start()
            clipboard.trim()
        } else {
            clipboard.stop()
            clipboardPanel.hide()
        }
        // dashboard อ่านค่าตั้งเอง (SwiftUI) → ตรงนี้วาด status bar ใหม่พอ
        renderStatusButton()
        scheduleStatsTimer()
    }

    // MARK: - Status bar + dashboard

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(togglePopover)
        }
        renderStatusButton()

        popover.behavior = .transient  // คลิกที่อื่น / กด esc → ปิดเอง
        popover.delegate = self
        popover.appearance = NSAppearance(named: .aqua)  // ธีม iOS 6 → popover สว่างเสมอ แม้เครื่องเป็นโหมดมืด
        let hosting = NSHostingController(rootView: DashboardView(model: dashboard) { [unowned self] in
            perform($0)
        }.refreshesOnLanguageChange())
        hosting.sizingOptions = .preferredContentSize  // popover สูงตามเนื้อหา
        popover.contentViewController = hosting
    }

    /// ปุ่มใน dashboard — ปิด popover ก่อนเสมอ (เช่นเลือกสี จะได้ไม่บังหน้าจอ)
    private func perform(_ action: DashboardAction) {
        popover.performClose(nil)
        switch action {
        case .openClipboard: clipboardPanel.show()
        case .pickColor: pickColor()
        case .showShortcuts: shortcuts.show()
        case .openCleaner: cleaner.show()
        case .startCleaningLock: startCleaningLock()
        case .openSettings(let section): settingsWindow.show(section)
        case .showAbout: about.show()
        case .quit: NSApp.terminate(nil)
        }
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            NSApp.activate(ignoringOtherApps: true)  // ให้คีย์ลัดใน popover (⌘, ⌘Q esc) ใช้ได้
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    // MARK: - อุณหภูมิ / RAM

    private func startStatsTimer() {
        refreshStats()
        scheduleStatsTimer()
    }

    /// timer เดินทุก ห.ร.ม. ของรอบที่ตั้งไว้ (รอบไม่เปลี่ยน = ไม่ต้องตั้งใหม่)
    private func scheduleStatsTimer() {
        let keys = monitor.sensorCatalog.map(\.key) + [SensorIntervals.ramKey]
        let seconds = settings.sensorIntervals.timerSeconds(for: keys)
        guard seconds != statsTimerSeconds else { return }
        statsTimerSeconds = seconds
        statsTimer?.invalidate()
        statsTimer = Timer.repeatingOnMain(every: TimeInterval(seconds)) { [weak self] in self?.refreshStats() }
    }

    /// ทุกรอบ timer: อ่านเฉพาะเซ็นเซอร์ที่ถึงรอบ → status bar + dashboard (อัปเดตสดแม้ popover เปิดอยู่)
    private func refreshStats() {
        let now = Date.now
        let snapshot = monitor.read(intervals: settings.sensorIntervals, now: now)
        self.snapshot = snapshot
        let isSlowTick = SensorIntervals.isDue(every: SensorIntervals.defaultSeconds, lastRead: lastSlowRefresh, now: now)
        if isSlowTick {
            lastSlowRefresh = now
            battery.refresh()
        }
        dashboard.update(snapshot, addToHistory: isSlowTick)
        renderStatusButton()
    }

    /// status bar: อุณหภูมิจุดที่ร้อนที่สุด + RAM ที่ใช้ เช่น 48° / 9.4G (เลือกได้ในหน้าตั้งค่า)
    /// (ยังไม่มีค่า = ตอนเปิดแอป → แสดง "--°")
    private func renderStatusButton() {
        let hottest = snapshot?.hottest
        render(StatusBarRenderer.Content(
            showTemperature: settings.showTemperatureInBar,
            celsius: hottest?.value,
            ramUsedGB: settings.showRAMInBar ? snapshot?.ramUsedGB : nil,
            compact: settings.compactStatusBar
        ))

        let toolTip = hottest.map { L("จุดที่ร้อนที่สุด", "Hottest") + ": \($0.name) \($0.value.celsiusText())" }
        if statusItem.button?.toolTip != toolTip { statusItem.button?.toolTip = toolTip }
    }

    /// วาดใหม่เฉพาะตอนเปลี่ยน → menu bar ไม่ต้อง layout ใหม่ทุกรอบ
    private func render(_ content: StatusBarRenderer.Content) {
        guard content != barContent else { return }
        barContent = content
        statusItem.button?.image = StatusBarRenderer.image(for: content)
    }

    // MARK: - คีย์บอร์ด

    private func setupKeyboard() {
        keyboard.onKeyDown = { [weak self] keyCode, flags in
            guard let self else { return false }

            // คีย์ลัด: (ฟีเจอร์, เปิดใช้อยู่ไหม, ทำอะไร) — ฟีเจอร์ที่ยังไม่ได้ตั้งคีย์จะไม่มีทางตรง
            let hotKeys: [(HotKeyAction, Bool, () -> Void)] = [
                (.clipboard, settings.isEnabled(.clipboard), { self.clipboardPanel.toggle() }),
                (.colorPicker, settings.isEnabled(.colorPicker), { self.colorPicker.pick() }),
                (.cleaner, true, { self.cleaner.show() }),
                (.cleaningLock, settings.isEnabled(.cleaningLock), { self.startCleaningLock() }),
                (.shortcuts, true, { self.shortcuts.show() }),  // หน้าคีย์ลัด เปิดใช้เสมอ
            ]
            if let (_, _, action) = hotKeys.first(where: { $0.1 && $0.0.current?.matches(keyCode, flags) == true }) {
                action()
                return true
            }

            // ถ้าหน้าต่าง clipboard เปิดอยู่ ให้มันจัดการ ↑ ↓ ⏎ esc
            return clipboardPanel.isVisible && clipboardPanel.handleKey(keyCode)
        }

        startKeyboardWhenAllowed()
    }

    /// เริ่มดักคีย์บอร์ด ถ้ายังไม่ได้สิทธิ์จะลองใหม่ทุก 2 วินาทีจนกว่าผู้ใช้จะอนุญาต
    private func startKeyboardWhenAllowed() {
        if Permissions.isAccessibilityTrusted(prompt: true) && keyboard.start() { return }

        permissionTimer = Timer.repeatingOnMain(every: 2) { [weak self] in
            guard let self, Permissions.isAccessibilityTrusted(prompt: false), keyboard.start() else { return }
            permissionTimer?.invalidate()
            permissionTimer = nil
        }
    }

    // MARK: - actions

    private func pickColor() {
        guard settings.isEnabled(.colorPicker) else { return }
        colorPicker.pick()
    }

    private func startCleaningLock() {
        guard settings.isEnabled(.cleaningLock),
              Permissions.requireAccessibility(granted: keyboard.isRunning, title: L("ยังล็อกคีย์บอร์ดไม่ได้", "Can't lock the keyboard yet"))
        else { return }
        cleaningLock.start()
    }
}

// MARK: - popover เปิด/ปิด → dashboard วาดใหม่เฉพาะตอนมีคนดู

extension AppDelegate: NSPopoverDelegate {
    func popoverWillShow(_ notification: Notification) {
        dashboard.isVisible = true
    }

    func popoverDidClose(_ notification: Notification) {
        dashboard.isVisible = false
    }
}
