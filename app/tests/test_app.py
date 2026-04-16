"""Тесты REST API."""

from __future__ import annotations


def test_index_returns_hello_world(client):
    response = client.get("/")
    assert response.status_code == 200
    assert response.get_json() == {"message": "Hello, World!"}


def test_health_returns_ok(client):
    response = client.get("/health")
    assert response.status_code == 200
    assert response.get_json() == {"status": "ok"}


def test_list_users_returns_empty_list_initially(client):
    response = client.get("/api/users")
    assert response.status_code == 200
    body = response.get_json()
    assert "users" in body
    assert body["users"] == []


def test_create_user_success(client):
    response = client.post(
        "/api/users",
        json={"name": "Alice", "email": "alice@example.com"},
    )
    assert response.status_code == 201
    body = response.get_json()
    assert body["id"] == 1
    assert body["name"] == "Alice"
    assert body["email"] == "alice@example.com"


def test_create_user_missing_fields_returns_400(client):
    response = client.post("/api/users", json={"name": "Bob"})
    assert response.status_code == 400
    body = response.get_json()
    assert "error" in body
    assert "email" in body.get("fields", [])


def test_create_user_empty_body_returns_400(client):
    response = client.post("/api/users", json={})
    assert response.status_code == 400
    assert set(response.get_json()["fields"]) == {"name", "email"}


def test_get_user_not_found_returns_404(client):
    response = client.get("/api/users/999")
    assert response.status_code == 404
    assert response.get_json() == {"error": "User not found"}


def test_get_user_after_creation(client):
    created = client.post(
        "/api/users",
        json={"name": "Carol", "email": "carol@example.com"},
    ).get_json()

    response = client.get(f"/api/users/{created['id']}")
    assert response.status_code == 200
    assert response.get_json() == created


def test_delete_user_returns_204(client):
    created = client.post(
        "/api/users",
        json={"name": "Dave", "email": "dave@example.com"},
    ).get_json()

    response = client.delete(f"/api/users/{created['id']}")
    assert response.status_code == 204
    assert response.get_data() == b""

    # Повторное удаление — уже 404.
    again = client.delete(f"/api/users/{created['id']}")
    assert again.status_code == 404


def test_delete_nonexistent_user_returns_404(client):
    response = client.delete("/api/users/42")
    assert response.status_code == 404
