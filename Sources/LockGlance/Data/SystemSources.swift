import Foundation
import IOKit
import IOKit.ps
import Darwin

// MARK: - Battery

struct PowerInfo {
    let hasBattery: Bool
    let percent: Int
    let charging: Bool
    let onAC: Bool
    let charged: Bool
    let minutesToEmpty: Int?
    let minutesToFull: Int?
}

enum PowerSource {
    static func read() -> PowerInfo {
        let blob = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let list = IOPSCopyPowerSourcesList(blob).takeRetainedValue() as [CFTypeRef]
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  (d["Type"] as? String) == "InternalBattery" else { continue }
            let cur = d["Current Capacity"] as? Int ?? 0
            let max = d["Max Capacity"] as? Int ?? 100
            let toEmpty = d["Time to Empty"] as? Int ?? -1
            let toFull = d["Time to Full Charge"] as? Int ?? -1
            return PowerInfo(
                hasBattery: true,
                percent: max > 0 ? Int((Double(cur) / Double(max) * 100).rounded()) : cur,
                charging: d["Is Charging"] as? Bool ?? false,
                onAC: (d["Power Source State"] as? String) == "AC Power",
                charged: d["Is Charged"] as? Bool ?? false,
                minutesToEmpty: toEmpty > 0 ? toEmpty : nil,
                minutesToFull: toFull > 0 ? toFull : nil)
        }
        return PowerInfo(hasBattery: false, percent: 100, charging: false, onAC: true, charged: true, minutesToEmpty: nil, minutesToFull: nil)
    }
}

// MARK: - System

struct SystemInfo {
    let cpu: Double            // 0...1
    let cpuHistory: [Double]
    let memoryUsed: UInt64
    let memoryTotal: UInt64
    let diskFree: Int64
    let diskTotal: Int64
    let rxPerSec: Double
    let txPerSec: Double
    let uptime: TimeInterval
    var memory: Double { memoryTotal > 0 ? Double(memoryUsed) / Double(memoryTotal) : 0 }
    var disk: Double { diskTotal > 0 ? 1 - Double(diskFree) / Double(diskTotal) : 0 }
}

final class SystemSampler {
    private var prevTicks: [UInt64]?
    private var prevNet: (rx: UInt64, tx: UInt64, at: Date)?
    private var history: [Double] = []

    func sample() -> SystemInfo {
        let cpu = cpuLoad()
        history.append(cpu)
        if history.count > 40 { history.removeFirst(history.count - 40) }
        let (used, total) = memory()
        let (free, diskTotal) = disk()
        let (rx, tx) = network()
        return SystemInfo(cpu: cpu, cpuHistory: history, memoryUsed: used, memoryTotal: total,
                          diskFree: free, diskTotal: diskTotal, rxPerSec: rx, txPerSec: tx,
                          uptime: ProcessInfo.processInfo.systemUptime)
    }

    private func cpuLoad() -> Double {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        let t = [UInt64(info.cpu_ticks.0), UInt64(info.cpu_ticks.1), UInt64(info.cpu_ticks.2), UInt64(info.cpu_ticks.3)]
        defer { prevTicks = t }
        guard let p = prevTicks else { return 0 }
        let d = zip(t, p).map { $0 &- $1 }
        let total = d.reduce(0, +)
        guard total > 0 else { return 0 }
        return Double(total - d[2]) / Double(total) // [2] is idle
    }

    private func memory() -> (UInt64, UInt64) {
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        let total = ProcessInfo.processInfo.physicalMemory
        guard kr == KERN_SUCCESS else { return (0, total) }
        let page = UInt64(vm_kernel_page_size)
        // Like Activity Monitor's "Memory Used": app memory + wired + compressed.
        let app = UInt64(vm.internal_page_count) &- UInt64(vm.purgeable_count)
        let used = (app + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)) * page
        return (min(used, total), total)
    }

    private func disk() -> (Int64, Int64) {
        let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        return (v?.volumeAvailableCapacityForImportantUsage ?? 0, Int64(v?.volumeTotalCapacity ?? 0))
    }

    private func network() -> (Double, Double) {
        var rx: UInt64 = 0, tx: UInt64 = 0
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return (0, 0) }
        defer { freeifaddrs(ifaddr) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let p = ptr {
            let ifa = p.pointee
            if let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
               String(cString: ifa.ifa_name).hasPrefix("en"), let data = ifa.ifa_data {
                let d = data.assumingMemoryBound(to: if_data.self).pointee
                rx += UInt64(d.ifi_ibytes); tx += UInt64(d.ifi_obytes)
            }
            ptr = ifa.ifa_next
        }
        let now = Date()
        defer { prevNet = (rx, tx, now) }
        guard let prev = prevNet else { return (0, 0) }
        let dt = now.timeIntervalSince(prev.at)
        guard dt > 0, rx >= prev.rx, tx >= prev.tx else { return (0, 0) } // counters are 32-bit and can wrap
        return (Double(rx - prev.rx) / dt, Double(tx - prev.tx) / dt)
    }
}

