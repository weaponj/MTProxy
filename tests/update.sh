#!/usr/bin/env bash
set -eo pipefail
cd "$(dirname "$0")/.."
source ./mtp.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
MTP_CMD=$work/mtp
cp mtp.sh "$MTP_CMD"
chmod +x "$MTP_CMD"

# Exercise both outcomes without contacting GitHub.
download_file() {
    [[ $1 == "https://raw.githubusercontent.com/weaponj/MTProxy/$revision/mtp.sh" ]] || return 1
    cp "$payload" "$2"
}
revision=0123456789012345678901234567890123456789
latest_revision() { echo "$revision"; }
if (MTP_CMD=$work/missing/mtp; update_script) 2>/dev/null; then echo 'false success'; exit 1; fi
payload=$work/new
printf '%s\n' 'SCRIPT_VERSION="test"' 'menu() { echo "代理链接"; }' 'menu' > "$payload"
cp "$payload" "$MTP_CMD"
out=$(update_script </dev/null)
[[ $out == *无需更新* ]]
printf 'old\n' > "$MTP_CMD"
out=$(update_script <<< 0)
[[ $out == *代理链接* ]]
cmp "$work/new" "$MTP_CMD"
payload=$work/bad
printf 'not a script\n' > "$payload"
if (update_script); then exit 1; fi
cmp "$work/new" "$MTP_CMD"
echo 'update PASS'
