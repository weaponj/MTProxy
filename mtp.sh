#!/usr/bin/env bash
#=========================================================
#   System Required: CentOS 7+ / Debian 8+ / Ubuntu 16+ / Alpine
#   Description: MTProxy (Go & Python) One-click Installer
#=========================================================

Red="\033[31m"
Green="\033[32m"
Yellow="\033[33m"
Blue="\033[34m"
Nc="\033[0m"

# 取消严格模式
set +u

BIN_PATH="/usr/local/bin/mtg"
PY_DIR="/opt/mtprotoproxy"
MTP_CMD="/usr/local/bin/mtp"
CONFIG_DIR="/etc/mtg"
SERVICE_NAME="mtg"
INIT_SYSTEM=""
OS_NAME=""
SCRIPT_VERSION="2026.12.29"
SCRIPT_URL="https://raw.githubusercontent.com/weaponj/MTProxy/main/mtp.sh"

check_root() { [[ "$(id -u)" != "0" ]] && echo -e "${Red}错误: 请以 root 运行！${Nc}" && exit 1; }

detect_os_name() {
    if [[ -f /etc/os-release ]]; then
        OS_NAME=$(grep -E '^PRETTY_NAME=' /etc/os-release | head -1 | cut -d= -f2- | tr -d '"')
        [[ -z "$OS_NAME" ]] && OS_NAME=$(grep -E '^NAME=' /etc/os-release | head -1 | cut -d= -f2- | tr -d '"')
    fi
    [[ -z "$OS_NAME" ]] && OS_NAME=$(uname -s)
}

detect_init_system() {
    detect_os_name
    if command -v systemctl >/dev/null 2>&1 && [[ -d /run/systemd/system || -d /etc/systemd/system ]]; then
        INIT_SYSTEM="systemd"
    elif command -v rc-service >/dev/null 2>&1 && command -v rc-update >/dev/null 2>&1; then
        INIT_SYSTEM="openrc"
    else
        echo -e "${Red}错误: 仅支持 Systemd 或 OpenRC 系统。${Nc}"
        exit 1
    fi
}

is_alpine() {
    [[ -f /etc/alpine-release ]] || grep -qi '^ID=alpine' /etc/os-release 2>/dev/null
}

install_base_deps() {
    if is_alpine && command -v apk >/dev/null 2>&1; then
        apk add --no-cache bash curl wget tar gzip iproute2 iptables ca-certificates >/dev/null
    elif command -v apt-get >/dev/null 2>&1; then
        apt-get update && apt-get install -y curl wget tar gzip iproute2 iptables ca-certificates
    elif command -v yum >/dev/null 2>&1; then
        yum install -y curl wget tar gzip iproute iptables ca-certificates
    elif command -v dnf >/dev/null 2>&1; then
        dnf install -y curl wget tar gzip iproute iptables ca-certificates
    fi
}

# --- 服务管理兼容层 ---
write_service_file() {
    local CORE="$1"
    local PORT="$2"
    local SECRET="$3"

    if [[ "$INIT_SYSTEM" == "systemd" ]]; then
        if [[ "$CORE" == "GO" ]]; then
            cat > /etc/systemd/system/${SERVICE_NAME}.service <<EOF
[Unit]
Description=MTProxy Service
After=network.target
[Service]
ExecStart=${BIN_PATH} run ${CONFIG_DIR}/mtg.toml
Restart=always
[Install]
WantedBy=multi-user.target
EOF
        else
            cat > /etc/systemd/system/${SERVICE_NAME}.service <<EOF
[Unit]
Description=MTProxy Service
After=network.target
[Service]
WorkingDirectory=${PY_DIR}
ExecStart=/usr/bin/python3 mtprotoproxy.py config.py
Restart=always
[Install]
WantedBy=multi-user.target
EOF
        fi
    else
        cat > /etc/init.d/${SERVICE_NAME} <<EOF
#!/sbin/openrc-run
name="MTProxy Service"
description="MTProxy Service"
supervisor="supervise-daemon"
respawn_delay=3
respawn_max=0
command_background="yes"
EOF
        if [[ "$CORE" == "GO" ]]; then
            cat >> /etc/init.d/${SERVICE_NAME} <<EOF
command="${BIN_PATH}"
command_args="run ${CONFIG_DIR}/mtg.toml"
EOF
        else
            cat >> /etc/init.d/${SERVICE_NAME} <<EOF
directory="${PY_DIR}"
command="/usr/bin/python3"
command_args="mtprotoproxy.py config.py"
EOF
        fi
        chmod +x /etc/init.d/${SERVICE_NAME}
    fi
}

