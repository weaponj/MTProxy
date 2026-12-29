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

输入 `0` 退出。重装和卸载默认取消，输入 `y` 确认。

## 主要路径

- 快捷命令：`/usr/local/bin/mtp`
- Go 二进制：`/usr/local/bin/mtg`
- Python 目录：`/opt/mtprotoproxy`
- 配置文件：`/etc/mtg/config`、`/etc/mtg/mtg.toml`（Go 版，默认 `tolerate-time-skewness = "30s"` 以兼容时钟略有偏移的服务器）
- 服务名：`mtg`
