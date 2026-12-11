# wg-proxy

Simple Wireguard socks5 proxy server.

**English** | [Русский](#wg-proxy-1)

A classic WireGuard client + SOCKS5 proxy wrapped in a Docker container.
It connects to a WireGuard server using a standard `.conf` config and exposes
a SOCKS5 proxy (port 1080) to other containers.

## Components

- [wireguard-go](https://github.com/wireguard/wireguard-go) — userspace WireGuard implementation (tunnel `wg0`, no WireGuard kernel module required)
- `wg` — CLI from [wireguard-tools](https://github.com/WireGuard/wireguard-tools)
- [gost](https://github.com/ginuerzh/gost) — SOCKS5 server on `0.0.0.0:1080`

## Quick start

```bash
cp .env.example .env
# put the .conf text into WG_CONFIG in docker-compose, or mount your own wg0.conf
docker compose up -d --build
```

Check that it works:

```bash
curl --socks5-hostname 127.0.0.1:1080 ipinfo.io/country
```

## Configuration

The client can be configured in one of the following ways:

1. Recommended. Place the config file in the directory next to `docker-compose.yml`

   ```yml
       volumes:
         - ./wg0.conf:/etc/wireguard/wg0.conf:ro
   ```

2. The `WG_CONFIG` variable (the full text of the `.conf`, conveniently passed via `environment` in docker-compose with the `|` block scalar)

   ```yaml
   environment:
     WG_CONFIG: |
       [Interface]
       PrivateKey = <your private key>
       Address = 10.0.0.2/32
       MTU = 1280
   
       [Peer]
       PublicKey = <server public key>
       Endpoint = vpn.example.com:51820
       AllowedIPs = 0.0.0.0/0
       PersistentKeepalive = 25
   ```

## Network isolation (proxy-net)

The proxy is reachable **only** from the `proxy-net` network — it is not
accessible from the compose default network or from other Docker projects:

- services that need the proxy must explicitly join `proxy-net`;
- example of connecting a third-party application to `proxy-net`:

```yaml
services:
  myapp:
    networks: [proxy-net]
    environment:
      ALL_PROXY: socks5://wg-proxy:1080
      NO_PROXY: localhost,127.0.0.1,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,*.local

networks:
  proxy-net:
    external: true
```

Recommendations for clients:

- always specify the `socks5://` scheme — without it .NET applications (jellyfin,
  sonarr/radarr) will try to connect over HTTP, while `gost` expects SOCKS5 and will
  answer such connections with a `bad version` error;
- add `NO_PROXY` for local address ranges so that LAN traffic
  does not go through the VPN;
- in the web UI of applications that use a proxy, enable the
  "bypass proxy for local addresses" option where possible.

## Switching the VPN server

Replace `WG_CONFIG` (or the mounted `wg0.conf`) and run
`docker compose up -d --force-recreate wg-proxy`.
The `.env` file is excluded from git (`.gitignore`) — keys will not end up in the repository.

## Troubleshooting

- **`dial tcp ...: i/o timeout`** — the DNS from the VPN config returns fake IPs; the fix
  is already included in the compose file (`dns: 1.1.1.1, 8.8.8.8`). To verify, run
  `docker exec wg-proxy getent hosts domain.org` — it should return
  a real public IP.

## Installing from a prebuilt image (no build)

```bash
docker load -i wg-proxy-1.0.0-image.tar.gz
cp .env.example .env   # set WG_CONFIG or mount wg0.conf
docker compose -f docker-compose.prebuilt.yml up -d
```

The image archive (`*.tar.gz`) is not stored in git — it is generated with the command
`docker save wg-proxy:1.0.0 | gzip > wg-proxy-1.0.0-image.tar.gz`.

---

# wg-proxy

[English](#wg-proxy) | **Русский**

Классический клиент WireGuard + SOCKS5-прокси обернутые в Docker контейнер.
Подключается к WireGuard-серверу по стандартному конфигу `.conf` и раздаёт
SOCKS5-прокси (порт 1080) для других контейнеров.

## Состав

- [wireguard-go](https://github.com/wireguard/wireguard-go) — userspace-реализация WireGuard (туннель `wg0`, не требует модуля  WireGuard в ядре)
- `wg` — CLI из [wireguard-tools](https://github.com/WireGuard/wireguard-tools)
- [gost](https://github.com/ginuerzh/gost) — SOCKS5 сервер на `0.0.0.0:1080`

## Быстрый старт

```bash
cp .env.example .env
# укажите в WG_CONFIG текст .conf в docker-compose или приложите свой wg0.conf
docker compose up -d --build
```

Проверка:

```bash
curl --socks5-hostname 127.0.0.1:1080 ipinfo.io/country
```

## Конфигурация

Конфигурация клиента  может быть выполнена одним из способов: 

1. Рекомендую. Файл конфигурации помещается в директорию, рядом с docker-compose.yml

   ```yml
       volumes:
         - ./wg0.conf:/etc/wireguard/wg0.conf:ro
   ```

2. Переменная `WG_CONFIG` (полный текст `.conf`, удобно через `environment` в docker-compose с блочным скаляром `|`)

   ```yaml
   environment:
     WG_CONFIG: |
       [Interface]
       PrivateKey = <ваш приватный ключ>
       Address = 10.0.0.2/32
       MTU = 1280
   
       [Peer]
       PublicKey = <публичный ключ сервера>
       Endpoint = vpn.example.com:51820
       AllowedIPs = 0.0.0.0/0
       PersistentKeepalive = 25
   ```

## Изоляция сети (proxy-net)

Прокси доступен **только** из сети `proxy-net` — из default-сети compose
и из других docker-проектов он недоступен:

- сервисы, которым нужен прокси должны явно подключатся к `proxy-net`;
- Пример подключения стороннего приложения к `proxy-net`:

```yaml
services:
  myapp:
    networks: [proxy-net]
    environment:
      ALL_PROXY: socks5://wg-proxy:1080
      NO_PROXY: localhost,127.0.0.1,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,*.local

networks:
  proxy-net:
    external: true
```

Рекомендации клиентам:

- указывайте схему `socks5://` — без неё .NET-приложения (jellyfin,
  sonarr/radarr) будут пытаться совершить соединение по протоколу HTTP, `gost` ожидает SOCKS5 и будет отвечать на такие соединения ошибкой `bad version`;
- добавляйте `NO_PROXY` для локальных диапазонов адресов, чтобы LAN-трафик
  не уходил в VPN;
- в web-интерфейсах приложений использующих прокси, по возможности включайте опцию
  «bypass proxy for local addresses».

## Смена VPN-сервера

Замените `WG_CONFIG` (или смонтированный `wg0.conf`) и выполните
`docker compose up -d --force-recreate wg-proxy`.
Файл `.env` исключён из git (`.gitignore`) — ключи не попадут в репозиторий.

## Возможные проблемы.

- **`dial tcp ...: i/o timeout`** — DNS из VPN-конфига отдаёт fake-IP; фикс
  уже включён в compose (`dns: 1.1.1.1, 8.8.8.8`). Проверка:
  `docker exec wg-proxy getent hosts domain.org` — должен вернуться
  реальный публичный IP.

## Установка из готового образа (без сборки)

```bash
docker load -i wg-proxy-1.0.0-image.tar.gz
cp .env.example .env   # укажите WG_CONFIG или смонтируйте wg0.conf
docker compose -f docker-compose.prebuilt.yml up -d
```

Архив образа (`*.tar.gz`) не хранится в git — он генерируется командой
`docker save wg-proxy:1.0.0 | gzip > wg-proxy-1.0.0-image.tar.gz`.
