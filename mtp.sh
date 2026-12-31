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
    valid_port "$PORT" || return 1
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

latest_revision() {
    local api="https://api.github.com/repos/weaponj/MTProxy/commits/main?ts=$(date +%s)-$RANDOM"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --max-time 12 -H 'Accept: application/vnd.github.sha' "$api"
    else
        wget -T 12 -t 1 -qO- --header='Accept: application/vnd.github.sha' "$api"
    fi
}

update_script() {
    local tmp url sha
    sha=$(latest_revision) && [[ $sha =~ ^[0-9a-f]{40}$ ]] || {
        echo '无法确认 GitHub 最新提交，未更新。'; return 1
    }
    url="https://raw.githubusercontent.com/weaponj/MTProxy/$sha/mtp.sh"
    tmp=$(mktemp "${MTP_CMD}.XXXXXX") || { echo '更新失败：无法写入安装目录。'; return 1; }
    echo "检查更新：${sha:0:7}"
    if ! download_file "$url" "$tmp" || ! grep -q '^SCRIPT_VERSION=' "$tmp" ||
       ! grep -q '^menu() {' "$tmp" || ! bash -n "$tmp"; then
        rm -f "$tmp"
        echo '下载或校验失败，原脚本未变。'; return 1
    fi
    if [[ -x $MTP_CMD ]] && cmp -s "$tmp" "$MTP_CMD"; then
        rm -f "$tmp"
        echo '与远端内容一致，无需更新。'
        [[ $0 -ef $MTP_CMD ]] && return 0
    elif [[ -d $MTP_CMD ]] || ! chmod 755 "$tmp" || ! mv -f "$tmp" "$MTP_CMD"; then
        rm -f "$tmp"
        echo "更新失败：无法替换 $MTP_CMD。"; return 1
    else
        echo "已更新 $MTP_CMD，正在打开新菜单。"
    fi
    exec bash "$MTP_CMD"
}

valid_port() {
    [[ $1 =~ ^[1-9][0-9]{0,4}$ ]] && (( $1 <= 65535 ))
}

valid_domain() {
    local LC_ALL=C label
    [[ $1 != *$'\n'* ]] || return 1
    local -a labels
    [[ ${#1} -le 253 && $1 == *.* && $1 != *. && $1 =~ [a-zA-Z] ]] || return 1
    IFS=. read -ra labels <<< "$1"
    for label in "${labels[@]}"; do
        [[ $label =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$ ]] || return 1
    done
}

valid_secret() {
    local hex
    valid_domain "$2" || return 1
    hex=$(printf '%s' "$2" | od -An -tx1 -v | tr -d '[:space:]')
    [[ -n $hex && $1 =~ ^ee[0-9a-fA-F]{32}${hex}$ ]]
}

listening() {
    local sockets
    sockets=$(ss -H -ltn "sport = :$1" 2>/dev/null) || return 2
    [[ -n $sockets ]]
}

choose_endpoint() {
    local old=$1 default=443 i
    read -r -p '伪装域名（默认 azure.microsoft.com）: ' DOMAIN || return 1
    DOMAIN=${DOMAIN:-azure.microsoft.com}
    valid_domain "$DOMAIN" || { echo '请输入有效域名，不含协议、路径或端口。'; return 1; }
    if valid_port "$old"; then
        default=$old
    elif listening 443; then
        default=8443
        for ((i=0; i<30; i++)); do
            listening "$default" || break
            default=$((10000 + RANDOM % 20000))
        done
    fi
    read -r -p "TCP 端口（默认 $default）: " PORT || return 1
    PORT=${PORT:-$default}
    valid_port "$PORT" || { echo '端口应为 1–65535 的整数。'; return 1; }
    if listening "$PORT"; then
        if [[ $PORT != "$old" ]] || ! service_is_active; then
            echo "TCP $PORT 已占用，请换一个端口。"; return 1
        fi
    elif [[ $? == 2 ]]; then
        echo '无法检查端口占用，请确认 ss 可用。'; return 1
    fi
    return 0
}

load_config() {
    local key value
    CORE='' PORT='' DOMAIN='' SECRET=''
    [[ -f $CONFIG_DIR/config ]] || return 1
    while IFS='=' read -r key value || [[ -n $key ]]; do
        case $key in
            CORE) CORE=$value ;;
            PORT) PORT=$value ;;
            DOMAIN) DOMAIN=$value ;;
            SECRET) SECRET=$value ;;
        esac
    done < "$CONFIG_DIR/config"
    [[ $CORE == GO || $CORE == PY ]] && valid_port "$PORT" && valid_secret "$SECRET" "$DOMAIN"
}

