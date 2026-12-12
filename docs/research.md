# Why compare copies?

Reviewed on 2026-12-12. This comparison covers the published interfaces below. Other tools may exist.

**中文摘要**　如果只想列出系统登记的副本和默认项，可直接用 [lsquery](https://github.com/mattstevens/lsquery#readme)。本工具进一步对照正在运行的路径、系统记录的进程版本和磁盘上的两个版本字段。这样可以区分“打开了另一份副本”和“同一路径的文件可能在启动后更新”。

## A real failure mode

The [lsquery author’s example](https://github.com/mattstevens/lsquery#readme) describes an older release, a debug build and a forgotten download competing for launches. The [OpenMessage runbook](https://github.com/MaxGhenis/openmessage/blob/main/docs/agent-runbook.md) traces two incidents to old builds that shared the installed app’s identity. A [Nextcloud desktop maintainer](https://github.com/nextcloud/desktop/issues/9929) asks affected users to check the paths of the running processes and explains why opening the app again can activate an existing instance. The current default and the instance on screen can differ. Even at one path the files may change after launch.

## What to reuse

| Existing tool and primary source | Good fit | Missing from the documented workflow for this question |
| --- | --- | --- |
| Apple `lsregister -h` (local macOS, path below) | Inspect registration options and the database dump | A dump is broad. It doesn't join an ID-scoped running instance to verified disk metadata and the current default. No need to register or rebuild anything here. |
| Apple Spotlight, `man 1 mdfind`, [query syntax](https://developer.apple.com/library/archive/documentation/Carbon/Conceptual/SpotlightQuery/Concepts/QueryFormat.html) | Find indexed locations by metadata, including paths outside Applications | Index hits alone cannot tell which copy is running or preferred. Missing or stale hits are possible. |
| [LaunchServices Health](https://github.com/laurigates/claude-plugins/blob/main/macos-plugin/skills/launchservices-health/SKILL.md) | Diagnose database bloat, daemon load and stalls | Its snapshot is system-wide and its repair workflow can change state. It doesn't attribute one running copy to one disk build. |
| [Mole CLI](https://github.com/tw93/Mole/blob/main/SECURITY_AUDIT.md) | Broad install discovery and protection of siblings sharing a bundle ID during cleanup | The sibling check protects shared data during removal. It doesn't present the running/default/disk comparison for a target. |
| [lsquery](https://github.com/mattstevens/lsquery#readme) | **Closest match.** Use `lsquery -a -b com.example.Editor` for registered paths, versions and the preferred match. | No running-instance comparison in its published CLI. A new wrapper that just lists registered copies would duplicate it. |
| Apple `man 8 lsappinfo` | Query selected fields such as version for one running instance | The running record alone doesn't inventory or verify other copies or establish the current default. |

Apple's built-in help was inspected on macOS 27.2.1. The local tool is at `/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister`. Only its help was consulted. No database dump or repair was needed.

## Decision

For one selected app or bundle ID, compare verified disk copies, the system's current default and matching running instances together. Flag a different running path separately from inconsistent versions at the same path. Keep missing evidence unknown. Users can then check the specific copy or the app's About window before changing anything.

[NSWorkspace](https://developer.apple.com/documentation/appkit/nsworkspace) exposes separate single- and multiple-URL queries. [NSRunningApplication](https://developer.apple.com/documentation/appkit/nsrunningapplication) provides bundle-scoped matches. Apple describes [bundle IDs](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleidentifier) as case-insensitive. A running lookup can still depend on the spelling supplied, as the [Mac checks](testing.md) illustrate.

These APIs do not guarantee the outcome of every Finder double-click, Dock shortcut, document association or activation of an existing process. No local bundle observation can establish account eligibility or server-side rollout.
