#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
base="http://127.0.0.1:${FRONTEND_PORT:-8080}"
api() { curl --noproxy '*' -fsS --max-time 10 "$@"; }
wait_api() {
  for i in $(seq 1 60); do
    if api "$base/api/health" 2>/dev/null; then echo; return 0; fi
    sleep 2
  done
  echo 'FAIL: API недоступен' >&2; return 1
}
echo '=== Три контейнера ==='
docker compose ps
wait_api
api -o /dev/null "$base/static/app.js"
api -o /dev/null "$base/static/styles.css"
echo '=== whoami ==='
actual=$(docker compose exec -T backend whoami)
echo "$actual"
[ "$actual" = app ]
echo '=== Запись заметки ==='
note="Lab2 persistence $(date +%s)"
api -H 'Content-Type: application/json' -d "$(printf '{"content":"%s"}' "$note")" "$base/api/notes"
echo
api "$base/api/notes" | grep -F "$note"
echo '=== Удаляем и пересоздаём контейнер БД, не том ==='
docker compose stop db
docker compose rm -f db
docker compose up -d --no-deps db
wait_api
api "$base/api/notes" | grep -F "$note"
echo 'PASS: запись осталась в именованном томе'
echo '=== Проверка сетевой изоляции ==='
docker compose exec -T frontend nc -zvw3 backend 5000
if docker compose exec -T frontend nc -zvw3 db 5432; then
    echo 'FAIL: frontend достучался до db' >&2; exit 1
fi
db_id=$(docker compose ps -q db)
db_ip=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$db_id")
[ -n "$db_ip" ]
echo "Проверяем прямой IP БД: $db_ip"
if docker compose exec -T frontend nc -zvw3 "$db_ip" 5432; then
    echo 'FAIL: frontend достучался до IP базы' >&2; exit 1
fi
docker compose exec -T backend python -c "import socket; s=socket.create_connection(('db',5432),3); s.close(); print('backend -> db: OK')"
echo 'PASS: frontend -> backend -> db; frontend -> db заблокирован'
