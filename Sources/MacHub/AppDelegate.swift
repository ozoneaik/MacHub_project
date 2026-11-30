import AppKit
import Combine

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
    private let battery = BatteryManager()
    private let about = AboutWindowController()
    private let settings = AppSettings.shared
    private lazy var settingsWindow = SettingsWindowController(context: SettingsContext(
        clipboard: clipboard,
        colorPicker: colorPicker,
        battery: battery,
        isAccessibilityGranted: { [unowned self] in keyboard.isRunning },
        pickColor: { [unowned self] in pickColor() },
        startCleaningLock: { [unowned self] in startCleaningLock() },
        showAbout: { [unowned self] in about.show() }
    ))

    // status bar + เมนู
    private var statusItem: NSStatusItem!
    private let hottestMenuItem = NSMenuItem(title: "จุดที่ร้อนที่สุด: --", action: nil, keyEquivalent: "")
    private let cpuMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let gpuMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let otherTempMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let allSensorsMenuItem = NSMenuItem(title: "เซ็นเซอร์ทั้งหมด", action: nil, keyEquivalent: "")
    private let ramMenuItem = NSMenuItem(title: "RAM: --", action: nil, keyEquivalent: "")
    private let batteryStatusMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let batterySeparator = NSMenuItem.separator()
    private var clipboardMenuItem: NSMenuItem!
    private var colorPickerMenuItem: NSMenuItem!
    private var cleaningLockMenuItem: NSMenuItem!
    private let actionsSeparator = NSMenuItem.separator()
    private var accessibilityMenuItem: NSMenuItem!

    // ไอคอนบน status bar สร้างครั้งเดียว
    private let normalIcon = NSImage(systemSymbolName: "thermometer.medium", accessibilityDescription: "MacHub")
    private let hotIcon = NSImage(systemSymbolName: "flame.fill", accessibilityDescription: "MacHub")

    /// ค่าที่อ่านล่าสุด — เมนูใช้ตอนเปิด (ไม่ต้องสร้างเมนูใหม่ทุก 2 วินาทีทั้งที่ไม่มีใครดู)
    private var snapshot: SystemMonitor.Snapshot?
    private var permissionTimer: Timer?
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
        // รายการในเมนูจะอัปเดตเองตอนเปิดเมนู → ตรงนี้วาด status bar ใหม่พอ
        renderStatusButton()
    }

    // MARK: - Status bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = normalIcon
            button.imagePosition = .imageLeading
            // ตัวเลขความกว้างเท่ากัน เวลาเลขเปลี่ยนจะได้ไม่กระตุก
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.title = " --"
        }

        let menu = NSMenu()
        menu.delegate = self
        addInfoItems(to: menu)
        addActionItems(to: menu)
        addFooterItems(to: menu)
        statusItem.menu = menu
    }

    /// บรรทัดข้อมูล (ไม่ต้องคลิกได้)
    private func addInfoItems(to menu: NSMenu) {
        let rows: [(NSMenuItem, String)] = [
            (hottestMenuItem, "flame.fill"),
            (cpuMenuItem, "cpu"),
            (gpuMenuItem, "square.stack.3d.up.fill"),
            (otherTempMenuItem, "thermometer.low"),
            (allSensorsMenuItem, "list.bullet"),
            (ramMenuItem, "memorychip"),
            (batteryStatusMenuItem, SettingsSection.battery.icon),
        ]
        for (item, symbol) in rows {
            item.isEnabled = item === allSensorsMenuItem
            setIcon(item, symbol)
        }
        allSensorsMenuItem.submenu = NSMenu()

        for item in [hottestMenuItem, cpuMenuItem, gpuMenuItem, otherTempMenuItem, allSensorsMenuItem] {
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(ramMenuItem)
        menu.addItem(.separator())
        menu.addItem(batteryStatusMenuItem)
        menu.addItem(batterySeparator)
    }

    /// ปุ่มใช้งานด่วน (ซ่อนเมื่อปิด feature ในหน้าตั้งค่า)
    private func addActionItems(to menu: NSMenu) {
        clipboardMenuItem = makeItem("เปิดประวัติ Clipboard  (\(HotKey.clipboard.display))", #selector(openClipboard),
                                     icon: SettingsSection.clipboard.icon)
        colorPickerMenuItem = makeItem("เลือกสีจากหน้าจอ  (\(HotKey.colorPicker.display))", #selector(pickColor),
                                       icon: SettingsSection.colorPicker.icon)
        cleaningLockMenuItem = makeItem("", #selector(startCleaningLock), icon: SettingsSection.cleaningLock.icon)
        menu.addItem(clipboardMenuItem)
        menu.addItem(colorPickerMenuItem)
        menu.addItem(cleaningLockMenuItem)
        menu.addItem(actionsSeparator)
    }

    private func addFooterItems(to menu: NSMenu) {
        // แสดงเฉพาะตอนยังไม่ได้สิทธิ์ (กดแล้วไปหน้าตั้งค่า)
        accessibilityMenuItem = makeItem("ยังไม่ได้สิทธิ์ Accessibility", #selector(openGeneralSettings),
                                         icon: "exclamationmark.triangle.fill")
        menu.addItem(accessibilityMenuItem)
        menu.addItem(makeItem("ตั้งค่า…", #selector(openSettings), key: ",", icon: SettingsSection.general.icon))
        menu.addItem(makeItem("ออกจาก MacHub", #selector(quit), key: "q", icon: "power"))
        menu.addItem(.separator())

        let createBy = NSMenuItem(title: "สร้างโดย : ozoneaik", action: nil, keyEquivalent: "")
        let createByView = GradientTextView(text: createBy.title, fontSize: 32)
        createByView.onClick = { [weak self] in self?.about.show() }
        createBy.view = createByView
        menu.addItem(createBy)
    }

    private func makeItem(_ title: String, _ action: Selector, key: String = "", icon: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        setIcon(item, icon)
        return item
    }

    private func setIcon(_ item: NSMenuItem, _ symbol: String) {
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
    }

    /// ซ่อน/แสดงรายการในเมนูตามค่าตั้งและสิทธิ์
    private func updateMenuStates() {
        accessibilityMenuItem.isHidden = keyboard.isRunning

        clipboardMenuItem.isHidden = !settings.clipboardEnabled
        colorPickerMenuItem.isHidden = !settings.colorPickerEnabled
        cleaningLockMenuItem.isHidden = !settings.cleaningLockEnabled
        cleaningLockMenuItem.title =
            "ล็อกคีย์บอร์ดเพื่อทำความสะอาด (\(AppSettings.durationText(settings.cleaningLockDuration)))"
        actionsSeparator.isHidden = !settings.clipboardEnabled && !settings.colorPickerEnabled
            && !settings.cleaningLockEnabled

        batteryStatusMenuItem.isHidden = !settings.showBatteryInMenu
        batterySeparator.isHidden = !settings.showBatteryInMenu
    }

    // MARK: - แบต

    private func updateBatteryMenu() {
        var title = battery.statusLine
        if battery.config.isLimitOn { title += " · จำกัด \(battery.config.limit)%" }
        batteryStatusMenuItem.title = title
    }

    @objc private func openSettings() {
        settingsWindow.show()
    }

    @objc private func openGeneralSettings() {
        settingsWindow.show(.general)
    }

    // MARK: - อุณหภูมิ / RAM

    private func startStatsTimer() {
        refreshStats()
        Timer.repeatingOnMain(every: AppConstants.refreshInterval) { [weak self] in self?.refreshStats() }
    }

    /// ทุก 2 วินาที: อ่านค่าใหม่ แต่วาดแค่ status bar (เมนูวาดตอนเปิด)
    private func refreshStats() {
        snapshot = monitor.read()
        battery.refresh()  // หน้าตั้งค่าแบตใช้ค่านี้ด้วย
        renderStatusButton()
    }

    /// status bar: แสดงค่าของจุดที่ร้อนที่สุด เช่น " 45°C  9.4/16G" (เลือกได้ในหน้าตั้งค่า)
    private func renderStatusButton() {
        guard let snapshot, let button = statusItem.button else { return }
        let hottest = snapshot.hottest

        var barParts: [String] = []
        if settings.showTemperatureInBar {
            barParts.append(hottest?.value.celsiusText(decimals: 0) ?? "--°C")
        }
        if settings.showRAMInBar {
            barParts.append(String(format: "%.1f/%.0fG", snapshot.ramUsedGB, snapshot.ramTotalGB))
        }
        let title = barParts.isEmpty ? "" : " " + barParts.joined(separator: "  ")
        let toolTip = hottest.map { "จุดที่ร้อนที่สุด: \($0.name) \($0.value.celsiusText())" }
        let image = (hottest?.value ?? 0) >= AppConstants.hotThreshold ? hotIcon : normalIcon

        // ตั้งเฉพาะตอนเปลี่ยน → menu bar ไม่ต้อง layout ใหม่ทุกรอบ
        if button.title != title { button.title = title }
        if button.toolTip != toolTip { button.toolTip = toolTip }
        if button.image !== image { button.image = image }
    }

    /// รายละเอียดในเมนู (เรียกตอนเปิดเมนู)
    private func renderMenuDetails(_ snapshot: SystemMonitor.Snapshot) {
        hottestMenuItem.title = snapshot.hottest.map { "จุดที่ร้อนที่สุด: \($0.name)  \($0.value.celsiusText())" }
            ?? "จุดที่ร้อนที่สุด: อ่านไม่ได้"

        cpuMenuItem.title = summaryLine("CPU", snapshot: snapshot) { $0.isCPU }
        gpuMenuItem.title = summaryLine("GPU", snapshot: snapshot) { $0 == .gpu }
        cpuMenuItem.isHidden = snapshot.hottest(where: { $0.isCPU }) == nil
        gpuMenuItem.isHidden = snapshot.hottest(where: { $0 == .gpu }) == nil

        // แบต / SSD / Wi-Fi รวมในบรรทัดเดียว
        let extras: [(String, SensorCategory)] = [("แบต", .battery), ("SSD", .ssd), ("Wi-Fi", .wifi)]
        let extraParts = extras.compactMap { label, category in
            snapshot.hottest(where: { $0 == category }).map { "\(label) \($0.value.celsiusText())" }
        }
        otherTempMenuItem.title = extraParts.joined(separator: "   ")
        otherTempMenuItem.isHidden = extraParts.isEmpty

        renderSensorSubmenu(snapshot)

        let ramPercent = snapshot.ramTotalGB > 0 ? snapshot.ramUsedGB / snapshot.ramTotalGB * 100 : 0
        ramMenuItem.title = String(
            format: "RAM: ใช้ %.2f GB จาก %.0f GB (%.0f%%)",
            snapshot.ramUsedGB, snapshot.ramTotalGB, ramPercent
        )
    }

    /// เมนูย่อย: รายการเซ็นเซอร์ทั้งหมด (จุดที่ร้อนที่สุดมีไอคอนเปลวไฟ)
    private func renderSensorSubmenu(_ snapshot: SystemMonitor.Snapshot) {
        let submenu = allSensorsMenuItem.submenu ?? NSMenu()
        submenu.removeAllItems()
        let hottestKey = snapshot.hottest?.key
        for sensor in snapshot.sensors {
            let item = NSMenuItem(title: "\(sensor.name)    \(sensor.value.celsiusText())", action: nil, keyEquivalent: "")
            item.isEnabled = false
            if sensor.key == hottestKey { item.image = hotIcon }
            submenu.addItem(item)
        }
        allSensorsMenuItem.isHidden = snapshot.sensors.isEmpty
    }

    /// เช่น "CPU  เฉลี่ย 43.6°C · สูงสุด 44.9°C"
    private func summaryLine(_ label: String, snapshot: SystemMonitor.Snapshot,
                             where include: (SensorCategory) -> Bool) -> String {
        guard let average = snapshot.average(where: include),
              let hottest = snapshot.hottest(where: include) else { return "" }
        return "\(label)  เฉลี่ย \(average.celsiusText()) · สูงสุด \(hottest.value.celsiusText())"
    }

    // MARK: - คีย์บอร์ด

    private func setupKeyboard() {
        keyboard.onKeyDown = { [weak self] keyCode, flags in
            guard let self else { return false }

            // คีย์ลัด: (ปุ่ม, เปิดใช้อยู่ไหม, ทำอะไร)
            let hotKeys: [(HotKey, Bool, () -> Void)] = [
                (.clipboard, settings.clipboardEnabled, { self.clipboardPanel.toggle() }),
                (.colorPicker, settings.colorPickerEnabled, { self.colorPicker.pick() }),
            ]
            if let (_, _, action) = hotKeys.first(where: { $0.0.matches(keyCode, flags) && $0.1 }) {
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

    // MARK: - เมนู actions

    @objc private func openClipboard() {
        clipboardPanel.show()
    }

    @objc private func pickColor() {
        guard settings.colorPickerEnabled else { return }
        colorPicker.pick()
    }

    @objc private func startCleaningLock() {
        guard settings.cleaningLockEnabled,
              Permissions.requireAccessibility(granted: keyboard.isRunning, title: "ยังล็อกคีย์บอร์ดไม่ได้")
        else { return }
        cleaningLock.start()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

// MARK: - เปิดเมนู → วาดรายละเอียดด้วยค่าล่าสุด

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem.menu else { return }
        if let snapshot { renderMenuDetails(snapshot) }
        updateBatteryMenu()
        updateMenuStates()
    }
}
