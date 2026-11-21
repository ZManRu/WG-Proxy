#!/bin/sh
set -e

mkdir -p /etc/wireguard /dev/net /var/run/wireguard
[ -c /dev/net/tun ] || mknod /dev/net/tun c 10 200 || true

# Конфигурация WireGuard клиента: переменная WG_CONFIG, файл WG_CONFIG_FILE
# или уже смонтированный /etc/wireguard/wg0.conf.
if [ -n "$WG_CONFIG" ]; then
  printf '%s\n' "$WG_CONFIG" > /etc/wireguard/wg0.conf
elif [ -n "$WG_CONFIG_FILE" ] && [ -f "$WG_CONFIG_FILE" ]; then
  cp "$WG_CONFIG_FILE" /etc/wireguard/wg0.conf
elif [ -f /etc/wireguard/wg0.conf ]; then
  : # уже смонтирован во volumes
else
  echo "FATAL: задайте WG_CONFIG (текст .conf), WG_CONFIG_FILE (путь к .conf) или смонтируйте /etc/wireguard/wg0.conf" >&2
  exit 1
fi

# Параметры, которые понимает только `ip`/`wg-quick` (не `wg setconf`):
ADDRESS=$(grep -E '^[[:space:]]*Address[[:space:]]*=' /etc/wireguard/wg0.conf | head -n1 | sed -E 's/.*Address[[:space:]]*=[[:space:]]*//; s/[[:space:]]//g')
MTU=$(grep -E '^[[:space:]]*MTU[[:space:]]*=' /etc/wireguard/wg0.conf | head -n1 | sed -E 's/.*MTU[[:space:]]*=[[:space:]]*//; s/[[:space:]]//g')
MTU=${MTU:-1280}
ENDPOINT=$(grep -E '^[[:space:]]*Endpoint[[:space:]]*=' /etc/wireguard/wg0.conf | head -n1 | sed -E 's/.*Endpoint[[:space:]]*=[[:space:]]*//; s/[[:space:]]//g')
EP_HOST=${ENDPOINT%%:*}

# Конфиг для `wg setconf` — без wg-quick-полей (Address/DNS/MTU и т.п.),
# иначе wg setconf падает с "Line unrecognized" (а set -e гасит контейнер)
grep -v -E '^[[:space:]]*(Address|DNS|MTU|SaveConfig|Table|PreUp|PostUp|PreDown|PostDown)[[:space:]]*=' /etc/wireguard/wg0.conf > /etc/wireguard/wg0.wgconf

# Поднимаем userspace WireGuard туннель (без ядерного модуля WireGuard)
wireguard-go -f wg0 &
for i in $(seq 1 30); do ip link show wg0 >/dev/null 2>&1 && break; sleep 1; done
ip link show wg0 >/dev/null 2>&1 || { echo "FATAL: wg0 did not appear"; exit 1; }

wg setconf wg0 /etc/wireguard/wg0.wgconf
[ -n "$ADDRESS" ] && ip -4 addr add "$ADDRESS" dev wg0 2>/dev/null || true
ip link set dev wg0 mtu "$MTU" up

# Маршрутизация: весь трафик через туннель, но до сервера WireGuard —
# через физический шлюз, иначе рукопожаление уйдёт в сам туннель.
GW=$(ip route | awk '$1=="default"{print $3; exit}')
if [ -n "$GW" ] && [ -n "$EP_HOST" ]; then
  ip route add "${EP_HOST}/32" via "${GW}" dev eth0 2>/dev/null || true
fi
ip route replace default dev wg0

echo "wg-proxy ready: SOCKS5 0.0.0.0:1080 via ${ENDPOINT:-wg0}"
exec gost -L "socks5://:1080"
