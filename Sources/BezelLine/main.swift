import AppKit
import Foundation

@MainActor
private func runApp() {
    let args = CommandLine.arguments
    let verifyMode = args.contains("--verify")
    var resultPath: String?
    if let idx = args.firstIndex(of: "--result-path"), idx + 1 < args.count {
        resultPath = args[idx + 1]
    } else if verifyMode {
        resultPath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/com.cedricporter.BezelLine/last-verify.txt").path
    }

    let app = NSApplication.shared
    let controller = AppController(verifyMode: verifyMode, verifyResultPath: resultPath)
    app.delegate = controller
    app.run()
}

MainActor.assumeIsolated {
    runApp()
}
