# Deploying the QaliFleet server

The server is one container next to its own PostgreSQL container. It does not
need QaliSuite and does not share its database.

## 1. On the server (any Linux machine with Docker)

```bash
git clone https://github.com/Qalibrated-Systems-Limited/qali-fleet.git
cd qali-fleet/server
cp deploy/compose.env.example .env.compose
```

Fill in `.env.compose`. Make each secret with
`openssl rand -base64 36 | tr -d '/+='`. Keep the file private (`chmod 600`).
`PUBLIC_URL` is the address people use: `https://qalifleet.qalibrated.com`.

```bash
docker compose --env-file .env.compose up -d --build
docker compose --env-file .env.compose ps          # db healthy, migrate exited 0, server healthy
curl -s http://127.0.0.1:3100/api/health           # {"ok":true,"service":"qalifleet",...}
```

## 2. The first company and its admin (once)

```bash
docker compose --env-file .env.compose run --rm migrate node scripts/setup.mjs \
  --company "Your Company" --admin-name "Your Name" --admin-email you@example.com
```

It prints a one-time password. Sign in at `PUBLIC_URL/login` and choose your own.

## 3. HTTPS

Phones send passwords and PINs, so in production put the server behind HTTPS.
With Caddy on the same machine (it gets the certificate itself):

1. At the DNS provider for `qalibrated.com`, add an **A record**: name
   `qalifleet`, value the server's public IP address. Check it with
   `dig +short qalifleet.qalibrated.com`.
2. Open ports 80 and 443 on the server's firewall (Caddy needs 80 to get
   the certificate).
3. Add to the Caddyfile and reload Caddy (`sudo systemctl reload caddy`):

```
qalifleet.qalibrated.com {
    reverse_proxy 127.0.0.1:3100
}
```

With nginx, proxy to `127.0.0.1:3100` and pass `X-Forwarded-For`. The server
binds to 127.0.0.1 by default (`BIND_ADDRESS`), so only the proxy reaches it.

To try it from phones on the same Wi-Fi without HTTPS, set
`BIND_ADDRESS=0.0.0.0` and give the phone `http://<the machine's address>:3100`.

## 4. Point the app at it

On a new phone: first screen → QaliFleet server → Change → the address. The app
checks the address is a QaliFleet server before keeping it. The production
APK (`mobile/config/prod.json`) already uses `https://qalifleet.qalibrated.com`.

## On the QaliSuite VPS

QaliFleet can share the machine that runs QaliSuite. They stay apart:
QaliSuite listens on port 3000 with its PostgreSQL on the host, QaliFleet on
127.0.0.1:3100 with its own PostgreSQL inside Docker (no port opened), and
the same Caddy serves both names.

1. DNS: an A record `qalifleet` in `qalibrated.com` → the VPS's IP.
2. Docker, if `docker compose version` fails:
   `curl -fsSL https://get.docker.com | sudo sh`.
3. Steps 1 and 2 above, in a checkout outside QaliSuite's folder, e.g.
   `/opt/qalifleet`, with `PUBLIC_URL=https://qalifleet.qalibrated.com` and
   `BIND_ADDRESS=127.0.0.1`.
4. **Add** a block to the Caddyfile (do not replace QaliSuite's), then check
   and reload Caddy:

```bash
sudo tee -a /etc/caddy/Caddyfile <<'EOF'

qalifleet.qalibrated.com {
    encode zstd gzip
    reverse_proxy 127.0.0.1:3100
}
EOF
```

```bash
sudo caddy validate --config /etc/caddy/Caddyfile && sudo systemctl reload caddy
```

5. `curl -s https://qalifleet.qalibrated.com/api/health` →
   `{"ok":true,"service":"qalifleet",...}`.

## Updating

```bash
git pull
docker compose --env-file .env.compose up -d --build   # migrations run first, automatically
```

## Backups

```bash
docker compose --env-file .env.compose exec -T db pg_dump -U qalifleet -Fc qalifleet > qalifleet-$(date +%F).dump
```

Restore into an empty database with `pg_restore -U qalifleet -d qalifleet`.
Copy dumps off the machine.
