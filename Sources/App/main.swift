import SwiftUI
import AppKit
import Foundation

// MARK: - Models

struct AppConfig: Codable, Equatable {
    var notificationEnabled: Bool = true
    var voiceEnabled: Bool = false
    var voiceName: String = "Samantha"
}

struct ComplimentEntry: Codable, Identifiable, Equatable {
    var id: String { "\(timestamp)\(commit)" }
    let timestamp: String
    let repo: String
    let commit: String
    let message: String
    let compliment: String
}

// MARK: - Store

final class ComplimentStore: ObservableObject {
    @Published var history: [ComplimentEntry] = []
    @Published var config: AppConfig = AppConfig()
    @Published var hookInstalled: Bool = false

    let supportDir: URL = {
        let url = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CommitCompliments", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    var historyURL: URL { supportDir.appendingPathComponent("history.json") }
    var configURL: URL { supportDir.appendingPathComponent("config.json") }
    var hooksDir: URL { supportDir.appendingPathComponent("hooks", isDirectory: true) }
    var binDir: URL { supportDir.appendingPathComponent("bin", isDirectory: true) }
    var complimentsURL: URL { supportDir.appendingPathComponent("compliments.json") }

    init() {
        loadAll()
        checkHookStatus()
        // poll history + status periodically
        Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.loadHistory()
        }
        Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.checkHookStatus()
        }
    }

    func loadAll() {
        loadHistory()
        loadConfig()
    }

    func loadHistory() {
        if let data = try? Data(contentsOf: historyURL),
           let entries = try? JSONDecoder().decode([ComplimentEntry].self, from: data) {
            if entries != self.history {
                DispatchQueue.main.async { self.history = entries }
            }
        }
    }

    func loadConfig() {
        if let data = try? Data(contentsOf: configURL),
           let cfg = try? JSONDecoder().decode(AppConfig.self, from: data) {
            self.config = cfg
        } else {
            saveConfig()
        }
    }

    func saveConfig() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(config) {
            try? data.write(to: configURL)
        }
    }

    // MARK: - Hook management

    func currentHooksPath() -> String {
        let task = Process()
        task.launchPath = "/usr/bin/env"
        task.arguments = ["git", "config", "--global", "--get", "core.hooksPath"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        } catch {
            return ""
        }
    }

    func checkHookStatus() {
        let expected = hooksDir.path
        let hookFile = hooksDir.appendingPathComponent("post-commit").path
        let installed =
            currentHooksPath() == expected &&
            FileManager.default.fileExists(atPath: hookFile)
        if installed != self.hookInstalled {
            DispatchQueue.main.async { self.hookInstalled = installed }
        }
    }

    @discardableResult
    func installHook() -> String? {
        do {
            try FileManager.default.createDirectory(at: hooksDir, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)

            // Locate bundled CLI binary inside the .app bundle
            guard let cliInBundle = Bundle.main.url(forResource: "git-compliment", withExtension: nil) else {
                return "git-compliment binary not found in bundle"
            }
            let cliDest = binDir.appendingPathComponent("git-compliment")
            if FileManager.default.fileExists(atPath: cliDest.path) {
                try FileManager.default.removeItem(at: cliDest)
            }
            try FileManager.default.copyItem(at: cliInBundle, to: cliDest)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cliDest.path)

            // Copy default compliments if user has none yet
            if !FileManager.default.fileExists(atPath: complimentsURL.path),
               let defaults = Bundle.main.url(forResource: "compliments", withExtension: "json") {
                try FileManager.default.copyItem(at: defaults, to: complimentsURL)
            }

            // Write post-commit hook that chains any local repo hook
            let hookScript = """
            #!/bin/sh
            # CommitCompliments post-commit hook
            GIT_DIR=$(git rev-parse --git-dir 2>/dev/null)
            if [ -n "$GIT_DIR" ] && [ -x "$GIT_DIR/hooks/post-commit" ]; then
                "$GIT_DIR/hooks/post-commit" "$@"
            fi
            BIN="$HOME/Library/Application Support/CommitCompliments/bin/git-compliment"
            if [ -x "$BIN" ]; then
                COMMIT=$(git rev-parse HEAD 2>/dev/null)
                MSG=$(git log -1 --pretty=%s 2>/dev/null)
                REPO=$(basename "$(git rev-parse --show-toplevel 2>/dev/null)")
                "$BIN" "$COMMIT" "$MSG" "$REPO" >/dev/null 2>&1 &
            fi
            exit 0
            """
            let hookURL = hooksDir.appendingPathComponent("post-commit")
            try hookScript.write(to: hookURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hookURL.path)

            // Set global core.hooksPath
            let task = Process()
            task.launchPath = "/usr/bin/env"
            task.arguments = ["git", "config", "--global", "core.hooksPath", hooksDir.path]
            try task.run()
            task.waitUntilExit()

            checkHookStatus()
            return nil
        } catch {
            return "Install failed: \(error.localizedDescription)"
        }
    }

    @discardableResult
    func uninstallHook() -> String? {
        let task = Process()
        task.launchPath = "/usr/bin/env"
        task.arguments = ["git", "config", "--global", "--unset", "core.hooksPath"]
        task.standardError = Pipe()
        try? task.run()
        task.waitUntilExit()
        checkHookStatus()
        return nil
    }

    func testCompliment() {
        let cli = binDir.appendingPathComponent("git-compliment")
        guard FileManager.default.fileExists(atPath: cli.path) else { return }
        let task = Process()
        task.launchPath = cli.path
        task.arguments = ["test-commit", "Test commit message", "CommitCompliments"]
        try? task.run()
    }

    func openHistoryFile() {
        NSWorkspace.shared.open(historyURL)
    }

    func openComplimentsFile() {
        if !FileManager.default.fileExists(atPath: complimentsURL.path),
           let defaults = Bundle.main.url(forResource: "compliments", withExtension: "json") {
            try? FileManager.default.copyItem(at: defaults, to: complimentsURL)
        }
        NSWorkspace.shared.open(complimentsURL)
    }
}

