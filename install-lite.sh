#!/bin/sh

# POSIX installer for systemd Linux and OpenWrt/procd soft routers.
# Soft routers usually lack bash and cannot run `curl | bash`.

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m'

log_info() {
    printf '%s\n' "$1"
}

log_success() {
    printf '%b\n' "${GREEN}$1${NC}"
}

log_error() {
    printf '%b\n' "${RED}$1${NC}"
}

log_step() {
    printf '%b\n' "${YELLOW}$1${NC}"
}

INSTALL_DIR="/opt/lite"
DATA_DIR="/opt/lite"
SERVICE_NAME="lite"
BINARY_PATH="$INSTALL_DIR/Lite"
ENV_FILE="$INSTALL_DIR/lite.env"
DEFAULT_PORT="27777"
LISTEN_PORT=""
REPO="Joan-bbs/lite"
CHANNEL="stable"
TUI_TOOL=""
SERVICE_MANAGER=""

detect_tui() {
    if command -v whiptail >/dev/null 2>&1; then
        TUI_TOOL="whiptail"
    elif command -v dialog >/dev/null 2>&1; then
        TUI_TOOL="dialog"
    else
        TUI_TOOL=""
    fi
}

tui_enabled() {
    [ -n "$TUI_TOOL" ]
}

ui_menu() {
    title="$1"
    shift
    prompt="$1"
    shift

    if tui_enabled; then
        $TUI_TOOL --title "$title" --menu "$prompt" 20 70 10 "$@" 3>&1 1>&2 2>&3
        return $?
    fi

    {
        echo
        echo "=============================================================="
        echo "  $title"
        echo "=============================================================="
        echo "$prompt"
        echo
        while [ $# -gt 0 ]; do
            echo "  $1) $2"
            shift
            [ $# -gt 0 ] && shift
        done
        echo
    } >&2
    printf '输入选项: ' >&2
    read -r choice
    printf '%s\n' "$choice"
}

ui_input() {
    title="$1"
    prompt="$2"
    default="$3"

    if tui_enabled; then
        $TUI_TOOL --title "$title" --inputbox "$prompt" 12 70 "$default" 3>&1 1>&2 2>&3
        return $?
    fi

    printf '%s [默认: %s]: ' "$prompt" "$default" >&2
    read -r input
    if [ -z "$input" ]; then
        printf '%s\n' "$default"
    else
        printf '%s\n' "$input"
    fi
}

ui_yesno() {
    title="$1"
    prompt="$2"

    if tui_enabled; then
        $TUI_TOOL --title "$title" --yesno "$prompt" 12 70
        return $?
    fi

    printf '%s (Y/n): ' "$prompt" >&2
    read -r confirm
    case "$confirm" in
        [Nn]|[Nn][Oo]) return 1 ;;
        *) return 0 ;;
    esac
}

ui_msgbox() {
    title="$1"
    content="$2"

    if tui_enabled; then
        $TUI_TOOL --title "$title" --msgbox "$content" 20 72
        return
    fi

    echo
    echo "=============================================================="
    echo "  $title"
    echo "=============================================================="
    printf '%b\n' "$content"
    echo "=============================================================="
    printf '按回车键继续...' >&2
    read -r _
}

show_banner() {
    if tui_enabled; then
        return
    fi
    clear 2>/dev/null || true
    echo "=============================================================="
    echo "            Lite Monitoring System Installer"
    echo "       https://github.com/Joan-bbs/lite"
    echo "=============================================================="
    echo
}

select_channel() {
    # This repository publishes stable builds only.
    CHANNEL=stable
    log_info "使用 Joan-bbs 稳定版"
}

check_root() {
    if [ "$(id -u)" -ne 0 ]; then
        log_error "请使用 root 权限运行此脚本"
        exit 1
    fi
}

detect_service_manager() {
    if [ -n "$SERVICE_MANAGER" ]; then
        printf '%s\n' "$SERVICE_MANAGER"
        return
    fi
    if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
        printf '%s\n' "systemd"
        return
    fi
    if [ -f /etc/openwrt_release ] || [ -f /etc/openwrt_version ] || [ -x /sbin/procd ]; then
        printf '%s\n' "procd"
        return
    fi
    if command -v systemctl >/dev/null 2>&1; then
        printf '%s\n' "systemd"
        return
    fi
    printf '%s\n' "none"
}

current_service_manager() {
    if [ -n "$SERVICE_MANAGER" ]; then
        printf '%s\n' "$SERVICE_MANAGER"
        return
    fi
    SERVICE_MANAGER=$(detect_service_manager)
    printf '%s\n' "$SERVICE_MANAGER"
}

service_available() {
    case "$(current_service_manager)" in
        systemd|procd) return 0 ;;
        *) return 1 ;;
    esac
}

service_unit() {
    printf '%s.service\n' "$SERVICE_NAME"
}

systemd_unit_file() {
    printf '/etc/systemd/system/%s\n' "$(service_unit)"
}

initd_script() {
    printf '/etc/init.d/%s\n' "$SERVICE_NAME"
}

pid_file() {
    printf '/var/run/%s.pid\n' "$SERVICE_NAME"
}

service_ctl() {
    action="$1"
    manager=$(current_service_manager)
    case "$manager" in
        systemd)
            systemctl "$action" "$(service_unit)"
            ;;
        procd)
            "$(initd_script)" "$action"
            ;;
        *)
            return 1
            ;;
    esac
}

service_is_active() {
    manager=$(current_service_manager)
    case "$manager" in
        systemd)
            systemctl is-active --quiet "$(service_unit)"
            ;;
        procd)
            script=$(initd_script)
            if [ -x "$script" ]; then
                "$script" running >/dev/null 2>&1 || "$script" status >/dev/null 2>&1
            else
                return 1
            fi
            ;;
        *)
            return 1
            ;;
    esac
}

