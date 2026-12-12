import Foundation

let usage = """
Usage: app-copy-check (--app PATH | --id BUNDLE_ID) [--json]
       app-copy-check --help
Compare disk copies, Launch Services default and running records without opening the app.
  --app PATH       Read the identifier from a .app bundle.
  --id BUNDLE_ID   Look up a bundle identifier directly.
  --json           Print a machine-readable report.
"""

func fail(_ message: String, code: Int32 = 2) -> Never {
    FileHandle.standardError.write(Data(("app-copy-check: " + message + "\n").utf8))
    exit(code)
}

var args = CommandLine.arguments.dropFirst()
if args.count == 1 && (args.first == "--help" || args.first == "-h") {
    print(usage)
    exit(0)
}
var json = false
var path: String?
var target: String?
while let arg = args.popFirst() {
    switch arg {
    case "--json" where !json: json = true
    case "--app", "--id":
        guard path == nil, target == nil, let value = args.popFirst(), !value.isEmpty else { fail(usage) }
        if arg == "--app" { path = value } else { target = value }
    default: fail(usage)
    }
}

var selected: URL?
if let path {
    let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        .resolvingSymlinksInPath()
    guard let info = BundleInfo.read(url) else {
        fail("Expected a readable .app with a valid Contents/Info.plist and bundle ID.")
    }
    selected = url
    target = info.id
}
guard let id = target else { fail(usage) }
guard validID(id) else { fail("Invalid bundle ID.") }
let report = discover(id: id, selected: selected)
if json {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    guard let data = try? encoder.encode(report) else { fail("Cannot encode report.", code: 1) }
    print(String(decoding: data, as: UTF8.self))
} else {
    print(report.human())
}
