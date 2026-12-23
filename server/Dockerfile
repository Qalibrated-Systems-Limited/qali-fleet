# QaliFleet server: the phone API and the office pages.
#
#   docker build -t qalifleet-server .
#
# The image runs the server. `node scripts/migrate.mjs` and
# `node scripts/setup.mjs` run from the same image (docker-compose.yml).

FROM node:22-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund --legacy-peer-deps

FROM node:22-alpine AS build
WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1
COPY --from=deps /app/node_modules ./node_modules
COPY . .
RUN npx next build

FROM node:22-alpine AS run
WORKDIR /app
ENV NODE_ENV=production NEXT_TELEMETRY_DISABLED=1 PORT=3100 HOSTNAME=0.0.0.0
RUN addgroup -S qalifleet && adduser -S qalifleet -G qalifleet
COPY --from=build --chown=qalifleet:qalifleet /app/.next/standalone ./
COPY --from=build --chown=qalifleet:qalifleet /app/.next/static ./.next/static
# Migrations and first-run setup use postgres and bcryptjs, already in the standalone node_modules.
COPY --chown=qalifleet:qalifleet db ./db
COPY --chown=qalifleet:qalifleet scripts/migrate.mjs scripts/setup.mjs ./scripts/
USER qalifleet
EXPOSE 3100
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD wget -qO- http://127.0.0.1:3100/api/health >/dev/null || exit 1
CMD ["node", "server.js"]
