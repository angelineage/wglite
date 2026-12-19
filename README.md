# wglite — Koolshare Merlin 380 纯 WireGuard 客户端插件

面向 R6300v2 / Koolshare Merlin 380（armv7l 软浮点、Linux 2.6.36、256MB RAM）的独立 WireGuard 客户端插件。
不依赖 Xray 内核，自带用户态 `wireguard-go` 与 Rust 控制工具 `wgctl`，从软件中心安装、页面导入 `.conf`、开关、查看状态、开机自启。

- 插件版本：`0.1.0`
- 适用平台：Koolshare Merlin 380 / `armv7l`
- 运行接口：`wg0`
- 与 XrayLite 互斥：检测到 XrayLite 启用或运行时拒绝启动，需先在 XrayLite 页面关闭它（手动切换）

---

## 1. 功能范围

| 能力 | 说明 |
|---|---|
| 配置导入 | 页面粘贴或选择 `.conf` 文件；`dbus` 中以 Base64 保存 |
| 双栈 | `Address`、`AllowedIPs`、`DNS`、`Endpoint` 均支持 IPv4/IPv6；支持多 `Peer` |
| 隧道协议 | 标准 WireGuard：`PrivateKey` / `PublicKey` / `PresharedKey` / `Endpoint` / `AllowedIPs` / `PersistentKeepalive` / `ListenPort` / `MTU`(576–1500，默认 1420) |
| 控制 | 保存并应用、停止、刷新状态、查看握手/收发流量；开机自启（`wan-start`）与防火墙恢复（`nat-start`） |
| IPv4 | LAN 源 `192.168.50.0/24` 走 `table 320`，`MASQUERADE` 出 `wg0`；IPv4 MSS clamp |
| IPv6（路由器自身） | AllowedIPs 中有 IPv6 路由时，自动加低 metric 主表默认路由经 `wg0`，路由器自身 IPv6 走隧道 |
| IPv6（LAN） | 页面填写 LAN IPv6 `/64` 后：dnsmasq 发 RA 广播该前缀，LAN 设备获得隧道前缀地址并经 `from <前缀> table 320` 走 `wg0`；若该 `/64` 与配置 `Address` 同前缀（route64 点对点 `/64`），自动改用 br0 空闲地址（如 `::3/64`）并把该前缀主路由交给 `br0`；同时暂停系统 `6relayd`，用 `ra-deprecate` 把旧 ISP/历史前缀标记为弃用 |
| LAN 直连保护 | 未填 LAN IPv6 前缀时，LAN IPv6 经 `iif br0 -> table 319` 回原 WAN IPv6 默认；填了前缀后旧 ISP 前缀会被弃用，设备优先改用隧道前缀 |
| DNS | `conf`：把配置内且被 AllowedIPs 覆盖的 DNS 设为 dnsmasq 唯一上游（`dnsmasq.postconf`），并加 `/32` 或 `/128` 主机路由走 `wg0`；`keep`：不改路由器 DNS |
| 日志 | 页面异步轮询 `/cmdRet_check.htm`，以 `XU6J03M6` 为命令结束标记 |

不包含：多配置切换、按设备/域名分流、IPv6 NAT66、内核 WireGuard、XrayLite 共存。

---

## 2. 目录结构

```
wglite-plugin/
├── pack.sh                         # 生成软件中心离线包 wglite.tar.gz
├── README.md
├── tools/
│   ├── wgctl/                      # Rust 控制工具源码与 ARM 构建脚本
│   │   ├── src/{main,conf,uapi,net}.rs
│   │   ├── build-arm.sh
│   │   └── Cargo.toml
│   ├── wireguard-go/
│   │   ├── legacy-sendmmsg.patch   # 2.6 内核兼容补丁：接收保留 recvmmsg 批处理，发送单包回退
│   │   └── build-arm.sh
│   └── ra-deprecate/               # C 小工具：发送 RA 弃用旧 IPv6 前缀
│       ├── ra-deprecate.c
│       └── build-arm.sh
└── wglite/                         # 打包进离线包的插件文件
    ├── install.sh                  # 安装/升级脚本（软件中心调用）
    ├── uninstall.sh                # 卸载脚本
    ├── version                     # 0.1.0
    ├── bin/{wireguard-go,wgctl,ra-deprecate}  # ARMv7 软浮点；wgctl/upx、ra-deprecate 静态
    ├── res/icon-wglite.png
    ├── webs/Module_wglite.asp      # 软件中心页面
    └── scripts/
        ├── wglite_config.sh        # 启停/应用/nat-start/boot
        ├── wglite_status.sh        # 状态输出
        ├── wglite_page_status.sh   # 页面轮询包装
        ├── wglite_boot.sh          # wan-start 调用
        ├── wglite_watchdog.sh      # cron 每分钟守护，异常自动 apply
        ├── wglite_probe.sh         # cron 每分钟经隧道 ping6 测延迟，写 dbus 供页面判定正常/异常
        └── wglite_dnsmasq_postconf.sh
```

二进制校验（2026-12-19）：

