#!/usr/bin/env bash
set -eo pipefail
cd "$(dirname "$0")/.."
source ./mtp.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
CONFIG_DIR=$work
PY_DIR=$work
valid_domain cdn.example.com
for d in '-a.example' 'a..b' 'a.com/path' 'https://example.com' '$(id).com' '127.0.0.1'; do
    if valid_domain "$d"; then exit 1; fi
done
valid_port 65535
for n in 0 0008 65536 '1+2' '-1'; do
    if valid_port "$n"; then exit 1; fi
done
listening() { [[ $1 == 443 ]]; }
choose_endpoint '' <<< $'example.com\n'
[[ $PORT == 8443 ]]
secret=ee00112233445566778899aabbccddeeff6578616d706c652e636f6d
valid_secret "$secret" example.com
! valid_secret "$secret" other.com || exit 1
printf 'CORE=PY\nPORT=8443\nDOMAIN=example.com\nSECRET=%s\nOTHER=$(touch %s/bad)\n' "$secret" "$work" > "$work/config"
load_config
[[ ! -e $work/bad && $SECRET == "$secret" ]]
printf 'PORT = 8443\n# keep\n' > "$work/config.py"
service_is_active() { return 0; }
service_restart() { return 0; }
sleep() { :; }
tag=00112233445566778899aabbccddeeff
manage_tag <<< "$tag"
grep -qx "AD_TAG = \"$tag\"" "$work/config.py"
[[ $(stat -c %a "$work/config.py") == 600 ]]
cp "$work/config.py" "$work/original"
manage_tag <<< 'invalid' || :
cmp "$work/config.py" "$work/original"
service_restart() { return 1; }
manage_tag <<< 0 || :
cmp "$work/config.py" "$work/original"
service_is_active() { return 1; }
manage_tag <<< 0
[[ $(<"$work/config.py") == $'PORT = 8443\n# keep' ]]
echo PASS
