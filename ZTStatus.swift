// ZTStatus: ZeroTier status in the macOS menu bar (macOS 11+)
// Build: swiftc ZTStatus.swift -o ztstatus
import AppKit

let home = FileManager.default.homeDirectoryForCurrentUser

func readTrimmed(_ path: String) -> String? {
    let s = try? String(contentsOf: home.appendingPathComponent(path), encoding: .utf8)
    return s?.trimmingCharacters(in: .whitespacesAndNewlines)
}

// Accepts an "api=..." line, or a file holding only the token
func apiToken() -> String? {
    guard let text = readTrimmed(".ztstatus-token") else { return nil }
    for line in text.components(separatedBy: .newlines) {
        let parts = line.split(separator: "=", maxSplits: 1).map {
            $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
        }
        if parts.count == 2 && parts[0] == "api" { return parts[1] }
    }
    return text.contains("=") ? nil : text
}

func getJSON(_ url: String, _ header: String, _ value: String) -> Any? {
    var req = URLRequest(url: URL(string: url)!, timeoutInterval: 8)
    req.setValue(value, forHTTPHeaderField: header)
    let done = DispatchSemaphore(value: 0)
    var result: Any?
    URLSession.shared.dataTask(with: req) { data, resp, _ in
        if (resp as? HTTPURLResponse)?.statusCode == 200, let data = data {
            result = try? JSONSerialization.jsonObject(with: data)
        }
        done.signal()
    }.resume()
    done.wait()
    return result
}

struct Row { let title: String; let copy: String? }

func loadState() -> (connected: Bool, rows: [Row]) {
    guard let local = readTrimmed("Library/Application Support/ZeroTier/One/authtoken.secret") else {
        return (false, [Row(title: "Local auth token not found", copy: nil)])
    }
    let base = "http://127.0.0.1:9993"
    guard let status = getJSON(base + "/status", "X-ZT1-Auth", local) as? [String: Any],
          let nets = getJSON(base + "/network", "X-ZT1-Auth", local) as? [[String: Any]] else {
        return (false, [Row(title: "ZeroTier service not reachable", copy: nil)])
    }
    let online = status["online"] as? Bool ?? false
    let api = apiToken()
    var connected = false
    var rows: [Row] = []

    for net in nets {
        let id = net["id"] as? String ?? ""
        let state = net["status"] as? String ?? "?"
        if online && state == "OK" { connected = true }
        rows.append(Row(title: "\(net["name"] as? String ?? id): \(online ? state : "OFFLINE")", copy: id))

        guard let token = api, !token.isEmpty else {
            rows.append(Row(title: "   Add API token to see members", copy: nil))
            continue
        }
        let url = "https://api.zerotier.com/api/v1/network/\(id)/member"
        guard let members = getJSON(url, "Authorization", "token \(token)") as? [[String: Any]] else {
            rows.append(Row(title: "   Could not load members", copy: nil))
            continue
        }
        let now = Date().timeIntervalSince1970 * 1000
        var list: [(seen: Bool, name: String, ip: String)] = []
        for m in members {
            let config = m["config"] as? [String: Any]
            if config?["authorized"] as? Bool != true { continue }
            let last = (m["lastSeen"] as? NSNumber)?.doubleValue ?? 0
            var name = m["name"] as? String ?? ""
            if name.isEmpty { name = m["nodeId"] as? String ?? "unnamed" }
            let ip = (config?["ipAssignments"] as? [String])?.first ?? ""
            list.append((now - last < 5 * 60 * 1000, name, ip))
        }
        list.sort { $0.seen != $1.seen ? $0.seen : $0.name.lowercased() < $1.name.lowercased() }
        for m in list {
            rows.append(Row(title: "   \(m.seen ? "🟢" : "⚪️") \(m.name)  \(m.ip)", copy: m.ip))
        }
    }
    if nets.isEmpty { rows.append(Row(title: "No networks joined", copy: nil)) }
    return (connected, rows)
}

class AppDelegate: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var busy = false

    func applicationDidFinishLaunching(_ n: Notification) {
        item.button?.title = "⚪️"
        refresh()
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in self.refresh() }
    }

    @objc func refresh() {
        if busy { return }
        busy = true
        DispatchQueue.global().async {
            let state = loadState()
            DispatchQueue.main.async {
                self.show(state.connected, state.rows)
                self.busy = false
            }
        }
    }

    func show(_ connected: Bool, _ rows: [Row]) {
        item.button?.title = connected ? "🟢" : "🔴"
        let menu = NSMenu()
        for row in rows {
            let entry = NSMenuItem(title: row.title, action: row.copy == nil ? nil : #selector(copyValue(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = row.copy
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        let again = NSMenuItem(title: "Refresh", action: #selector(refresh), keyEquivalent: "r")
        again.target = self
        menu.addItem(again)
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
    }

    @objc func copyValue(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
