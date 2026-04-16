"""Фикстуры для pytest.

Каждый тест получает свежее Flask-приложение с пустым хранилищем,
поэтому тесты независимы друг от друга.
"""

from __future__ import annotations

import os
import sys

import pytest

# Добавляем корень пакета app в sys.path, чтобы импорт работал
# как при запуске `pytest app/tests/`, так и из IDE.
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from main import create_app  # noqa: E402


@pytest.fixture
def app():
    return create_app()


@pytest.fixture
def client(app):
    return app.test_client()
