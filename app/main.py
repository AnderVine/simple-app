"""Простое REST API приложение на Flask.

Реализует endpoints из тестового задания:
    GET    /                   — приветствие
    GET    /health             — health check (всегда 200)
    GET    /api/users          — список пользователей
    POST   /api/users          — создание пользователя
    GET    /api/users/<id>     — получить пользователя по id
    DELETE /api/users/<id>     — удалить пользователя по id

Хранилище пользователей — in-memory (по ТЗ БД не требуется).
"""

from __future__ import annotations

import logging
import os
from threading import Lock
from typing import Any

from flask import Flask, jsonify, request


def _configure_logging() -> None:
    """Настраивает корневой логгер с читаемым форматом.

    Уровень берётся из переменной окружения ``LOG_LEVEL`` (по умолчанию INFO).
    """
    level_name = os.environ.get("LOG_LEVEL", "INFO").upper()
    level = getattr(logging, level_name, logging.INFO)
    logging.basicConfig(
        level=level,
        format="%(asctime)s %(levelname)s %(name)s %(message)s",
    )


def create_app() -> Flask:
    """Фабрика Flask-приложения.

    Используется как в production (gunicorn ``main:app``), так и в тестах,
    где каждый тест получает свежий экземпляр с пустым хранилищем.
    """
    _configure_logging()
    logger = logging.getLogger("simple-app")

    app = Flask(__name__)

    # In-memory хранилище пользователей.
    users: dict[int, dict[str, Any]] = {}
    next_id = {"value": 1}
    lock = Lock()

    @app.get("/")
    def index():
        return jsonify({"message": "Hello, World!"}), 200

    @app.get("/health")
    def health():
        return jsonify({"status": "ok"}), 200

    @app.get("/api/users")
    def list_users():
        return jsonify({"users": list(users.values())}), 200

    @app.post("/api/users")
    def create_user():
        logger.info("Создание нового пользователя")
        payload = request.get_json(silent=True) or {}
        name = payload.get("name")
        email = payload.get("email")

        missing = [field for field, value in (("name", name), ("email", email)) if not value]
        if missing:
            logger.warning("Не хватает полей: %s", missing)
            return (
                jsonify({"error": "Missing required fields", "fields": missing}),
                400,
            )

        with lock:
            user_id = next_id["value"]
            next_id["value"] += 1
            user = {"id": user_id, "name": name, "email": email}
            users[user_id] = user

        logger.info("Пользователь создан: id=%s", user_id)
        return jsonify(user), 201

    @app.get("/api/users/<int:user_id>")
    def get_user(user_id: int):
        user = users.get(user_id)
        if user is None:
            return jsonify({"error": "User not found"}), 404
        return jsonify(user), 200

    @app.delete("/api/users/<int:user_id>")
    def delete_user(user_id: int):
        with lock:
            user = users.pop(user_id, None)
        if user is None:
            return jsonify({"error": "User not found"}), 404
        logger.info("Пользователь удалён: id=%s", user_id)
        return "", 204

    return app


app = create_app()


if __name__ == "__main__":
    # Dev-запуск. В production используется gunicorn (см. Dockerfile).
    port = int(os.environ.get("PORT", "5000"))
    app.run(host="0.0.0.0", port=port)
