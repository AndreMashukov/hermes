# Hermes Agent — Docker Quick Start

## Prerequisites

- [Docker Desktop](https://www.docker.com/products/docker-desktop/) (Mac) or `docker` + `docker-compose` (Linux)
- `.env` file with your GLM API key in the project folder

---

## Accessing the Interface

Hermes does **not** have a browser-based web UI when self-hosted via Docker. There are two ways to interact with it:

### Option 1: Terminal UI (inside the container)
```bash
docker exec -it hermes-hermes-1 hermes
```
This opens the interactive TUI directly in your terminal.

### Option 2: Messaging Gateway (Telegram, Discord, Slack, etc.)
Run the gateway so you can chat with Hermes from your phone or desktop app:
```bash
docker exec -it hermes-hermes-1 hermes gateway setup   # one-time setup
docker exec -it hermes-hermes-1 hermes gateway start   # start gateway
```
Then message your bot on the configured platform.

> 💡 If you want a browser UI without self-hosting, use the hosted version at [flyhermes.ai](https://flyhermes.ai).

---

## Run

### Start in the background
```bash
docker-compose up -d
```

### Start with live logs (foreground)
```bash
docker-compose up
```

### Check it's running
```bash
docker-compose ps
```

### View logs
```bash
docker-compose logs -f hermes
```

---

## Stop

### Stop the container (preserves data)
```bash
docker-compose stop
```

### Stop and remove the container (preserves volume data in `./data`)
```bash
docker-compose down
```

### Stop, remove container **and** delete all Hermes data
```bash
docker-compose down -v
```

> ⚠️ `down -v` removes the `./data` volume — memory, sessions, and config will be lost.

---

## Restart

```bash
docker-compose restart hermes
```

---

## Upgrade

Pull the latest image and recreate the container:
```bash
docker-compose pull && docker-compose up -d
```

---

## File Structure

```
Hermes/
├── .env               # GLM API key (never commit this)
├── .gitignore
├── config.yaml        # Hermes + Tirith security config
├── docker-compose.yml
├── Dockerfile
└── data/              # Persistent storage (created on first run)
```
