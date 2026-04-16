# simple-app

Тестовый DevOps junior проект: простое REST API на Flask с полной инфраструктурной обвязкой — Docker, Docker Compose, Ansible, GitHub Actions CI и удобным Makefile.

## Требования

- **Python 3.12+**
- **Docker** 24+ и **Docker Compose v2** (для контейнеризации)
- **Ansible** 2.14+ (для автоматического развертывания на удалённых серверах)
- **make**, **bash**, **shellcheck**, **curl** (для разработки/диагностики)

## Структура проекта

```
simple-app/
├── app/
│   ├── main.py              # Flask REST API
│   ├── requirements.txt     # Python-зависимости
│   └── tests/
│       ├── conftest.py      # фикстуры pytest
│       └── test_app.py      # тесты endpoints
├── scripts/
│   └── server-info.sh       # Bash-скрипт диагностики сервера
├── ansible/
│   ├── playbook.yml         # основной playbook (vars + handlers)
│   ├── inventory.ini        # инвентори (пример)
│   └── roles/
│       ├── docker/tasks/main.yml   # установка Docker + compose plugin
│       └── app/
│           ├── tasks/main.yml                         # развертывание приложения
│           └── templates/docker-compose.yml.j2        # jinja2 шаблон compose
├── .github/workflows/build.yml  # CI: lint + test + docker build + health
├── Dockerfile                   # multi-stage, non-root, HEALTHCHECK
├── docker-compose.yml           # локальное развертывание
├── Makefile                     # удобные команды
└── README.md
```

## Быстрый старт

### Локальный запуск

```bash
# Установить зависимости (лучше в venv)
make install

# Запустить приложение
make run

# В другом терминале — проверить
curl http://localhost:5000/health
# => {"status": "ok"}
```

### Через Docker Compose

```bash
make compose-up        # сборка + запуск в фоне
make compose-logs      # логи
curl http://localhost:5000/health
make compose-down      # остановить
```

## API endpoints

| Метод | Путь | Описание | Пример успешного ответа |
|---|---|---|---|
| GET | `/` | приветствие | `{"message": "Hello, World!"}` |
| GET | `/health` | health check, всегда 200 | `{"status": "ok"}` |
| GET | `/api/users` | список пользователей | `{"users": []}` |
| POST | `/api/users` | создать пользователя (201) | `{"id": 1, "name": "Alice", "email": "alice@example.com"}` |
| GET | `/api/users/<id>` | получить по id (200 или 404) | `{"id": 1, "name": "...", "email": "..."}` |
| DELETE | `/api/users/<id>` | удалить по id (204 или 404) | пустое тело |

### Примеры curl

```bash
curl http://localhost:5000/
curl http://localhost:5000/health
curl http://localhost:5000/api/users

# Создание — ожидается 201
curl -X POST http://localhost:5000/api/users \
     -H 'Content-Type: application/json' \
     -d '{"name":"Alice","email":"alice@example.com"}'

# Ошибка валидации — ожидается 400
curl -X POST http://localhost:5000/api/users \
     -H 'Content-Type: application/json' \
     -d '{"name":"Bob"}'

curl http://localhost:5000/api/users/1
curl -X DELETE http://localhost:5000/api/users/1   # 204
curl http://localhost:5000/api/users/1             # 404
```

## Bash-скрипт диагностики

`scripts/server-info.sh` собирает системную информацию и проверяет HTTP-сервисы.

```bash
# Информация о системе + проверка двух сервисов
./scripts/server-info.sh http://localhost:5000/health http://localhost:8080/health

# Только справка
./scripts/server-info.sh --help

# Без URL — выводит только инфу о сервере
./scripts/server-info.sh
```

Вывод дублируется в `./logs/server-info-<timestamp>.log`. Exit code `1`, если хотя бы один сервис недоступен.

Пример вывода:

```
=== Server Diagnostics ===
Date:     2026-04-17 15:30:00
Hostname: app-server-1
OS:       Ubuntu 24.04 LTS
Kernel:   6.8.0-51-generic
Uptime:   up 5 days, 3 hours, 22 minutes

=== Resources ===
CPU:      4 cores, load average: 0.15, 0.10, 0.05
RAM:      1.2G / 4.0G (used/total)
Disk /:   12G / 50G (24% used)

=== Docker ===
CONTAINER ID   IMAGE              STATUS
a1b2c3d4e5f6   simple-app:latest  Up 2 hours (healthy)

=== Service Health Checks ===
[OK]    http://localhost:5000/health (200, 0.012s)
[FAIL]  http://localhost:8080/health (HTTP 000)

Result: 1/2 services healthy
```

## Тестирование

```bash
make test
# или напрямую:
pytest app/tests/ -v
```

## Ansible — развертывание

1. Отредактируйте `ansible/inventory.ini`, указав реальный хост и пользователя.
2. Проверьте playbook:

```bash
make ansible-check   # --syntax-check
make ansible-dry     # --check (dry-run)
make ansible-run     # реальный запуск
```

Что делает playbook:

1. **Role `docker`** — обновляет apt, ставит `docker-ce` + `docker-compose-plugin`, включает демон, добавляет пользователя в группу `docker`.
2. **Role `app`** — создаёт `/opt/simple-app`, копирует исходники, разворачивает `docker-compose.yml` из jinja2-шаблона с переменными (`app_port`, `docker_image`, `app_dir`), запускает `docker compose up -d --build`, проверяет, что контейнер запущен, и делает HTTP-запрос к `/health`.

Handlers перезапускают `docker` и приложение при изменении конфигурации.

## Makefile — все команды

| Команда | Что делает |
|---|---|
| `make help` | показать все команды |
| `make install` | установить Python-зависимости |
| `make lint` | shellcheck + py_compile |
| `make test` | запустить pytest |
| `make run` | запустить приложение локально |
| `make server-info` | запустить Bash-скрипт диагностики |
| `make docker-build` | собрать Docker образ |
| `make docker-run` | запустить контейнер |
| `make compose-up` | поднять через Docker Compose |
| `make compose-down` | остановить Docker Compose |
| `make compose-logs` | логи compose |
| `make ansible-check` | syntax-check Ansible |
| `make ansible-dry` | dry-run Ansible |
| `make ansible-run` | запустить Ansible playbook |

## CI

`.github/workflows/build.yml` срабатывает на `push`/`pull_request` в `main`:

1. `shellcheck scripts/*.sh`
2. `pytest app/tests/ -v`
3. `ansible-playbook --syntax-check`
4. `docker build` + запуск контейнера и проверка `/health`

## Troubleshooting

- **Порт 5000 уже занят.** Остановите предыдущий процесс: `lsof -i :5000` / `netstat -ano | findstr 5000`, либо запустите на другом порту: `PORT=5001 python app/main.py`.
- **`docker compose up` падает с ошибкой прав.** На Linux добавьте пользователя в группу `docker` (`sudo usermod -aG docker $USER`) и перелогиньтесь.
- **`pytest` не находит `main`.** Запускайте `pytest` из корня репозитория: `pytest app/tests/ -v`. Фикстура в `conftest.py` добавляет `app/` в `sys.path`.
- **Ansible не может подключиться.** Убедитесь, что в `inventory.ini` указан правильный `ansible_host` и `ansible_user`, а ваш SSH-ключ принимается целевым хостом.
- **На Windows `server-info.sh` не запускается.** Используйте Git Bash / WSL. Путь в bash: `/c/Users/.../simple-app`.
