import Foundation

struct AppConfig: Codable {
    var notificationEnabled: Bool = true
    var voiceEnabled: Bool = false
    var voiceName: String = "Samantha"
}

struct Entry: Codable {
    let timestamp: String
    let repo: String
    let commit: String
    let message: String
    let compliment: String
}

let defaultCompliments = [
    "Nice commit. That's some clean work.",
    "Another step toward greatness.",
    "Look at you, shipping like a pro.",
    "Your future self will thank you for this one.",
    "Beautiful work — keep going.",
    "Solid logic, solid code, solid you.",
    "This is the way.",
    "Crisp. Clean. Committed.",
    "Builders gonna build.",
    "Your repo is lucky to have you."
]

let supportDir: URL = {
    let url = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("CommitCompliments", isDirectory: true)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}()

func loadConfig() -> AppConfig {
    let url = supportDir.appendingPathComponent("config.json")
    guard let data = try? Data(contentsOf: url),
          let cfg = try? JSONDecoder().decode(AppConfig.self, from: data) else {
        return AppConfig()
    }
    return cfg
}

func loadCompliments() -> [String] {
    let url = supportDir.appendingPathComponent("compliments.json")
    if let data = try? Data(contentsOf: url),
       let arr = try? JSONDecoder().decode([String].self, from: data),
       !arr.isEmpty {
        return arr
    }
    return defaultCompliments
}

let args = CommandLine.arguments
let commit = args.count > 1 ? args[1] : ""
let message = args.count > 2 ? args[2] : ""
let repo = args.count > 3 ? args[3] : ""

let config = loadConfig()
let compliments = loadCompliments()
let chosen = compliments.randomElement() ?? "Nice commit!"

if config.notificationEnabled {
    let safe = chosen
        .replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
    let title = "Commit Compliment"
    let subtitle = repo.isEmpty ? "" : repo
    let script: String
    if subtitle.isEmpty {
        script = "display notification \"\(safe)\" with title \"\(title)\""
    } else {
        script = "display notification \"\(safe)\" with title \"\(title)\" subtitle \"\(subtitle)\""
    }
    let task = Process()
    task.launchPath = "/usr/bin/osascript"
    task.arguments = ["-e", script]
    try? task.run()
    task.waitUntilExit()
}

if config.voiceEnabled {
    let task = Process()
    task.launchPath = "/usr/bin/say"
    task.arguments = ["-v", config.voiceName, chosen]
    try? task.run()
}

let historyURL = supportDir.appendingPathComponent("history.json")
var history: [Entry] = []
if let data = try? Data(contentsOf: historyURL),
   let existing = try? JSONDecoder().decode([Entry].self, from: data) {
    history = existing
}
let entry = Entry(
    timestamp: ISO8601DateFormatter().string(from: Date()),
    repo: repo,
    commit: commit,
    message: message,
    compliment: chosen
)
history.append(entry)
if history.count > 200 {
    history = Array(history.suffix(200))
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
if let data = try? encoder.encode(history) {
    try? data.write(to: historyURL)
}

print(chosen)
