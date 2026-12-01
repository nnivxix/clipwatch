import Foundation
import AppKit
import CoreGraphics

// MARK: - Config

struct Config {
    var appendFile: String = "~/Downloads/clipwatch/all.md"
    var content: String = "## {timestamp} — {app}\n\n{content}\n\n---\n\n"
    var templateFile: String? = nil
    var onlyApps: [String] = []
    var match: String? = nil
    var trim: Bool = true
    var minLength: Int = 1
    var pollMs: Int = 250
}

func expand(_ path: String) -> String {
    return (path as NSString).expandingTildeInPath
}

func loadConfig(path: String) -> Config {
    var cfg = Config()
    guard let data = FileManager.default.contents(atPath: path),
          let any = try? JSONSerialization.jsonObject(with: data),
          let obj = any as? [String: Any] else {
        FileHandle.standardError.write(Data("warning: could not read config at \(path); using built-in defaults\n".utf8))
        return cfg
    }
    if let v = obj["appendFile"] as? String { cfg.appendFile = v }
    if let v = obj["content"] as? String { cfg.content = v }
    if let v = obj["templateFile"] as? String { cfg.templateFile = v }
    if let v = obj["onlyApps"] as? [String] { cfg.onlyApps = v }
    if let v = obj["match"] as? String { cfg.match = v }
    if let v = obj["trim"] as? Bool { cfg.trim = v }
    if let v = obj["minLength"] as? Int { cfg.minLength = v }
    if let v = obj["pollMs"] as? Int { cfg.pollMs = max(50, v) }
    return cfg
}

// MARK: - Clipboard reading

func stripHTML(_ html: String) -> String {
    var s = html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    let entities = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'"]
    for (k, v) in entities { s = s.replacingOccurrences(of: k, with: v) }
    return s
}

func readClipboardText() -> String? {
    let pb = NSPasteboard.general
    if let s = pb.string(forType: .string) { return s }
    if let data = pb.data(forType: .html), let s = String(data: data, encoding: .utf8) {
        let text = stripHTML(s)
        if !text.isEmpty { return text }
    }
    if let data = pb.data(forType: .rtf),
       let attr = NSAttributedString(rtf: data, documentAttributes: nil) {
        return attr.string
    }
    return nil
}

// MARK: - Template rendering

func render(_ template: String, content: String, app: String, bundle: String, seq: Int) -> String {
    let now = Date()
    let iso = ISO8601DateFormatter()
    iso.formatOptions = [.withInternetDateTime]

    let df = DateFormatter()
    df.locale = Locale(identifier: "en_US_POSIX")
    df.dateFormat = "yyyy-MM-dd"

    let tf = DateFormatter()
    tf.locale = Locale(identifier: "en_US_POSIX")
    tf.dateFormat = "HH:mm:ss"

    // Substitute {content} last so braces inside the copied text are left untouched.
    let sentinel = "\u{0}__CLIP_CONTENT__\u{0}"
    var s = template
    s = s.replacingOccurrences(of: "{content}", with: sentinel)
    s = s.replacingOccurrences(of: "{app}", with: app)
    s = s.replacingOccurrences(of: "{bundle}", with: bundle)
    s = s.replacingOccurrences(of: "{timestamp}", with: iso.string(from: now))
    s = s.replacingOccurrences(of: "{date}", with: df.string(from: now))
    s = s.replacingOccurrences(of: "{time}", with: tf.string(from: now))
    s = s.replacingOccurrences(of: "{unix}", with: String(Int(now.timeIntervalSince1970)))
    s = s.replacingOccurrences(of: "{seq}", with: String(seq))
    s = s.replacingOccurrences(of: "{uuid}", with: UUID().uuidString)
    s = s.replacingOccurrences(of: sentinel, with: content)
    return s
}

// MARK: - Frontmost app

// NSWorkspace.frontmostApplication is unreliable in a CLI process: it only updates
// when a run loop delivers activation notifications, so it stays frozen at its
// startup value. The window list is queried live, so it reflects the real frontmost app.
func frontmostApp() -> (name: String, bundle: String) {
    if let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
        for w in list {
            let layer = w[kCGWindowLayer as String] as? Int ?? -1
            if layer != 0 { continue } // 0 == normal windows; skip menu bar/panels/overlays
            let pid = w[kCGWindowOwnerPID as String] as? Int ?? -1
            if let app = NSRunningApplication(processIdentifier: pid_t(pid)) {
                return (app.localizedName ?? "?", app.bundleIdentifier ?? "?")
            }
            let owner = w[kCGWindowOwnerName as String] as? String ?? "?"
            return (owner, "?")
        }
    }
    let ws = NSWorkspace.shared.frontmostApplication
    return (ws?.localizedName ?? "?", ws?.bundleIdentifier ?? "?")
}