service_enable() {
    if [[ "$INIT_SYSTEM" == "systemd" ]]; then
        systemctl daemon-reload && systemctl enable ${SERVICE_NAME} >/dev/null 2>&1
    else
        rc-update add ${SERVICE_NAME} default >/dev/null 2>&1
    fi
}

service_restart() {
    if [[ "$INIT_SYSTEM" == "systemd" ]]; then
        systemctl restart ${SERVICE_NAME}
    else
        rc-service ${SERVICE_NAME} restart
    fi
}

service_stop() {
    if [[ "$INIT_SYSTEM" == "systemd" ]]; then
        systemctl stop ${SERVICE_NAME}
    else
        rc-service ${SERVICE_NAME} stop
    fi
}

service_disable() {
    if [[ "$INIT_SYSTEM" == "systemd" ]]; then
        systemctl disable ${SERVICE_NAME} >/dev/null 2>&1
    else
        rc-update del ${SERVICE_NAME} default >/dev/null 2>&1
    fi
}

service_is_active() {
    if [[ "$INIT_SYSTEM" == "systemd" ]]; then
        systemctl is-active --quiet ${SERVICE_NAME}
    else
        rc-service ${SERVICE_NAME} status >/dev/null 2>&1
    fi
}

service_status() {
    if [[ "$INIT_SYSTEM" == "systemd" ]]; then
        systemctl --no-pager --full status ${SERVICE_NAME} || true
    else
        rc-service ${SERVICE_NAME} status || true
        tail -n 80 /var/log/${SERVICE_NAME}.log 2>/dev/null || true
    fi
}

service_logs() {
    echo -e "${Blue}=== ${SERVICE_NAME} 最近 50 条日志 ===${Nc}"
    if [[ "$INIT_SYSTEM" == "systemd" ]]; then
        journalctl -u "${SERVICE_NAME}" -n 50 --no-pager || true
    else
        rc-service "${SERVICE_NAME}" status || true
        if [[ -f "/var/log/${SERVICE_NAME}.log" ]]; then
            tail -n 50 "/var/log/${SERVICE_NAME}.log" || true
        else
            echo -e "${Yellow}未找到 /var/log/${SERVICE_NAME}.log${Nc}"
        fi
    fi
}

remove_service_file() {
    if [[ "$INIT_SYSTEM" == "systemd" ]]; then
        rm -f /etc/systemd/system/${SERVICE_NAME}.service
        systemctl daemon-reload 2>/dev/null || true
        systemctl reset-failed 2>/dev/null || true
    else
        rm -f /etc/init.d/${SERVICE_NAME}
    fi
}

firewalld_active() {
    command -v firewall-cmd >/dev/null 2>&1 || return 1
    if command -v systemctl >/dev/null 2>&1; then
        systemctl is-active --quiet firewalld 2>/dev/null
    else
        return 1
    fi
}

# --- 功能函数 ---
open_port() {
    local PORT=$1
    if firewalld_active; then
        firewall-cmd --zone=public --add-port=${PORT}/tcp --permanent && firewall-cmd --reload
    fi
    if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
        ufw allow ${PORT}/tcp
    fi
    iptables -I INPUT -p tcp --dport ${PORT} -j ACCEPT 2>/dev/null
}