wait_for_service_active() {
    attempt=1
    while [ "$attempt" -le 10 ]; do
        if service_is_active; then
            sleep 2
            service_is_active && return 0
        fi
        sleep 1
        attempt=$((attempt + 1))
    done
    return 1
}

service_enable() {
    manager=$(current_service_manager)
    case "$manager" in
        systemd)
            systemctl daemon-reload
            systemctl enable "$(service_unit)"
            ;;
        procd)
            "$(initd_script)" enable
            ;;
        *)
            return 1
            ;;
    esac
}

detect_arch() {
    arch=$(uname -m)
    case "$arch" in
        x86_64|amd64) printf '%s\n' "amd64" ;;
        aarch64|arm64) printf '%s\n' "arm64" ;;
        i386|i686) printf '%s\n' "386" ;;
        riscv64) printf '%s\n' "riscv64" ;;
        loongarch64|loong64) printf '%s\n' "loong64" ;;
        *)
            log_error "不支持的架构: $arch"
            log_error "当前官方 Linux 包提供 amd64 / arm64 / 386 / riscv64 / loong64。"
            return 1
            ;;
    esac
}

is_installed() {
    [ -f "$BINARY_PATH" ]
}

has_downloader() {
    command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1 || command -v uclient-fetch >/dev/null 2>&1
}

install_dependencies() {
    log_step "检查并安装依赖..."
    if has_downloader; then
        return 0
    fi
    if command -v opkg >/dev/null 2>&1; then
        log_info "使用 opkg 安装 wget 与证书..."
        opkg update
        opkg install ca-bundle >/dev/null 2>&1 || opkg install ca-certificates >/dev/null 2>&1 || true
        opkg install wget >/dev/null 2>&1 || opkg install wget-ssl >/dev/null 2>&1 || opkg install uclient-fetch >/dev/null 2>&1 || true
    elif command -v apt >/dev/null 2>&1; then
        log_info "使用 apt 安装 curl..."
        apt update
        apt install -y curl ca-certificates
    elif command -v yum >/dev/null 2>&1; then
        log_info "使用 yum 安装 curl..."
        yum install -y curl ca-certificates
    elif command -v apk >/dev/null 2>&1; then
        log_info "使用 apk 安装 curl..."
        apk add curl ca-certificates
    else
        log_error "未找到 curl 或 wget，且没有可用的包管理器 (opkg/apt/yum/apk)"
        return 1
    fi
    has_downloader
}

download_file() {
    url="$1"
    dest="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fL --retry 3 -o "$dest" "$url"
    elif command -v wget >/dev/null 2>&1; then
        wget -O "$dest" "$url"
    elif command -v uclient-fetch >/dev/null 2>&1; then
        uclient-fetch -O "$dest" "$url"
    else
        return 1
    fi
}

download_stdout() {
    url="$1"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 3 "$url"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO- "$url"
    elif command -v uclient-fetch >/dev/null 2>&1; then
        uclient-fetch -O- "$url"
    else
        return 1
    fi
}

verify_binary_checksum() {
    download_url="$1"
    file_path="$2"
    file_name="$3"

    sums_url="${download_url%/*}/SHA256SUMS"
    sums_tmp=$(mktemp /tmp/lite-sums.XXXXXX) || {
        log_error "无法创建校验和临时文件"
        return 1
    }
    if ! download_file "$sums_url" "$sums_tmp"; then
        rm -f "$sums_tmp"
        log_error "下载 SHA256SUMS 失败: $sums_url"
        return 1
    fi

    expected=$(awk -v target="$file_name" '$2 == target || $2 == ("*" target) { print tolower($1); exit }' "$sums_tmp")
    rm -f "$sums_tmp"
    case "$expected" in
        ""|*[!0-9a-f]*)
            log_error "SHA256SUMS 中未找到有效的 ${file_name} 校验值"
            return 1
            ;;
    esac
    if [ "${#expected}" -ne 64 ]; then
        log_error "SHA256SUMS 中 ${file_name} 的校验值长度无效"
        return 1
    fi

    if command -v sha256sum >/dev/null 2>&1; then
        actual=$(sha256sum "$file_path" | awk '{print tolower($1)}')
    elif command -v openssl >/dev/null 2>&1; then
        actual=$(openssl dgst -sha256 "$file_path" | awk '{print tolower($NF)}')
    else
        log_error "未找到 sha256sum 或 openssl，无法校验二进制完整性"
        return 1
    fi

    if [ "$actual" != "$expected" ]; then
        log_error "二进制 SHA-256 校验失败: 期望 ${expected}，实际 ${actual}"
        return 1
    fi
    log_success "SHA-256 完整性校验通过 (${file_name})"
    return 0
}

get_download_url() {
    arch="$1"
    file_name="Lite-linux-${arch}"

    printf 'https://github.com/%s/releases/latest/download/%s\n' "$REPO" "$file_name"
}

write_env_file() {
    port="$1"
    mkdir -p "$INSTALL_DIR"
    cat > "$ENV_FILE" << EOF
LISTEN_PORT=${port}
EOF
    chmod 600 "$ENV_FILE"
}