// MARK: - Writing

func appendText(_ text: String, to url: URL) throws {
    let fm = FileManager.default
    if !fm.fileExists(atPath: url.path) {
        try text.write(to: url, atomically: true, encoding: .utf8)
        return
    }
    let handle = try FileHandle(forWritingTo: url)
    defer { try? handle.close() }
    handle.seekToEndOfFile()
    handle.write(Data(text.utf8))
}

// MARK: - Help

func printHelp() {
    print("""
    clipwatch — append copied text (rendered through a template) to a file.

    USAGE:
        clipwatch [--config <path>] [--dry-run]

    OPTIONS:
        --config <path>   Config file (default: ./config.json, then next to the binary)
        --dry-run         Print what would be written, but don't touch the file
        -h, --help        Show this help

    PLACEHOLDERS:
        {content} {app} {bundle} {date} {time} {timestamp} {unix} {seq} {uuid}
    """)
}

// MARK: - Main

@main
struct Clipwatch {
    static func main() {
        setvbuf(stdout, nil, _IONBF, 0) // keep logs visible even when piped/redirected

        var configPath = "config.json"
        var dryRun = false

        let args = Array(CommandLine.arguments.dropFirst())
        var i = 0
        while i < args.count {
            switch args[i] {
            case "--config" where i + 1 < args.count:
                configPath = args[i + 1]
                i += 2
                continue
            case "--dry-run":
                dryRun = true
            case "-h", "--help":
                printHelp()
                return
            default:
                break
            }
            i += 1
        }

        if !FileManager.default.fileExists(atPath: configPath) {
            let exeDir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().path
            let alt = exeDir + "/config.json"
            if FileManager.default.fileExists(atPath: alt) { configPath = alt }
        }

        let cfg = loadConfig(path: configPath)
        var template = cfg.content
        if let tf = cfg.templateFile {
            var tplPath = expand(tf)
            if !tplPath.hasPrefix("/") {
                let cfgDir = URL(fileURLWithPath: configPath).deletingLastPathComponent().path
                tplPath = cfgDir + "/" + tplPath
            }
            if let s = try? String(contentsOfFile: tplPath, encoding: .utf8) {
                template = s
            } else {
                FileHandle.standardError.write(Data("warning: could not read template at \(tplPath); falling back to inline content\n".utf8))
            }
        }
        let outPath = expand(cfg.appendFile)
        let outURL = URL(fileURLWithPath: outPath)

        if !dryRun {
            try? FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
        }

        let pb = NSPasteboard.general
        var lastCount = pb.changeCount
        var seq = 0

        print("clipwatch: watching clipboard every \(cfg.pollMs)ms")
        print("clipwatch: config  \(configPath)")
        print("clipwatch: output  \(outPath)\(dryRun ? "  [dry-run]" : "")")
        print("clipwatch: filters apps=\(cfg.onlyApps.isEmpty ? "any" : cfg.onlyApps.joined(separator: ",")) match=\(cfg.match ?? "-")")
        print("clipwatch: Ctrl+C to stop")

        while true {
            Thread.sleep(forTimeInterval: Double(cfg.pollMs) / 1000.0)

            let count = pb.changeCount
            if count == lastCount { continue }
            lastCount = count

            // Let the source app finish populating the pasteboard, then absorb
            // any additional increments caused by the same copy.
            Thread.sleep(forTimeInterval: 0.15)
            lastCount = pb.changeCount

            guard var text = readClipboardText() else { continue }
            if cfg.trim { text = text.trimmingCharacters(in: .whitespacesAndNewlines) }
            if text.isEmpty || text.count < cfg.minLength { continue }

            let front = frontmostApp()
            let app = front.name
            let bundle = front.bundle

            if !cfg.onlyApps.isEmpty && !cfg.onlyApps.contains(bundle) { continue }
            if let pat = cfg.match, text.range(of: pat, options: .regularExpression) == nil { continue }

            seq += 1
            let rendered = render(template, content: text, app: app, bundle: bundle, seq: seq)
            let ts = ISO8601DateFormatter().string(from: Date())

            if dryRun {
                print("[\(ts)] (dry-run) would append \(text.count) chars from \(app):")
                print(rendered)
                continue
            }

            do {
                try appendText(rendered, to: outURL)
                print("[\(ts)] appended \(text.count) chars from \(app) -> \(outPath)")
            } catch {
                FileHandle.standardError.write(Data("error writing to \(outPath): \(error)\n".utf8))
            }
        }
    }
}
