import AppKit

if CommandLine.arguments.contains("--check") {
    Task { @MainActor in
        await SelfCheck.run()
        exit(0)
    }
    RunLoop.main.run()
}

if let i = CommandLine.arguments.firstIndex(of: "--render"), i + 1 < CommandLine.arguments.count {
    let path = CommandLine.arguments[i + 1]
    Task { @MainActor in
        await RenderSheet.run(to: path)
        exit(0)
    }
    RunLoop.main.run()
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