# Accept -l ADDR, --listen=ADDR and systemd's effective argv[] form.
lite_exec_port() {
    awk '
        /^([[:space:]]*ExecStart[[:space:]]*=|.*argv\[\]=)/ {
            sub(/^.*argv\[\]=/, "")
            sub(/^[[:space:]]*ExecStart[[:space:]]*=/, "")
            gsub(/["\047]/, "")
            for (i=1; i<=NF; i++) {
                if ($i == ";") break
                if ($i == "-l" || $i == "--listen") addr=$(++i)
                else if ($i ~ /^(-l|--listen)=/) { addr=$i; sub(/^[^=]*=/,"",addr) }
                else continue
                sub(/^.*:/,"",addr)
                if (addr ~ /^[0-9]+$/ && addr+0>0 && addr+0<65536) port=addr
            }
        }
        END { if (port) print port }
    '
}

read_listen_port() (
    manager=$(current_service_manager)
    if [ "$manager" = systemd ]; then
        port=$(systemctl show "$(service_unit)" --property=ExecStart --value 2>/dev/null | lite_exec_port)
        if [ -z "$port" ]; then
            unit=$(systemd_unit_file)
            if [ -f "$unit" ]; then port=$(lite_exec_port < "$unit"); fi
        fi
        if [ -z "$port" ]; then
            port=$(systemctl show "$(service_unit)" --property=Environment --value 2>/dev/null |
                tr ' ' '\n' | sed -n 's/^LITE_LISTEN=.*:\([0-9][0-9]*\)"*$/\1/p' | tail -n 1)
        fi
        if [ -n "$port" ]; then printf '%s\n' "$port"; exit 0; fi
    fi
    if [ -n "$LISTEN_PORT" ]; then printf '%s\n' "$LISTEN_PORT"; exit 0; fi
    if [ -f "$ENV_FILE" ]; then
        port=$(sed -n 's/^LISTEN_PORT=["'\'']*\([0-9][0-9]*\)["'\'']*$/\1/p' "$ENV_FILE" | tail -n 1)
        if [ -n "$port" ]; then printf '%s\n' "$port"; exit 0; fi
    fi
    if [ "$manager" = procd ]; then
        script=$(initd_script)
        if [ -f "$script" ]; then
            port=$(sed -n 's/^PORT="\([0-9][0-9]*\)".*/\1/p' "$script" | head -n 1)
            if [ -n "$port" ]; then printf '%s\n' "$port"; exit 0; fi
        fi
    fi
    printf '%s\n' "$DEFAULT_PORT"
)

create_systemd_service() {
    port="$1"
    log_step "创建 systemd 服务..."
    service_file=$(systemd_unit_file)
    cat > "$service_file" << EOF
[Unit]
Description=Lite Service
After=network.target

[Service]
Type=simple
ExecStart=${BINARY_PATH} server -l 0.0.0.0:${port}
WorkingDirectory=${DATA_DIR}
Restart=always
User=root
Environment=LITE_DEPLOYMENT=linux
Environment=LITE_SERVICE_NAME=$(service_unit)
Environment=LITE_SERVICE_MANAGER=systemd
Environment=LITE_LISTEN=0.0.0.0:${port}
Environment=GODEBUG=disablethp=1

[Install]
WantedBy=multi-user.target
EOF
    log_success "systemd 服务文件创建完成"
}

create_procd_service() {
    port="$1"
    log_step "创建 OpenWrt / procd 服务..."
    script=$(initd_script)
    cat > "$script" << EOF
#!/bin/sh /etc/rc.common

START=99
STOP=10
USE_PROCD=1

PROG="${BINARY_PATH}"
DATA_DIR="${DATA_DIR}"
PORT="${port}"
PIDFILE="$(pid_file)"

start_service() {
	[ -f "${ENV_FILE}" ] && . "${ENV_FILE}"
	[ -n "\$LISTEN_PORT" ] && PORT="\$LISTEN_PORT"
	procd_open_instance
	procd_set_param command "\$PROG" server -l "0.0.0.0:\${PORT}"
	procd_set_param cwd "\$DATA_DIR"
	procd_set_param env LITE_DEPLOYMENT=linux LITE_SERVICE_NAME=${SERVICE_NAME} LITE_SERVICE_MANAGER=procd LITE_LISTEN=0.0.0.0:\${PORT} GODEBUG=disablethp=1
	procd_set_param pidfile "\$PIDFILE"
	procd_set_param respawn 3600 5 5
	procd_set_param stdout 1
	procd_set_param stderr 1
	procd_close_instance
}
EOF
    chmod +x "$script"
    log_success "procd 服务脚本创建完成"
}

create_service() {
    port="$1"
    write_env_file "$port"
    manager=$(current_service_manager)
    case "$manager" in
        systemd) create_systemd_service "$port" ;;
        procd) create_procd_service "$port" ;;
        *)
            log_error "未检测到 systemd 或 OpenWrt procd，已跳过服务创建"
            return 1
            ;;
    esac
}

detect_ip() {
    ip_addr=""
    if command -v ip >/dev/null 2>&1; then
        ip_addr=$(ip -4 route get 1 2>/dev/null | awk '{for (i = 1; i <= NF; i++) if ($i == "src") { print $(i + 1); exit }}')
    fi
    if [ -z "$ip_addr" ] && command -v hostname >/dev/null 2>&1; then
        ip_addr=$(hostname -I 2>/dev/null | awk '{print $1}')
    fi
    if [ -z "$ip_addr" ]; then
        ip_addr="<路由器 IP>"
    fi
    printf '%s\n' "$ip_addr"
}

show_access_info() {
    port=${1:-$DEFAULT_PORT}
    ip=$(detect_ip)
    manager=$(current_service_manager)
    content="安装完成！\n\n"
    content="${content}访问信息：\n"
    content="${content}  URL: http://${ip}:${port}\n"
    content="${content}\n首次使用请访问上述地址，按安装向导创建管理员账号。\n"
    content="${content}\n服务管理命令：\n"
    case "$manager" in
        systemd)
            content="${content}  状态: systemctl status $SERVICE_NAME\n"
            content="${content}  启动: systemctl start $SERVICE_NAME\n"
            content="${content}  停止: systemctl stop $SERVICE_NAME\n"
            content="${content}  重启: systemctl restart $SERVICE_NAME\n"
            content="${content}  日志: journalctl -u $SERVICE_NAME -f"
            ;;
        procd)
            content="${content}  状态: /etc/init.d/$SERVICE_NAME status\n"
            content="${content}  启动: /etc/init.d/$SERVICE_NAME start\n"
            content="${content}  停止: /etc/init.d/$SERVICE_NAME stop\n"
            content="${content}  重启: /etc/init.d/$SERVICE_NAME restart\n"
            content="${content}  日志: logread -e Lite"
            ;;
    esac
    ui_msgbox "安装完成" "$content"
}

