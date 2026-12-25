# Лабораторная работа № 2 — Docker

**Выполнил:** Насонов Николай Дмитриевич  
**Группа:** К3241  
**Дисциплина:** DevOps  
**Дата выполнения:** 25.12.2026

## Цель работы

Контейнеризовать сервис заметок, сравнить наивный и оптимизированный Docker-образы, проверить сохранность данных в именованном томе и сетевую изоляцию компонентов.

## Реализация

В состав стека входят три контейнера: Nginx (frontend), Flask (backend) и PostgreSQL (db). Контейнер backend включён в две сети, frontend и db не имеют общей сети. PostgreSQL хранит данные в именованном томе notes_data. База данных и backend не публикуют порты на хост.

```text
Браузер → frontend (127.0.0.1:8080)
              │ frontend_net
           backend
              │ database_net (internal)
              db → notes_data
```

### Сравнение Dockerfile

| Недостаток наивного образа | Исправление в оптимизированном образе |
|---|---|
| Большой базовый образ python:3.12 с плавающим тегом | Зафиксированная версия python:3.12.16-slim-bookworm |
| Одноэтапная сборка | Multi-stage build: перенос только подготовленного виртуального окружения |
| Запуск от root | Выделенный непривилегированный пользователь app |
| Копирование всего кода до установки зависимостей | Сначала requirements.txt, затем установка зависимостей и копирование app.py |
| Кеш pip сохраняется в слое | Установка с --no-cache-dir |
| Отсутствует HEALTHCHECK | Проверка доступности /api/health |

Файлы: [Dockerfile.bad](backend/Dockerfile.bad), [Dockerfile.good](backend/Dockerfile.good), [.dockerignore](backend/.dockerignore), [compose.yaml](compose.yaml).
Файл .dockerignore исключает локальное окружение, кеши и служебные файлы из контекста сборки.

### Плохой Dockerfile

<details>
<summary>Содержимое backend/Dockerfile.bad</summary>

```dockerfile
# Учебный антипример: плавающий тег, большой образ, root,
# COPY всего контекста до установки зависимостей, кеш pip остаётся.
ARG BAD_BASE=python:3.12
FROM ${BAD_BASE}
WORKDIR /app
COPY . .
RUN pip install -r requirements.txt
CMD ["python", "app.py"]
```

</details>

### Хороший Dockerfile

<details>
<summary>Содержимое backend/Dockerfile.good</summary>

```dockerfile
ARG PYTHON_IMAGE=python:3.12.16-slim-bookworm
FROM ${PYTHON_IMAGE} AS builder
WORKDIR /build
COPY requirements.txt .
RUN python -m venv /opt/venv && /opt/venv/bin/pip install --no-cache-dir -r requirements.txt

FROM ${PYTHON_IMAGE} AS runtime
ENV PATH=/opt/venv/bin:$PATH PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PORT=5000
# Обновляем пакеты ОС и удаляем списки APT в одном слое.
RUN apt-get update && apt-get upgrade -y && rm -rf /var/lib/apt/lists/* \
    && groupadd --system app && useradd --system --gid app --home-dir /app app
WORKDIR /app
COPY --from=builder /opt/venv /opt/venv
COPY --chown=app:app app.py .
USER app
EXPOSE 5000
HEALTHCHECK --interval=10s --timeout=4s --start-period=20s --retries=5 \
    CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5000/api/health', timeout=3)"]
CMD ["python", "app.py"]
```

</details>

### Docker Compose

<details>
<summary>Содержимое compose.yaml</summary>

```yaml
name: notes-lab2
services:
  db:
    image: postgres:16-alpine
    environment:
      POSTGRES_DB: labdb
      POSTGRES_USER: labuser
      POSTGRES_PASSWORD: ${LAB_DB_PASSWORD:-labpass}
    volumes:
      - notes_data:/var/lib/postgresql/data
    networks: [database_net]
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U labuser -d labdb"]
      interval: 3s
      timeout: 3s
      retries: 20
  backend:
    image: ${BACKEND_IMAGE:-lab2-notes:good}
    build:
      context: ./backend
      dockerfile: Dockerfile.good
    environment:
      DATABASE_URL: postgresql://labuser:${LAB_DB_PASSWORD:-labpass}@db:5432/labdb
    networks: [frontend_net, database_net]
    depends_on:
      db:
        condition: service_healthy
  frontend:
    image: lab2-notes-frontend:local
    build: ./frontend
    ports:
      - "127.0.0.1:${FRONTEND_PORT:-8080}:80"
    networks: [frontend_net]
    depends_on:
      backend:
        condition: service_healthy
networks:
  frontend_net:
  database_net:
    internal: true
volumes:
  notes_data:
```

