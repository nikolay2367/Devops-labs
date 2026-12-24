# Лабораторная работа № 1 — Nginx

**Выполнил:** Насонов Николай Дмитриевич  
**Группа:** К3241  
**Дисциплина:** DevOps  
**Дата выполнения:** 24.12.2026

## Цель и реализация

Цель работы — настроить Nginx в качестве обратного прокси-сервера и балансировщика нагрузки для сервиса заметок, обеспечив доступность API при остановке одного из двух экземпляров бэкенда.

Nginx принимает HTTPS-запросы, раздаёт фронтенд, перенаправляет HTTP на HTTPS и проксирует API на два экземпляра Flask (backend1:5001 и backend2:5002), работающих с одной PostgreSQL.

Конфигурация: [nginx.conf](nginx/nginx.conf). Скрипт проверки: [check.sh](check.sh).

## Порядок выполнения и запуск

В среде macOS с запущенным Docker Desktop из каталога проекта были выполнены команды:

```bash
bash setup.sh
docker compose up -d --build
docker compose ps
```

Скрипт setup.sh создаёт самоподписанный TLS-сертификат, ключ и htpasswd для локального запуска. Каталог `.local/` и файл `.env` не добавляются в Git. Учебная авторизация: admin / labadmin (только localhost).

Работоспособность интерфейса проверена созданием заметки на https://localhost/. Проверка локального сертификата выполняется командой `curl --cacert .local/server.crt https://localhost/`.

При первом запуске на macOS возникла ошибка доступа Docker к Desktop. После переноса проекта в домашний каталог запуск прошёл успешно.

Для автоматической проверки использован скрипт `check.sh`. Команда запуска с сохранением текстового вывода:

```bash
mkdir -p evidence
set -o pipefail
bash check.sh 2>&1 | tee evidence/check.txt
```

## Конфигурация Nginx

```nginx
worker_processes 1;
events { worker_connections 1024; }
http {
    include /etc/nginx/mime.types;
    default_type application/octet-stream;
    limit_req_zone $binary_remote_addr zone=api_limit:10m rate=5r/s;
    upstream notes_backend {
        server backend1:5001 max_fails=1 fail_timeout=10s;
        server backend2:5002 max_fails=1 fail_timeout=10s;
    }
    ssl_certificate /etc/nginx/local/server.crt;
    ssl_certificate_key /etc/nginx/local/server.key;
    ssl_protocols TLSv1.2 TLSv1.3;

    server {
        listen 80 default_server;
        server_name _;
        return 404;
    }
    server {
        listen 80;
        server_name localhost notes.test other.test;
        return 301 https://$host$request_uri;
    }
    server {
        listen 443 ssl default_server;
        server_name _;
        return 404;
    }
    server {
        listen 443 ssl;
        server_name localhost notes.test;
        root /srv/notes;
        index index.html;
        error_page 404 /404.html;

        location / { try_files $uri $uri/ =404; }
        location = /404.html { internal; }
        location /api/ {
            limit_req zone=api_limit burst=5 nodelay;
            limit_req_status 429;
            proxy_pass http://notes_backend;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-Proto $scheme;
            proxy_connect_timeout 2s;
            proxy_read_timeout 5s;
            proxy_next_upstream error timeout http_502 http_503 http_504;
            proxy_next_upstream_tries 2;
        }
        location = /docs { return 301 /docs/; }
        location /docs/ { alias /srv/docs/; index index.html; }
        location = /admin {
            auth_basic "Lab 1 admin";
            auth_basic_user_file /etc/nginx/local/.htpasswd;
            alias /srv/notes/admin.html;
        }
        location /admin/ {
            auth_basic "Lab 1 admin";
            auth_basic_user_file /etc/nginx/local/.htpasswd;
            try_files $uri =404;
        }
        location = /admin.html { return 404; }
    }
    server {
        listen 443 ssl;
        server_name other.test;
        root /srv/other;
        index index.html;
        location / { try_files $uri $uri/ =404; }
    }
}
```

## Скрипт автоматической проверки

Исходный файл: [check.sh](check.sh).

<details>
<summary>Содержимое check.sh</summary>

```bash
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
```

</details>

## Фактические результаты запуска bash check.sh

| Проверка | Результат |
|---|---|
| HTTP → HTTPS | 301; Location: https://localhost/ |
| HTTPS и статика | 200 для /, /static/app.js, /static/styles.css |
| Запись и чтение заметки | Заметка создана через API и прочитана обратно |
| Балансировка | 3 ответа backend1 и 3 backend2, чередование |
| Отказоустойчивость | backend1 остановлен; 3 ответа 200 с backend2; backend1 запущен снова |
| Alias | LAB1-DOCS-ALIAS |
| Виртуальные хосты | LAB1-OTHER-VHOST; чужой API и неизвестный Host — 404 |
| Basic Auth | 401 без пароля; 200 с учебным паролем |
| Собственная страница 404 | 404; LAB1-CUSTOM-404 |
| Rate limit | 6 ответов 200, 19 ответов 429; после паузы — 200 |

Итоговая строка фактического вывода: `PASS: проверки Nginx завершены`. Полный вывод представлен на рисунке 4.

## Скриншоты

**Рисунок 1 — Создание TLS и настройка Basic Auth.**

![Создание TLS и Basic Auth](evidence/01-setup.png)

**Рисунок 2 — Успешный запуск четырёх контейнеров.**

![Запуск контейнеров](evidence/02-containers.png)

**Рисунок 3 — Работающий сайт с сохранённой заметкой.**

![Сайт с сохранённой заметкой](evidence/03-application.png)

**Рисунок 4 — Полный фактический вывод check.sh.**

![Результат всех проверок](evidence/04-check.png)

## Вывод

Все проверки пройдены. API доступен после остановки одного бэкенда; второй экземпляр продолжает отвечать. Общие Nginx и PostgreSQL остаются единичными точками отказа.

Для остановки стека: `docker compose down` (данные PostgreSQL сохраняются в именованном томе).