ask_listen_port() {
    while true; do
        input_port=$(ui_input "监听端口" "请输入 Lite 的监听端口 (1-65535)：" "$DEFAULT_PORT")
        if [ $? -ne 0 ]; then
            log_info "安装已取消"
            return 1
        fi
        case "$input_port" in
            "")
                LISTEN_PORT="$DEFAULT_PORT"
                return 0
                ;;
            *[!0-9]*)
                ui_msgbox "错误" "端口号无效，请输入 1-65535 之间的数字。"
                ;;
            *)
                if [ "$input_port" -ge 1 ] && [ "$input_port" -le 65535 ]; then
                    LISTEN_PORT="$input_port"
                    return 0
                fi
                ui_msgbox "错误" "端口号无效，请输入 1-65535 之间的数字。"
                ;;
        esac
    done
}

# Separate from any system Caddy installation. Never edit /etc/caddy.
LITE_CADDY_DIR=/opt/lite-caddy
LITE_CADDY_UNIT=/etc/systemd/system/lite-caddy.service

valid_lite_domain() (
    export LC_ALL=C
    case "$1" in
        ''|*[!a-z0-9.-]*|.*|*.|*..*|localhost|*.localhost|*.local|*.internal|*.home.arpa|*.invalid|*.test|*.example) return 1 ;;
    esac
    [ "${#1}" -le 253 ] && printf '%s\n' "$1" | awk -F'[.]' '
        NF < 2 || $NF !~ /^[a-z]/ {exit 1}
        {for (i=1;i<=NF;i++) if (length($i)>63 || $i ~ /^-|-$/) exit 1}
    '
)

lite_http_host() (
    for host in 127.0.0.1 '[::1]'; do
        base="http://$host:$1"
        if [ "$(curl -q --noproxy '*' -gfs --max-time 3 "$base/ping")" = pong ] ||
           curl -q --noproxy '*' -gfs --max-time 3 "$base/api/install/status" | grep -Eq '"required"[[:space:]]*:[[:space:]]*(true|false)'; then
            printf '%s\n' "$host"
            exit 0
        fi
    done
    exit 1
)

lite_caddy_config() {
    case "${3:-127.0.0.1}" in '127.0.0.1'|'[::1]') ;; *) return 1 ;; esac
    valid_lite_domain "$1" || return 1
    case "$2" in ''|*[!0-9]*|0*|80|443) return 1 ;; esac
    [ "$2" -le 65535 ] || return 1
    cat <<EOF
{
    admin off
    servers {
        protocols h1 h2
    }
}
$1 {
    reverse_proxy ${3:-127.0.0.1}:$2
}
EOF
}

lite_caddy_unit() {
    cat <<EOF
# Managed by Joan-bbs/Lite
[Unit]
Description=Lite HTTPS reverse proxy
After=network-online.target lite.service
Wants=network-online.target

[Service]
DynamicUser=yes
StateDirectory=lite-caddy
Environment=XDG_DATA_HOME=/var/lib/lite-caddy
Environment=XDG_CONFIG_HOME=/var/lib/lite-caddy
ExecStart=$LITE_CADDY_DIR/caddy run --config $LITE_CADDY_DIR/Caddyfile --adapter caddyfile
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
}

lite_caddy_binary() (
    cd "$1" || return 1
    arch=$(detect_arch) || return 1
    case "$arch" in
        amd64) digest=5b8cb7faf8726a2028ad96a66e54e6e81e8f361bc6175e5d22bbd997cc5177fb ;;
        arm64) digest=5e377cff994fc9362a6fcf695c53f226cfca3a3ef85bd3a3687cf252d6310165 ;;
        riscv64) digest=26f3eaa43eb9202a29f5ebcbf2bf98bba2e0f2a7bb578686f848ab6e5490ea92 ;;
        *) log_error "暂不支持此 Caddy 架构"; return 1 ;;
    esac
    curl -q -fsSL --proto '=https' --retry 2 --max-time 120 -o caddy.tar.gz \
        "https://github.com/caddyserver/caddy/releases/download/v2.11.9/caddy_2.11.9_linux_${arch}.tar.gz" &&
    printf '%s  caddy.tar.gz\n' "$digest" | sha256sum -c - &&
    tar -xzf caddy.tar.gz caddy && chmod 755 caddy
)

lite_caddy_owned() {
    [ -f "$LITE_CADDY_UNIT" ] && [ ! -L "$LITE_CADDY_UNIT" ] &&
        grep -qxF '# Managed by Joan-bbs/Lite' "$LITE_CADDY_UNIT" &&
        [ -d "$LITE_CADDY_DIR" ] && [ ! -L "$LITE_CADDY_DIR" ]
}

disable_lite_caddy() {
    lite_caddy_owned || { log_info "没有由 Lite 管理的 Caddy 服务"; return 0; }
    systemctl disable --now lite-caddy.service || return 1
    log_info "Lite HTTPS 已停用，配置和证书已保留。"
}

