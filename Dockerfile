# Base image pinned by DIGEST, not tag: a tag can be repointed, a digest cannot.
# Dependabot (docker ecosystem) proposes digest bumps as reviewable PRs.
FROM python:3.12-slim@sha256:191083cdf6c7bda8c76158983163ead5d5cf7b77cf3033e805bb0f5296f51b4b

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /app

# Apply Debian security updates published after the base image was built.
# Why: the digest pin makes the base reproducible, but upstream rebuilds lag behind
# Debian security fixes (e.g. libzstd1 CVE-2026-124851 was fixable in Debian before
# python:3.12-slim was rebuilt). The deployed artifact is still immutable: it is the
# signed image digest, not this Dockerfile.
RUN apt-get update \
 && apt-get upgrade -y --no-install-recommends \
 && rm -rf /var/lib/apt/lists/*

# Dedicated unprivileged user (UID > 10000 so it never collides with a host user).
RUN groupadd --system --gid 10001 app \
 && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app

# --require-hashes: every package must match the SHA-256 in the lockfile.
# --no-deps: nothing outside the lockfile can be pulled in transitively.
COPY requirements.txt .
RUN pip install --require-hashes --no-deps -r requirements.txt

# Copy only the application code (see .dockerignore: allowlist, not denylist).
COPY app.py .

USER 10001:10001

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/health', timeout=2)"]

# Production WSGI server instead of Flask's development server.
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "--worker-tmp-dir", "/tmp", "app:app"]
