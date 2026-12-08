#!/bin/sh
# Railway tidak bisa memasang file dari laptop, jadi sertifikat dan akun awal buatan setup.sh
# dikirim sebagai variabel base64 lalu ditulis di sini. Di docker compose variabel ini kosong
# dan file datang dari ./certs dan ./emqx/accounts.csv.
set -e
dir=/opt/emqx/etc/smarttps
if [ -n "$EMQX_SERVER_KEY_B64" ]; then
  echo "$EMQX_CA_CRT_B64" | base64 -d > "$dir/certs/ca.crt"
  echo "$EMQX_SERVER_CRT_B64" | base64 -d > "$dir/certs/server.crt"
  echo "$EMQX_SERVER_KEY_B64" | base64 -d > "$dir/certs/server.key"
  echo "$EMQX_ACCOUNTS_B64" | base64 -d > "$dir/accounts.csv"
fi
exec /usr/bin/docker-entrypoint.sh "$@"
