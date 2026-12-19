import Foundation

let fm = FileManager.default
let root = URL(fileURLWithPath: ".build/" + UUID().uuidString, isDirectory: true)
try fm.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: root) }
let id = "org.example.CopyTest"

func fixture(_ name: String, _ version: String?, _ build: String?, identifier: String = id) throws -> URL {
    let app = root.appendingPathComponent(name + ".app")
    let contents = app.appendingPathComponent("Contents")
    try fm.createDirectory(at: contents, withIntermediateDirectories: true)
    var plist = ["CFBundleIdentifier": identifier, "PrivateTestKey": "not-for-output"]
    plist["CFBundleShortVersionString"] = version
    plist["CFBundleVersion"] = build
    let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
    try data.write(to: contents.appendingPathComponent("Info.plist"))
    return app
}

for bad in ["", "?", "-x", "org.f*", "org.\n", "org..abc", "org.'", "x/y", "a b", ".abc"] {
    precondition(!validID(bad))
}
precondition(validID("org.example.App-1"))
let raw = """
    bundleID="org.example.CopyTest"
    pid = 73421 !cgsConnection !signalled type=[ NULL ]  flavor=[ NULL ]  Version="317.4.2" Arch=!!none
"""
precondition(runningVersion(raw, id: id.lowercased(), pid: 73421) == "317.4.2")
precondition(runningVersion(raw, id: id, pid: 7342) == nil)
precondition(runningVersion(raw, id: id + "X", pid: 73421) == nil)
precondition(runningVersion(raw + "\n" + raw, id: id, pid: 73421) == nil)
precondition(runningVersion(raw.replacingOccurrences(of: "Version", with: "OtherVersion"), id: id, pid: 73421) == nil)

let current = try fixture("Current Copy", "2.0", "200")
let old = try fixture("Other", "1.0", "100")
let alias = root.appendingPathComponent("Shortcut.app")
try fm.createSymbolicLink(at: alias, withDestinationURL: current)
let stale = root.appendingPathComponent("Missing.app")
let wrong = try fixture("Replaced", "9.9", "999", identifier: "com.example.Unrelated")

// AppKit may only find a running app when passed its exact bundle ID spelling.
let alternate = try fixture("Alternate", "3.0", "300", identifier: "org.example.copytest")
let candidates: [(URL, Source)] = [
    (alternate, .spotlight), (old, .default), (current, .registered), (alias, .spotlight),
    (wrong, .registered), (stale, .spotlight)
]
for order in [candidates, Array(candidates.reversed())] {
    var lookups: [String] = []
    var versions: [Int32] = []
    let result = collectReport(id: "ORG.EXAMPLE.COPYTEST", paths: order, indexed: true, runningApps: { spelling in
        lookups.append(spelling)
        switch spelling {
        case "org.example.CopyTest": return [(42, alias), (32, old)]
        case "org.example.copytest": return [(42, current), (22, alternate)]
        default: return []
        }
    }, versionForPID: { pid in
        versions.append(pid)
        return [42: "200", 32: "100", 22: "300"][pid]
    })
    precondition(result.running.map(\.pid) == [22, 32, 42], "Exact spellings must recover each PID once")
    precondition(lookups == ["ORG.EXAMPLE.COPYTEST", "org.example.CopyTest", "org.example.copytest"])
    precondition(versions.sorted() == [22, 32, 42])
    precondition(result.running.map(\.reportedVersion) == ["300", "100", "200"])
    precondition(result.running.last?.path == current.resolvingSymlinksInPath().path)
    precondition(result.copies.filter { $0.sources.contains(.running) }.count == 3)
}

let paths: [(URL, Source)] = [
    (current, .selected), (old, .default), (old, .registered), (alias, .spotlight),
    (alias, .spotlight), (stale, .registered), (wrong, .spotlight)
]
let report = collectReport(id: id.lowercased(), paths: paths, indexed: false, runningApps: { spelling in
    guard spelling == id else { return [] }
    return [(10, alias), (20, old), (30, old), (40, nil)]
}, versionForPID: { [10: "150", 20: "100", 30: "1.0"][$0] })
precondition(report.copies.count == 4 && report.spotlight == "unavailable")
precondition(report.copies.first(where: { $0.sources.contains(.selected) })?.sources == [.selected, .spotlight, .running])
precondition(report.copies.contains { $0.status == "unavailable" })
precondition(report.copies.contains { $0.status == "idMismatch" && $0.build == nil })
let codes = report.findings.map(\.code)
precondition(Set(codes) == ["selectedNotDefault", "runningNotSelected", "runningNotDefault",
                            "differentVersions", "runningVersionDiffers"])
