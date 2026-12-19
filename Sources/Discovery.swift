import AppKit

// Read a bounded amount while the child runs so a full pipe cannot block completion.
func query(_ executable: String, _ arguments: [String], timeout: Double) -> Data? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    let output = Pipe()
    process.standardOutput = output
    let fd = output.fileHandleForReading.fileDescriptor
    guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { return nil }
    do { try process.run() } catch { return nil }
    defer { if process.isRunning { process.terminate() } }
    let deadline = DispatchTime.now() + timeout
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 16384)
    while DispatchTime.now() < deadline && data.count <= 2 * 1024 * 1024 {
        let count = read(fd, &buffer, buffer.count)
        if count > 0 {
            data.append(contentsOf: buffer.prefix(count))
        } else if count == 0 && !process.isRunning {
            return process.terminationStatus == 0 ? data : nil
        } else if count < 0 && errno != EAGAIN && errno != EINTR {
            return nil
        } else {
            usleep(10000)
        }
    }
    return nil
}

func runningVersion(_ text: String, id: String, pid: Int32) -> String? {
    func unique(_ pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        guard matches.count == 1, let range = Range(matches[0].range(at: 1), in: text) else {
            return nil
        }
        return String(text[range])
    }
    guard pid > 0, unique(#"(?:^|\s)bundleID\s*=\s*"([^"\r\n]+)"(?=\s|$)"#)?.caseInsensitiveCompare(id) == .orderedSame,
          unique(#"(?:^|\s)pid\s*=\s*(\d+)(?=\s|$)"#) == String(pid) else { return nil }
    return versionField(unique(#"(?:^|\s)Version\s*=\s*"([^"\r\n]+)"(?=\s|$)"#))
}

func discover(id: String, selected: URL?) -> Report {
    let workspace = NSWorkspace.shared
    var paths: [(URL, Source)] = []
    if let selected { paths.append((selected, .selected)) }
    if let preferred = workspace.urlForApplication(withBundleIdentifier: id) {
        paths.append((preferred, .default))
    }
    for url in workspace.urlsForApplications(withBundleIdentifier: id) {
        paths.append((url, .registered))
    }

    let hits = query("/usr/bin/mdfind", ["-0", "kMDItemCFBundleIdentifier == '\(id)'c"], timeout: 4)
    if let hits {
        for bytes in hits.split(separator: 0) {
            if let path = String(bytes: bytes, encoding: .utf8), path.hasPrefix("/"),
               path.lowercased().hasSuffix(".app") {
                paths.append((URL(fileURLWithPath: path, isDirectory: true), .spotlight))
            }
        }
    }

    return collectReport(id: id, paths: paths, indexed: hits != nil, runningApps: { identifier in
        NSRunningApplication.runningApplications(withBundleIdentifier: identifier).map {
            ($0.processIdentifier, $0.bundleURL)
        }
    }, versionForPID: { pid in
        if pid > 0, let data = query("/usr/bin/lsappinfo",
            ["info", "-only", "version", "-only", "bundleid", "-only", "pid", String(pid)],
            timeout: 1), let text = String(data: data, encoding: .utf8) {
            return runningVersion(text, id: id, pid: pid)
        }
        return nil
    })
}

func collectReport(id: String, paths: [(URL, Source)], indexed: Bool,
                   runningApps: (String) -> [(pid: Int32, url: URL?)],
                   versionForPID: (Int32) -> String?) -> Report {
    var catalog = CopyCatalog(id: id)
    for (url, source) in paths { catalog.add(url, source: source) }

    // AppKit can require exact case. Never expand the search to unrelated apps.
    let identifiers = [id] + catalog.spellings.subtracting([id]).sorted()
    var seen = Set<Int32>()
    var running: [Instance] = []
    for identifier in identifiers {
        for (pid, url) in runningApps(identifier) where seen.insert(pid).inserted {
            let path = url.flatMap { catalog.add($0, source: .running) }
            running.append(Instance(pid: pid, path: path, reportedVersion: versionForPID(pid)))
        }
    }
    return Report(id: id, copies: catalog.copies, instances: running, indexed: indexed)
}