| 文件 | 大小 | md5 |
|---|---:|---|
| `wglite/bin/wireguard-go` | 1,010,664 B | `2a670625945cab38227d4d92eccab348` |
| `wglite/bin/wgctl` | 240,576 B | `3d33cec65543d8941cdbccf8797575e6` |
| `wglite/bin/ra-deprecate` | 35,064 B | `a98f9da01ed1cd6b5512349b01fb4400` |

软件中心显示名与图标（2026-12-19）：`softcenter_module_wglite_title="wglite"`（`install.sh` 写入，页面标题/选项卡/页头同步为 `wglite`）；`res/icon-wglite.png` 为 120×120、透明背景，仿 XrayLite 蓝色玻璃环风格并内嵌 `W` 标记，安装到 `/koolshare/res/icon-wglite.png`。

---

## 3. 工作原理

### 3.1 用户态 WireGuard

内核 2.6.36 的 WireGuard 模块被禁用，插件运行官方 `WireGuard/wireguard-go`（commit `b3bc704ef0ee21a36298601a9e1e5ff90377ac52`，Go 1.27.5，`GOOS=linux GOARCH=arm GOARM=5 CGO_ENABLED=0`）。

该内核对 WireGuard 的两个影响：

1. **没有内核 WireGuard**：使用 `/dev/net/tun` + 用户态 TUN。插件启动时确保加载 `tun.ko`（`/lib/modules/<uname -r>/kernel/drivers/net/tun.ko`）并创建 `/dev/net/tun`（c 10 200）。
2. **没有 `sendmmsg(2)`，但支持 `recvmmsg(2)`**：上游 `wireguard-go` 在 Linux 默认用 `ReadBatch/WriteBatch`（`recvmmsg/sendmmsg`），2.6.36 调用 `sendmmsg` 会报 `sendmmsg: function not implemented`。补丁 `tools/wireguard-go/legacy-sendmmsg.patch` 在 `conn/bind_std.go` 里分别检测收发能力：接收端在 Linux ≥ 2.6.33（当前 2.6.36 实测 `recvmmsg` 可用）**保留 `ReadBatch` 批量收包**；发送端因无 `sendmmsg` 回退为逐包 `WriteMsgUDP`，并关闭 UDP GSO/offload。更老内核（< 2.6.33）收发都回退单包。补丁已在 R6300v2 实际握手、转发与设备下载中验证。

`wireguard-go` 运行参数：`WG_PROCESS_FOREGROUND=1 LOG_LEVEL=error wireguard-go -f wg0`，UAPI 套接字 `/var/run/wireguard/wg0.sock`。

### 3.2 wgctl（Rust）

替代 shell 中大量 `ip`/`iptables` 字符串拼接与 jq 类解析，负责：

- `parse <conf>`：解析并校验 `.conf`，输出摘要 JSON（不含私钥）；未知字段、`PostUp/PreUp/Table/...` 等给 warning 不执行；**非 `key = value` 的杂项行（如配置末尾残留的 `ping <addr>`）忽略并 warning**。
- `up`：清理旧 `table 320`，通过 UAPI 下发密钥/Peer/PSK/Endpoint/Keepalive/AllowedIPs；配置 MTU、地址、链路；写 AllowedIPs 路由到 `table 320`；添加 LAN 策略规则；路由器 IPv6 出口；可选 LAN IPv6 前缀、`br0` 地址、DNS 主机路由；写 `/tmp/wglite/state`；最后写防火墙规则。
- `down`：按 state 清理防火墙、IPv4/IPv6 规则、主表默认路由、`table 319`、`table 320`、DNS 主机路由、`br0` 上由插件添加的 IPv6 地址，删除 state。
- `status [--json]`：向 UAPI 发送 `get=1`，解析监听端口、对端 Endpoint、最近握手时间、收发字节、AllowedIPs。

正常启动的 `up` 失败时会调用 `down` 清理半成品；`nat-start --restore 1` 失败时**不会**清理正在运行的隧道和 state（只报错，避免恢复失败把在线连接拆掉）。重复添加已存在的 DNS 主机路由时先检查，兼容 BusyBox IPv6 `route replace/add` 报 `File exists`。

### 3.3 路由与策略

常量：隧道表 `320`，LAN 回退表 `319`，排除规则优先级 `3000`，LAN/隧道规则 `3100`，LAN 回退规则 `3110`。

- **IPv4**（AllowedIPs 含 IPv4 时）：
  - `table 320` 写入 AllowedIPs 路由；
  - `ip rule from <br0 CIDR> table 320 pref 3100`（`br0` 从 `ip -4 route show dev br0` 探测，通常 `192.168.50.0/24`）；
  - `iptables -t nat POSTROUTING -s <lan4> -o wg0 -j MASQUERADE`；
  - `iptables mangle FORWARD` 双向 `TCPMSS --clamp-mss-to-pmtu`；
  - `iptables INPUT -i wg0 ACCEPT`、`FORWARD br0<->wg0 ACCEPT`（带 `--comment wglite`，增删精确匹配）。
