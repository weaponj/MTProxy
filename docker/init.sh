#!/usr/bin/env bash
set -eo pipefail
cd "$(dirname "$0")"
source ../mtp.sh
DOMAIN=${1:-azure.microsoft.com}
valid_domain "$DOMAIN" || { echo '无效域名'; exit 1; }
[[ ! -e config.toml ]] || { echo '已存在 config.toml，不覆盖密钥。'; exit 1; }
secret=$(docker run --rm --network none nineseconds/mtg:2.3.0 generate-secret --hex "$DOMAIN")
valid_secret "$secret" "$DOMAIN" || { echo '密钥校验失败'; exit 1; }
umask 077
set -C
printf 'secret = "%s"\nbind-to = "0.0.0.0:3128"\ntolerate-time-skewness = "30s"\n' "$secret" > config.toml
echo '已生成 config.toml。请确认端口后执行 docker compose up -d。'
