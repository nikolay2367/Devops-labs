#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
curl_local() { curl -4 --noproxy '*' -k -sS --max-time 12 "$@"; }
base=https://localhost
fail() { echo "FAIL: $*" >&2; exit 1; }
status() { curl_local -o /dev/null -w '%{http_code}' "$@"; }
expect() {
  local expected=$1; shift
  local actual
  actual=$(status "$@")
  printf '%s -> HTTP %s (ожидается %s)\n' "$*" "$actual" "$expected"
  [ "$actual" = "$expected" ] || fail "$*"
}
echo '=== Конфигурация и контейнеры ==='
docker compose ps
docker compose exec -T nginx nginx -t
echo '=== HTTP -> HTTPS ==='
curl_local -I http://localhost/
expect 301 http://localhost/
expect 200 "$base/"
# Дополнительно проверяем сертификат против созданного самоподписанного сертификата.
curl -4 --noproxy '*' --cacert .local/server.crt -fsS -o /dev/null "$base/"
expect 200 "$base/static/app.js"
expect 200 "$base/static/styles.css"
echo '=== Сохранение заметки через Nginx ==='
note="Lab1 nginx $(date +%s)"
curl_local -f -H 'Content-Type: application/json' -d "$(printf '{"content":"%s"}' "$note")" "$base/api/notes"
echo
curl_local -f "$base/api/notes" | grep -F "$note"
sleep 2
echo '=== Два бэкенда ===' 
seen=''
for i in 1 2 3 4 5 6; do
  header=$(curl_local -D - -o /dev/null "$base/api/health" | tr -d '\r' | grep -i '^X-Backend-ID:')
  echo "$header"
  seen="$seen $header"
  sleep 0.35
done
[[ "$seen" == *backend1* && "$seen" == *backend2* ]] || fail 'не достигнуты оба бэкенда'
echo '=== Остановка backend1; восстановление после проверки ==='
trap 'docker compose start backend1 >/dev/null || true' EXIT
docker compose stop backend1
docker compose ps -a
for i in 1 2 3; do
  expect 200 "$base/api/health"
  curl_local -D - -o /dev/null "$base/api/health" | tr -d '\r' | grep -i '^X-Backend-ID: backend2'
  sleep 0.5
done
docker compose start backend1
trap - EXIT
echo '=== Alias ==='
curl_local -f "$base/docs/" | grep -o 'LAB1-DOCS-ALIAS'
echo '=== Виртуальные хосты ==='
curl_local -f --resolve other.test:443:127.0.0.1 https://other.test/ | grep -o 'LAB1-OTHER-VHOST'
expect 404 --resolve other.test:443:127.0.0.1 https://other.test/api/health
expect 404 --resolve unknown.test:443:127.0.0.1 https://unknown.test/
echo '=== Basic Auth и 404 ==='
expect 401 "$base/admin"
expect 200 -u admin:labadmin "$base/admin"
expect 404 "$base/admin.html"
expect 404 "$base/no-such-page"
curl_local "$base/no-such-page" | grep -o 'LAB1-CUSTOM-404'
echo '=== Rate limit ==='
sleep 2
temp=$(mktemp)
trap 'rm -f "$temp"' EXIT
for i in $(seq 1 25); do
  (printf "%s\n" "$(status "$base/api/health")") >> "$temp" &
done
wait
sort "$temp" | uniq -c
grep -qx 429 "$temp" || fail 'нет HTTP 429'
sleep 2
expect 200 "$base/api/health"
echo 'PASS: проверки Nginx завершены'