- **IPv6 路由器自身**（AllowedIPs 含 IPv6 时）：
  - 先把原主表 IPv6 默认路由（若存在）复制到 `table 319`；没有 WAN IPv6 默认时向 `table 319` 写 `unreachable default`，确保 LAN 不会被漏进隧道；
  - 添加 `ip -6 rule iif br0 table 319 pref 3110`，让不经隧道的 LAN 流量回原 WAN 默认；
  - 排除规则 `to fe80::/10`、`br0` 各直连前缀（如 ISP `/64`、LAN 前缀）走 `main`；IPv6 Endpoint 走 `table 319`；
  - 添加低 metric 的主表默认 `default dev wg0 metric <原最小 metric - 1，或 1024>`，路由器自身 IPv6 出隧道；
  - 若对端是 IPv6 Endpoint 且当前无 IPv6 上游默认路由，跳过主默认下发并提示，避免把 WireGuard 外层流量卷回隧道。
- **IPv6 LAN**（页面填写 `/64` 前缀时）：
  - `ip -6 rule from <前缀> table 320 pref 3100`；
  - 普通可路由 `/64`：`br0` 添加 `前缀::1/64`；
  - **与隧道 `Address` 同前缀的 `/64`（route64 场景）**：`br0` 添加空闲地址（优先 `前缀::3/64`，跳过配置内已用地址与远端网关 `::1`），并把该前缀的 main 主路由交给 `br0`（删除 `wg0` 的 connected route），使回程流量到 `br0`、出程仍按策略规则走 `wg0` 隧道；
  - dnsmasq 写 `/jffs/configs/dnsmasq.d/wglite.conf`：`enable-ra`、`dhcp-range=<前缀>::1,<前缀>::400,ra-stateless,64`；
  - `ip6tables`：`INPUT -i wg0 ACCEPT`、`FORWARD br0<->wg0 ACCEPT`、`mangle` 双向 MSS clamp（失败仅 warning，不阻断 IPv6 隧道）；
  - 排除规则加入 `to ff00::/8 -> main` 与 `to <LAN 前缀> -> main`，保证 LAN 内部 NDP/组播与 LAN-to-LAN 不误入隧道；
  - 启动后停止 Merlin 的 `6relayd -drs -Rrelay -Dserver -N -n vlan2 br0`（并保存原始命令行到 `/tmp/wglite/relayd.cmd`），避免它继续广播旧 ISP `/64` 与旧 RDNSS；停止 wglite 时自动恢复 `6relayd`；
  - 启动 `ra-deprecate br0 60 <旧前缀列表>`：启动先连发 3 次 RA，每 60s 发送一次，将旧 ISP `/64`、旧 XrayLite `fd99:1::/64`（不含隧道前缀）以 Valid/Preferred Lifetime=0 的 PIO 标记弃用，促使已有设备立即把流量源切到隧道前缀。日志 `/tmp/wglite/ra.log`、PID `/tmp/wglite/ra.pid`。
  - **兼容性**：route64 服务端 Peer AllowedIPs 为 `0.0.0.0/0, ::/0`，实测接受其隧道 `/64` 内其他地址（如 `::3` 与 SLAAC 地址）作为源并经隧道回程。
- **WireGuard 外层流量**：Endpoint 为 IPv4 时不受 IPv6 主默认影响；Endpoint 为 IPv6 时通过 `table 319`/排除规则走原 WAN 默认。

### 3.4 DNS 两种模式

- `conf`：状态文件记录 `dns=<被 AllowedIPs 覆盖的 DNS 列表>`。`apply_dnsmasq` 将 `/jffs/scripts/dnsmasq.postconf` 软链到 `/koolshare/wglite/dnsmasq.postconf`，重启 dnsmasq 时该脚本删除 `/etc/dnsmasq.conf` 中 `resolv-file=`、`servers-file=`、`server=<IP>`（保留 `server=/domain/...` 形式），追加 `no-resolv` 与配置内 `server=<DNS>`。同时 `wgctl` 在 main 表为这些 DNS 加 `/32` 或 `/128` 主机路由走 `wg0`。
- `keep`：不写 postconf、不改 DNS 主机路由，dnsmasq 保持路由器原设置。
- 配置无 `DNS` 时，`conf` 模式等同于不改上游（不创建 postconf）。

### 3.5 设备经隧道上网（route64 实测配置）

1. `.conf` 中添加隧道内可用的 IPv6 DNS，例如：
   ```
   [Interface]
   ...
   DNS = 2606:4700:4700::1111, 2001:4860:4860::8888
   ```
   页面 DNS 模式选“使用配置中的 DNS”。`dnsmasq.postconf` 会把路由器 dnsmasq 的上游清空并改为上述 IPv6 DNS（路由器的 DNS 查询也经 `wg0` 发出），避免 ISP DNS 污染（污染时 `www.google.com` 会解析到 `2001::1` 等假地址）。