setup_lite_caddy() (
    [ "$(current_service_manager)" = systemd ] && is_installed && service_is_active || {
        log_error "请先在 systemd 服务器上启动 Lite。"; return 1
    }
    domain=$(ui_input "可选：Caddy 自动 HTTPS" "域名须解析至本机并放行 TCP 80/443。输入域名启用，留空跳过" "") || return 0
    [ -n "$domain" ] || return 2
    domain=$(printf '%s' "$domain" | LC_ALL=C tr 'A-Z' 'a-z')
    port=$(read_listen_port)
    lite_caddy_config "$domain" "$port" >/dev/null || {
        log_error "请只输入公网域名，例如 lite.example.com。Lite 端口不能为 80 或 443。"; return 1
    }
    for tool in curl ss tar sha256sum install; do
        command -v "$tool" >/dev/null || { log_error "缺少 $tool，请安装后重试"; return 1; }
    done
    upstream=$(lite_http_host "$port") || {
        log_error "本机 Lite HTTP 无响应，请检查端口和内置 HTTPS。"; return 1
    }
    existing=no
    running=no
    if lite_caddy_owned; then
        existing=yes
        systemctl is-active --quiet lite-caddy.service && running=yes
    elif [ -e "$LITE_CADDY_DIR" ] || [ -L "$LITE_CADDY_DIR" ] ||
         [ -e "$LITE_CADDY_UNIT" ] || [ -L "$LITE_CADDY_UNIT" ] ||
         systemctl cat lite-caddy.service >/dev/null 2>&1; then
        log_error "存在非本脚本管理的 lite-caddy 文件或服务，已停止。"; return 1
    fi
    if [ "$running" = no ]; then
        listeners=$(ss -H -ltn 'sport = :80 or sport = :443') || return 1
        [ -z "$listeners" ] || { log_error "TCP 80/443 已占用，请使用现有反代。"; return 1; }
    fi
    work=$(mktemp -d /opt/.lite-https.XXXXXX) || return 1
    trap 'rm -rf "$work"' EXIT
    lite_caddy_config "$domain" "$port" "$upstream" > "$work/Caddyfile" || return 1
    if [ "$existing" = yes ]; then
        binary=$LITE_CADDY_DIR/caddy
        cp "$LITE_CADDY_DIR/Caddyfile" "$work/previous" || return 1
    else
        lite_caddy_binary "$work" || { log_error "下载或校验 Caddy 失败"; return 1; }
        binary=$work/caddy
    fi
    "$binary" validate --config "$work/Caddyfile" --adapter caddyfile || return 1
    if [ "$existing" = no ]; then
        lite_caddy_unit > "$work/lite-caddy.service" &&
        mkdir -m 755 "$LITE_CADDY_DIR" &&
        install -m 755 "$binary" "$LITE_CADDY_DIR/caddy" &&
        install -m 644 "$work/lite-caddy.service" "$LITE_CADDY_UNIT" || return 1
    fi
    install -m 644 "$work/Caddyfile" "$LITE_CADDY_DIR/Caddyfile.new" &&
    mv "$LITE_CADDY_DIR/Caddyfile.new" "$LITE_CADDY_DIR/Caddyfile" &&
    systemctl daemon-reload && systemctl restart lite-caddy.service && sleep 2 &&
    systemctl is-active --quiet lite-caddy.service && systemctl enable lite-caddy.service || {
        if [ "$existing" = yes ]; then
            install -m 644 "$work/previous" "$LITE_CADDY_DIR/Caddyfile"
        fi
        if [ "$running" = yes ]; then
            systemctl restart lite-caddy.service
        else
            systemctl stop lite-caddy.service
        fi
        log_error "Caddy 启动失败，请查看 journalctl -u lite-caddy.service"; return 1
    }
    log_info "Caddy 正在申请证书，最多等待约 1 分钟…"
    for attempt in 1 2 3 4 5 6 7 8 9 10 11 12; do
        if curl -q --noproxy '*' --resolve "$domain:443:127.0.0.1" --max-time 3 -fs \
            -o /dev/null "https://$domain/"; then
            ui_msgbox "HTTPS 已验证" "本机证书及反向代理检查通过：https://$domain\n请从外网确认访问，原 HTTP 端口仍保留。"
            return 0
        fi
        sleep 2
    done
    if [ "$running" = yes ] && ! cmp -s "$work/previous" "$work/Caddyfile"; then
        install -m 644 "$work/previous" "$LITE_CADDY_DIR/Caddyfile" && systemctl restart lite-caddy.service || return 1
        ui_msgbox "HTTPS 尚未验证" "新配置验证未通过，已恢复此前的反代配置。请查看 journalctl -u lite-caddy -n 50"
        return 1
    fi
    ui_msgbox "HTTPS 尚未验证" "Caddy 已启动，签发或代理检查尚未通过。请检查 DNS 和端口。\n日志：journalctl -u lite-caddy -n 50\n原 Lite 端口仍可使用。"
    return 1
)