// MARK: - Views

struct MenuView: View {
    @ObservedObject var store: ComplimentStore
    @State private var installMessage: String?

    var notificationBinding: Binding<Bool> {
        Binding(
            get: { store.config.notificationEnabled },
            set: { v in store.config.notificationEnabled = v; store.saveConfig() }
        )
    }
    var voiceBinding: Binding<Bool> {
        Binding(
            get: { store.config.voiceEnabled },
            set: { v in store.config.voiceEnabled = v; store.saveConfig() }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "sparkles")
                    .foregroundColor(.yellow)
                Text("Commit Compliments")
                    .font(.headline)
                Spacer()
            }

            Divider()

            if let last = store.history.last {
                Text("Last compliment")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text("\u{201C}\(last.compliment)\u{201D}")
                    .font(.body)
                    .italic()
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text(last.repo.isEmpty ? "(unknown repo)" : last.repo)
                    Text("·")
                    Text(formatTime(last.timestamp))
                }
                .font(.caption2)
                .foregroundColor(.secondary)
            } else {
                Text("No compliments yet. Make a commit!")
                    .font(.body)
                    .foregroundColor(.secondary)
            }

            Divider()

            Toggle("Show notifications", isOn: notificationBinding)
            Toggle("Speak compliments", isOn: voiceBinding)

            Divider()

            HStack {
                Text("Git hook:")
                Spacer()
                if store.hookInstalled {
                    Text("Installed")
                        .foregroundColor(.green)
                        .font(.caption)
                    Button("Uninstall") {
                        installMessage = store.uninstallHook()
                    }
                } else {
                    Text("Not installed")
                        .foregroundColor(.orange)
                        .font(.caption)
                    Button("Install") {
                        installMessage = store.installHook()
                    }
                }
            }
            if let msg = installMessage, !msg.isEmpty {
                Text(msg).font(.caption2).foregroundColor(.red)
            }

            Divider()

            HStack {
                Button("Test compliment") { store.testCompliment() }
                Spacer()
            }

            HStack {
                Button("Edit compliments") { store.openComplimentsFile() }
                Spacer()
                Button("History (\(store.history.count))") { store.openHistoryFile() }
            }

            Divider()

            HStack {
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 340)
    }

    func formatTime(_ iso: String) -> String {
        let f = ISO8601DateFormatter()
        guard let d = f.date(from: iso) else { return iso }
        let rf = RelativeDateTimeFormatter()
        rf.unitsStyle = .short
        return rf.localizedString(for: d, relativeTo: Date())
    }
}

@main
struct CommitComplimentsApp: App {
    @StateObject private var store = ComplimentStore()

    var body: some Scene {
        MenuBarExtra {
            MenuView(store: store)
        } label: {
            Image(systemName: "sparkles")
        }
        .menuBarExtraStyle(.window)
    }
}
