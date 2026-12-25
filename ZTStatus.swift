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

func getJSON(_ url: String, _ header: String, _ value: String,
             method: String = "GET", body: [String: Any]? = nil) -> Any? {
    var req = URLRequest(url: URL(string: url)!, timeoutInterval: 8)
    req.setValue(value, forHTTPHeaderField: header)
    req.httpMethod = method
    if let body = body { req.httpBody = try? JSONSerialization.data(withJSONObject: body) }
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

struct Toggle { let id: String; let name: String; let join: Bool; let settings: [String: Bool] }
struct Row { let title: String; let copy: String?; var toggle: Toggle? = nil; var seen: Bool? = nil }

// A tinted SF Symbol; change the names passed in to use other symbols
func symbol(_ name: String, _ color: NSColor, _ label: String) -> NSImage? {
    guard let base = NSImage(systemSymbolName: name, accessibilityDescription: label) else { return nil }
    return NSImage(size: base.size, flipped: false) { rect in
        base.draw(in: rect)
        color.set()
        rect.fill(using: .sourceAtop)
        return true
    }
}

// ZeroTier forgets a network when you leave it, so remember it here to reconnect
let savedKey = "disconnectedNetworks"
func savedNetworks() -> [String: [String: Any]] {
    UserDefaults.standard.dictionary(forKey: savedKey) as? [String: [String: Any]] ?? [:]
}

// Returns false if the ZeroTier service did not accept the request
func applyToggle(_ t: Toggle) -> Bool {
    guard let local = readTrimmed("Library/Application Support/ZeroTier/One/authtoken.secret") else { return false }
    let before = savedNetworks()
    if !t.join {
        var saved = before
        saved[t.id] = ["name": t.name, "settings": t.settings]
        UserDefaults.standard.set(saved, forKey: savedKey)
    }
    let ok = getJSON("http://127.0.0.1:9993/network/\(t.id)", "X-ZT1-Auth", local,
                     method: t.join ? "POST" : "DELETE",
                     body: t.join ? t.settings : nil) != nil
    if !ok && !t.join { UserDefaults.standard.set(before, forKey: savedKey) }
    return ok
}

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

    var saved = savedNetworks()
    for net in nets {
        let id = net["id"] as? String ?? ""
        let state = net["status"] as? String ?? "?"
        if online && state == "OK" { connected = true }
        saved[id] = nil // joined again, here or elsewhere
        let name = net["name"] as? String ?? ""
        let title = name.isEmpty ? id : name
        rows.append(Row(title: "\(title): \(online ? state : "OFFLINE")", copy: id))
        var settings: [String: Bool] = [:]
        for key in ["allowManaged", "allowGlobal", "allowDefault", "allowDNS"] {
            settings[key] = net[key] as? Bool
        }
        rows.append(Row(title: "   Disconnect", copy: nil,
                        toggle: Toggle(id: id, name: title, join: false, settings: settings)))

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
            list.append((now - last < 60 * 1000, name, ip))
        }
        list.sort { $0.seen != $1.seen ? $0.seen : $0.name.lowercased() < $1.name.lowercased() }
        for m in list {
            rows.append(Row(title: "\(m.name)  \(m.ip)", copy: m.ip, seen: m.seen))
        }
    }
    UserDefaults.standard.set(saved, forKey: savedKey)
    for (id, info) in saved.sorted(by: { $0.key < $1.key }) {
        let name = info["name"] as? String ?? id
        rows.append(Row(title: "\(name): DISCONNECTED", copy: id))
        rows.append(Row(title: "   Connect", copy: nil,
                        toggle: Toggle(id: id, name: name, join: true,
                                       settings: info["settings"] as? [String: Bool] ?? [:])))
    }
    if nets.isEmpty && saved.isEmpty { rows.append(Row(title: "No networks joined", copy: nil)) }
    return (connected, rows)
}

class AppDelegate: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var busy = false
    // Serial, so a refresh never overlaps a connect or disconnect
    let work = DispatchQueue(label: "local.ztstatus.work")

    func applicationDidFinishLaunching(_ n: Notification) {
        item.button?.image = symbol("cycle.dashed", .systemGray, "Loading")
        refresh()
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in self.refresh() }
    }

    @objc func refresh() {
        if busy { return }
        busy = true
        work.async {
            let state = loadState()
            DispatchQueue.main.async {
                self.show(state.connected, state.rows)
                self.busy = false
            }
        }
    }

    func show(_ connected: Bool, _ rows: [Row]) {
        item.button?.image = connected
            ? symbol("circle",NSColor(srgbRed: 0, green: 0.7, blue: 0.4, alpha: 1), "Connected")
            : symbol("circle.slash", NSColor(srgbRed: 0.9, green: 0.3, blue: 0, alpha: 1), "Not connected")
        let menu = NSMenu()
        for row in rows {
            let action: Selector? = row.toggle != nil ? #selector(toggleNetwork(_:))
                : row.copy != nil ? #selector(copyValue(_:)) : nil
            let entry = NSMenuItem(title: row.title, action: action, keyEquivalent: "")
            entry.target = self
            if let toggle = row.toggle { entry.representedObject = toggle }
            else { entry.representedObject = row.copy }
            if let seen = row.seen {
                entry.image = seen
                    ? symbol("circle.fill", .systemGreen, "Online")
                    : symbol("circle", .systemGray, "Offline")
                entry.indentationLevel = 1
            }
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        let again = NSMenuItem(title: "Refresh", action: #selector(refresh), keyEquivalent: "r")
        again.target = self
        menu.addItem(again)
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
    }

    @objc func toggleNetwork(_ sender: NSMenuItem) {
        guard let toggle = sender.representedObject as? Toggle else { return }
        work.async {
            let ok = applyToggle(toggle)
            DispatchQueue.main.async {
                if ok {
                    self.refresh()
                    // Queue one more in case a refresh was already running
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.refresh() }
                    return
                }
                let alert = NSAlert()
                alert.messageText = "Could not \(toggle.join ? "connect to" : "disconnect from") \(toggle.name)"
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            }
        }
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