install_binary() {
    log_step "开始二进制安装..."

    if is_installed; then
        ui_msgbox "提示" "Lite 已安装。\n如需升级，请使用主菜单中的升级选项。"
        return
    fi

    select_channel
    ask_listen_port || return

    if ! install_dependencies; then
        ui_msgbox "错误" "安装下载工具失败。软路由请先执行：opkg update && opkg install wget ca-bundle"
        return 1
    fi

    arch=$(detect_arch) || return 1
    log_info "检测到架构: $arch"
    log_info "服务管理: $(current_service_manager)"

    log_step "创建安装目录: $INSTALL_DIR"
    mkdir -p "$INSTALL_DIR"
    log_step "创建数据目录: $DATA_DIR"
    mkdir -p "$DATA_DIR"

    download_url=$(get_download_url "$arch") || {
        ui_msgbox "错误" "获取下载链接失败，请检查网络连接或稍后重试。"
        return 1
    }

    log_step "下载 Lite 二进制文件..."
    log_info "URL: $download_url"
    tmp_bin=$(mktemp /tmp/lite-download.XXXXXX) || {
        ui_msgbox "错误" "无法创建下载临时文件。"
        return 1
    }
    if ! download_file "$download_url" "$tmp_bin"; then
        rm -f "$tmp_bin"
        ui_msgbox "错误" "下载失败，请检查网络连接。"
        return 1
    fi

    if ! verify_binary_checksum "$download_url" "$tmp_bin" "Lite-linux-${arch}"; then
        rm -f "$tmp_bin"
        ui_msgbox "错误" "二进制 SHA-256 校验失败，已中止安装。"
        return 1
    fi

    chmod 755 "$tmp_bin"
    if ! mv -f "$tmp_bin" "$BINARY_PATH"; then
        rm -f "$tmp_bin"
        ui_msgbox "错误" "写入二进制文件失败: $BINARY_PATH"
        return 1
    fi
    log_success "Lite 二进制文件安装完成: $BINARY_PATH"

    if ! service_available; then
        ui_msgbox "安装完成" "警告：未检测到 systemd 或 OpenWrt procd，已跳过服务创建。\n\n您可以手动运行 Lite：\n    $BINARY_PATH server -l 0.0.0.0:$LISTEN_PORT"
        return
    fi

    create_service "$LISTEN_PORT" || return 1
    service_enable
    service_ctl start

    if wait_for_service_active; then
        log_success "轻量.Lite 服务启动成功"
        if [ "$(current_service_manager)" = systemd ]; then
            setup_lite_caddy && systemctl is-active --quiet lite-caddy.service && return 0
        fi
        show_access_info "$LISTEN_PORT"
    else
        ui_msgbox "错误" "Lite 服务启动失败。请查看系统日志。"
        return 1
    fi
}

# Check the local listener, not an external reverse proxy or a cached page.
lite_get_local() (
    if command -v curl >/dev/null 2>&1; then
        curl -q --noproxy '*' -gkfs --max-time 3 "$1"
    elif command -v wget >/dev/null 2>&1; then
        http_proxy= https_proxy= no_proxy=127.0.0.1,::1 wget -T 3 -qO- "$1"
    else
        uclient-fetch -Y off -T 3 -O- "$1" 2>/dev/null
    fi
)

lite_build_id() {
    doc=$(tr -d '[:space:]')
    version=$(printf '%s' "$doc" | sed -n 's/.*"version":"\([^"]*\)".*/\1/p')
    hash=$(printf '%s' "$doc" | sed -n 's/.*"hash":"\([^"]*\)".*/\1/p')
    [ -n "$version" ] && [ -n "$hash" ] || return 1
    printf '%s@%s\n' "$version" "$hash"
}

lite_probe() (
    port=$(read_listen_port)
    case "$port" in ''|*[!0-9]*) exit 1 ;; esac
    [ "$port" -ge 1 ] && [ "$port" -le 65535 ] || exit 1
    for host in 127.0.0.1 '[::1]'; do
        for scheme in http https; do
            base="$scheme://$host:$port"
            body=$(lite_get_local "$base/ping") || continue
            [ "$body" = pong ] || continue
            if [ -n "$1" ]; then
                observed=$(lite_get_local "$base/api/version" | lite_build_id) || continue
                [ "$observed" = "$1" ] || continue
            fi
            exit 0
        done
    done
    exit 1
)

wait_for_lite_ready() (
    good=0
    attempt=0
    while [ "$attempt" -lt 60 ]; do
        if service_is_active && lite_probe "$1"; then
            good=$((good+1))
            [ "$good" -lt 3 ] || exit 0
        else
            good=0
        fi
        attempt=$((attempt+1))
        sleep 2
    done
    exit 1
)

# Only copy data while the managed service is stopped. Keep the last
# successful snapshot until the replacement has passed its health checks.
save_upgrade_files() (
    umask 077
    mkdir -m 700 "$backup_dir" || exit 1
    trap 'rm -rf "$backup_dir"' EXIT
    cp -p "$BINARY_PATH" "$backup_path" || exit 1
    if [ -d "$DATA_DIR/data" ]; then
        cp -a "$DATA_DIR/data/." "$backup_dir/data" || exit 1
    fi
    trap - EXIT
)

keep_upgrade_files() (
    last="$INSTALL_DIR/.lite-previous"
    if [ -d "$last" ] && [ ! -L "$last" ] && [ -f "$last/.lite-managed-backup" ]; then
        mv "$last" "$backup_dir/old" || exit 1
    fi
    [ ! -e "$last" ] && [ ! -L "$last" ] || exit 1
    touch "$backup_dir/.lite-managed-backup" && mv "$backup_dir" "$last" || exit 1
    if [ -f "$last/old/.lite-managed-backup" ]; then rm -rf "$last/old"; fi
)

restore_upgrade_backup() {
    rm -f "$download_path"
    service_ctl stop >/dev/null 2>&1 || return 1
    if service_is_active; then return 1; fi
    restore_tmp="${BINARY_PATH}.restore.$$"
    if ! cp "$backup_path" "$restore_tmp"; then
        rm -f "$restore_tmp"
        log_error "恢复原二进制文件失败: $backup_path"
        return 1
    fi
    if ! chmod 755 "$restore_tmp" || ! mv -f "$restore_tmp" "$BINARY_PATH"; then
        rm -f "$restore_tmp"
        log_error "原子替换原二进制文件失败: $BINARY_PATH"
        return 1
    fi
    service_ctl start || return 1
    wait_for_lite_ready
}

