import AppKit
import CoreAudio

enum TapCatalog {
    struct Client {
        let process: TapProcess
        let name: String
        let bundleID: String?
        let path: String?
    }

    struct Owner {
        let name: String
        let bundleID: String
        let path: String

        func owns(_ client: Client) -> Bool {
            if let path = client.path {
                return path == self.path || path.hasPrefix(self.path + "/Contents/")
            }
            guard let identifier = client.bundleID else { return false }
            let helperID = bundleID + ".helper"
            return identifier == bundleID || identifier == helperID || identifier.hasPrefix(helperID + ".")
        }
    }

    static func sources() -> [TapSource] {
        let objects = TapHardware.objects(TapHardware.system, kAudioHardwarePropertyProcessObjectList)
        let clients = objects.compactMap { object -> Client? in
            guard let pid = TapHardware.processID(object), pid > 0, pid != getpid(),
                  TapHardware.read(object, kAudioProcessPropertyIsRunningOutput, initial: UInt32(0)) == 1 else {
                return nil
            }
            let app = NSRunningApplication(processIdentifier: pid)
            let bundle = TapHardware.string(object, kAudioProcessPropertyBundleID) ?? app?.bundleIdentifier
            let name = app?.localizedName ?? commandName(pid) ?? bundle ?? "Audio process"
            return Client(process: TapProcess(objectID: object, pid: pid), name: name,
                          bundleID: bundle, path: app?.bundleURL?.path)
        }
        let owners = NSWorkspace.shared.runningApplications.compactMap { app -> Owner? in
            guard app.activationPolicy == .regular, let bundleID = app.bundleIdentifier,
                  let name = app.localizedName, let path = app.bundleURL?.path else { return nil }
            return Owner(name: name, bundleID: bundleID, path: path)
        }
        return choices(clients: clients, owners: owners, excluding: getpid())
    }

    static func choices(clients: [Client], owners: [Owner], excluding ownPID: pid_t) -> [TapSource] {
        var groups: [String: [TapProcess]] = [:]
        var names: [String: String] = [:]
        for client in clients where client.process.pid != ownPID {
            let owner = owners.first { $0.owns(client) }
            let key = owner?.path ?? "pid:\(client.process.pid)"
            names[key] = owner?.name ?? "\(client.name) (\(client.process.pid))"
            groups[key, default: []].append(client.process)
        }
        return groups.map { key, members in
            let title = names[key] ?? "Audio process"
            let suffix = members.count > 1 ? " (\(members.count) processes)" : ""
            return TapSource(title: title + suffix, processes: members.sorted { $0.pid < $1.pid })
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    static func commandName(_ pid: pid_t) -> String? {
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.size
        guard sysctl(&query, 4, &info, &size, nil, 0) == 0, size == MemoryLayout<kinfo_proc>.size else {
            return nil
        }
        return withUnsafeBytes(of: info.kp_proc.p_comm) { bytes in
            let name = String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
            return name.isEmpty ? nil : name
        }
    }
}
