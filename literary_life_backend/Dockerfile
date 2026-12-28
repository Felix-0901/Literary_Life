# syntax=docker/dockerfile:1

# ── 相依套件 ──────────────────────────────────────────────────────────────────
FROM python:3.13-slim AS builder
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy UV_PYTHON_DOWNLOADS=never
WORKDIR /app
RUN pip install --no-cache-dir --root-user-action=ignore uv==0.14.0
COPY pyproject.toml uv.lock ./
RUN uv sync --locked --no-dev --extra speech

# ── 語音模型 ──────────────────────────────────────────────────────────────────
# 預先放進映像檔，容器重啟時不必重新下載。連不到 Hugging Face 的環境可用
# --build-arg WHISPER_PRELOAD=0 略過，第一次使用語音功能時才會下載。
FROM builder AS model
ARG WHISPER_PRELOAD=1
ARG WHISPER_MODEL_SIZE=small
RUN mkdir /models && if [ "$WHISPER_PRELOAD" = "1" ]; then \
      .venv/bin/python -c "from faster_whisper import download_model; download_model('${WHISPER_MODEL_SIZE}', cache_dir='/models')"; \
    fi

# ── 執行環境 ──────────────────────────────────────────────────────────────────
# psycopg[binary] 與 PyAV 已自帶 libpq、FFmpeg，不需要另外用 apt 安裝。
FROM python:3.13-slim
ARG WHISPER_MODEL_SIZE=small
ENV PATH=/app/.venv/bin:$PATH \
    PYTHONUNBUFFERED=1 \
    WHISPER_MODEL_SIZE=${WHISPER_MODEL_SIZE} \
    WHISPER_MODEL_DIR=/app/models \
    WHISPER_COMPUTE_TYPE=int8 \
    # 只信任內部網段的反向代理（Coolify 的 Traefik）所附的 X-Forwarded-For，
    # 限流才能辨識真正的來源 IP。
    FORWARDED_ALLOW_IPS=127.0.0.1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16

RUN useradd --uid 10001 --create-home app
WORKDIR /app
COPY --from=builder /app/.venv .venv
COPY --from=model --chown=app:app /models models
COPY alembic.ini ./
COPY alembic alembic
COPY app app

USER app
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
  CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=4)"]
CMD ["sh", "-c", "alembic upgrade head && exec uvicorn app.main:app --host 0.0.0.0 --port 8000 --proxy-headers --no-access-log"]
