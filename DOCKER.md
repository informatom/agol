# 🐳 agol in Docker

How to run agol on a server with Docker Compose, e.g. the home server at
`https://agol.mittenin.at`. This is a test deployment for the exploration
phase (backlog #016); there are no accounts, uploads or emails yet.

## 📋 Prerequisites

* A server with Docker and Docker Compose v2, on x86_64 (the `Dockerfile`'s
  base images are pinned to Ubuntu 24.04 and the versions in `.tool-versions`)
* This repository checked out on the server
* Your user in the `docker` group (`sudo usermod -aG docker $USER`, then log
  out and in), otherwise prefix the commands below with `sudo`
* A reverse proxy on the server that does HTTPS for the domain (Caddy below)
* A DNS record for the domain pointing to the server, and ports 80/443 reaching
  the reverse proxy

## 🧱 What runs

* `app`: the agol release. Before every start it runs the database migrations
  and imports the pattern library (`priv/patterns/*.rle`; existing patterns
  are updated, nothing is deleted).
* `db`: PostgreSQL 17, with the volume `db_data`. It survives `down`/`up`;
  `down -v` deletes it.

Games live in the app's memory only (#027): a restart or update ends all
running games.

The app is published on `127.0.0.1:4020` only, so the reverse proxy on the same
host is the only way in.

## 🛠 Setup

```sh
cp .env.example .env
$EDITOR .env
```

In `.env` set:

* `POSTGRES_PASSWORD`: any strong password; used by both services.
* `SECRET_KEY_BASE`: the output of
  ```sh
  openssl rand -base64 48
  ```
* `PHX_HOST`: the public domain, `agol.mittenin.at`. The share links of Five in
  a row use it, and LiveView only accepts websocket connections from pages on
  this host.
* `APP_PORT` (optional): the port on `127.0.0.1`, default `4020`. Change it if
  it's taken; the mercator demo uses 4010.

`.env` is gitignored, so `git pull` never touches it. It is read when the
containers start; after changing it, `docker compose up -d` is enough.

## 🔀 Reverse proxy (Caddy)

The proxy terminates HTTPS and forwards to `http://127.0.0.1:4020`. Caddy gets
the certificate by itself and already forwards WebSockets (LiveView needs
them), the host and `X-Forwarded-For`/`-Proto`. Add to the `Caddyfile`:

```caddy
agol.mittenin.at {
    reverse_proxy 127.0.0.1:4020
}
```

No `request_body` limit is needed: agol has no uploads. After changing it:
`sudo systemctl reload caddy` (or `caddy reload` in the directory of the
`Caddyfile`).

The app redirects plain HTTP to HTTPS unless the proxy says the request came
in over HTTPS (`X-Forwarded-Proto: https`, which Caddy sends). So a proxy that
doesn't send it ends up in a redirect loop.

If Caddy runs in a container itself, `127.0.0.1` is not reachable from it:
change the port mapping in `docker-compose.yml` to the host's Docker address
or put both on one Docker network.

## 🏗 Build and run

```sh
docker compose build
docker compose up -d
```

The first build takes a few minutes: dependencies, the Rust NIF, assets and
the release. Later builds reuse the dependency layers unless `mix.exs` or
`mix.lock` changed.

## 🔍 Verify

```sh
docker compose ps
docker compose logs -f app
```

The log shows the migrations, `Pattern library: 9 patterns.` and
`Running AgolWeb.Endpoint`. Then open `https://agol.mittenin.at`: the
screensaver starts with the "Pick Another Game of Life" dialog. For Five in a
row, open `/five` in two browsers (or a normal and a private window), create a
game in one and join from the other.

The browser smoke tests also run against any running server, e.g. from the
laptop:

```sh
node test/browser/run.mjs https://agol.mittenin.at tmp/browser-server
```

## 🖥 Remote console

```sh
docker compose exec app bin/agol remote
```

## 🔄 Update after a code change

```sh
docker tag agol:latest agol:previous   # keep the running version for a rollback
git pull
docker compose build
docker compose up -d
docker image prune -f                  # delete untagged old images
```

Migrations and the pattern import run on start, and the database stays.
Running games end.

On the very first update `docker tag` fails, because there is no
`agol:latest` yet; that's fine.

### Rollback

```sh
docker tag agol:previous agol:latest
docker compose up -d --no-build
```

## 💾 Backup

Only the pattern library is in the database, and it is imported from the
repository on every start, so there is nothing to back up yet. Once games or
accounts are stored (#027, #011):

```sh
docker compose exec db pg_dump -U postgres agol | gzip > agol-$(date +%F).sql.gz
```

## 🧯 Troubleshooting

* **Page loads, but nothing moves / "reconnecting" forever:** the LiveView
  websocket was refused. `PHX_HOST` must be the host in the browser's address
  bar, and the proxy must forward WebSockets.
* **Redirect loop:** the proxy doesn't send `X-Forwarded-Proto: https` (see
  Reverse proxy).
* **A new subdomain doesn't resolve yet** ("Name or service not known"),
  although the server already works: a resolver looked the name up before
  the DNS record existed and now caches "doesn't exist", for up to the
  domain's negative TTL (the last number of its SOA record, one hour for
  mittenin.at). Restarting the local DNS server doesn't help when the
  upstream resolver (e.g. Quad9) holds it. Check with
  `dig agol.mittenin.at @1.1.1.1` (works) against `@9.9.9.9` (still
  `NXDOMAIN`), and test the server directly with
  `curl --resolve agol.mittenin.at:443:<server IP> https://agol.mittenin.at/`.
  Until the cache expires, use a DNS rewrite in AdGuard Home (Filters → DNS
  rewrites) or a temporary `/etc/hosts` line, and remove it afterwards.
  Next time, create the DNS record before opening the name anywhere.
* **Port already in use:** set another `APP_PORT` in `.env` and in the
  `Caddyfile`.
* **Start from scratch:** `docker compose down -v` deletes the database volume;
  the next `up` migrates and imports the patterns again.