close_port() {
    local PORT=$1
    [[ -z "$PORT" ]] && return
    if firewalld_active; then
        firewall-cmd --zone=public --remove-port=${PORT}/tcp --permanent && firewall-cmd --reload
    fi
    [[ -x "$(command -v ufw)" ]] && ufw delete allow ${PORT}/tcp >/dev/null 2>&1
    iptables -D INPUT -p tcp --dport ${PORT} -j ACCEPT 2>/dev/null
}

download_file() {
    local url="$1"
    local dest="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -LfsS "$url" -o "$dest" && return 0
    fi
    if command -v wget >/dev/null 2>&1; then
        wget -qO "$dest" "$url" && return 0
    fi
    return 1
}

write_mtg_toml() {
    local PORT="$1"
    local SECRET="$2"
    mkdir -p "$CONFIG_DIR"
    cat > "${CONFIG_DIR}/mtg.toml" <<EOF
secret = "${SECRET}"
bind-to = "0.0.0.0:${PORT}"
concurrency = 8192
prefer-ip = "prefer-ipv6"
tolerate-time-skewness = "30s"
allow-fallback-on-unknown-dc = true

[defense.anti-replay]
enabled = true
max-size = "1mib"
error-rate = 0.001

[defense.blocklist]
enabled = false
EOF
}

