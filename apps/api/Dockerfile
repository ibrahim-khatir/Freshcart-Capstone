# ---- build stage: install dependencies into a virtualenv ----
FROM python:3.12-slim AS build
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# ---- runtime stage: only the venv + code, no build tools ----
FROM python:3.12-slim
ARG APP_VERSION=dev
ARG BREAK_READINESS=false
ENV PATH="/opt/venv/bin:$PATH" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    APP_VERSION=${APP_VERSION} \
    BREAK_READINESS=${BREAK_READINESS}

# Numeric UID so Kubernetes can verify runAsNonRoot.
RUN useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin app
COPY --from=build /opt/venv /opt/venv
COPY src/ /app/
WORKDIR /app
USER 10001
EXPOSE 8080
# --worker-tmp-dir /tmp lets us run with a read-only root filesystem (/tmp is an emptyDir).
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "--worker-tmp-dir", "/tmp", "--access-logfile", "-", "app:app"]