manage_tag() {
    local file=$PY_DIR/config.py tag tmp backup active=no
    [[ $CORE == PY && -f $file ]] || { echo '仅支持 Python 版，mtg v2 不支持赞助 TAG。'; return 1; }
    if grep -Eq '^[[:space:]]*AD_TAG[[:space:]]*=' "$file"; then echo '已配置 TAG'; else echo '未配置 TAG'; fi
    echo '从 @MTProxybot 获取 TAG。运行中的服务将重启，连接会短暂中断。'
    read -r -p '输入 32 位十六进制 TAG，0 清除，回车取消: ' tag || return 1
    [[ -n $tag ]] || return 0
    [[ $tag == 0 || $tag =~ ^[0-9a-fA-F]{32}$ ]] || { echo 'TAG 格式错误，配置未变。'; return 1; }
    service_is_active && active=yes
    tmp=$(mktemp "$file.new.XXXXXX") || return 1
    backup=$(mktemp "$file.bak.XXXXXX") || { rm -f "$tmp"; return 1; }
    if ! cp "$file" "$backup" || ! awk -v tag="$tag" '
        !/^[[:space:]]*AD_TAG[[:space:]]*=/ { print }
        END { if (tag != "0") print "AD_TAG = \"" tag "\"" }
    ' "$file" > "$tmp" || ! mv "$tmp" "$file"; then
        rm -f "$tmp" "$backup"; echo '写入失败。'; return 1
    fi
    if [[ $active == yes ]] && ! (service_restart && sleep 2 && service_is_active); then
        mv "$backup" "$file" || { echo "回滚失败，原配置位于 $backup"; return 1; }
        echo '重启检查失败，已恢复原配置。'
        service_restart || echo '服务未恢复，请检查日志。'
        return 1
    fi
    rm -f "$backup"
    echo 'TAG 配置已更新。'
}

diagnose() {
    local CORE PORT DOMAIN SECRET algo available
    algo=$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null)
    available=$(cat /proc/sys/net/ipv4/tcp_available_congestion_control 2>/dev/null)
    printf 'TCP 拥塞控制：%s（可用：%s）\n' "${algo:-未知}" "${available:-未知}"
    load_config || { echo '配置缺失或异常，请检查核心、端口、域名和 ee 密钥。'; return 1; }
    echo 'Fake-TLS：密钥格式及域名匹配。'
    service_is_active && echo '服务运行中' || echo '服务未运行，请查看日志。'
    if listening "$PORT"; then
        echo "本机 TCP $PORT 有监听。外网不通请检查安全组、防火墙和系统时间。"
    elif [[ $? == 2 ]]; then echo '无法读取监听信息。'
    else echo "本机 TCP $PORT 未监听，请查看日志。"; fi
}

