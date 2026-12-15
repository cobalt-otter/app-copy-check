import Foundation

let usage = """
Usage: app-copy-check (--app PATH | --id BUNDLE_ID) [--json]

Compare disk copies, the Launch Services default and running records.
This check never opens the app. It cannot confirm account features.

  --app PATH       Read the identifier from the .app you updated.
  --id BUNDLE_ID   Look up a bundle identifier directly.
  --json           Print a machine-readable report.
  -h, --help       Show this help.

Examples after running make
  .build/app-copy-check --app "/System/Applications/TextEdit.app"
  .build/app-copy-check --id com.apple.TextEdit --json

To enter a path, type --app and a space, then drag the app from Finder.
"""

func fail(_ message: String, code: Int32 = 2) -> Never {
    try? FileHandle.standardError.write(contentsOf: Data(("app-copy-check: " + message + "\n").utf8))
    exit(code)
}

func output(_ data: Data) {
    do {
        try FileHandle.standardOutput.write(contentsOf: data)
        try FileHandle.standardOutput.write(contentsOf: Data([10]))
    } catch {
        fail("Cannot write to standard output. Check the destination.", code: 1)
    }
}

enum Flag: String {
    case app = "--app", id = "--id", json = "--json", help = "--help", shortHelp = "-h"
}

var args = CommandLine.arguments.dropFirst()
var json = false
var target: (flag: Flag, value: String)?
while let arg = args.popFirst() {
    guard let flag = Flag(rawValue: arg) else {
        if arg.hasPrefix("-") { fail("Unknown option. See --help for supported options.") }
        if target?.flag == .app { fail("Unexpected argument. Quote the whole path if it has spaces.") }
        fail("Unexpected argument. Use --app PATH or --id BUNDLE_ID.")
    }
    switch flag {
    case .help, .shortHelp:
        guard CommandLine.arguments.count == 2 else { fail("Use --help or -h by itself.") }
        output(Data(usage.utf8))
        exit(0)
    case .json:
        guard !json else { fail("Use --json only once.") }
        json = true
    case .app, .id:
        if let target {
            if target.flag == flag { fail("Use \(flag.rawValue) only once.") }
            fail("--app and --id cannot be combined. Choose one target.")
        }
        guard let value = args.popFirst(), !value.isEmpty, Flag(rawValue: value) == nil else {
            fail(flag == .app ? "--app requires a path. Drag the app from Finder after --app."
                              : "--id requires a bundle ID, for example com.apple.TextEdit.")
        }
        target = (flag, value)
    }
}

guard let request = target else { fail("Choose one target with --app or --id.\n\n" + usage) }
let id: String
var selected: URL?
if request.flag == .app {
    let url = URL(fileURLWithPath: (request.value as NSString).expandingTildeInPath, isDirectory: true)
        .resolvingSymlinksInPath()
    guard url.pathExtension.lowercased() == "app" else {
        fail("Select the .app itself. You can drag the app from Finder.")
    }
    guard let info = BundleInfo.read(url) else {
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) else {
            fail("Cannot find or access that .app. Check the path and permissions.")
        }
        guard directory.boolValue else { fail("The .app must be a directory. Select an installed app.") }
        fail("Cannot read valid app metadata.\nCheck Contents/Info.plist for a valid CFBundleIdentifier.")
    }
    selected = url
    id = info.id
} else {
    id = request.value
    guard validID(id) else {
        fail("Invalid bundle ID. Use a value like com.apple.TextEdit.\nFor a path, use --app and quote the entire path.")
    }
}
let report = discover(id: id, selected: selected)
if json {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    guard let data = try? encoder.encode(report) else { fail("Cannot encode report.", code: 1) }
    output(data)
} else {
    output(Data(report.human().utf8))
}
