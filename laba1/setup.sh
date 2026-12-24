#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .local
umask 077
if [ ! -s .local/server.key ] || [ ! -s .local/server.crt ]; then
  cat > .local/openssl.cnf <<'EOF'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = localhost
[ext]
subjectAltName = DNS:localhost,DNS:notes.test,DNS:other.test,IP:127.0.0.1
EOF
  openssl req -x509 -nodes -newkey rsa:2048 -days 365 -keyout .local/server.key -out .local/server.crt -config .local/openssl.cnf
fi
# Учебные данные, только на localhost. Не используйте реальный пароль.
printf 'admin:%s\n' "$(openssl passwd -apr1 'labadmin')" > .local/.htpasswd
chmod 755 .local
chmod 644 .local/server.crt .local/.htpasswd
chmod 600 .local/server.key
echo 'TLS и Basic Auth готовы. Локальный логин admin, пароль labadmin.'