# --- 核心安装逻辑 ---
install_mtp() {
    local OLD_PORT="$1"
    echo -e "${Yellow}请选择版本：${Nc}"
    echo -e "1) Go 版     (9seconds - 推荐)"
    echo -e "2) Python 版 (alexbers - 支持赞助 TAG)"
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
    local OLD_PORT="$1" DOMAIN PORT SECRET
    install_base_deps || return 1
    choose_endpoint "$OLD_PORT" || return 1
    ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/')
    VERSION=$(curl -fsSL --max-time 10 https://api.github.com/repos/9seconds/mtg/releases/latest 2>/dev/null | grep '"tag_name":' | sed -E 's/.*"([^"]+)".*/\1/')
    VERSION=${VERSION:-"v2.3.0"}
    echo -e "${Blue}正在下载 Go 核心 (${VERSION})...${Nc}"
    local TMP_DIR
    TMP_DIR=$(mktemp -d) || return 1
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
    local binary="$TMP_DIR/mtg-${VERSION#v}-linux-${ARCH}/mtg"
    SECRET=$("$binary" generate-secret --hex "$DOMAIN") && valid_secret "$SECRET" "$DOMAIN" || {
        rm -rf "$TMP_DIR"; echo '生成 Fake-TLS 密钥失败。'; return 1
    }
    mv "$binary" "$BIN_PATH" && chmod +x "$BIN_PATH" || return 1
    rm -rf "$TMP_DIR"

    mkdir -p "$CONFIG_DIR" && chmod 700 "$CONFIG_DIR" || return 1
    (umask 077
     echo -e "CORE=GO\nPORT=${PORT}\nSECRET=${SECRET}\nDOMAIN=${DOMAIN}" > "${CONFIG_DIR}/config" &&
     write_mtg_toml "$PORT" "$SECRET" && chmod 600 "$CONFIG_DIR/config" "$CONFIG_DIR/mtg.toml"
    ) || return 1

    rm -rf "$PY_DIR"
    write_service_file "GO" "$PORT" "$SECRET"
    finish_install "$PORT" "$OLD_PORT"
}

install_py_deps() {
    if is_alpine && command -v apk >/dev/null 2>&1; then
        apk add --no-cache python3 py3-cryptography wget
    elif command -v apt-get >/dev/null 2>&1; then
        apt-get update && apt-get install -y python3 wget python3-cryptography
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
    local OLD_PORT="$1" DOMAIN PORT
    echo -e "${Blue}正在配置 Python 环境...${Nc}"
    echo -e "${Yellow}Python 版将使用系统 Python 依赖，避免安装 git/pip/build-essential。${Nc}"

    install_base_deps || return 1
    choose_endpoint "$OLD_PORT" || return 1
    local RAW_S D_HEX
    install_py_deps || return 1
    RAW_S=$(python3 -c 'import os; print(os.urandom(16).hex())') || return 1
    D_HEX=$(printf '%s' "$DOMAIN" | od -An -tx1 -v | tr -d '[:space:]')
    valid_secret "ee${RAW_S}${D_HEX}" "$DOMAIN" || return 1
    install_py_core
    mkdir -p "$CONFIG_DIR" && chmod 700 "$CONFIG_DIR" || return 1
    (umask 077
    echo -e "CORE=PY\nPORT=${PORT}\nSECRET=ee${RAW_S}${D_HEX}\nDOMAIN=${DOMAIN}\nRAW_SECRET=${RAW_S}\nDOMAIN_HEX=${D_HEX}" > "${CONFIG_DIR}/config" || exit 1

    cat > "${PY_DIR}/config.py" <<EOF || exit 1
PORT = ${PORT}
USERS = { "tg": "${RAW_S}" }
MODES = { "classic": False, "secure": False, "tls": True }
TLS_DOMAIN = "${DOMAIN}"
MASK_HOST = "${DOMAIN}"
MASK_PORT = 443
LISTEN_ADDR_IPV4 = "0.0.0.0"
LISTEN_ADDR_IPV6 = None
EOF
    chmod 600 "$CONFIG_DIR/config" "$PY_DIR/config.py"
    ) || return 1
    echo '可在菜单 9 设置赞助频道 TAG。'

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

    sleep 2
    if ! service_is_active; then
        echo -e "${Red}安装失败：${SERVICE_NAME} 服务未处于运行状态。${Nc}"
        service_status
        exit 1
    fi

    if valid_port "$OLD_PORT" && [[ "$OLD_PORT" != "$NEW_PORT" ]]; then
        close_port "$OLD_PORT"
    fi

    local manager
    if manager=$(mktemp "${MTP_CMD}.XXXXXX") && download_file "$SCRIPT_URL" "$manager" &&
       [[ -s $manager ]] && bash -n "$manager" && chmod 755 "$manager" && mv "$manager" "$MTP_CMD"; then
        :
    else
        [[ -z $manager ]] || rm -f "$manager"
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
    local CORE PORT DOMAIN SECRET
    load_config || { echo '配置或密钥异常，请运行菜单 8。'; return 1; }

    has_global_ipv6() {
        ip -6 addr show scope global 2>/dev/null | grep -q 'inet6'
    }

    echo -e "${Blue}正在获取公网地址...${Nc}"

    IP4=$(curl -fs4 --connect-timeout 3 --max-time 5 https://ip.sb 2>/dev/null \
        || curl -fs4 --connect-timeout 3 --max-time 5 https://ipinfo.io/ip 2>/dev/null \
        || true)

    IP6=""
    IPv6_STATUS=""
    if has_global_ipv6 && valid_port "$PORT" && [[ -n $(ss -6 -H -ltn "sport = :$PORT" 2>/dev/null) ]]; then
        IP6=$(curl -fs6 --connect-timeout 3 --max-time 5 https://ip.sb 2>/dev/null \
            || curl -fs6 --connect-timeout 3 --max-time 5 https://icanhazip.com 2>/dev/null \
            || true)
        [[ -z "$IP6" ]] && IPv6_STATUS="本机未探测到可用公网 IPv6 地址"
    else
        IPv6_STATUS="未检测到公网 IPv6 或对应的 IPv6 监听"
    fi

    [[ $IP4 =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || IP4=""
    [[ $IP6 =~ ^[a-fA-F0-9:]+$ && $IP6 == *:* ]] || IP6=""
    echo -e "\n${Green}======= MTProxy 链接信息 (${CORE}版) =======${Nc}"
    echo -e "代理端口: ${Yellow}${PORT}${Nc} | 伪装域名: ${Blue}${DOMAIN}${Nc}"
    echo -e "代理密钥: ${Yellow}${SECRET}${Nc}"
    [[ -n "$IP4" ]] && echo -e "IPv4 链接: ${Green}tg://proxy?server=${IP4}&port=${PORT}&secret=${SECRET}${Nc}"
    [[ -n "$IP4" ]] && echo "分享链接: https://t.me/proxy?server=${IP4}&port=${PORT}&secret=${SECRET}"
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
    local choice confirm state core installed label
    local CORE PORT DOMAIN SECRET
    while true; do
        [[ -t 1 && -n ${TERM:-} && $TERM != dumb ]] && clear
        CORE='' PORT='' DOMAIN='' installed=no
        load_config || :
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
        label='安装'
        [[ $installed == yes ]] && label='重装/换核'
        echo -e "${Green}MTProxy 管理${Nc}     v${SCRIPT_VERSION}"
        printf '系统  %s · %s\n' "$OS_NAME" "$INIT_SYSTEM"
        echo -e "状态  $state"
        if [[ $installed == yes ]]; then
            printf '核心  %s    端口  %s\n域名  %s\n' "$core" "${PORT:-未知}" "${DOMAIN:-未知}"
        fi
        echo '────────────────────────────'
        echo -e "  ${Green}1${Nc} $label"
        echo -e "  ${Green}2${Nc} 端口/域名"
        echo -e "  ${Green}3${Nc} 代理链接"
        echo -e "  ${Green}4${Nc} 更新脚本"
        echo -e "  ${Green}5${Nc} 启动/重启"
        echo -e "  ${Green}6${Nc} 停止"
        echo -e "  ${Red}7${Nc} 卸载"
        echo -e "  ${Green}8${Nc} 诊断/日志"
        echo -e "  ${Green}9${Nc} 赞助 TAG"
        echo -e "  ${Yellow}0${Nc} 退出"
        read -r -p '选择: ' choice || return 0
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
            8)
                diagnose || :
                read -r -p '查看日志？[y/N]: ' confirm || return 0
                [[ $confirm == [yY] ]] || continue
                service_logs ;;
            9) manage_tag ;;
            0) return 0 ;;
            '') continue ;;
            *) echo '无效选项，请输入 0-9。' ;;
        esac
        pause_menu || return 0
    done
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    check_root
    detect_init_system
    menu
fi
