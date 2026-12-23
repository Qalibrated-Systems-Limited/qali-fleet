#!/usr/bin/env bash
# Builds and runs the server as the Docker image does (Next.js standalone), on
# PORT (default 3100), reading .env. For trying it on your own machine.
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; . ./.env; set +a
npx next build
cp -r .next/static .next/standalone/.next/static
[ -d public ] && cp -r public .next/standalone/public
PORT="${PORT:-3100}" HOSTNAME="${HOSTNAME_BIND:-0.0.0.0}" exec node .next/standalone/server.js
