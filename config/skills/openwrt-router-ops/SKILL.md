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
- **设备 / 系统**：TP-Link TL-7DR7299 v1 / ImmortalWrt 24.10-SNAPSHOT `r0-07525c98`（PadavanOnly `ImmortalWrt-798x-24.10`，Target `mediatek/filogic_hwifi_a73`，内核 `6.6.159`，`CONFIG_PSTORE_RAM=y`，非重度 DEBUG 内核）。
- **无线驱动与固件**：MT7992 `mt_wifi7` + `mtk_hwifi` 驱动栈（`6.6.159.TEST`）+ WM/WA/DSP FW `20260310` + WO FW `20240523`。
- **DNS 链路**：`dnsmasq`（`ujail` 沙箱，`:53`，`cachesize=0`，劫持 `br-lan`/`wg0` 的 IPv4/IPv6 TCP+UDP 53）→ `AdGuardHome`（`127.0.0.1:5335`，`use_private_ptr_resolvers: false` 防私网 PTR 回环）→ 阿里直连 DoH（`223.5.5.5` / `223.6.6.6`）。
- **转发加速与 QoS**：MediaTek HNAT + WED0（`WHNAT=1`，`fast_bind_pkt=30`，IPv6 HNAT 开）+ `mtk_qos` 硬件 QDMA `coprocessor_4x`（DPI + PCE）+ `fw4` 软件 `flowtable` 兜底；CPU 调频保持 `performance`（`1.8 GHz`）。
- **Web 与管理面**：`uhttpd.main` 仅绑定 LAN/WG/回环/ULA 地址提供 HTTP `:80` + HTTPS `:443`（EC P-256 自签证书，`redirect_https='0'`）；`ttyd` 默认关闭禁用；`/etc/rc.local` 调用 `/root/crash-archive.sh` 归档 pstore。

## 3. 已知硬件/驱动注意事项、定制补丁台账与核验命令
1. **MT7992 `WTBL 257`（BMC 广播/组播表项）历史缺陷与现状**：
   - 旧版 FW `20240805` 下开启 `PMFMFPC=1`（WPA3-SAE）会导致 `WTBL 257` 停在 `KID:0 / CIPHER_PGTK:0` 引起无线广播/IPv6 NDP 全挂。
   - 升级至 `hwifi` + FW `20260310` 后已修复，5G `encryption='sae'` 实测 `iwpriv rai0 show wtbl=257` 为 `KID:1 / CIPHER_PGTK:4 / CIPHER_IGTK:1 / Key Loc 0/1:0/1`。升级固件后仍应按此命令复核。
   - 当前 `TEST` 驱动与 `20260310` FW 存在少量 `uni_event_all_sta_validate_entries: entry stride mismatch` 日志告警，不影响主数据面，随上游更新观察。
2. **慎用触发全信道扫描或频繁 `wifi reload`**：
   - `iwinfo` 扫描会触发无线中断；避免无必要的 `wifi reload`。
3. **Overlay 定制补丁台账（`sysupgrade` 后必复核）**：
   - `/sbin/mtwifi_cfg`：本地添加了 `hnat_quiesce_for_hwifi()` / `hnat_restore_after_hwifi()`，在 `mtk_hwifi` 重载前后先关停 HNAT 排空 300ms 再恢复并重载 `mtk-qos`/`smp.sh`。
   - `/www/luci-static/resources/network.js`：`iface_patterns_wireless` 补入了 `/^ra[xiyez]?\d+/` 和 `/^apcli[xiyez]?\d+/`。
   - `/etc/opkg/distfeeds.conf`：`immortalwrt_core` 因 `filogic_hwifi_a73` 为 PadavanOnly 自定义 target 在公共镜像站 404，已注释停用（切勿改为标准 `mediatek/filogic` 安装不匹配的 `kmod-*`）。
4. **LuCI / `uhttpd` 文件权限红线**：
   - 写入 `/www/luci-static/` 与 `/usr/share/ucode/luci/` 前确保 `umask 022`（`uhttpd` 要求静态资源至少 `0644` 具 `o+r`）；更新带 `.gz` 静态资源时必须同步重压。
   - `/srv/wol/cgi-bin/wake` 需保留 `0701`（`uhttpd` CGI 安全校验要求 `o+x`），Token 隔离在 `0600 /etc/wol-wake.token`。