upgrade_lite() {
    log_step "升级 Lite..."

    if ! is_installed; then
        ui_msgbox "错误" "Lite 未安装。请先安装它。"
        return 1
    fi

    if ! service_available; then
        ui_msgbox "错误" "未检测到 systemd 或 OpenWrt procd。无法管理服务。"
        return 1
    fi

    select_channel

    arch=$(detect_arch)
    if [ $? -ne 0 ] || [ -z "$arch" ]; then
        log_error "检测系统架构失败，升级已取消"
        ui_msgbox "错误" "检测系统架构失败，升级已取消，原服务未受影响。"
        return 1
    fi

    download_url=$(get_download_url "$arch")
    if [ $? -ne 0 ] || [ -z "$download_url" ]; then
        log_error "获取下载链接失败，升级已取消"
        ui_msgbox "错误" "获取下载链接失败，升级已取消，原服务未受影响。"
        return 1
    fi

    download_path=$(mktemp /tmp/lite-download.XXXXXX)
    if [ $? -ne 0 ] || [ -z "$download_path" ]; then
        log_error "创建下载临时文件失败，升级已取消"
        ui_msgbox "错误" "无法创建下载临时文件，升级已取消，原服务未受影响。"
        return 1
    fi

    log_step "下载最新版本..."
    if ! download_file "$download_url" "$download_path"; then
        rm -f "$download_path"
        log_error "下载失败，升级已取消"
        ui_msgbox "错误" "下载失败，升级已取消，原服务未受影响。"
        return 1
    fi

    if ! verify_binary_checksum "$download_url" "$download_path" "Lite-linux-${arch}"; then
        rm -f "$download_path"
        log_error "SHA-256 校验失败，升级已取消"
        ui_msgbox "错误" "新版本 SHA-256 校验失败，升级已取消，原服务未受影响。"
        return 1
    fi

    log_step "停止 Lite 服务..."
    if ! service_ctl stop; then
        rm -f "$download_path"
        if service_ctl start && wait_for_service_active; then
            ui_msgbox "错误" "停止 Lite 服务失败，升级已取消并已确认原服务正常运行。"
        else
            ui_msgbox "错误" "停止 Lite 服务失败，升级已取消，但原服务状态异常，请检查服务日志。"
        fi
        return 1
    fi

    log_step "备份旧程序和本地 data 目录..."
    backup_dir="$INSTALL_DIR/.lite-upgrade.$(date +%Y%m%d_%H%M%S).$$"
    backup_path="$backup_dir/Lite"
    if service_is_active || ! save_upgrade_files; then
        rm -f "$download_path"
        log_error "未能停服或备份，升级已取消，请检查磁盘空间和目录权限"
        if service_ctl start && wait_for_service_active; then
            ui_msgbox "错误" "备份当前版本失败，升级已取消并已重新启动原服务。"
        else
            ui_msgbox "错误" "备份当前版本失败，升级已取消，但原服务未能重新启动，请检查服务日志。"
        fi
        return 1
    fi

    if ! chmod 755 "$download_path" || ! mv -f "$download_path" "$BINARY_PATH"; then
        log_error "安装新版本失败，正在从本次备份恢复"
        if restore_upgrade_backup; then
            ui_msgbox "错误" "安装新版本失败，已从本次备份恢复。"
        else
            ui_msgbox "错误" "安装新版本失败，且原版本恢复后未能正常运行，请检查服务日志。"
        fi
        return 1
    fi

    log_step "检查服务配置..."
    manager=$(current_service_manager)
    service_exists=0
    case "$manager" in
        systemd)
            [ -f "$(systemd_unit_file)" ] && service_exists=1
            ;;
        procd)
            [ -f "$(initd_script)" ] && service_exists=1
            ;;
    esac
    if [ "$service_exists" -eq 1 ]; then
        log_info "保留现有服务配置（避免覆盖自定义监听地址与运行用户）"
        [ -f "$ENV_FILE" ] && chmod 600 "$ENV_FILE" 2>/dev/null || true
        if [ "$manager" = "systemd" ]; then
            systemctl daemon-reload >/dev/null 2>&1 || true
        fi
    else
        if ! create_service "$(read_listen_port)"; then
            log_error "创建服务配置失败，正在从本次备份恢复"
            if restore_upgrade_backup; then
                ui_msgbox "错误" "创建服务配置失败，已从本次备份恢复。"
            else
                ui_msgbox "错误" "创建服务配置失败，且原版本恢复后未能正常运行，请检查服务日志。"
            fi
            return 1
        fi
        service_enable >/dev/null 2>&1 || true
    fi

    log_step "重启 Lite 服务..."
    if expected_build=$("$BINARY_PATH" version --json | lite_build_id) &&
       service_ctl start && wait_for_lite_ready "$expected_build"; then
        if keep_upgrade_files; then backup_dir="$INSTALL_DIR/.lite-previous"; fi
        ui_msgbox "升级完成" "Lite 已连续三次通过 /ping 和版本检查。升级前备份：$backup_dir"
    else
        log_error "健康检查失败，恢复旧程序。数据备份位于 $backup_dir，未覆盖现有数据。"
        if restore_upgrade_backup; then
            ui_msgbox "错误" "新版本未能启动，已恢复并重新启动原版本。"
        else
            ui_msgbox "错误" "新版本未能启动，且原版本恢复后仍未正常运行，请检查服务日志。"
        fi
        return 1
    fi
}

stop_and_confirm() (
    service_ctl stop || exit 1
    case "$(current_service_manager)" in
        systemd)
            state=$(systemctl show "$(service_unit)" -p ActiveState --value) || exit 1
            case "$state" in inactive|failed) ;; *) exit 1 ;; esac
            [ "$(systemctl show "$(service_unit)" -p MainPID --value)" = 0 ] || exit 1
            ;;
        procd)
            if service_is_active; then exit 1; fi
            ;;
        *) exit 1 ;;
    esac
    exit 0
)