update_script() {
    echo -e "${Blue}正在从远程更新脚本...${Nc}"
    TMP_FILE=$(mktemp)
    if curl -LfsS "$SCRIPT_URL" -o "$TMP_FILE" || wget -qO "$TMP_FILE" "$SCRIPT_URL"; then
        mv "$TMP_FILE" "$MTP_CMD" && chmod +x "$MTP_CMD"
        if [[ -f "$0" && "$0" != "$MTP_CMD" && "$0" != /dev/fd/* && "$0" != /proc/*/fd/* ]]; then
            cp "$MTP_CMD" "$0" 2>/dev/null || true
        fi
        echo -e "${Green}管理脚本更新成功！请重新运行。${Nc}"
        exit 0
    else
        rm -f "$TMP_FILE"
        echo -e "${Red}更新失败，请检查网络。${Nc}"
    fi
}

# --- 核心安装逻辑 ---
install_mtp() {
    local OLD_PORT="$1"
    echo -e "${Yellow}请选择版本：${Nc}"
    echo -e "1) Go 版     (9seconds - 推荐)"
    echo -e "2) Python 版 (alexbers - 兼容)"
    local core_choice
    read -r -p "选择核心 [1-2，0 返回]: " core_choice || return
    case "$core_choice" in
        1) install_go_version "$OLD_PORT" ;;
        2) install_py_version "$OLD_PORT" ;;
        0|'') return 0 ;;
        *) echo '无效选项，未执行安装。' ;;
    esac
}

install_go_version() {
    local OLD_PORT="$1"
    install_base_deps
    ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/')
    VERSION=$(curl -fsSL --max-time 10 https://api.github.com/repos/9seconds/mtg/releases/latest 2>/dev/null | grep '"tag_name":' | sed -E 's/.*"([^"]+)".*/\1/')
    VERSION=${VERSION:-"v2.3.0"}
    echo -e "${Blue}正在下载 Go 核心 (${VERSION})...${Nc}"
    local TMP_DIR
    TMP_DIR=$(mktemp -d)
    local TGZ_URL="https://github.com/9seconds/mtg/releases/download/${VERSION}/mtg-${VERSION#v}-linux-${ARCH}.tar.gz"
    if ! download_file "$TGZ_URL" "${TMP_DIR}/mtg.tar.gz"; then
        rm -rf "$TMP_DIR"
        echo -e "${Red}错误: Go 核心下载失败 (${TGZ_URL})${Nc}"
        exit 1
    fi
    if ! tar xzf "${TMP_DIR}/mtg.tar.gz" -C "$TMP_DIR"; then
        rm -rf "$TMP_DIR"
        echo -e "${Red}错误: Go 核心解压失败${Nc}"
        exit 1
    fi
    mv "${TMP_DIR}"/mtg-*/mtg "$BIN_PATH" && chmod +x "$BIN_PATH"
    rm -rf "$TMP_DIR"

    mkdir -p "$CONFIG_DIR"
    read -p "伪装域名 (默认: azure.microsoft.com): " DOMAIN
    DOMAIN=${DOMAIN:-azure.microsoft.com}
    SECRET=$($BIN_PATH generate-secret --hex "$DOMAIN")
    read -p "端口 (默认随机): " PORT
    PORT=${PORT:-$((10000 + RANDOM % 20000))}

    echo -e "CORE=GO\nPORT=${PORT}\nSECRET=${SECRET}\nDOMAIN=${DOMAIN}" > "${CONFIG_DIR}/config"
    write_mtg_toml "$PORT" "$SECRET"

    rm -rf "$PY_DIR"
    write_service_file "GO" "$PORT" "$SECRET"
    finish_install "$PORT" "$OLD_PORT"
}

install_py_deps() {
    if is_alpine && command -v apk >/dev/null 2>&1; then
        apk add --no-cache python3 py3-cryptography wget xxd
    elif command -v apt-get >/dev/null 2>&1; then
        apt-get update && apt-get install -y python3 wget xxd python3-cryptography
    else
        echo -e "${Red}Python 版当前仅支持 Alpine/Debian/Ubuntu 系统。${Nc}"
        exit 1
    fi
}

install_py_core() {
    rm -rf "$PY_DIR"
    mkdir -p "$PY_DIR"

    if command -v git >/dev/null 2>&1; then
        git clone https://github.com/alexbers/mtprotoproxy.git "$PY_DIR" && return 0
        rm -rf "$PY_DIR"
        mkdir -p "$PY_DIR"
    fi

    local PY_RAW="https://raw.githubusercontent.com/alexbers/mtprotoproxy/master"
    mkdir -p "${PY_DIR}/pyaes"
    for f in mtprotoproxy.py pyaes/__init__.py pyaes/aes.py pyaes/blockfeeder.py pyaes/util.py; do
        if ! download_file "${PY_RAW}/${f}" "${PY_DIR}/${f}"; then
            echo -e "${Red}错误: 下载 ${f} 失败，请检查网络。${Nc}"
            exit 1
        fi
    done
}

install_py_version() {
    local OLD_PORT="$1"
    echo -e "${Blue}正在配置 Python 环境...${Nc}"
    echo -e "${Yellow}Python 版将使用系统 Python 依赖，避免安装 git/pip/build-essential。${Nc}"

    install_base_deps
    install_py_deps
    install_py_core

    mkdir -p "$CONFIG_DIR"
    read -p "伪装域名 (默认: azure.microsoft.com): " DOMAIN
    DOMAIN=${DOMAIN:-azure.microsoft.com}

    RAW_S=$(head -c 16 /dev/urandom | xxd -ps -c 16 | tr -d '[:space:]')
    D_HEX=$(echo -n "$DOMAIN" | xxd -p -c 256 | tr -d '[:space:]')
    read -p "端口 (默认随机): " PORT
    PORT=${PORT:-$((10000 + RANDOM % 20000))}

    echo -e "CORE=PY\nPORT=${PORT}\nSECRET=ee${RAW_S}${D_HEX}\nDOMAIN=${DOMAIN}\nRAW_SECRET=${RAW_S}\nDOMAIN_HEX=${D_HEX}" > "${CONFIG_DIR}/config"

    cat > ${PY_DIR}/config.py <<EOF
PORT = ${PORT}
USERS = { "tg": "${RAW_S}" }
MODES = { "classic": False, "secure": False, "tls": True }
TLS_DOMAIN = "${DOMAIN}"
MASK_HOST = "${DOMAIN}"
MASK_PORT = 443
LISTEN_ADDR_IPV4 = "0.0.0.0"
LISTEN_ADDR_IPV6 = None
EOF

    rm -f "$BIN_PATH"
    write_service_file "PY" "$PORT" ""
    finish_install "$PORT" "$OLD_PORT"
}

finish_install() {
    local NEW_PORT="$1"
    local OLD_PORT="$2"

    open_port "$NEW_PORT"

    if ! service_enable; then
        echo -e "${Red}安装失败：无法启用 ${SERVICE_NAME} 服务。${Nc}"
        service_status
        exit 1
    fi

    if ! service_restart; then
        echo -e "${Red}安装失败：${SERVICE_NAME} 服务启动失败。${Nc}"
        service_status
        exit 1
    fi

    if ! service_is_active; then
        echo -e "${Red}安装失败：${SERVICE_NAME} 服务未处于运行状态。${Nc}"
        service_status
        exit 1
    fi

    if [[ -n "$OLD_PORT" && "$OLD_PORT" != "$NEW_PORT" ]]; then
        close_port "$OLD_PORT"
    fi

    if curl -LfsS "$SCRIPT_URL" -o "$MTP_CMD" || wget -qO "$MTP_CMD" "$SCRIPT_URL"; then
        chmod +x "$MTP_CMD"
    else
        echo -e "${Yellow}警告：管理脚本更新失败，但代理服务已安装成功。${Nc}"
    fi

    echo -e "\n${Green}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${Nc}"
    echo -e "${Green}   安装成功！代理服务已在后台稳定运行。          ${Nc}"
    echo -e "${Yellow}   >>> 管理快捷键: ${Red}mtp${Nc}"
    echo -e "${Green}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${Nc}\n"
    show_info
}

show_info() {
    [[ ! -f "${CONFIG_DIR}/config" ]] && return
    source "${CONFIG_DIR}/config"

    has_global_ipv6() {
        ip -6 addr show scope global 2>/dev/null | grep -q 'inet6'
    }

    echo -e "${Blue}正在获取公网地址...${Nc}"

    IP4=$(curl -fs4 --connect-timeout 3 --max-time 5 ip.sb 2>/dev/null \
        || curl -fs4 --connect-timeout 3 --max-time 5 ipinfo.io/ip 2>/dev/null \
        || true)

    IP6=""
    IPv6_STATUS=""
    if has_global_ipv6; then
        IP6=$(curl -fs6 --connect-timeout 3 --max-time 5 ip.sb 2>/dev/null \
            || curl -fs6 --connect-timeout 3 --max-time 5 icanhazip.com 2>/dev/null \
            || true)
        [[ -z "$IP6" ]] && IPv6_STATUS="本机未探测到可用公网 IPv6 地址"
    else
        IPv6_STATUS="本机无公网 IPv6 地址"
    fi

    echo -e "\n${Green}======= MTProxy 链接信息 (${CORE}版) =======${Nc}"
    echo -e "代理端口: ${Yellow}${PORT}${Nc} | 伪装域名: ${Blue}${DOMAIN}${Nc}"
    echo -e "代理密钥: ${Yellow}${SECRET}${Nc}"
    [[ -n "$IP4" ]] && echo -e "IPv4 链接: ${Green}tg://proxy?server=${IP4}&port=${PORT}&secret=${SECRET}${Nc}"
    [[ -n "$IP6" ]] && echo -e "IPv6 链接: ${Green}tg://proxy?server=[${IP6}]&port=${PORT}&secret=${SECRET}${Nc}"
    [[ -n "$IPv6_STATUS" ]] && echo -e "IPv6 状态: ${Yellow}${IPv6_STATUS}${Nc}"
    [[ -z "$IP4" && -z "$IP6" ]] && echo -e "${Yellow}提示：未能探测到公网 IP，可稍后手动查看。${Nc}"
    echo -e "========================================\n"
}

# --- 菜单界面 ---

pause_menu() {
    echo ""
    read -r -p "按回车键返回菜单..." _
}

menu() {
    local choice confirm state core installed label key value
    local CORE PORT DOMAIN
    while true; do
        [[ -t 1 && -n ${TERM:-} && $TERM != dumb ]] && clear
        CORE='' PORT='' DOMAIN='' installed=no
        if [[ -f ${CONFIG_DIR}/config ]]; then
            while IFS='=' read -r key value; do
                case "$key" in
                    CORE) CORE=$value ;;
                    PORT) PORT=$value ;;
                    DOMAIN) DOMAIN=$value ;;
                esac
            done < "${CONFIG_DIR}/config"
        fi
        case "$CORE" in
            GO) core=Go ;;
            PY) core=Python ;;
            *) core=未知 ;;
        esac
        if service_is_active 2>/dev/null; then
            state="${Green}● 运行中${Nc}" installed=yes
        elif [[ -f /etc/systemd/system/${SERVICE_NAME}.service || -f /etc/init.d/${SERVICE_NAME} ]]; then
            state="${Yellow}○ 未运行${Nc}" installed=yes
        elif [[ -f ${CONFIG_DIR}/config ]]; then
            state="${Yellow}仅有配置${Nc}" installed=yes
        else
            state="${Yellow}○ 未安装${Nc}"
        fi
        label='安装 MTProxy'
        [[ $installed == yes ]] && label='重装 / 切换核心'
        echo -e "${Green}MTProxy 管理${Nc}     v${SCRIPT_VERSION}"
        printf '系统  %s · %s\n' "$OS_NAME" "$INIT_SYSTEM"
        echo -e "状态  $state"
        if [[ $installed == yes ]]; then
            printf '核心  %s    端口  %s\n域名  %s\n' "$core" "${PORT:-未知}" "${DOMAIN:-未知}"
        fi
        echo -e "${Blue}── 代理配置 ───────────────────${Nc}"
        echo -e "  ${Green}1${Nc}  $label"
        echo -e "  ${Green}2${Nc}  重设端口 / 域名（重装）"
        echo -e "  ${Green}3${Nc}  查看代理链接"
        echo -e "  ${Green}4${Nc}  更新管理脚本"
        echo -e "${Blue}── 服务管理 ───────────────────${Nc}"
        echo -e "  ${Green}5${Nc}  启动 / 重启服务"
        echo -e "  ${Green}6${Nc}  停止服务"
        echo -e "  ${Red}7${Nc}  卸载 MTProxy"
        echo -e "  ${Green}8${Nc}  查看服务日志"
        echo -e "───────────────────────────────"
        echo -e "  ${Yellow}0${Nc}  退出"
        read -r -p '请选择 [0-8]: ' choice || return 0
        if [[ $installed == no && $choice == [23567] ]]; then
            echo '尚未安装，请先选择 1。'
            pause_menu || return 0
            continue
        fi
        case "$choice" in
            1|2)
                if [[ $installed == yes ]]; then
                    read -r -p '重装会覆盖配置并更换密钥，继续？[y/N]: ' confirm || return 0
                    [[ $confirm == [yY] ]] || continue
                fi
                install_mtp "$PORT" ;;
            3)
                if [[ -f ${CONFIG_DIR}/config ]]; then show_info; else echo '未找到代理配置。'; fi ;;
            4) update_script ;;
            5)
                if service_restart && service_is_active; then echo '服务已启动。'; else service_status; fi ;;
            6)
                if service_stop; then echo '服务已停止。'; else service_status; fi ;;
            7)
                read -r -p '确认卸载并删除配置和密钥？[y/N]: ' confirm || return 0
                [[ $confirm == [yY] ]] || continue
                [[ $PORT =~ ^[0-9]{1,5}$ ]] && close_port "$PORT"
                service_stop 2>/dev/null || true
                service_disable 2>/dev/null || true
                remove_service_file
                rm -rf "$CONFIG_DIR" "$BIN_PATH" "$PY_DIR" "$MTP_CMD" && echo '已卸载。'
                return ;;
            8) service_logs ;;
            0) return 0 ;;
            '') continue ;;
            *) echo '无效选项，请输入 0-8。' ;;
        esac
        pause_menu || return 0
    done
}

check_root
detect_init_system
menu
