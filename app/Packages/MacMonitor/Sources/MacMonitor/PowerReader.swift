import Foundation

/// Power draw: the whole system from the SMC (`PSTR`), and CPU/GPU/ANE/DRAM from IOReport's
/// "Energy Model" counters (the approach macmon uses, MIT). No privilege needed. Each tick compares
/// against the previous sample, so no tick sleeps to measure.
final class PowerReader {
    enum Component: Int, CaseIterable {
        case cpu, gpu, ane, dram
    }

    private typealias CopyChannels = @convention(c) (CFString?, CFString?, UInt64, UInt64, UInt64) -> Unmanaged<CFDictionary>?
    private typealias CreateSubscription = @convention(c) (
        UnsafeRawPointer?, CFMutableDictionary?, UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>?, UInt64, CFTypeRef?
    ) -> Unmanaged<CFTypeRef>?
    private typealias CreateSamples = @convention(c) (CFTypeRef?, CFMutableDictionary?, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias CreateDelta = @convention(c) (CFDictionary?, CFDictionary?, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias ChannelText = @convention(c) (CFDictionary?) -> Unmanaged<CFString>?
    private typealias IntegerValue = @convention(c) (CFDictionary?, Int32) -> Int64

    private struct Library {
        let createSamples: CreateSamples
        let createDelta: CreateDelta
        let channelName: ChannelText
        let unitLabel: ChannelText
        let integerValue: IntegerValue
    }

    private static let path = "/usr/lib/libIOReport.dylib"
    private let library: Library?
    private let subscription: (handle: CFTypeRef, channels: CFMutableDictionary)?
    private var previous: (at: Date, sample: CFDictionary)?

    init() {
        func load<T>(_ name: String, _ type: T.Type) -> T? { PrivateSymbol.load(name, from: Self.path, as: type) }
        guard let copyChannels = load("IOReportCopyChannelsInGroup", CopyChannels.self),
              let subscribe = load("IOReportCreateSubscription", CreateSubscription.self),
              let createSamples = load("IOReportCreateSamples", CreateSamples.self),
              let createDelta = load("IOReportCreateSamplesDelta", CreateDelta.self),
              let channelName = load("IOReportChannelGetChannelName", ChannelText.self),
              let unitLabel = load("IOReportChannelGetUnitLabel", ChannelText.self),
              let integerValue = load("IOReportSimpleGetIntegerValue", IntegerValue.self) else {
            library = nil
            subscription = nil
            return
        }
        library = Library(createSamples: createSamples, createDelta: createDelta, channelName: channelName,
                          unitLabel: unitLabel, integerValue: integerValue)
        guard let channels = copyChannels("Energy Model" as CFString, nil, 0, 0, 0)?.takeRetainedValue(),
              let desired = CFDictionaryCreateMutableCopy(kCFAllocatorDefault, CFDictionaryGetCount(channels), channels) else {
            subscription = nil
            return
        }
        var subscribed: Unmanaged<CFMutableDictionary>?
        guard let handle = subscribe(nil, desired, &subscribed, 0, nil)?.takeRetainedValue(),
              let subscribed = subscribed?.takeRetainedValue() else {
            subscription = nil
            return
        }
        subscription = (handle, subscribed)
    }

    func sample(smc: SMC?, now: Date = Date()) -> Power {
        var power = Power(systemWatts: smc?.read("PSTR"))
        guard let library, let subscription,
              let current = library.createSamples(subscription.handle, subscription.channels, nil)?.takeRetainedValue()
        else { return power }
        defer { previous = (now, current) }
        guard let last = previous,
              let delta = library.createDelta(last.sample, current, nil)?.takeRetainedValue() else { return power }
        let seconds = now.timeIntervalSince(last.at)
        var totals = [Double?](repeating: nil, count: Component.allCases.count)
        for item in (delta as NSDictionary)["IOReportChannels"] as? [NSDictionary] ?? [] {
            let channel = item as CFDictionary
            guard let name = library.channelName(channel)?.takeUnretainedValue() as String?,
                  let unit = library.unitLabel(channel)?.takeUnretainedValue() as String?,
                  let component = Self.component(name),
                  let watts = Self.watts(library.integerValue(channel, 0), unit: unit, seconds: seconds) else { continue }
            totals[component.rawValue] = (totals[component.rawValue] ?? 0) + watts
        }
        power.cpuWatts = totals[Component.cpu.rawValue]
        power.gpuWatts = totals[Component.gpu.rawValue]
        power.aneWatts = totals[Component.ane.rawValue]
        power.dramWatts = totals[Component.dram.rawValue]
        return power
    }

    /// Which component an "Energy Model" channel adds to. Per-core channels (`PCPU3`, ...) are
    /// skipped: the cluster totals already include them.
    static func component(_ channel: String) -> Component? {
        if channel.hasSuffix("CPU Energy") { return .cpu }
        if channel == "GPU Energy" { return .gpu }
        if channel.hasPrefix("ANE") { return .ane }
        if channel.hasPrefix("DRAM") { return .dram }
        return nil
    }

    /// Watts from an energy counter delta in the channel's own unit.
    static func watts(_ energy: Int64, unit: String, seconds: Double) -> Double? {
        let joulesPerUnit: Double
        switch unit.trimmingCharacters(in: .whitespaces) {
        case "mJ": joulesPerUnit = 1e-3
        case "uJ", "µJ": joulesPerUnit = 1e-6
        case "nJ": joulesPerUnit = 1e-9
        default: return nil
        }
        guard seconds > 0 else { return nil }
        return Double(max(energy, 0)) * joulesPerUnit / seconds
    }
}