uninstall_lite() {
    log_step "卸载 Lite..."

    if ! is_installed; then
        ui_msgbox "提示" "Lite 未安装。"
        return 0
    fi

    if ! ui_yesno "确认卸载" "这将删除 Lite 二进制文件和服务。\n\n您确定要继续吗？"; then
        log_info "卸载已取消"
        return 0
    fi

    if service_available; then
        log_step "停止并禁用服务..."
        stop_and_confirm || {
            ui_msgbox "错误" "无法确认服务已停止，已取消卸载，保留程序和配置。"
            return 1
        }
        manager=$(current_service_manager)
        case "$manager" in
            systemd)
                systemctl disable "$(service_unit)" || return 1
                rm -f "$(systemd_unit_file)" || return 1
                systemctl daemon-reload || return 1
                log_success "systemd 服务已删除"
                ;;
            procd)
                script=$(initd_script)
                if [ -x "$script" ]; then
                    "$script" disable || return 1
                    rm -f "$script" || return 1
                fi
                rm -f "$(pid_file)"
                log_success "procd 服务已删除"
                ;;
        esac
    else
        log_error "无法确认服务已停止，已取消卸载。"
        return 1
    fi

    if lite_caddy_owned; then disable_lite_caddy || return 1; fi
    log_step "删除二进制文件..."
    rm -f "$BINARY_PATH" || return 1
    rmdir "$INSTALL_DIR" 2>/dev/null || log_info "数据目录 $INSTALL_DIR 不为空，未删除"
    log_success "Lite 二进制文件已删除"
    ui_msgbox "卸载完成" "Lite 卸载完成。\n\n数据文件保留在 $DATA_DIR"
}

show_status() {
    if ! is_installed; then
        ui_msgbox "错误" "Lite 未安装。"
        return
    fi
    if ! service_available; then
        ui_msgbox "错误" "未检测到 systemd 或 OpenWrt procd。无法获取服务状态。"
        return
    fi
    manager=$(current_service_manager)
    if tui_enabled; then
        case "$manager" in
            systemd) status_output=$(systemctl status "$(service_unit)" --no-pager -l 2>&1) ;;
            procd) status_output=$("$(initd_script)" status 2>&1) ;;
        esac
        ui_msgbox "服务状态" "$status_output"
    else
        log_step "Lite 服务状态:"
        case "$manager" in
            systemd) systemctl status "$(service_unit)" --no-pager -l ;;
            procd) "$(initd_script)" status ;;
        esac
        printf '按回车键继续...' >&2
        read -r _
    fi
}

show_logs() {
    if ! is_installed; then
        ui_msgbox "错误" "Lite 未安装。"
        return
    fi
    if ! service_available; then
        ui_msgbox "错误" "未检测到 systemd 或 OpenWrt procd。无法获取服务日志。"
        return
    fi
    if tui_enabled; then
        clear 2>/dev/null || true
    fi
    log_step "查看 Lite 服务日志 (按 Ctrl+C 退出)..."
    manager=$(current_service_manager)
    case "$manager" in
        systemd) journalctl -u "$SERVICE_NAME" -f --no-pager ;;
        procd)
            if command -v logread >/dev/null 2>&1; then
                logread -f -e Lite
            else
                log_error "未找到 logread"
            fi
            ;;
    esac
}

restart_service() {
    if ! is_installed; then
        ui_msgbox "错误" "Lite 未安装。"
        return 1
    fi
    if ! service_available; then
        ui_msgbox "错误" "未检测到 systemd 或 OpenWrt procd。无法重启服务。"
        return 1
    fi
    log_step "重启 Lite 服务..."
    if service_ctl restart && wait_for_service_active; then
        ui_msgbox "成功" "服务重启成功。"
    else
        ui_msgbox "错误" "服务重启失败，请检查日志。"
        return 1
    fi
}

stop_service() {
    if ! is_installed; then
        ui_msgbox "错误" "Lite 未安装。"
        return 1
    fi
    if ! service_available; then
        ui_msgbox "错误" "未检测到 systemd 或 OpenWrt procd。无法停止服务。"
        return 1
    fi
    log_step "停止 Lite 服务..."
    if ! stop_and_confirm; then
        ui_msgbox "错误" "无法确认 Lite 已停止，请检查服务状态。"
        return 1
    fi
    ui_msgbox "成功" "服务已停止。"
}

main_menu() {
    while true; do
        show_banner
        choice=$(ui_menu "Lite 监控系统安装器" "请选择操作：" \
            "1" "安装 Lite" \
            "2" "升级 Lite" \
            "3" "卸载 Lite" \
            "4" "查看状态" \
            "5" "查看日志" \
            "6" "重启服务" \
            "7" "停止服务" \
            "8" "退出" \
            "9" "配置 Caddy 自动 HTTPS（systemd）" \
            "10" "停用 Lite 专用 Caddy")

        if [ $? -ne 0 ] && tui_enabled; then
            clear 2>/dev/null || true
            exit 0
        fi

        action_status=0
        case $choice in
            1) install_binary ;;
            2) upgrade_lite ;;
            3) uninstall_lite ;;
            4) show_status ;;
            5) show_logs ;;
            6) restart_service ;;
            7) stop_service ;;
            9) setup_lite_caddy ;;
            10) disable_lite_caddy ;;
            8)
                tui_enabled && clear 2>/dev/null || true
                exit 0
                ;;
            *) ui_msgbox "错误" "无效选项"; action_status=1 ;;
        esac || action_status=$?

        if ! tui_enabled; then
            return "$action_status"
        fi
    done
}

if [ "${LITE_INSTALLER_LIBRARY_ONLY:-0}" != "1" ]; then
    check_root
    detect_tui
    SERVICE_MANAGER=$(detect_service_manager)
    main_menu
fi
