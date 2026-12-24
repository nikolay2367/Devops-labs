# Лаба 0 — сервис заметок

Небольшое веб-приложение с тремя логическими частями:

- **Frontend:** HTML, CSS и JavaScript (`static/`). Форма добавляет заметку, список показывает сохранённые записи.
- **Backend:** Python + Flask (`app.py`). REST API: `GET /api/notes`, `POST /api/notes`, `GET /api/health`.
- **Database:** PostgreSQL 16 — отдельный сетевой сервис. Записи хранятся в таблице `notes`.

## Быстрый запуск (Docker Compose)

Нужны установленные Docker Engine и Docker Compose.

```bash
docker compose up --build
```

Откройте http://localhost:5000. Добавьте заметку, обновите страницу — запись останется в списке, так как хранится в PostgreSQL.

Остановить сервисы:

```bash
docker compose down
```

Остановить и удалить также данные БД:

```bash
docker compose down -v
```

**Важно:** `postgres_data` — именованный volume. Обычная команда `docker compose down` его не удаляет, поэтому данные сохраняются между перезапусками.

## Локальный запуск без Docker

Нужен Python 3.11+ и установленный/запущенный PostgreSQL 16 (или совместимый).

1. Создайте базу и пользователя в PostgreSQL:

```sql
CREATE USER labuser WITH PASSWORD 'labpass';
CREATE DATABASE labdb OWNER labuser;
```

2. Создайте виртуальное окружение и установите зависимости:

```bash
python -m venv .venv
# macOS/Linux:
source .venv/bin/activate
# Windows PowerShell:
# .venv\Scripts\Activate.ps1

pip install -r requirements.txt
```

3. Укажите строку подключения и запустите backend:

```bash
# macOS/Linux:
export DATABASE_URL='postgresql://labuser:labpass@localhost:5432/labdb'
# Windows PowerShell:
# $env:DATABASE_URL='postgresql://labuser:labpass@localhost:5432/labdb'

python app.py
```

Откройте http://localhost:5000.

## Скриншот работающего приложения

![Сохранённая заметка «Проверка»](screenshots/app-working.png)

## API

| Метод | URL | Назначение |
|---|---|---|
| GET | `/api/health` | Проверка доступности backend и PostgreSQL |
| GET | `/api/notes` | Получить заметки, новые сначала |
| POST | `/api/notes` | Сохранить заметку |

Пример запроса:

```bash
curl -X POST http://localhost:5000/api/notes \
  -H 'Content-Type: application/json' \
  -d '{"content":"Моя первая заметка"}'
```

## Как компоненты взаимодействуют

1. Браузер загружает страницу с Flask.
2. JavaScript отправляет `POST /api/notes` с JSON.
3. Flask валидирует текст и выполняет `INSERT ... RETURNING` в PostgreSQL.
4. При открытии/обновлении страницы браузер вызывает `GET /api/notes`; Flask читает записи через `SELECT`.
5. PostgreSQL находится в отдельном контейнере `db`; backend подключается к нему по имени сервиса `db` в Docker-сети Compose.

## Проверка перед сдачей

- [ ] `docker compose up --build` запускается без ошибок.
- [ ] Открывается http://localhost:5000.
- [ ] Добавленная заметка появляется в списке.
- [ ] После обновления страницы заметка остаётся.
- [ ] `/api/health` возвращает `{"status":"ok","database":"connected"}`.

## Что приложить к отчёту

1. Ссылку на ваш GitHub/GitLab-репозиторий.
2. Этот README с инструкцией запуска.
3. Реальный скриншот работающего приложения после добавления заметки (например, `screenshots/app-working.png`).

Реальный скриншот локально запущенного приложения уже находится в `screenshots/app-working.png`. Пароль в Compose — демонстрационный, только для локального учебного запуска.
