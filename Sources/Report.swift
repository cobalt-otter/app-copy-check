import Foundation

private func terminal(_ value: String?) -> String {
    guard let value else { return "unknown" }
    let unsafe = CharacterSet.controlCharacters.union(.newlines)
    var result = ""
    for scalar in value.unicodeScalars {
        if unsafe.contains(scalar) {
            result += "\\u{\(String(scalar.value, radix: 16))}"
        } else {
            result.unicodeScalars.append(scalar)
        }
    }
    return result
}

enum Source: String, Encodable {
    case selected, `default`, registered, spotlight, running
}

struct Instance: Encodable {
    let pid: Int32
    let path: String?
    let reportedVersion: String?
}

struct Copy: Encodable {
    let path: String
    var sources: [Source]
    let status: String
    let version: String?
    let build: String?

    init(url: URL, source: Source, id: String, info: BundleInfo?) {
        path = url.path
        sources = [source]
        let matches = info?.id.caseInsensitiveCompare(id) == .orderedSame
        status = matches ? "verified" : info == nil ? "unavailable" : "idMismatch"
        version = matches ? info?.version : nil
        build = matches ? info?.build : nil
    }
}

struct CopyCatalog {
    let id: String
    private(set) var copies: [Copy] = []
    private(set) var spellings = Set<String>()
    private var indices: [String: Int] = [:]

    init(id: String) {
        self.id = id
    }

    // Reuse the verified metadata both for the report and for targeted AppKit queries.
    @discardableResult
    mutating func add(_ url: URL, source: Source) -> String? {
        guard url.isFileURL else { return nil }
        let resolved = url.resolvingSymlinksInPath()
        var metadata = stat()
        let key = stat(resolved.path, &metadata) == 0
            ? "\(metadata.st_dev):\(metadata.st_ino)" : resolved.path
        if let index = indices[key] {
            if !copies[index].sources.contains(source) {
                copies[index].sources.append(source)
            }
            return copies[index].path
        }
        let info = BundleInfo.read(resolved)
        let copy = Copy(url: resolved, source: source, id: id, info: info)
        if let info, copy.status == "verified" { spellings.insert(info.id) }
        indices[key] = copies.count
        copies.append(copy)
        return copy.path
    }
}

struct Finding: Encodable {
    let code: String
    let message: String
}

struct Report: Encodable {
    let bundleID: String
    let copies: [Copy]
    let running: [Instance]
    let spotlight: String
    var findings: [Finding] = []
    let limits = [
        "Default is the Launch Services choice by ID. Finder, Dock and document opens may differ.",
        "Running versions are launch records, not verified in-memory code. Session or indexing limits can hide matches.",
        "Local versions cannot prove account access or server-side rollout."
    ]

    init(id: String, copies: [Copy], instances: [Instance], indexed: Bool) {
        bundleID = id
        spotlight = indexed ? "completed" : "unavailable"
        self.copies = copies.sorted { $0.path < $1.path }
        running = instances.sorted { $0.pid < $1.pid }
        diagnose()
    }

    private mutating func diagnose() {
        let selected = copies.first { $0.sources.contains(.selected) }
        let preferred = copies.first { $0.sources.contains(.default) }
        let verified = copies.filter { $0.status == "verified" }
        if verified.isEmpty {
            findings.append(Finding(code: "noVerifiedCopy", message: "No matching disk copy verified. Try --app with a known path."))
        }
        if Set(verified.compactMap(\.version)).count > 1 || Set(verified.compactMap(\.build)).count > 1 {
            findings.append(Finding(code: "differentVersions", message: "Disk copies have different versions or builds. Check which path you intended to open."))
        }
        if let selected, let preferred, selected.path != preferred.path {
            findings.append(Finding(code: "selectedNotDefault", message: "The selected path differs from the default."))
        }
        for item in running {
            guard let path = item.path else { continue }
            if let selected, selected.path != path {
                findings.append(Finding(code: "runningNotSelected", message: "PID \(item.pid) is running from a different path than the selected app."))
            }
            if let preferred, preferred.path != path {
                findings.append(Finding(code: "runningNotDefault", message: "PID \(item.pid) is running from a different path than the default."))
            }
            if let disk = verified.first(where: { $0.path == path }),
               let value = item.reportedVersion, let version = disk.version, let build = disk.build,
               value != version && value != build {
                findings.append(Finding(code: "runningVersionDiffers", message: "PID \(item.pid) reports neither disk version nor build at this path. A copy may have changed since launch. Check the app’s About window."))
            }
        }
    }

    func human() -> String {
        let preferred = copies.first { $0.sources.contains(.default) }
        var lines = ["Bundle ID: \(bundleID)", "Default: \(terminal(preferred?.path))",
                     "Spotlight: \(spotlight)", "", "Copies and candidates (\(copies.count))"]
        for copy in copies {
            lines.append("  [\(copy.sources.map(\.rawValue).joined(separator: ", "))] \(terminal(copy.path))")
            lines.append(copy.status == "verified"
                ? "    Disk version: \(terminal(copy.version))   Build: \(terminal(copy.build))"
                : "    Disk metadata: \(copy.status)")
        }
        lines.append("\nRunning records observed (\(running.count))")
        for instance in running {
            lines.append("  PID \(instance.pid)   Reported version: \(terminal(instance.reportedVersion))   \(terminal(instance.path))")
        }
        if !findings.isEmpty {
            lines.append("\nFindings")
            lines += findings.map { "  • " + $0.message }
        }
        return (lines + [""] + limits).joined(separator: "\n")
    }
}
