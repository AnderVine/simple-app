# syntax=docker/dockerfile:1.7
# Multi-stage build: отдельный stage для зависимостей даёт меньший
# итоговый образ и более быстрые инкрементальные сборки.

# --- Stage 1: сборка зависимостей -----------------------------------------
FROM python:3.12-slim AS builder

ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PYTHONDONTWRITEBYTECODE=1

WORKDIR /build

COPY app/requirements.txt ./requirements.txt

# Ставим зависимости в отдельный префикс, чтобы потом скопировать целиком.
RUN pip install --prefix=/install --no-cache-dir -r requirements.txt


# --- Stage 2: runtime-образ -----------------------------------------------
FROM python:3.12-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    LOG_LEVEL=INFO

# Non-root пользователь для безопасности.
RUN groupadd --system --gid 1001 app \
 && useradd  --system --uid 1001 --gid app --shell /sbin/nologin app

# Копируем установленные пакеты из builder-а.
COPY --from=builder /install /usr/local

WORKDIR /app
COPY --chown=app:app app/ /app/

USER app

EXPOSE 5000

# HEALTHCHECK без curl в образе — используем python stdlib.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request,sys; \
sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:5000/health', timeout=3).status == 200 else 1)"

CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "2", "--access-logfile", "-", "main:app"]
