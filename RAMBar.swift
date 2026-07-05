import AppKit

// MARK: - Memory reading (Activity Monitor's "Memory Used" = app + wired + compressed)

let pageSize = UInt64(vm_kernel_page_size)

struct MemStats {
    let total: Double
    let app: Double
    let wired: Double
    let compressed: Double
    let swapUsed: Double
    var used: Double { app + wired + compressed }
    var pct: Double { used / total * 100 }
}

func readMemory() -> MemStats? {
    var stats = vm_statistics64()
    var count = mach_msg_type_number_t(
        MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride
    )
    let kr = withUnsafeMutablePointer(to: &stats) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
        }
    }
    guard kr == KERN_SUCCESS else { return nil }

    let appPages = UInt64(stats.internal_page_count) &- UInt64(stats.purgeable_count)

    var swap = xsw_usage()
    var size = MemoryLayout<xsw_usage>.stride
    sysctlbyname("vm.swapusage", &swap, &size, nil, 0)

    return MemStats(
        total: Double(ProcessInfo.processInfo.physicalMemory),
        app: Double(appPages &* pageSize),
        wired: Double(UInt64(stats.wire_count) &* pageSize),
        compressed: Double(UInt64(stats.compressor_page_count) &* pageSize),
        swapUsed: Double(swap.xsu_used)
    )
}

func gb(_ bytes: Double) -> String {
    String(format: "%.1fG", bytes / 1_073_741_824)
}

// MARK: - Gauge icon

// Vertical fill bar. nil color = template image so it adapts to light/dark menu bars.
func gaugeImage(fraction: CGFloat, color: NSColor?) -> NSImage {
    let img = NSImage(size: NSSize(width: 8, height: 15), flipped: false) { rect in
        let base = color ?? NSColor.black
        let r = rect.insetBy(dx: 0.5, dy: 0.5)
        let outline = NSBezierPath(roundedRect: r, xRadius: 2.5, yRadius: 2.5)
        outline.lineWidth = 1
        base.setStroke()
        outline.stroke()

        let inner = r.insetBy(dx: 1.5, dy: 1.5)
        let fillH = max(1, inner.height * min(max(fraction, 0), 1))
        let fillRect = NSRect(x: inner.minX, y: inner.minY, width: inner.width, height: fillH)
        base.setFill()
        NSBezierPath(roundedRect: fillRect, xRadius: 1, yRadius: 1).fill()
        return true
    }
    img.isTemplate = (color == nil)
    return img
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var timer: Timer?
    private var lastPct = -1

    private let usedItem = NSMenuItem()
    private let appItem = NSMenuItem()
    private let wiredItem = NSMenuItem()
    private let compressedItem = NSMenuItem()
    private let swapItem = NSMenuItem()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.imagePosition = .imageLeft

        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        for item in [usedItem, appItem, wiredItem, compressedItem, swapItem] {
            item.isEnabled = false
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(
            title: "Quit RAMBar",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ))
        statusItem.menu = menu

        refresh()
        let t = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        t.tolerance = 10 // let macOS coalesce wakeups -> better battery
        timer = t
    }

    private func refresh() {
        guard let m = readMemory() else { return }
        let pct = Int(m.pct.rounded())
        guard pct != lastPct else { return } // skip redraw when nothing changed
        lastPct = pct

        let color: NSColor? = pct >= 85 ? .systemRed : (pct >= 70 ? .systemOrange : nil)

        var attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        ]
        if let c = color { attrs[.foregroundColor] = c }
        statusItem.button?.attributedTitle = NSAttributedString(string: "\(pct)%", attributes: attrs)
        statusItem.button?.image = gaugeImage(fraction: CGFloat(m.pct / 100), color: color)
    }

    // Fetch fresh numbers only when the menu is actually opened.
    func menuWillOpen(_ menu: NSMenu) {
        guard let m = readMemory() else { return }
        usedItem.title = "Used: \(gb(m.used)) of \(gb(m.total)) (\(Int(m.pct.rounded()))%)"
        appItem.title = "App Memory: \(gb(m.app))"
        wiredItem.title = "Wired: \(gb(m.wired))"
        compressedItem.title = "Compressed: \(gb(m.compressed))"
        swapItem.title = "Swap Used: \(gb(m.swapUsed))"
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // no Dock icon, menu bar only
app.run()