2. 页面“LAN IPv6 前缀”填一个 `/64`，保存应用。两种填法都实测可用：
   - **推荐**：填服务端路由给你的 `/56` 里切出的一个 `/64`（route64 当前为 `2a11:6c7:330a:7600::/56`，生产用 `2a11:6c7:330a:7601::/64`）。`wgctl` 给 br0 挂该前缀的 `::1/64`，地址与隧道 `Address` 分离，不需要改主路由；`/56` 由 route64 路由到隧道 `::2`，设备拿真实公网地址，**公网可主动访问设备**（防火墙已放行 `wg0 → br0`，如不需要请自行收紧）。
   - **备选**：填配置 `Address` 所在的 `/64`（`2a11:6c7:f49:a76::/64`）。此时 `::1` 是远端网关，`wgctl` 会避开它给 br0 选 `::3/64` 并把该 `/64` 主路由从 `wg0` 改到 br0；可用但属于绕路写法，且该 `/64` 不是路由给你的网段，公网入站不可靠。
3. 设备通过 dnsmasq RA 获得该前缀地址；其它前缀（旧运营商 `2409:...`、`fd99:1::`、以及隧道自身 `/64`）被 `ra-deprecate` 弃用；Windows `Find-NetRoute` 自动选中新前缀源；设备访问 Google/YouTube 等 IPv6 站点经 `wg0` 出口。
4. **限制**：route64 是 IPv6-only 隧道，没有 IPv4；纯 IPv4 网站仍走宽带直连。需要设备所有流量（IPv4+IPv6）都像 XrayLite 那样走代理时，需要一份带 IPv4 的 WireGuard 配置（`AllowedIPs` 含 `0.0.0.0/0`）或切回 XrayLite。

### 3.6 与 XrayLite 互斥

启动前检查：

- `ps w` 中是否存在 `/koolshare/bin/xray`、`xray run -config`、`/koolshare/bin/xl_dns`、`xl_dns -c`（已排除 `grep` 自身进程，避免误判）；
- `dbus get xraylite_basic_enable` 是否为 `1`。

命中则打印提示、把 `wglite_basic_enable` 置 0 并返回失败，不触碰 XrayLite 配置。需用户先关闭 XrayLite，再启用 wglite。

### 3.7 状态探测（每分钟延迟）

页面只报「正常 / 异常 / 停止」三态，判定依据是延迟探测而不是进程列表：

- cron `wglite_mon` 每分钟运行 `/koolshare/scripts/wglite_probe.sh`；
- 未启用或 `wg0` 不存在 → `wglite_status_state=stopped`；
- 存在时从 `wg0` 源地址 `ping6 2606:4700:4700::1111`（3 包、2 秒超时），取平均往返延迟写入 `wglite_status_ms`；有回包记 `ok`，无回包记 `fail`；
- 同时写入 `wglite_status_detail`（人读描述）与 `wglite_status_time`（检测时刻）。

页面启动时读这些 dbus 值显示「正常 · 延迟 xx ms」，失败显示「异常」，未启用显示「停止」；详细状态（握手、流量、路由、防火墙、DNS、dnsmasq）全部放在「日志」选项卡，由 `wglite_status.sh` 输出。启动校验失败时 `wglite_config.sh` 会立即把状态写成异常，不等下一分钟探测。

---

## 4. 安装 / 升级 / 卸载

### 4.1 软件中心离线安装

在项目根执行：

```sh
sh pack.sh          # 生成 wglite.tar.gz（根目录为 wglite/）
```

把 `wglite.tar.gz` 上传到路由器 `/tmp/`，在软件中心离线安装，或手动：

```sh
rm -rf /tmp/wglite && tar xzf /tmp/wglite.tar.gz -C /tmp
sh /tmp/wglite/install.sh
```

安装脚本会：

- 校验 `uname -m` 为 `armv7l`；
- 停掉旧 wglite（若存在）；
- 复制 `bin/` 到 `/koolshare/bin`，脚本到 `/koolshare/scripts`，页面、图标；
- 复制 `dnsmasq.postconf` 到 `/koolshare/wglite/`；
- 向 `/jffs/scripts/wan-start` 追加 `sh /koolshare/scripts/wglite_boot.sh`；
- 向 `/jffs/scripts/nat-start` 追加 `sh /koolshare/scripts/wglite_config.sh nat-start`（均先删旧行去重）；
- 写 `dbus` 默认值及 `softcenter_module_wglite_*` 注册信息。

安装后到「软件中心」刷新即可看到 WireGuard 插件。

### 4.2 页面使用

1. 先在 XrayLite 页面关闭 XrayLite。
2. 打开 WireGuard 页面，导入或粘贴 `.conf`。
3. DNS 模式一般保持 `使用配置中的 DNS`；要让设备 DNS 也走隧道并避开污染，在配置 `[Interface]` 里加 `DNS = 2606:4700:4700::1111`（可再加 `2001:4860:4860::8888`）。需要完全沿用路由器 DNS 则选 `保持路由器当前 DNS 设置`。
4. LAN IPv6 前缀：要让局域网设备走隧道就填一个 `/64`。推荐填服务端路由给你的 `/56` 里切出的一个 `/64`（route64 如 `2a11:6c7:330a:7601::/64`）；也可以直接填隧道 `Address` 所在的 `/64`（如 `2a11:6c7:f49:a76::/64`）；只有完全不需要设备经隧道时才留空。
5. 打开「启用」开关（iPhone 式滑动开关，不是复选框）→ **拨动即立即启动或停止**，按已保存的配置执行，无需再点保存；开机时会按这个开关状态自动启动/保持关闭。只有**修改了配置**（配置文本、DNS 模式、LAN IPv6 前缀）才需要点「保存并应用」——未改动时该按钮是灰色不可按的；改动后按钮点亮，点击保存并应用（若开关为开则同时用新配置重启）。拨动开关时若检测到有未保存的改动，会先弹窗确认「是否先保存再执行」，避免误操作。