precondition(codes.filter { $0 == "runningVersionDiffers" }.count == 1)
let json = try JSONEncoder().encode(report)
precondition(!String(decoding: json, as: UTF8.self).contains("not-for-output"))
let empty = collectReport(id: id, paths: [], indexed: true, runningApps: { spelling in
    precondition(spelling == id)
    return []
}, versionForPID: { _ in nil })
precondition(empty.findings.map(\.code) == ["noVerifiedCopy"])

// Missing metadata should still allow a verified copy without a false version mismatch.
let partial = try fixture("No short version", nil, "123")
var exactQueries: [String] = []
let incomplete = collectReport(id: id, paths: [(partial, .default)], indexed: true, runningApps: { spelling in
    exactQueries.append(spelling)
    return [(45, partial)]
}, versionForPID: { _ in "1.0" })
precondition(exactQueries == [id])
precondition(incomplete.copies.first?.status == "verified")
precondition(incomplete.copies.first?.version == nil && incomplete.copies.first?.build == "123")
precondition(incomplete.findings.isEmpty)

// An unresolved build setting or blank field cannot establish a mismatch.
let unfinished = try fixture("Unfinished", " \t ", "$(CURRENT_PROJECT_VERSION)")
let padded = try fixture("Padded", " 2.0\n", " 200 ")
let unknown = collectReport(id: id, paths: [(current, .registered), (unfinished, .registered),
                                             (padded, .registered)], indexed: true,
                            runningApps: { _ in [(Int32(47), unfinished)] }, versionForPID: { _ in "100" })
precondition(unknown.copies.allSatisfy { $0.status == "verified" })
precondition(unknown.copies.filter { $0.version == nil && $0.build == nil }.count == 1)
precondition(unknown.findings.isEmpty)
for invalid in ["  ", "${MARKETING_VERSION}", "1.$(BUILD_NUMBER)"] {
    precondition(runningVersion(raw.replacingOccurrences(of: "317.4.2", with: invalid),
                                id: id, pid: 73421) == nil)
}
precondition(runningVersion(raw.replacingOccurrences(of: "317.4.2", with: " 317.4.2 "),
                            id: id, pid: 73421) == "317.4.2")

// Even if disk discovery found nothing, still query the supplied ID.
let runningOnly = collectReport(id: id, paths: [], indexed: false, runningApps: { spelling in
    precondition(spelling == id)
    return [(46, current)]
}, versionForPID: { _ in nil })
precondition(runningOnly.copies.first?.sources == [.running])
precondition(runningOnly.copies.first?.version == "2.0")
precondition(runningOnly.running.first?.pid == 46)

let weird = try fixture("Line\nBreak", "1\u{1b}[31m", "\u{202e}2")
let text = collectReport(id: id, paths: [(weird, .selected)], indexed: true,
                         runningApps: { _ in [] }, versionForPID: { _ in nil }).human()
precondition(!text.contains("Line\nBreak") && !text.contains("\u{1b}") && !text.contains("\u{202e}"))
precondition(text.contains("Line\\u{a}Break"))
let linked = root.appendingPathComponent("Linked.app")
try fm.createDirectory(at: linked, withIntermediateDirectories: false)
let contents = linked.appendingPathComponent("Contents")
try fm.createSymbolicLink(at: contents, withDestinationURL: current.appendingPathComponent("Contents"))
precondition(BundleInfo.read(linked) == nil)
try fm.removeItem(at: contents)
try fm.createDirectory(at: contents, withIntermediateDirectories: false)
try fm.createSymbolicLink(at: contents.appendingPathComponent("Info.plist"),
                          withDestinationURL: current.appendingPathComponent("Contents/Info.plist"))
precondition(BundleInfo.read(linked) == nil)
precondition(query("/bin/sleep", ["5"], timeout: 0.05) == nil)
print("Synthetic report, bundle and subprocess checks passed.")
