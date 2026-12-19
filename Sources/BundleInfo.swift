import Foundation

func validID(_ value: String) -> Bool {
    value.utf8.count <= 255 &&
        value.range(of: #"\A[A-Za-z0-9][A-Za-z0-9-]*(?:\.[A-Za-z0-9-]+)*\z"#,
                    options: .regularExpression) != nil
}

// Compare disk and launch records using the same rules for missing evidence.
func versionField(_ raw: String?) -> String? {
    guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
          !value.isEmpty,
          value.range(of: #"\$(?:\([^)]+\)|\{[^}]+\})"#, options: .regularExpression) == nil
    else { return nil }
    return value
}

struct BundleInfo {
    let id: String
    let version: String?
    let build: String?

    // Anchor both opens to directories and never follow a replacement symlink.
    static func read(_ app: URL) -> BundleInfo? {
        guard app.pathExtension.lowercased() == "app" else { return nil }
        let flags = O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK
        let root = open(app.path, flags | O_DIRECTORY)
        guard root >= 0 else { return nil }
        defer { close(root) }
        let contents = openat(root, "Contents", flags | O_DIRECTORY)
        guard contents >= 0 else { return nil }
        defer { close(contents) }
        let fd = openat(contents, "Info.plist", flags)
        guard fd >= 0 else { return nil }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var st = stat()
        let limit = 8 * 1024 * 1024
        guard fstat(fd, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG,
              st.st_size > 0, st.st_size <= limit,
              let data = try? file.read(upToCount: limit + 1), data.count == st.st_size,
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil)
                    as? [String: Any],
              let id = plist["CFBundleIdentifier"] as? String, validID(id) else { return nil }
        func field(_ key: String) -> String? {
            versionField(plist[key] as? String)
        }
        return BundleInfo(id: id, version: field("CFBundleShortVersionString"),
                          build: field("CFBundleVersion"))
    }
}
