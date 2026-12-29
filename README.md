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

1. 安装 / 重置
2. 修改端口 / 域名
3. 查看链接信息（IPv4 / IPv6 `tg://proxy` 链接）
4. 更新脚本
5. 重启服务
6. 停止服务
7. 卸载

## 主要路径

- 快捷命令：`/usr/local/bin/mtp`
- Go 二进制：`/usr/local/bin/mtg`
- Python 目录：`/opt/mtprotoproxy`
- 配置文件：`/etc/mtg/config`、`/etc/mtg/mtg.toml`（Go 版，默认 `tolerate-time-skewness = "30s"` 以兼容时钟略有偏移的服务器）
- 服务名：`mtg`
