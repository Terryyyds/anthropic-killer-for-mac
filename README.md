# Anthropic Killer for Mac

在 Mac 上为 Claude 和 Claude Code 加一道直连保护。代理断开、分流出错或应用绕过系统代理时，阻止发往已知 Anthropic 和相关遥测网段的直连。

**[下载最新版](https://github.com/Terryyyds/anthropic-killer-for-mac/releases/latest)** · [v0.2.1 更新说明](https://github.com/Terryyyds/anthropic-killer-for-mac/releases/tag/v0.2.1) · macOS 12+ · Apple Silicon / Intel · MIT

## App 特色

**如果你宁愿 Claude 暂时连不上，也不希望它在代理出错时改走直连，这个工具就是为你设计的。**

例如，代理仍在运行，但一条分流规则把 Claude 的请求送到了 `DIRECT`。只要这条新连接从受保护的物理网卡发出，且目标 IP 命中防护网段，macOS 的包过滤器（PF）就会把它拦下。你可以继续使用现有代理和分流配置。

| 为什么选它 | 实际体验 |
| --- | --- |
| **在物理出口拦截** | 兼容 TUN 和本地系统代理。即使终端工具忽略系统代理，或代理客户端自己发起直连，同一套规则仍然适用。 |
| **只拦指定目标** | 同时覆盖 IPv4 和 IPv6。代理掉线时，未命中防护网段的其他网站仍可按原有网络设置访问。 |
| **看得见，也能验证** | 菜单栏列出受保护的以太网、Wi-Fi 等出口和拦截包数。可用独立测试地址验证拦截，不需要登录 Claude。 |
| **适合长期运行** | 开启自启后，开机优先加载防护。运行期间定期检查并修复规则。软件每周检查，防护网段每天检查。安装新版后自动切换菜单进程。 |
| **网段分开更新** | 三个来源各自校验。遥测服务暂时不可用时，核心网段仍能更新。新增地址不依赖本机 DNS，避免把代理的 Fake-IP 写进规则。 |
| **日常操作免密码** | 安装时授权一次。暂停、恢复、退出和检查更新都不需要重复输入管理员密码。 |

> 防护依据是**出口网卡和目标 IP**。它不会替你配置代理、把直连改送代理，也无法判断远端代理节点最终从哪里出网。

## 安装与升级

1. 在 [Releases](https://github.com/Terryyyds/anthropic-killer-for-mac/releases/latest) 下载同一版本的 `Anthropic-Killer-for-Mac-*.dmg` 和 `SHA256SUMS`。在下载目录执行以下命令，确认对应的 DMG 显示 `OK`。
   ```sh
   shasum -a 256 -c SHA256SUMS --ignore-missing
   ```
2. 打开 DMG，双击 **Anthropic Killer for Mac.pkg**，按提示授权。安装器会配置应用、PF 规则、后台服务和登录项。无需安装 Python 或 Homebrew。
3. 点击菜单栏盾牌。看到 **Protected** 后，检查常用网卡是否已列出。首次使用建议在 **… → Test Interfaces** 运行一次测试。

当前版本采用本地临时签名，未经 Apple 公证。Gatekeeper 可能阻止安装。首次配置 PF 时可能重新加载 `/etc/pf.conf`。使用自定义 PF 规则或受企业管理的 Mac，请先确认兼容性。

**已有用户**可在 **App** 一行点 **Check**。升级前请先恢复暂停中的防护。从旧版 Claude Kill Switch 迁移时，安装器会接替原有守护服务和菜单登录项，请勿再运行旧安装器。

## 怎样看懂菜单栏

| 显示 | 含义 |
| --- | --- |
| **Protected** | PF 已启用，守护服务正在运行，已检查物理接口的阻断规则和地址表。 |
| **IPv4 / IPv6** | 各选一个 Anthropic 目标地址查询系统路由。`Tunnel` 表示指向隧道，`Physical` 表示指向物理接口，`Unavailable` 表示未查到路由。 |
| **IP ranges** 旁的数字 | 当前管控列表中 IPv4 和 IPv6 合并去重后的条目总数。一个网段或一个独立 IP 各计一条。暂停时仍显示已配置的数量。 |
| **Blocked** | 当前规则命中的数据包数。一次连接可能产生多个包，规则重载后计数可能重置。 |
| **Ethernet · en0 / Wi-Fi · en1** | 有默认路由的受保护网卡。`Default` 标记系统未限定接口的默认路由。使用隧道时可能列出多个候选出口。 |

**为什么显示 Tunnel 也可能有拦截记录？** 系统先把请求送进隧道，代理客户端随后仍可能根据分流规则选择直连。路由栏显示系统的第一步选择，拦截计数反映物理出口实际命中的包。仅凭 `Tunnel` 无法确认某次请求的最终去向。

**Test Interfaces** 会在活跃网卡上测试到公共地址的 IPv4/TCP 443 连接，依次验证可达、临时阻断命中和恢复可达。候选地址为 `1.1.1.1`、`223.5.5.5`、`9.9.9.9`。测试不连接 Anthropic，也不验证 IPv6 或 UDP/QUIC。

## 日常使用

- **Pause / Resume** 可暂停 5 分钟、30 分钟或 1 小时，到期自动恢复，也可提前恢复。暂停期间允许直连。
- **… → Stop Protection and Quit** 先撤销并确认本工具的阻断规则，再退出。重新打开应用会恢复防护。强制退出由监测服务在下次轮询时处理。
- **Start at login** 同时控制系统防护和菜单自启。开启后系统在开机时启动防护，登录后显示菜单。关闭后当前防护继续运行，下次开机需手动打开应用。退出不会改变自启偏好。
- **… → Diagnostics / Startup Log** 查看详细状态和启动日志。服务文件位于 `/var/db/local.claude.menu/`，可在其中查看 `startup.log`、`software.result` 和 `networks.result`。

### 自动更新

**App** 和 **IP ranges** 分别提供 **Check** 按钮。后台每 6 小时判断是否到期，软件检查间隔为 7 天，网段检查间隔为 24 小时。到期后在下次调度时联网，网段更新失败时在下次调度重试。10 秒内重复点击可能复用上次结果。

- **App** 从 GitHub 最新正式版获取更新，校验 Ed25519 签名和包内版本后安装。**从 v0.1.3 起**，升级时会先等待新版菜单启动，再结束旧进程。若自动切换失败，重新打开应用即可。
- **IP ranges** 合并以下三个来源。每个来源独立校验，失败时保留该来源上次通过校验的地址。合并结果变化时才重新加载本工具的 PF 规则，回读失败则尝试恢复旧表。暂停期间不会应用变更。

| 来源 | 范围 |
| --- | --- |
| [Anthropic](https://platform.claude.com/docs/en/api/ip-addresses#inbound-ip-addresses) | 只读取官方 Inbound 部分的 IPv4、IPv6 网段，排除 Anthropic 主动访问其他系统的 Outbound 列表。 |
| [Datadog US5](https://ip-ranges.us5.datadoghq.com/) | 只读取 `logs` 的两组地址，不扩大至整个 Datadog 或云服务商。 |
| [Supplementary](rules/supplementary.json) | 经维护者核实并用 Ed25519 签名的单个公网地址。v0.2.0 发布时为空。过期条目在下一次可应用的网段检查中移除。 |

**怎么看更新是否正常？** 打开 **… → Diagnostics** 查看各来源的条目数和状态、合并后的 IPv4 / IPv6 数量、上次检查及实际变更时间。主界面仍只显示一行网段状态。

- **Partial** 表示部分来源暂时无法更新。**Outdated** 表示有来源缺少成功记录，或距离上次成功检查超过 48 小时。网络恢复后可点 **Check** 重试。
- **Review needed** 表示发现异常变化或补充条目到期。官方来源按协议族分别比较，覆盖规模超过上次的两倍、降至不足一半、移除至少一半已有前缀或超出数量与规模上限时，会保留该来源旧表，等待复核。
- **Protected** 表示现有规则通过检查；网段新鲜度单独显示。工具不主动解析域名扩展拦截列表，也不会修改代理或 Claude 的配置。

## 防护边界

- 规则对整台 Mac 生效。其他应用直连同一共享 IP 时也会被拦截，尤其是[遥测服务](https://code.claude.com/docs/en/network-config)。未列入地址表的服务、第三方云入口或其他隧道中的流量可能不受保护。
- 守护服务优先启用已有规则，通常每 10 秒检查一次 `en` 和 `bridge` 硬件接口及地址表。无法保证先于所有开机连接生效，也不保证阻断已建立的连接或桥接虚拟机流量。
- 日常控制服务由 launchd 按需启动，检查当前控制台用户、进程路径和代码签名哈希，只接受预设操作。应用不保存管理员密码。

## 卸载

从[对应版本的 Release](https://github.com/Terryyyds/anthropic-killer-for-mac/releases) 下载并解压 `AK.zip`，运行 `Uninstall.command` 并授权。仅删除应用会保留系统服务和 PF 配置。

## 项目与许可

本项目整合了 [Claude Kill Switch](https://github.com/W0gdx/claude-killswitch-macos) 与 ClaudeMenu，沿用原项目的 PF 锚点和服务标识，保留 [MIT 许可](LICENSE)。本项目与 Anthropic 官方无隶属关系。

<details>
<summary>从源码构建与发布</summary>

使用 Xcode 命令行工具执行 `./build`，生成 build-dir/AK.zip。构建 DMG 另需 Python 3 和 ds_store 1.3.1，安装后执行 `./package`。可通过 APP_IDENTITY 与 INSTALLER_IDENTITY 指定本机签名身份，公证需要另外完成。维护者以 swift sign.swift build-dir/AK.zip 生成 AK.zip.sig，与 DMG 和 SHA256SUMS 一起发布。密钥由 swift sign.swift init 在本机生成，须先设置 umask 077，私钥不要上传。分叉项目应替换 public.key 和 update 中的仓库地址。发布前运行 python3 test_startup.py、python3 test_autostart.py、python3 tests.py、python3 test_acceptance.py、python3 test_control.py、python3 test_update_display.py 和 python3 test_feeds.py。

### 补充网段维护

只收录有公开依据的专用地址，避免共享 CDN、整段云服务和临时 DNS 结果。编辑 `rules/supplementary.json`，保持 `schema` 为 1，每次变更递增 `revision`。每条记录填写 `cidr`（规范化的 IPv4 /32 或 IPv6 /128）、`source`（HTTPS 证据链接）、`purpose` 和 `reviewBy`（UTC 日期 YYYY-MM-DD，含当日），最多 64 条。运行 `swift sign.swift rules/supplementary.json`，将 JSON 与同名 .sig 同一次提交至 main。客户端拒绝签名错误、版本倒退及同版本不同内容。无需重新发行应用。基准快照 `rules/baseline.json` 与内置 `ranges` 在构建前应一起核对。

## 发布维护

固定使用 `release` 分支。每次仅保留一份待发布文件，版本标签指向 `main` 的源码提交。私钥留在本机。已发布版本以 GitHub Releases 为准。

1. 在 Mac 上构建、签名并实机验收。将 AK.zip、AK.zip.sig、对应版本的 DMG 和 SHA256SUMS 放入 `outputs/vX.Y.Z/`。发布说明另存为 `work/notes.md`。确认源码已同步至 main 且工作区干净。
2. 已配置 Git 写权限时，在仓库根目录执行 `python3 .github/stage.py outputs/vX.Y.Z --publish work/notes.md --push`。省略 `--publish work/notes.md` 仅校验已发布版本，不会创建标签。省略 `--push` 仅生成本地暂存提交和 JSON 清单。
3. 使用 GitHub 连接器时省略 `--push`。从清单的 commit 读取 dist 下的文件，按原始字节创建 blob 并核对 SHA。以 base 为基础创建 entries 对应的树，核对 tree 后以 parent 为唯一父提交、message 为标题创建提交。首次创建 release，之后用 previous 作为 expected_sha 更新 release（force=true）。分支已变化时停止并检查，不要覆盖未知提交。
4. 在 Actions 查看 Publish Mac release。它校验源码、包内版本、文件摘要和 Ed25519 签名，仅在有明确发布标记且版本更高时创建 Release，随后下载复核。已有标签不会被覆盖。发布失败时先检查运行日志和草稿。

</details>
