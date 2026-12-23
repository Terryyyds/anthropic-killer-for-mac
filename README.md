# Anthropic Killer for Mac

独立菜单栏工具，使用 macOS PF 在物理出口阻断发往已知 Anthropic 服务和相关遥测网段的直连。基于 [Claude Kill Switch](https://github.com/W0gdx/claude-killswitch-macos) 与 ClaudeMenu，保留原 MIT 许可。非 Anthropic 官方产品。

## 安装和移除

支持 macOS 12 及以上版本，兼容 Apple Silicon 与 Intel。

1. 从 [Releases](https://github.com/Terryyyds/anthropic-killer-for-mac/releases/latest) 下载 **Anthropic-Killer-for-Mac-*.dmg** 与 SHA256SUMS。可在下载目录运行 `shasum -a 256 -c SHA256SUMS --ignore-missing` 核对磁盘映像。
2. 打开 DMG，双击 **Anthropic Killer for Mac.pkg**，按系统提示授权。安装器会写入应用、PF 规则、后台服务和当前用户的登录项。
3. 菜单栏出现盾牌后即可推出 DMG。无需额外安装 Python 或 Homebrew。

本版使用本地临时签名，未经 Apple 公证。Gatekeeper 可能阻止安装。可审阅源码后自行构建。AK.zip 与 AK.zip.sig 供应用自动更新使用。完整卸载请解压对应版本 AK.zip，运行 Uninstall.command。单独删除应用会保留系统服务。

升级前请恢复暂停中的防护。沿用原项目 PF 锚点及服务标识，接替旧守护和当前用户的菜单启动项。旧版程序文件保留，不应再单独运行旧安装器。“Start at login”统一控制当前用户的菜单栏和整台 Mac 的防护、监测与更新服务。开启后防护优先在开机时启动，登录后显示菜单。关闭不停止当前防护，下次开机后需手动打开应用。首次注册锚点可能重新加载系统 pf.conf，请先确认与自定义 PF 或企业管理策略兼容。

## 防护范围

- 守护启动优先启用已有 PF 规则，每 10 秒检查 en 和 bridge 硬件接口及 IPv4、IPv6 表。不能保证先于所有网络连接或拦截已建立的连接、桥接虚拟机、第三方云入口、未列出的域名或其他隧道。不会启动代理或调整其他应用的启动顺序。
- 使用 [Anthropic 入站网段](https://platform.claude.com/docs/en/api/ip-addresses) 与 [Datadog US5](https://ip-ranges.us5.datadoghq.com/) 的 logs IPv4 和 IPv6 前缀。[Claude Code 网络文档](https://code.claude.com/docs/en/network-config) 列出的遥测使用共享服务，其他应用直连同一 IP 也会受阻。未单独公布的浏览器错误上报地址不保证覆盖。
- “Stop Protection and Quit” 会先撤销本工具的规则并回读确认，再退出。重新打开应用恢复防护。强制退出由监测服务在下次轮询时处理。登录自启设置不变。Diagnostics 和 Startup Log 位于右上角菜单。
- 网卡栏列出有默认路由的受保护硬件接口。Default 表示非限定接口的默认路由。隧道下可能有多条候选线路，无法据此确定单个连接的实际出口。物理网卡测试临时在本锚点阻断首个可达测试地址（1.1.1.1、223.5.5.5、9.9.9.9）的 TCP 443，验证命中后恢复，不测试真实账号或 IPv6。
- 安装目录为 /var/db/local.claude.menu，启动记录见 startup.log，更新结果见 software.result 和 networks.result。暂停或停止可能使应用直连。

## 更新与构建

系统每 6 小时检查两个任务是否到期，每项成功后 7 天再次联网，失败后下次重试。菜单中的“Check”通过本机套接字唤醒更新服务，无需重复认证。服务仅接受当前控制台用户的两种固定请求，10 秒内重复检查会复用结果。安装时授权一次。暂停、恢复、退出、重启防护、网卡测试和修改自启由 launchd 按需启动的控制服务处理。服务检查前台用户、进程路径和代码签名哈希，只执行固定操作。卸载仍需管理员授权。仅从 GitHub 最新正式版接收更高的 vX.Y.Z，先校验固定 Ed25519 公钥的独立签名和包内版本，才运行安装。安装成功后，正在运行的菜单会自动切换到新版。未打开的应用不会被主动启动。若自动切换失败，请重新打开应用。网段只接受两个来源均通过格式检查的完整结果，PF 回读失败时尝试恢复原表。

使用 Xcode 命令行工具执行 `./build`，生成 build-dir/AK.zip。构建 DMG 另需 Python 3 和 ds_store 1.3.1，安装后执行 `./package`。可通过 APP_IDENTITY 与 INSTALLER_IDENTITY 指定本机签名身份，公证需要另外完成。维护者以 swift sign.swift build-dir/AK.zip 生成 AK.zip.sig，与 DMG 和 SHA256SUMS 一起发布。密钥由 swift sign.swift init 在本机生成，须先设置 umask 077，私钥不要上传。分叉项目应替换 public.key 和 update 中的仓库地址。发布前运行 python3 test_startup.py、python3 test_autostart.py、python3 tests.py 和 python3 test_acceptance.py。

## 发布维护

固定使用 `release` 分支。每次仅保留一份待发布文件，版本标签指向 `main` 的源码提交。私钥留在本机。已发布版本以 GitHub Releases 为准。

1. 在 Mac 上构建、签名并实机验收。将 AK.zip、AK.zip.sig、对应版本的 DMG 和 SHA256SUMS 放入 `outputs/vX.Y.Z/`。发布说明另存为 `work/notes.md`。确认源码已同步至 main 且工作区干净。
2. 已配置 Git 写权限时，在仓库根目录执行 `python3 .github/stage.py outputs/vX.Y.Z --publish work/notes.md --push`。省略 `--publish work/notes.md` 仅校验已发布版本，不会创建标签。省略 `--push` 仅生成本地暂存提交和 JSON 清单。
3. 使用 GitHub 连接器时省略 `--push`。从清单的 commit 读取 dist 下的文件，按原始字节创建 blob 并核对 SHA。以 base 为基础创建 entries 对应的树，核对 tree 后以 parent 为唯一父提交、message 为标题创建提交。首次创建 release，之后用 previous 作为 expected_sha 更新 release（force=true）。分支已变化时停止并检查，不要覆盖未知提交。
4. 在 Actions 查看 Publish Mac release。它校验源码、包内版本、文件摘要和 Ed25519 签名，仅在有明确发布标记且版本更高时创建 Release，随后下载复核。已有标签不会被覆盖。发布失败时先检查运行日志和草稿。
