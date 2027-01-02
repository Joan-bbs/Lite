#!/bin/sh
set -e
LITE_INSTALLER_LIBRARY_ONLY=1
. ./install-lite.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
INSTALL_DIR="$work"
DATA_DIR="$work"
BINARY_PATH="$work/Lite"
ENV_FILE="$work/lite.env"
mkdir "$work/data"
echo sample > "$work/data/lite.db"
echo old > "$BINARY_PATH"
touch "$work/active" "$work/unit"
service_available() { return 0; }
current_service_manager() { echo systemd; }
systemd_unit_file() { echo "$work/unit"; }
systemctl() { return 0; }
service_ctl() {
    case "$1" in
        start) touch "$work/active" ;;
        stop) rm -f "$work/active" ;;
    esac
}
service_is_active() { test -f "$work/active"; }
ui_msgbox() { echo "$2"; }
download_file() { printf '%s\n' '#!/bin/sh' "echo '{\"version\":\"$build\",\"hash\":\"test123\"}'" > "$2"; }
verify_binary_checksum() { return 0; }
sleep() { :; }
curl() {
    case "$*" in
        */api/version) "$BINARY_PATH" version --json ;;
        *) if grep -q broken "$BINARY_PATH"; then echo '<html>bad</html>'
           else echo pong; echo ok >> "$work/checks"; fi ;;
    esac
}
build=broken
if upgrade_lite; then exit 1; fi
grep -qx old "$BINARY_PATH"
grep -qx sample "$backup_dir/data/lite.db"
test "$(wc -l < "$work/checks")" -eq 3
# Simulate distinct invocations.
mv "$backup_dir" "$work/failed"
build=new
upgrade_lite
grep -qx old "$work/.lite-previous/Lite"
test "$(wc -l < "$work/checks")" -eq 6
build=next
upgrade_lite
grep -q '"version":"new"' "$work/.lite-previous/Lite"
grep -qx sample "$work/.lite-previous/data/lite.db"
grep -q '"version":"next"' "$BINARY_PATH"
test ! -e "$work/.lite-previous/old"

echo LISTEN_PORT=28888 > "$ENV_FILE"
echo "ExecStart=/opt/lite/Lite server -l 127.0.0.1:38080" > "$work/unit"
test "$(read_listen_port)" = 38080
echo "ExecStart=/opt/lite/Lite server --listen=[::1]:39090" > "$work/unit"
test "$(read_listen_port)" = 39090
systemctl() { echo '{ path=/opt/lite/Lite ; argv[]=/opt/lite/Lite server --listen :30001 ; ignore_errors=no ; }'; }
test "$(read_listen_port)" = 30001
current_service_manager() { echo procd; }
test "$(read_listen_port)" = 28888
backup_dir="$work/partial"
backup_path="$backup_dir/Lite"
cp() { if [ "$1" = "-a" ]; then return 1; fi; command cp "$@"; }
if save_upgrade_files; then exit 1; fi
test ! -e "$backup_dir"
grep -q '"version":"new"' "$work/.lite-previous/Lite"
TUI_TOOL=""
show_banner() { :; }
ui_menu() { echo 2; }
upgrade_lite() { return 7; }
rc=0
main_menu || rc=$?
test "$rc" = 7
upgrade_lite() { return 0; }
main_menu
echo 'OK: ports, failed backup, rotation and menu status'
curl() { case "$*" in *"http://[::1]:28888/ping"*) echo pong ;; *) return 1 ;; esac; }
lite_probe

test "$(lite_http_host 28888)" = '[::1]'
lite_caddy_config lite.example.com 28888 '[::1]' | grep -F 'reverse_proxy [::1]:28888'
if lite_caddy_config lite.example.com 28888 example.org; then exit 1; fi
curl() { case "$*" in */api/version) echo '{"data":{"version":"old","hash":"abc1234"}}' ;; *) echo pong ;; esac; }
if lite_probe 'new@abc1234'; then exit 1; fi
if lite_probe 'old@wrong'; then exit 1; fi
lite_probe 'old@abc1234'
current_service_manager() { echo systemd; }
ui_yesno() { return 0; }
lite_caddy_owned() { return 1; }
service_ctl() { return 1; }
if stop_service || restart_service || uninstall_lite; then exit 1; fi
test -f "$BINARY_PATH" && test -f "$work/unit" || exit 1
service_ctl() { return 0; }
systemctl() { echo active; }
if stop_service || uninstall_lite; then exit 1; fi
test -f "$BINARY_PATH" && test -f "$work/unit" || exit 1
systemctl() { case "$*" in *ActiveState*) echo inactive ;; *MainPID*) echo 0 ;; esac; }
stop_service
test -s "$work/data/lite.db"
echo 'OK: build verification, service failures, blocked uninstall, IPv6'