</details>

### Файл .dockerignore

<details>
<summary>Содержимое backend/.dockerignore</summary>

```text
__pycache__/
*.pyc
.venv/
.env
.git/
```

</details>

## Порядок выполнения

### 1. Сборка и сравнение двух образов

При запущенном Docker Desktop из каталога laba2:

```bash
mkdir -p evidence
set -o pipefail
bash compare.sh 2>&1 | tee evidence/build-compare.txt
```

Скрипт [compare.sh](compare.sh) выполняет исходные сборки, измеряет размеры, затем изменяет одну строку app.py во временной копии и измеряет время повторной сборки обоих образов. Оригинальный код не изменяется. В наивном образе изменение кода инвалидирует слой COPY и последующий pip install; в оптимизированном образе слой зависимостей может быть взят из кеша.

### 2. Запуск контейнеров

```bash
docker compose up -d --build
docker compose ps
```

Интерфейс сервиса доступен по адресу http://localhost:8080. Для проверки интерфейса создаётся заметка и обновляется страница.

### 3. Автоматическая проверка

```bash
set -o pipefail
bash check.sh 2>&1 | tee evidence/check.txt
```

Скрипт [check.sh](check.sh) проверяет принадлежность процесса пользователю app, записывает заметку, останавливает и удаляет контейнер PostgreSQL (без удаления тома), запускает его заново, проверяет сохранение записи, доступ frontend к backend, недоступность db из frontend и доступность db из backend.

## Результаты измерений

Результаты получены на локальном компьютере в Docker Desktop 25.12.2026.

| Показатель | Наивный образ | Оптимизированный образ |
|---|---:|---:|
| Место на диске (DISK USAGE) | 1,66 ГБ | 257 МБ |
| Размер содержимого (CONTENT SIZE) | 417 МБ | 55,5 МБ |
| Время повторной сборки (real) | 25,298 с | 1,116 с |

По округлённым значениям Docker место на диске уменьшилось примерно на 84,5%, размер содержимого — на 86,7%. Повторная сборка оптимизированного образа заняла примерно в 22,7 раза меньше времени.

В выводе сборки хорошего образа видны отметки CACHED для COPY requirements.txt, установки зависимостей, обновления системных пакетов и переноса виртуального окружения. Заново выполняется COPY app.py. Это подтверждает эффективность порядка слоёв. В плохом Dockerfile приложение копируется до установки зависимостей, поэтому изменение файла инвалидирует слой установки pip.

![Измерение времени пересборки](evidence/01-rebuild.png)

**Рисунок 1 — Время повторной сборки обоих образов и использование кеша.**

![Размеры плохого и хорошего образов](evidence/02-images.png)

**Рисунок 2 — Размеры образов в выводе docker image ls.**

## Результаты запуска и проверок

![Запуск всех трёх контейнеров](evidence/03-containers.png)

**Рисунок 3 — Запуск контейнеров, создание сетей и именованного тома.**

![Работающий сервис заметок](evidence/04-application.png)

**Рисунок 4 — Сервис с сохранённой заметкой «Проверка Docker».**

| Проверка | Фактический результат | Статус |
|---|---|---|
| Три компонента | frontend запущен, backend и db healthy | Пройдена |
| whoami | app | Пройдена |
| Запись и чтение заметки | Создана заметка Lab2 persistence 1798175876, ID 2 | Пройдена |
| Пересоздание db | Контейнер остановлен, удалён и создан заново; заметка с ID 2 сохранилась | Пройдена |
| frontend → backend | TCP 5000 доступен | Пройдена |
| frontend → db по DNS | Name does not resolve | Пройдена |
| frontend → db по IP | TCP 5432: timed out | Пройдена |
| backend → db | OK | Пройдена |

В выводе check.sh подтверждены обе ключевые проверки: сохранность записи в именованном томе и блокировка прямой связи frontend с db.

![Фактический вывод check.sh](evidence/05-check.png)

**Рисунок 5 — Проверка пользователя, сохранности данных и сетевой изоляции.**

## Вывод

Сервис успешно контейнеризирован и запущен с помощью Docker Compose. Оптимизированный образ меньше наивного, а его повторная сборка существенно быстрее благодаря кешированию зависимостей. Backend работает от непривилегированного пользователя app. Именованный том обеспечивает сохранность данных при пересоздании контейнера PostgreSQL, а отдельные сети исключают прямое подключение frontend к базе данных. Все проверенные требования выполнены.