页面结构：

- **运行状态卡**：只显示「正常 · 延迟 xx ms」「异常」「停止」三态，延迟来自每分钟探测（见 3.7）；未启用为停止，探测失败为异常。
- **设置选项卡**：启用开关（拨动即启停）、配置文本框（可直接粘贴或导入 `.conf`）、DNS 模式、LAN IPv6 前缀、保存并应用（仅在配置改动时可点）。
- **日志选项卡**：完整状态与脚本输出（握手、流量、路由、LAN 策略、路由器 IPv6 出口、DNS/dnsmasq 接管情况），可手动刷新。
- 各项说明以鼠标悬停提示（tooltip）呈现，页面本身不堆长文字。

### 4.3 命令行

```sh
sh /koolshare/scripts/wglite_config.sh apply     # 按 enable 开关应用或停止
sh /koolshare/scripts/wglite_config.sh start|stop|restart
sh /koolshare/scripts/wglite_config.sh nat-start # 防火墙/WAN 重连后恢复
sh /koolshare/scripts/wglite_config.sh boot      # 开机等待网络后启动
sh /koolshare/scripts/wglite_status.sh           # 文本状态
```

日志/运行文件：`/tmp/wglite/{daemon.log,up.log,restore.log,parse.err,decode.err,state,ra.log,watchdog.log,crash.log,relayd.cmd,overcommit.orig}`；锁 `/tmp/wglite.lock`；cron 任务 `wglite_wd`（看门狗）、`wglite_mon`（延迟探测）。

### 4.4 卸载

软件中心卸载，或执行：

```sh
sh /koolshare/scripts/uninstall_wglite.sh
```

卸载会停止 wglite、清理 `/tmp/wglite`、`wg0` 套接字、dnsmasq 配置与属于 wglite 的 `dnsmasq.postconf` 软链（只删指向 `/koolshare/wglite/dnsmasq.postconf` 的链接，不覆盖/不删除 XrayLite 的软链）、二进制/脚本/页面/图标/钩子行与 `wglite*`/`softcenter_module_wglite*` dbus 键。不影响 XrayLite 文件与配置。

---

## 5. 构建

公共工具链：`D:/Documents/Buddy/toolchains/`（见其 `README.md`：Zig 0.17.1、UPX 3.94、Go 1.27.5、Rust 1.100.1 在 `~/.cargo`）。

### 5.1 wgctl

```sh
cd tools/wgctl
cargo test --release          # 6 个单元测试
./build-arm.sh --upx          # target/armv7-unknown-linux-musleabi/release/wgctl.upx
cp target/armv7-unknown-linux-musleabi/release/wgctl.upx ../../wglite/bin/wgctl
```

注意：R6300v2 必须 `armv7-unknown-linux-musleabi`（软浮点），UPX 使用 3.94 `--lzma -9`。

### 5.2 wireguard-go

```sh
cd tools/wireguard-go
WG_SRC=/path/to/wireguard-go-checkout ./build-arm.sh
# 不指定 WG_SRC 时会 git clone 官方仓库到临时目录
```

脚本会 checkout 基线 `b3bc704ef0ee21a36298601a9e1e5ff90377ac52`、打上 `legacy-sendmmsg.patch`、交叉编译 ARMv5、UPX 压缩并复制到 `wglite/bin/wireguard-go`。已验证补丁可干净应用到基线源码，当前产物 md5 为 `2a670625945cab38227d4d92eccab348`。

### 5.3 ra-deprecate

```sh
cd tools/ra-deprecate
./build-arm.sh      # Zig cc -target arm-linux-musleabi -Os -static -s -> ../../wglite/bin/ra-deprecate
```

### 5.4 打包

```sh
sh pack.sh      # 输出 wglite.tar.gz
```

---

## 6. 已完成的实机验证（2026-12-19，R6300v2 192.168.50.1）

