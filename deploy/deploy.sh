#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

cd "$REPO_ROOT"
echo "==> Pulling latest changes from Git..."
git pull --ff-only

cd "$SCRIPT_DIR"
mkdir -p "$SCRIPT_DIR/secrets"
if [ ! -f .env ]; then
  echo "==> Creating deploy/.env from .env.example (please review secrets!)..."
  cp .env.example .env
fi

echo "==> Building and starting MinePro containers..."
docker compose up -d --build

echo "==> Cleaning up dangling Docker images..."
docker image prune -f

echo "==> Service status:"
docker compose ps
