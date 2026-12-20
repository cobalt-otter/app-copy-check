# app-copy-check

[中文快速开始](README.zh-CN.md) · [Tool comparison and case reports](docs/research.md) · [Test scope](docs/testing.md)

**Updated a Mac app but still seeing the old version?** Give this read-only CLI the app you updated. It compares the files at that path, other copies with the same bundle ID, the current Launch Services default and the instances macOS reports as running.

## Quick start

Use macOS 12 or later with Xcode Command Line Tools providing Swift 5.7 or newer and `make`. Run these commands from the extracted source directory. There are no package downloads or install steps.

```sh
make
.build/app-copy-check --help
.build/app-copy-check --app "/System/Applications/TextEdit.app"
.build/app-copy-check --id com.apple.TextEdit --json
```

Choose **one** target. Replace the path with the app you updated, or type `.build/app-copy-check --app ` and drag the app from Finder into Terminal before pressing Return. Use `--id` if you already know its bundle ID. Apps with similar names and different IDs stay separate. The CLI never opens the target.

## Reading a report

Here is a shortened, fictional example.

```text
Default: /Applications/Editor.app
  [selected, default, registered] /Applications/Editor.app
    Disk version: 3.1   Build: 310
  [registered, running] /Volumes/Editor/Editor.app
    Disk version: 3.0   Build: 300
  PID 815   Reported version: 300   /Volumes/Editor/Editor.app
```

The updated copy is the default. The current instance comes from a mounted volume. Check the path and the running app’s **About** window before changing anything.

| Observation | What to check |
| --- | --- |
| Running path differs from the selected path or default | Check which copy is open. An existing instance may be activated again. |
| Same path, reported version differs from both disk fields | The files may have changed after launch. Compare About with the disk version and build. |
| Several verified copies | Check their paths and build numbers. A duplicate alone doesn't show which one you intended to use. |
| No match or unknown version | Try the exact `--app` path in your usual logged-in Mac session. Indexing, permissions and session visibility affect the results. |

**Default** means the [system choice for this bundle ID](https://developer.apple.com/documentation/appkit/nsworkspace/urlforapplication(withbundleidentifier:)). Double-clicking a particular app in Finder, using a Dock shortcut or opening a document can take a different route. **Local versions cannot prove that an account has a feature or that a server-side rollout has reached you.**

## Evidence and privacy

- `selected` is your path. `registered` and `default` come from separate NSWorkspace queries. `spotlight` comes from an exact bundle ID query. `running` comes from matching NSRunningApplication records. No full-disk scan is performed.
- For each candidate the tool checks the ID in `Contents/Info.plist`. Disk version and build are [CFBundleShortVersionString](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleshortversionstring) and [CFBundleVersion](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleversion). A verified match only establishes ID agreement. It says nothing about code signing, launchability or which version is newest.
- Version and build fields are trimmed. Blank fields and unresolved build settings such as `$(CURRENT_PROJECT_VERSION)` count as unknown.
- For a matching PID, the tool requests only version, bundle ID and PID from `lsappinfo`. Its version may be a build number. Missing or ambiguous evidence stays unknown. A launch record cannot verify the bytes in memory.
- The CLI does not register, modify, move, launch or quit apps. It sends no reports and reads no other process’s command line, browser state, credentials or account data. Reports contain local paths and PIDs. Redact them before sharing.

Use the exact ID spelling if you can. The tool also checks spellings from verified copies. Without those copies, case-sensitive running lookups can miss a match. It follows a symlink to an app but rejects symlinks at `Contents` or `Info.plist`. Plists must be regular files of at most 8 MiB. A helper timeout or oversized response leaves that evidence unavailable. See [test results and limitations](docs/testing.md).

## Automation

`--json` writes one object with `bundleID`, `copies`, `running`, `spotlight`, `findings` and `limits`. Check `copies[].sources` for `default`. Each candidate has a `status` of `verified`, `unavailable` or `idMismatch`. Optional values such as `running[].reportedVersion` are omitted when unknown. Use `findings[].code` for automation.

Exit **0** means a report was produced, including empty or partial results. Exit **2** means invalid input or an unreadable selected app. Check the hint on standard error and quote paths that contain spaces. Exit **1** covers encoding and detected output write errors. Check the exit status before using redirected JSON. An interrupted write can leave a partial file. Run `make test` to check the build and CLI.

[MITNC-1.0](LICENSE)

本分支中本项目有权授权的原创材料使用 [MITNC-1.0](LICENSE)。已发布的旧版、第三方组件和单独标注许可的快照，均保留各自的原许可。