1. **纯用户态双栈隔离测试**：两个 `wireguard-go` 实例（IPv4+IPv6 地址、PSK、Keepalive）经 `wgctl` 下发 UAPI，握手成功，`status`/`--json` 正常，清理干净。
2. **XrayLite 互斥**：XrayLite 启用/运行时 `wglite` 拒绝启动并自动置 `enable=0`，不启动进程、不加规则。
3. **真实 route64 IPv6 配置测试**（IPv6-only：`Address` 为 `/64`，`AllowedIPs ::/1, 8000::/1`，IPv4 Endpoint，文件尾部带一行裸 `ping ...`）：
   - 配置校验通过，裸行被忽略并给出 warning；
   - UAPI 下发、握手成功（`最近握手 0 秒前`，有收发字节）；
   - 路由器 `ping6` 隧道网关与该配置注释中的地址成功；
   - 路由器 `ping6 2606:4700:4700::1111` 经 `wg0` 成功（主默认 metric 1024 = wg0）；
   - 路由器 `ping6` 局域网 `2409:...` 主机成功，`wg0` 计数不增长，LAN IPv6 未被导入隧道；
   - 主机强制从以太网全局源地址访问外网 IPv6 得到不可达（`table 319 unreachable default` 生效），不会经隧道泄漏；
   - 路由器 IPv4（`223.5.5.5`、WAN 网关）保持直连正常；
   - 停止后：`wg0` 消失、主表 IPv6 默认/`table 319/320`/`ip rule`/`iptables`/`ip6tables` 规则全部清理，dnsmasq 无残留。
4. **nat-start 恢复 / 幂等性**：连续执行 `nat-start` 与重复 `apply`，规则条数稳定无重复，主默认/回退表/WAN 规则/防火墙完整重建。
5. **DNS `conf` 模式（合成配置）**：`/jffs/scripts/dnsmasq.postconf` 正确接管，`/etc/dnsmasq.conf` 变为无 `resolv-file`/`servers-file`、`no-resolv` + `server=<配置 DNS>`，`dnsmasq --test` 通过；停止后软链与配置移除、恢复系统原设置。
6. **route64 让局域网设备经隧道上网（2026-12-19 01:10-01:40）**：
   - 在配置中加入 `DNS = 2606:4700:4700::1111, 2001:4860:4860::8888`，页面 LAN IPv6 前缀填 `2a11:6c7:f49:a76::/64`；
   - `wgctl` 在 br0 添加 `2a11:6c7:f49:a76::3/64`，删除 wg0 的 connected `/64` 主路由，策略路由 `from 2a11...::/64 table 320`，转发 `to 2a11...::/64 main`；
   - 停用 `6relayd`（停止 wglite 自动恢复），`ra-deprecate` 弃用 `2409:8a20:c90:eae0::/64` 与 `fd99:1::/64`；Windows 局域网主机旧地址变 Deprecated，`Find-NetRoute` 选择 `2a11` 源；
   - 局域网主机不指定源地址访问 `https://www.google.com`、Google 搜索、`https://www.youtube.com` 均 HTTP 200，本地源为 `2a11:6c7:f49:a76:...`，`wg0` 计数与 conntrack 显示 IPv6 443 流量经隧道；DNS 走隧道后 `www.google.com` 返回真实 AAAA（未配置 DNS 前被污染为 `2001::1` 导致打不开）；
   - 停止/恢复回归：停止 wglite 会移除 RA 配置/地址/规则并恢复 6relayd；重新启用后 6relayd 再次暂停、RA 助手重发；`nat-start` 连续执行无报错、状态/路由/防火墙/DNS 路由完整保留；
   - 修复：`wgctl` `add_route` 兼容 BusyBox IPv6 已存在路由（先检测再添加）；`--restore 1` 失败不再调用 `down` 清理在线隧道；LAN 前缀与隧道同 `/64` 的主路由/地址处理。
7. **新 UI 与延迟探测（2026-12-19 11:20-11:56）**：
   - `wglite_probe.sh` + cron `wglite_mon` 生效：实测 `wglite_status_state=ok`、`wglite_status_ms=52~56`、检测时刻正常刷新；
   - 系统 Edge（headless + CDP）实测页面：状态卡「正常 · 延迟 52 ms · 11:46 检测」、滑动开关、4 处悬停提示、设置/日志两个选项卡均正常，日志页输出完整状态（握手 54 秒前、接收 46.23 MiB / 发送 11.77 MiB）；
   - 页面无 4xx/5xx 请求、无 JS 异常（仅有路由器自身脚本触发的 `unload` permissions policy 提示，与本插件无关）；
   - 路由器部署文件与仓库一致：`Module_wglite.asp` `aa190efd4500064ad3a10261ef38e60c`、`wglite_config.sh` `724d5d978293e29033f81a5587418cd7`、`wglite_probe.sh` `1afdeb69d28fcbd33d1e236361b834d5`、`wglite_watchdog.sh` `2c18037bf954802147669fc9aff7d313`；
   - 离线包重新打包：`wglite.tar.gz` 1,293,696 B md5 `beb8b0059b120094b67ce7f300037954`。
