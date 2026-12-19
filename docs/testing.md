# Verification

[English quick start](../README.md) · [中文快速开始](../README.zh-CN.md)

Checked on 2026-12-12 using **macOS 27.2.1 (26B131), arm64, Apple Swift 6.4.2, SDK 27.2 and GNU Make 3.81**. The binary targets macOS 12.0. The deployment target does not imply testing on older releases, on Intel Macs or with older compilers.

## Repeatable checks

The CLI revision was compared locally with `ae5210f` on the same Mac. Both builds passed their own `make test` suites. The revision reused the local Swift module cache.

| Same input to each compiled CLI | Baseline | Revision |
| --- | --- | --- |
| First 21 invalid invocations in `Tests/cli.sh`, checking for a specific recovery hint, exit 2, empty stdout and no fixture marker on stderr | 1 of 21 passed | 21 of 21 passed |
| Read-only output descriptor for help, text and JSON | All three exited 0 without a diagnostic | All three exited 1 with a diagnostic and left the sink unchanged |
| SIGINT during synthetic app discovery | No report bytes emitted | No report bytes emitted |

Both interruption checks preserved the synthetic plist's hash and modification time. These checks do not cover a signal during output or a broken pipe. On the first desktop recheck Spotlight was unavailable for TextEdit and the strict source check failed. A paired rerun returned matching versions and sources for TextEdit and both Finder spellings on both builds.

The comparison above covers argument handling and output errors. Current tests also cover whitespace and unresolved build settings in both plist and launch versions. Excessively long version strings can still appear as real evidence. Ambiguous helper fields may be misread. Multiple process lookups still have individual timeouts without a shared deadline. No speedup is claimed.

Run from a fresh copy of the source.

```sh
make test
```

- `Tests/main.swift` creates binary plists and injects synthetic discovery results. Cases include two different builds, an old default, a running path differing from the selected or default path, a running version differing from both disk fields at one path, a missing field, multiple PIDs, unknown paths and stale or mismatched candidates.
- Additional checks cover deduplication by file identity and PID, case-sensitive provider behavior, a running-only copy, symlinked metadata, unexpected version records, terminal escapes, unrelated keys and a helper timeout.
- `Tests/cli.sh` runs the compiled binary against a synthetic XML plist in a path containing Chinese characters and a space. It checks text and JSON, help, invalid invocations, an unrelated random ID with no matching copy, and malformed metadata. These CLI checks use the real discovery APIs with synthetic IDs.

Both suites passed. Test bundles contain metadata only. No fixture has to be launched, registered or set as a default.

Additional manual CLI checks passed with a quoted Unicode path, a symlink to the bundle root, missing version fields, a malformed ID, control characters, an oversized plist and a named pipe in place of a plist. The synthetic binary plist’s hash and modification time were unchanged after inspection.

## Desktop session checks

These are optional read-only checks using system apps. No target was launched or stopped. Paths and versions below are observations from this Mac, not required values for other machines.

```sh
.build/app-copy-check --app "/System/Applications/TextEdit.app"
.build/app-copy-check --id com.apple.TextEdit --json
.build/app-copy-check --id com.apple.finder --json
.build/app-copy-check --id COM.APPLE.FINDER --json
```

| Target | Observed result |
| --- | --- |
| TextEdit | The selected, default, registered and indexed paths collapsed into one row at `/System/Applications/TextEdit.app`. Disk version 1.21, build 419. No running record observed. |
| Finder, already running | The default, registered, indexed and running paths agreed on `/System/Library/CoreServices/Finder.app`. Disk version 27.2, build 1865.1.20. The running record reported 1865.1.20. Both ID spellings returned identical copies and one identical running record. |

Before the case-handling fix, the uppercase ID found the Finder files but missed the running instance. A synthetic regression reproduced the failure. Querying verified spellings as well as the supplied ID fixed it. If the correct spelling cannot be recovered from disk, use the app’s exact identifier.

In a restricted sandbox the same system queries could return empty results, even when Spotlight exited successfully. An explicit TextEdit path still supplied the disk metadata. `spotlight: completed` indicates that the query finished. It cannot guarantee visibility of all copies.

## Boundaries

The two-copy conflict and replacement-after-launch cases used synthetic evidence. These checks never changed the launch database or replaced a live application. They did not test network volumes, multi-user sessions, every launch route, account access or server-side features.

**中文实测摘要**　在上述 Apple 芯片 Mac 上，合成测试、编译后的命令行入口和真实桌面只读检查均通过。文本编辑的磁盘信息和默认位置一致。访达的两种大小写写法均查到同一个正在运行的实例。新旧副本冲突和同路径更新由合成数据覆盖。未实测 Intel、旧版 macOS 或在真实进程运行中替换应用。受限会话下系统可能返回空结果。
