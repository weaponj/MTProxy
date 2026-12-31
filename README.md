# MTProxy

MTProxy（Go / Python）一键安装与管理脚本（当前版本 `2026.12.29`）。

## 一键安装

```bash
bash <(curl -LfsS https://raw.githubusercontent.com/weaponj/MTProxy/main/mtp.sh)
```

安装完成后，直接输入 `mtp` 即可打开管理菜单。

## 支持环境

- 系统：CentOS 7+ / Debian 8+ / Ubuntu 16+ / Alpine
- Init：Systemd / OpenRC
- 核心：Go 版（[9seconds/mtg](https://github.com/9seconds/mtg)）/ Python 版（[alexbers/mtprotoproxy](https://github.com/alexbers/mtprotoproxy)）

## 菜单功能

首页显示系统、服务状态、核心、端口和伪装域名，不显示密钥。保留原有快捷编号：

1. 安装 / 重装或切换核心
2. 重设端口 / 域名（沿用重装流程，会更换密钥）
3. 查看代理链接（IPv4 / IPv6）
4. 更新管理脚本
5. 启动 / 重启服务
6. 停止服务
7. 卸载 MTProxy
8. 查看最近 50 条服务日志（OpenRC 需已有日志文件）
9. 配置、更换或清除赞助频道 TAG（仅 Python）
10. 只读诊断：服务、TCP 监听、Fake-TLS 密钥与域名、当前及可用拥塞控制算法

输入 `0` 退出。重装和卸载默认取消，输入 `y` 确认。

## 主要路径

- 快捷命令：`/usr/local/bin/mtp`
- Go 二进制：`/usr/local/bin/mtg`
- Python 目录：`/opt/mtprotoproxy`
- 配置文件：`/etc/mtg/config`、`/etc/mtg/mtg.toml`（Go 版，默认 `tolerate-time-skewness = "30s"` 以兼容时钟略有偏移的服务器）
- 服务名：`mtg`

## 端口与连接

新装默认优先 TCP 443，已占用则选 8443，再冲突则尝试随机高端口。重装默认沿用原端口。域名只填主机名，不含协议、端口或路径。两种核心均使用 `ee` + 32 位十六进制随机值 + 域名十六进制编码，长度随域名变化。菜单 3 显示 `tg://` 和 IPv4 `https://t.me/proxy` 链接，链接含密钥，请勿公开日志或截图。仅检测到公网 IPv6 和对应端口 IPv6 监听时才尝试生成 IPv6 链接。

连接超时先选 10，再看 8。监听不代表外网可达，还需检查云安全组、系统防火墙、NAT 端口映射和服务器时间。BBR 属于主机级设置，脚本只显示状态，不改 sysctl。

## 赞助频道（Python）

向 [@MTProxybot](https://t.me/MTProxybot) 发送 `/newproxy`，按提示注册。若要求 32 位原始密钥，使用 `/etc/mtg/config` 中的 `RAW_SECRET`，不要把整个 `ee` 链接当成 TAG。选菜单 9 输入机器人返回的 32 位十六进制 TAG，再通过 `/myproxies` → Set promotion 选择频道。是否展示由 Telegram 决定。

修改 TAG 不换密钥。服务运行时会短暂重启，重启检查失败则还原配置；已停止时只保存。清除输入 `0`。启用 TAG 后 Python 核心默认走 Telegram 中间代理，连接异常时可清除对比。重装会重置配置，需重新核对注册信息。mtg v2 不支持 TAG。

## Docker Compose（独立部署 Go 版）

使用 Docker Compose v2，在完整仓库的 `docker/` 目录执行，与宿主机菜单二选一，不要占用相同端口：

```bash
cd docker
bash init.sh azure.microsoft.com
# 默认对外 TCP 443；如需改用 8443，在此目录的 .env 中设置 MTP_PORT=8443
docker compose up -d
docker compose ps
docker compose logs --tail 30
```

`init.sh` 在本地通过 mtg 镜像生成 `config.toml`，已有文件不会覆盖。容器内固定监听 3128。客户端填服务器公网地址、实际对外端口和 `config.toml` 的 `secret`。请自行放行对外 TCP 端口。停止用 `docker compose down`，保留配置文件即可复用密钥。此部署不受 `mtp` 管理。