8. **改用 route64 路由的 /56（2026-12-19 12:33）**：
   - manager 给出的 `/56` 为 `2a11:6c7:330a:7600::/56`（含 `7600`–`76ff` 共 256 个 `/64`），生产选 `2a11:6c7:330a:7601::/64` 填页面 LAN IPv6 前缀；
   - 应用日志：br0 加 `2a11:6c7:330a:7601::1/64`、策略 `from 2a11:6c7:330a:7601::/64 table 320 (pref 3100)`、排除 `to 2a11:6c7:330a:7601::/64 main (pref 3000)`，`wg0` 仍为 `2a11:6c7:f49:a76::2/64` 且**不再需要**删除 wg0 主路由；
   - `ra-deprecate` 现在同时弃用 `2409:8a20:c90:eae0::/64`、隧道自身 `2a11:6c7:f49:a76::/64` 与 `fd99:1::/64`（`collect_old_prefixes` 增加读取 `wg0` 路由），旧地址全部变 Deprecated；
   - 连通性：路由器 `ping6 -I 2a11:6c7:330a:7601::1 2606:4700:4700::1111` 3/3（avg 62.8 ms），证明 `/56` 确由 route64 路由到隧道 `::2`；局域网 Windows 主机获得 `2a11:6c7:330a:7601:...`（Preferred，旧前缀 Deprecated），`curl -6` 访问 Google HTTP 200、YouTube HTTP 200（本地源为新前缀），IPv4 仍直连 `192.168.50.38`；
   - 探测：`wglite_status_state=ok`（ms 107–148）；页面与 `wglite_config.sh` 已同步部署。

---

## 7. 已知限制与注意事项

- **IPv6 Endpoint**：需要路由器已有可用的 IPv6 上游默认路由，否则跳过路由器 IPv6 出口设置并在日志提示（避免外层流量回环）。
- **IPv6 LAN 前缀 / NAT66**：内核 2.6.36 无 `ip6table_nat`，LAN IPv6 不做 NAT66，设备直接拿公网地址。推荐填服务端路由给你的 `/56` 里切出的一个 `/64`（地址与隧道分离，插件给 br0 挂 `::1/64`）；route64 这类隧道 `Address` 所在 `/64` 也可用（插件自动避开远端网关 `::1` 用 `::3/64` 并调整主路由）。**注意入站**：填 `/56` 里的 `/64` 后，该前缀由服务端路由到隧道，插件防火墙又放行 `wg0 → br0`，局域网设备可被公网主动访问（route64 侧入站可达性为 best-effort）；如不需要，请在 `ip6tables` 自行收紧（例如只保留 ESTABLISHED,RELATED 与 ICMPv6）。
- **旧前缀与 6relayd**：只要填写 LAN IPv6 前缀，插件会暂停 `6relayd` 并弃用旧 ISP `/64` 与旧 `fd99:1::/64`；停止 wglite 时恢复 `6relayd`。若固件其他脚本重启 `6relayd`，`nat-start` 会再次暂停它。设备上旧地址从 Preferred 变为 Deprecated 最多需等一个 RA 周期（启动时立即连发 3 次，之后每 60s；`ra.log` 可查）。
- **IPv4**：route64 是 IPv6-only 隧道，设备 IPv4 仍是直连（Google/YouTube 可通过 IPv6 访问）；需要设备全流量（IPv4+IPv6）代理时，用带 `AllowedIPs = 0.0.0.0/0` 的 WireGuard 配置，或切回 XrayLite。
- **DNS 污染**：配置里没有 `DNS` 时 `conf` 模式不会改路由器 DNS，设备会拿到被污染的地址（如 `www.google.com -> 2001::1`）；请加 `DNS = 2606:4700:4700::1111`（可再加 `2001:4860:4860::8888`）并选“使用配置中的 DNS”。
- **配置项兼容性**：`PostUp/PostDown/PreUp/Table/SaveConfig/Fwmark` 等只 warning 不执行；不要依赖 wg-quick 钩子。DNS 只接受 IP 字面量（与 wg-quick 一致）。
- **无多配置**：单份配置保存于 `wglite_basic_conf`，切换配置即重启接口。
- **MTU**：默认 1420，可配置 576–1500；TCP MSS clamp 已处理，UDP 大包受 MTU 限制。
- **性能 / CPU**：R6300v2 的 ARMv7 无 VFP/NEON（`Features: swp half thumb fastmult edsp`），`wireguard-go` 只能用 `GOARM=5` 纯软件运算；2.6.36 无 `sendmmsg`，发送仍逐包系统调用。接收端已用 `recvmmsg` 批量收包降低系统调用开销，但高流量（约 30 Mbps 以上）时 `wireguard-go` 仍会占用 1 个以上 CPU 核，这是平台与用户态实现的硬限制。
- **开机顺序 / 防火墙扩展模块**：固件 `wan-start` 早于防火墙初始化，`xt_comment`、`ip6table_mangle`、`ip6table_filter` 可能尚未加载，导致所有带 `-m comment --comment wglite` 的防火墙规则添加失败（`No chain/target/match by that name`）。插件在 `up`/恢复前会先 `modprobe` 这些模块；`boot` 首次应用失败且开关仍为 1 时会在 6 秒后自动重试一次；`nat-start` 在防火墙重载后也会恢复规则。若设备只能 `ping6` 不能访问 TCP 网站，先检查 `ip6tables -S | grep wglite` 是否有规则。
- **内存 / Go 运行时**：R6300v2 默认 `vm.overcommit_memory=2`（`CommitLimit` 约 125 MB、无 Swap），而 `wireguard-go` 作为 Go 程序会映射几十 MB 仅部分触碰的虚拟内存，严格承诺下会触发 `fatal error: runtime: out of memory`。插件在启动 `wireguard-go` 前临时把 `vm.overcommit_memory` 设为 `1`（原值保存在 `/tmp/wglite/overcommit.orig`，停止时恢复），并以 `GOGC=50 GOMEMLIMIT=48MiB` 限制 Go 堆；另有 cron 任务 `wglite_wd` 每分钟运行 `wglite_watchdog.sh`，发现进程或 `wg0` 消失时自动重新 `apply`（崩溃时会保留 `daemon.log` 头部到 `/tmp/wglite/crash.log`，恢复记录在 `/tmp/wglite/watchdog.log`）。
- **内核模块**：依赖 `tun.ko`；若固件无该模块或 `/dev/net/tun` 无法创建，启动会报错。
- **页面刷新**：依赖 Koolshare `applydb.cgi` + `/cmdRet_check.htm` 机制，与 XrayLite/Tailscale 380 插件一致。

