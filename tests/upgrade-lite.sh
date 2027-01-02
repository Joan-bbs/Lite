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
download_file() { echo "$build" > "$2"; }
verify_binary_checksum() { return 0; }
sleep() { :; }
curl() {
    if grep -qx broken "$BINARY_PATH"; then echo '<html>bad</html>'
    else echo pong; echo ok >> "$work/checks"; fi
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
grep -qx new "$work/.lite-previous/Lite"
grep -qx sample "$work/.lite-previous/data/lite.db"
grep -qx next "$BINARY_PATH"
test ! -e "$work/.lite-previous/old"
