#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
TIMEFORMAT='real %3R s'
echo '=== Прогрев кеша: обе исходные сборки ==='
docker build --progress=plain -t lab2-notes:bad -f backend/Dockerfile.bad backend
docker build --progress=plain -t lab2-notes:good -f backend/Dockerfile.good backend
echo '=== Размер образов ==='
docker image ls lab2-notes
bad=$(docker image inspect --format '{{.Size}}' lab2-notes:bad)
good=$(docker image inspect --format '{{.Size}}' lab2-notes:good)
echo "bad=$bad bytes; good=$good bytes"
awk -v b="$bad" -v g="$good" 'BEGIN {printf "bad=%.2f MB; good=%.2f MB; reduction=%.1f%%\n", b/1000000,g/1000000,100*(b-g)/b}'
if [ "$good" -ge "$bad" ]; then echo 'FAIL: хороший образ не меньше плохого'; exit 1; fi
echo '=== Смена одной строки кода в временной копии ==='
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp -R backend/. "$tmp/"
printf '\n# cache comparison %s\n' "$(date +%s)" >> "$tmp/app.py"
echo 'BAD rebuild:'
time docker build --progress=plain -t lab2-notes:bad-cache -f "$tmp/Dockerfile.bad" "$tmp"
echo 'GOOD rebuild:'
time docker build --progress=plain -t lab2-notes:good-cache -f "$tmp/Dockerfile.good" "$tmp"
echo 'Сравните real и строки CACHED в выводе. Оригинал app.py не изменён.'
echo 'PASS: оба образа собраны, размеры и время пересборки измерены.'