---

## 8. 故障排查

| 现象 | 排查 |
|---|---|
| 启用时提示与 XrayLite 冲突 | 在 XrayLite 页面关闭并确认 `dbus get xraylite_basic_enable` 为 0；`ps w \| grep -E 'xray run\|xl_dns' \| grep -v grep` 应无输出 |
| 启动失败 | `sh /koolshare/scripts/wglite_config.sh apply` 看日志；`cat /tmp/wglite/parse.err /tmp/wglite/up.log /tmp/wglite/daemon.log` |
| 运行一段时间后隧道断开 / 进程消失 | 新版插件已自动恢复：`tail -n 30 /tmp/wglite/watchdog.log`；`cat /tmp/wglite/crash.log` 可见上次崩溃原因。若为 `fatal error: runtime: out of memory`，确认 `cat /proc/sys/vm/overcommit_memory` 为 1（wglite 运行时应为 1）以及 `wglite_basic_enable=1`；`cru l` 应有 `wglite_wd` |
| 从未握手 | 检查 Endpoint 解析/可达、`wgctl status`、防火墙；`ping` 对端 IP 或域名；查看 `daemon.log` 是否有 `sendmmsg`/`recvmmsg` 等错误（若出现说明内核兼容或二进制不匹配） |
| 无 IPv6 外网 | `ip -6 route show default` 应显示 `default dev wg0 metric ...`；`ip -6 route show table 319` 应有 WAN 回退或 unreachable；`ip -6 rule show` 应有 `3110 iif br0 lookup 319` |
| 路由器重启后设备只能 ping 不能开网页 | 多为开机时防火墙模块未加载，规则添加失败：检查 `ip6tables -S \| grep wglite` 与 `/tmp/wglite/up.log` 是否报 `No chain/target/match`；执行 `modprobe xt_comment ip6table_mangle ip6table_filter` 后 `sh /koolshare/scripts/wglite_config.sh apply`，新版脚本已自动预加载 |
| LAN IPv6 仍不进隧道 | 确认已填 LAN `/64`（route64 填 `Address` 所在 `/64`）且 `ip -6 rule show` 有 `from <前缀> lookup 320`；`/jffs/configs/dnsmasq.d/wglite.conf` 存在；`ps w \| grep -E '6relayd\|ra-deprecate'` 应只有 `ra-deprecate` 且 `/tmp/wglite/ra.log` 有发送记录 |
| 设备能连但打不开 Google | 检查是否 DNS 被污染：`nslookup www.google.com 127.0.0.1` 应返回真实 AAAA（`2001:4860:...`）而非 `2001::1`；需要配置里加 `DNS = 2606:4700:4700::1111, 2001:4860:4860::8888`；`curl.exe --noproxy "*" -s -o NUL -w "%{http_code} %{local_ip}\n" https://www.google.com` 在局域网设备应为 200 且 `local_ip` 为隧道前缀 |
| 局域网设备还选旧前缀 | 运行 `sh /koolshare/scripts/wglite_status.sh` 看「旧 IPv6 前缀弃用」「系统 IPv6 中继(6relayd)」；重启应用或等 60s 内 RA 生效；查看 `cat /tmp/wglite/ra.log` |
| DNS 未按配置生效 | `ls -l /jffs/scripts/dnsmasq.postconf` 应指向 `/koolshare/wglite/dnsmasq.postconf`；`grep -E 'no-resolv\|server=' /etc/dnsmasq.conf`；确认 DNS 在 AllowedIPs 内且 `ip route show \| grep <dns>` 有主机路由 |
| 停用后仍有残留 | 再次执行 `sh /koolshare/scripts/wglite_config.sh stop`；`ip rule show`、`ip -6 rule show`、`ip route show table 319/320`、`iptables -S | grep wglite` 检查；最后手段执行卸载脚本后重装 |

全局状态检查：

```sh
sh /koolshare/scripts/wglite_status.sh
/koolshare/bin/wgctl status --iface wg0 --json
cat /tmp/wglite/state
```
