---
name: openwrt-router-ops
description: >-
  Troubleshooting and maintenance runbook for the user's home OpenWrt/ImmortalWrt router
  (192.168.6.1, TP-Link TL-7DR7299 v1, MT7988A + MT7992 mt_wifi). Use whenever the user
  asks to inspect, debug, or modify LuCI, Wi-Fi, IPv6, DNS/AdGuardHome, HNAT, firewall,
  or firmware stability via SSH.
---

# OpenWrt / ImmortalWrt 路由器运维手册（192.168.6.1）

## 1. SSH 连接与 Windows/BusyBox 防坑
- **目标主机**：`root@192.168.6.1`（Dropbear 仅开启公钥认证，已禁用密码登录）。
- **本机私钥路径**：`C:\Users\1\Documents\deepseek-harness\default-workspace\id_ed25519_router`
- **多行命令标准写法（防 PowerShell 引号破坏与 CRLF 报错）**：
  ```powershell
  $k = "C:\Users\1\Documents\deepseek-harness\default-workspace\id_ed25519_router"
  $cmd = @'
  # remote sh commands here
  '@
  $cmd | ssh -i $k -o BatchMode=yes root@192.168.6.1 "tr -d '\r' | sh -s"
  ```
- **BusyBox 环境注意事项**：
  - `ping` / `ping6` 必须加 `-w <秒数>` 总超时（例如 `ping6 -c 3 -w 4 <addr>`），单用 `-W` 在无响应时可能阻塞。
  - 无 `diff` / `tcpdump`，对比文件可用 `awk` 或 `cmp`。

## 2. 硬件与当前架构基线
- **设备 / 系统**：TP-Link TL-7DR7299 v1 / ImmortalWrt 24.10-SNAPSHOT（MT7988A + MT7992 闭源 `mt_wifi.ko` + FW `20240805`）。
- **DNS 链路**：`dnsmasq`（`:53`，`cachesize=0`，劫持 `br-lan`/`wg0` 的 IPv4/IPv6 TCP+UDP 53）→ `AdGuardHome`（`127.0.0.1:5335`，`use_private_ptr_resolvers: false` 防私网 PTR 回环）→ 阿里直连 DoH（`223.5.5.5` / `223.6.6.6`）。
- **转发加速**：MediaTek HNAT + WED（`WHNAT=1`，`bind_rate=30`）；CPU 调频保持 `performance`（避免 `schedutil` 高频跳频诱发无 pstore 硬重启）。

## 3. 已知硬件/驱动坑与核验命令
1. **MT7992 `WTBL 257`（BMC 广播/组播表项）PMF/WPA3 缺陷**：
   - 在当前闭源 `mt_wifi` + FW `20240805` 下，只要开启 `PMFMFPC=1`（`sae` 或 `sae-mixed`），`WTBL 257` 会停留在 `KID:0 / CIPHER_PGTK:0 / Key Loc 8191/0`，导致所有 Wi-Fi 二层广播（ARP）与组播（IPv6 NDP、mDNS）100% 失效、无线 IPv6 卡死 `SYN_RECV`。
   - 保持 `encryption='psk2'`（`WPA2PSK AES`, `PMFMFPC=0`）时恢复正常。
   - 核验命令：`iwpriv rai0 show wtbl=257`（确认 `KID:1`、`CIPHER_PGTK:4`、`Key Loc 0/1:0/8191`）+ 删缓存实测 IPv4 ARP 与 IPv6 组播 NDP。
2. **慎用触发全信道扫描或频繁 `wifi reload`**：
   - `iwinfo` 扫描会触发 `mt_wifi` 约 2.7 秒无线中断；频繁 `wifi reload` 在当前 DEBUG 内核下存在偶发硬重启风险。
3. **LuCI / `uhttpd` 文件权限红线**：
   - 写入 `/www/luci-static/` 与 `/usr/share/ucode/luci/` 前确保 `umask 022`（`uhttpd` 要求静态资源至少 `0644` 具 `o+r`）；更新带 `.gz` 静态资源时必须同步重压。
   - `/srv/wol/cgi-bin/wake` 需保留 `0701`（`uhttpd` CGI 安全校验要求 `o+x`），Token 隔离在 `0600 /etc/wol-wake.token`。
