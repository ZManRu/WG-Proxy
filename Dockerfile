FROM golang:1.25-alpine AS build
# linux-headers нужен для сборки wireguard-tools (UAPI-заголовки ядра)
RUN apk add --no-cache git make gcc musl-dev libmnl-dev linux-headers
RUN mkdir -p /out
# userspace WireGuard (работает через /dev/net/tun, ядерный модуль не требуется)
RUN git clone --depth 1 https://github.com/wireguard/wireguard-go /wg-go && \
    cd /wg-go && CGO_ENABLED=0 make && cp wireguard-go /out/
# CLI для настройки туннеля (аналог amneziawg-tools `awg`)
RUN git clone --depth 1 https://github.com/WireGuard/wireguard-tools /wg-tools && \
    cd /wg-tools/src && make && cp wg /out/
# SOCKS5 прокси
RUN git clone --depth 1 https://github.com/ginuerzh/gost /gost && \
    cd /gost && go build -o /out/gost ./cmd/gost

FROM alpine:3.20
RUN apk add --no-cache iproute2 ca-certificates libmnl
COPY --from=build /out/wireguard-go /usr/local/bin/wireguard-go
COPY --from=build /out/wg /usr/local/bin/wg
COPY --from=build /out/gost /usr/local/bin/gost
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
EXPOSE 1080
ENTRYPOINT ["/entrypoint.sh"]
