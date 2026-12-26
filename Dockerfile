# Coolify-ready Headless Godot 4 WebSocket Dedicated Server for Project 1v1
# Works behind Traefik / Nginx Proxy Manager / Cloudflare (wss://1v1.hagenow.dev).

FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
ENV GODOT_VERSION=4.4.1
ENV SERVER_MODE=1
ENV PORT=7777

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    unzip \
    libfontconfig1 \
    && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip" -o /tmp/godot.zip \
    && unzip /tmp/godot.zip -d /usr/local/bin \
    && mv "/usr/local/bin/Godot_v${GODOT_VERSION}-stable_linux.x86_64" /usr/local/bin/godot \
    && chmod +x /usr/local/bin/godot \
    && rm /tmp/godot.zip

WORKDIR /app
COPY . /app

EXPOSE 7777/tcp

ENTRYPOINT ["/usr/local/bin/godot", "--headless", "--path", "/app", "--", "--server"]