// MARK: - Connected devices

struct DeviceBattery: Identifiable, Hashable {
    enum Kind { case keyboard, mouse, trackpad, headphones, other }
    let id: String
    let name: String
    let kind: Kind
    let percent: Int
    /// AirPods: left, right and case.
    var parts: [(String, Int)] = []

    static func == (a: DeviceBattery, b: DeviceBattery) -> Bool { a.id == b.id && a.percent == b.percent }
    func hash(into h: inout Hasher) { h.combine(id) }

    var symbol: String {
        switch kind {
        case .keyboard: "keyboard"
        case .mouse: "magicmouse"
        case .trackpad: "rectangle.and.hand.point.up.left"
        case .headphones: "airpods"
        case .other: "dot.radiowaves.left.and.right"
        }
    }

    static func kind(from name: String) -> Kind {
        let n = name.lowercased()
        if n.contains("keyboard") { return .keyboard }
        if n.contains("mouse") { return .mouse }
        if n.contains("trackpad") { return .trackpad }
        if n.contains("airpods") || n.contains("beats") || n.contains("headphone") || n.contains("buds") { return .headphones }
        return .other
    }
}

enum DeviceSource {
    /// Bluetooth keyboards, mice and trackpads publish "BatteryPercent" in the I/O Registry.
    static func hidDevices() -> [DeviceBattery] {
        var out: [String: DeviceBattery] = [:]
        for cls in ["AppleDeviceManagementHIDEventService", "AppleBluetoothHIDKeyboard", "BNBMouseDevice", "BNBTrackpadDevice", "IOHIDDevice"] {
            var iter: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(cls), &iter) == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(iter) }
            while case let s = IOIteratorNext(iter), s != 0 {
                defer { IOObjectRelease(s) }
                func prop(_ key: String) -> Any? {
                    IORegistryEntryCreateCFProperty(s, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
                }
                guard let pct = prop("BatteryPercent") as? Int, let name = prop("Product") as? String else { continue }
                let id = (prop("SerialNumber") as? String) ?? (prop("DeviceAddress") as? String) ?? name
                out[id] = DeviceBattery(id: id, name: name, kind: DeviceBattery.kind(from: name), percent: pct)
            }
        }
        return Array(out.values)
    }

    /// AirPods and other audio devices only report battery through system_profiler.
    static func bluetoothAudio() async -> [DeviceBattery] {
        guard let data = try? await Shell.run("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json", "-detailLevel", "basic"], timeout: 20),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let controllers = json["SPBluetoothDataType"] as? [[String: Any]] else { return [] }
        var out: [DeviceBattery] = []
        let pct: (Any?) -> Int? = { ($0 as? String).flatMap { Int($0.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)) } }
        for c in controllers {
            for entry in c["device_connected"] as? [[String: Any]] ?? [] {
                for (name, raw) in entry {
                    guard let d = raw as? [String: Any] else { continue }
                    var parts: [(String, Int)] = []
                    if let l = pct(d["device_batteryLevelLeft"]) { parts.append(("L", l)) }
                    if let r = pct(d["device_batteryLevelRight"]) { parts.append(("R", r)) }
                    if let c = pct(d["device_batteryLevelCase"]) { parts.append(("Case", c)) }
                    let main = pct(d["device_batteryLevelMain"]) ?? pct(d["device_batteryLevel"])
                    guard !parts.isEmpty || main != nil else { continue }
                    let buds = parts.filter { $0.0 != "Case" }.map(\.1)
                    let shown = main ?? (buds.min() ?? parts[0].1)
                    let minor = (d["device_minorType"] as? String ?? "").lowercased()
                    var kind = DeviceBattery.kind(from: name)
                    if kind == .other, minor.contains("head") || !parts.isEmpty { kind = .headphones }
                    out.append(DeviceBattery(id: (d["device_address"] as? String) ?? name, name: name, kind: kind,
                                             percent: shown, parts: parts))
                }
            }
        }
        return out
    }
}
