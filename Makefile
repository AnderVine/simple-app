.DEFAULT_GOAL := help

PY        ?= python
PIP       ?= pip
APP_DIR   := app
REQS      := $(APP_DIR)/requirements.txt
IMAGE     := simple-app:latest

.PHONY: help install lint test run server-info \
        docker-build docker-run \
        compose-up compose-down compose-logs \
        ansible-check ansible-dry ansible-run

help:  ## показать все команды
	@awk 'BEGIN {FS = ":.*?## "; printf "Доступные команды:\n\n"} \
	      /^[a-zA-Z_-]+:.*?## / {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}' \
	      $(MAKEFILE_LIST)

install:  ## установить зависимости
	$(PIP) install -r $(REQS)

lint:  ## проверить качество кода (shellcheck для Bash, py_compile для Python)
	shellcheck scripts/*.sh
	$(PY) -m py_compile $(APP_DIR)/main.py

test:  ## запустить тесты
	$(PY) -m pytest $(APP_DIR)/tests/ -v

run:  ## запустить приложение локально
	$(PY) $(APP_DIR)/main.py

server-info:  ## запустить Bash-скрипт диагностики сервера
	./scripts/server-info.sh http://localhost:5000/health

docker-build:  ## собрать Docker образ
	docker build -t $(IMAGE) .

docker-run:  ## запустить контейнер
	docker run --rm -p 5000:5000 --name simple-app $(IMAGE)

compose-up:  ## запустить Docker Compose
	docker compose up -d --build

compose-down:  ## остановить Docker Compose
	docker compose down

compose-logs:  ## просмотреть логи
	docker compose logs -f app

ansible-check:  ## проверить Ansible playbook (syntax-check)
	ansible-playbook --syntax-check -i ansible/inventory.ini ansible/playbook.yml

ansible-dry:  ## dry-run Ansible
	ansible-playbook -i ansible/inventory.ini ansible/playbook.yml --check

ansible-run:  ## запустить Ansible playbook
	ansible-playbook -i ansible/inventory.ini ansible/playbook.yml
