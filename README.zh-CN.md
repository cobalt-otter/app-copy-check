# app-copy-check

[English](README.md) · [同类工具与案例](docs/research.md) · [实测范围](docs/testing.md)

**Mac 应用更新后，打开却像是旧版？** 把刚更新的应用交给这个只读命令行工具。它会对照同一 bundle ID 的磁盘副本、系统默认位置和当前运行记录，帮助你判断打开的是哪一份。

## 快速开始

需要 macOS 12 或更高版本，以及带有 Swift 5.7 或更新版本和 `make` 的 Xcode 命令行工具。在解压后的源码目录里运行以下命令。构建无需下载第三方依赖。

```sh
make
.build/app-copy-check --help
.build/app-copy-check --app "/System/Applications/TextEdit.app"
.build/app-copy-check --id com.apple.TextEdit --json
```

两种查询方式任选其一。可以把示例路径换成你刚更新的应用。更简单的办法是输入 `.build/app-copy-check --app `，留一个空格，把访达里的应用拖进终端，再按回车。如果知道 bundle ID，也可以直接用 `--id`。显示名称相同、标识不同的应用会分开处理。工具不会启动目标应用。

## 怎么读报告

下面是一个虚构的精简示例。

```text
Default: /Applications/Editor.app
  [selected, default, registered] /Applications/Editor.app
    Disk version: 3.1   Build: 310
  [registered, running] /Volumes/Editor/Editor.app
    Disk version: 3.0   Build: 300
  PID 815   Reported version: 300   /Volumes/Editor/Editor.app
```

这里，系统默认项已经指向“应用程序”目录里的新版。正在运行的那份却来自挂载卷，报告的构建号与卷里的旧版一致。可以先在正在使用的应用里打开“关于”，核对版本和路径。

| 看到的情况 | 建议核对 |
| --- | --- |
| 运行路径与指定路径或默认路径不同 | 已存在的进程可能会被再次激活。确认当前窗口属于哪个副本。 |
| 路径相同，运行记录的版本与磁盘版本和构建号都不同 | 文件可能在进程启动后被替换。对照“关于”里的版本和磁盘信息。 |
| 有多份副本 | 比较路径和构建号。多份副本本身不足以说明哪一份有问题。 |
| 没有匹配项或版本未知 | 在平时登录的 Mac 桌面会话里用 `--app` 指定准确路径。权限、索引和会话可见性都会影响结果。 |

**Default** 取自 [macOS 按 bundle ID 查询的默认应用](https://developer.apple.com/documentation/appkit/nsworkspace/urlforapplication(withbundleidentifier:))。在访达中双击某个具体应用、使用程序坞快捷方式或打开文档时，实际结果可能不同。**本机版本无法证明账号已获得某项功能，也无法判断服务端灰度是否已覆盖该账号。**

## 证据与隐私

- `selected` 是指定路径。系统分别提供 `registered` 候选和 `default` 默认项。`spotlight` 来自按标识精确查询的索引，`running` 来自匹配该标识的运行记录。工具不会遍历整块磁盘。
- 每个候选路径都要核对 `Contents/Info.plist`。磁盘上的显示版本取自 `CFBundleShortVersionString`，构建号取自 `CFBundleVersion`。`verified` 只说明标识匹配，无法证明签名可信、应用能启动或版本最新。
- 版本和构建号会去掉首尾空白。空白字段或包含 `$(CURRENT_PROJECT_VERSION)` 等未展开构建变量的字段按未知处理。
- 对匹配的进程只向 `lsappinfo` 请求版本、bundle ID 和进程号。版本字段可能是构建号。记录不全或有歧义时会显示未知。运行记录无法验证内存里的代码。
- 工具不会注册、修改、移动、启动或退出应用，不上传报告，也不读取其他进程的命令行、浏览器状态、凭证或账号信息。分享报告前请遮掉个人路径和进程号。

建议保留标识原有的大小写。工具会补查已核实副本中的标识拼写。若磁盘上无法核实任何副本，大小写差异仍可能导致漏报。可以使用指向应用的符号链接，但 `Contents` 和 `Info.plist` 本身不能是符号链接。元数据须为不超过 8 MiB 的普通文件。辅助查询超时或返回内容过多时，相关证据会显示为不可用。详见[实测范围与限制](docs/testing.md)。

## 用于脚本

`--json` 输出一个对象，包含 `bundleID`、`copies`、`running`、`spotlight`、`findings` 和 `limits`。在 `copies[].sources` 中查找 `default`。候选状态 `verified`、`unavailable`、`idMismatch` 分别表示标识匹配、无法核实、标识不符。未知的可选字段会省略。脚本可按 `findings[].code` 筛选。

退出码 **0** 表示已生成报告，可能没有匹配项或只有部分证据。**2** 表示参数无效或指定的应用无法读取。请参考标准错误中的提示，路径含空格时用引号括起整个路径。**1** 表示编码失败或检测到输出写入失败。写入中断时文件可能不完整，使用重定向的 JSON 前请先检查退出码。运行 `make test` 可检查构建和命令行入口。

[MITNC-1.0 许可证](LICENSE)
