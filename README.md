# wg-proxy

Docker-контейнер: классический клиент WireGuard + SOCKS5-прокси.
Подключается к WireGuard-серверу по стандартному конфигу `.conf` и раздаёт
SOCKS5-прокси (порт 1080) для других контейнеров через туннель.

## Состав

- [wireguard-go](https://github.com/wireguard/wireguard-go) — userspace-реализация WireGuard (туннель `wg0`, не требует ядерного модуля WireGuard)
- `wg` — CLI из [wireguard-tools](https://github.com/WireGuard/wireguard-tools)
- [gost](https://github.com/ginuerzh/gost) — SOCKS5 сервер на `0.0.0.0:1080`

## Быстрый старт

```bash
cp .env.example .env
# укажите WG_CONFIG (текст .conf) в docker-compose или смонтируйте свой wg0.conf
docker compose up -d --build
```

Проверка:

```bash
curl --socks5-hostname 127.0.0.1:1080 ipinfo.io/country
```

## Конфигурация

Задайте конфигурацию клиента одним из способов: 

1. Приоритетная конфигурация через монтирования файла конфигурации. Файл конфигурации помещается в директорию, рядом с docker-compose.yml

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

3. смонтируйте готовый файл: `- ./wg0.conf:/etc/wireguard/wg0.conf:ro` — точка монтирования
   обрабатывается автоматически, `WG_CONFIG` при этом не нужен.

Поля `Address` и `MTU` применяются через `ip`; остальное — через `wg setconf`.
Поле `DNS` из конфига игнорируется — DNS задаётся секцией `dns:` в compose
(фикс fake-IP, см. «Troubleshooting»).

## Развёртывание

Актуальная схема: **wg-proxy запускается внутри compose-проекта** как обычный сервис с образом
`wg-proxy:1.0.0`. Репозиторий хранит исходники для сборки образа (Dockerfile,
entrypoint.sh) и standalone-варианты compose (см. ниже).

## Изоляция сети (proxy-net)

Прокси подключён **только** к сети `proxy-net` — из default-сети compose
и из других docker-проектов он недоступен:

- сервисы, которым нужен прокси (jellyfin, qbittorrent,
  sonarr, radarr, jackett, flaresolverr), явно перечислены в `proxy-net`;
- контейнеры, не перечисленные в `proxy-net`, до `:1080` не достучатся
  (bridge-сети изолированы iptables);
- контейнеры из других compose-проектов подключаются только явно:

```yaml
services:
  myapp:
    networks: [proxy-net]
    environment:
      ALL_PROXY: socks5://wg-proxy:1080
      NO_PROXY: localhost,127.0.0.1,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,*.local

networks:
  proxy-net:
    external: true   # сеть создаётся Media-server-conf (name: proxy-net)
```

Рекомендации клиентам:

- указывайте схему `socks5://` — без неё .NET-приложения (jellyfin,
  sonarr/radarr) шлют HTTP CONNECT и gost отвечает `bad version`;
- добавляйте `NO_PROXY` для локальных диапазонов, чтобы LAN-трафик
  не уходил в VPN;
- в web-интерфейсах sonarr/radarr/jackett включайте опцию
  «bypass proxy for local addresses».

## Подключение других контейнеров (standalone-вариант)

Если прокси запускается автономно из этого репозитория
(`docker compose up -d`), сеть `proxy-net` создаётся здесь:

```yaml
services:
  myapp:
    networks: [proxy-net]
    environment:
      ALL_PROXY: socks5://wg-proxy:1080

networks:
  proxy-net:
    external: true
```

Либо с хоста: `127.0.0.1:1080`.

## Смена VPN-сервера

Замените `WG_CONFIG` (или смонтированный `wg0.conf`) и выполните
`docker compose up -d --force-recreate wg-proxy`.
Файл `.env` исключён из git (`.gitignore`) — ключи не попадут в репозиторий.

## Troubleshooting

- **`bad version` в логе gost** — клиент обращается по HTTP CONNECT вместо
  SOCKS5: добавьте схему `socks5://` в адрес прокси у клиента.
- **`dial tcp ...: i/o timeout`** — DNS из VPN-конфига отдаёт fake-IP; фикс
  уже включён в compose (`dns: 1.1.1.1, 8.8.8.8`). Проверка:
  `docker exec wg-proxy getent hosts rutracker.org` — должен вернуться
  реальный публичный IP.
- **Клиент не резолвит `wg-proxy`** — клиент не добавлен в сеть
  `proxy-net` (см. «Изоляция сети» выше).
- **Туннель не поднимается** — убедитесь, что на хосте есть `/dev/net/tun` и
  контейнеру выданы `NET_ADMIN` и устройство tun (уже настроено в compose).

## Требования

- Docker + docker compose
- `/dev/net/tun` на хосте (контейнеру нужны `NET_ADMIN` и tun-устройство — уже настроено в compose)

## Установка из готового образа (без сборки)

```bash
docker load -i wg-proxy-1.0.0-image.tar.gz
cp .env.example .env   # укажите WG_CONFIG или смонтируйте wg0.conf
docker compose -f docker-compose.prebuilt.yml up -d
```

Архив образа (`*.tar.gz`) не хранится в git — он генерируется командой
`docker save wg-proxy:1.0.0 | gzip > wg-proxy-1.0.0-image.tar.gz`.
