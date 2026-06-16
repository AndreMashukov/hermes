# Telegram Connection Issue — Problem Report

**Date:** 2026-06-16  
**Container:** `hermes-hermes-1` (`nousresearch/hermes-agent:latest`, linux/amd64)  
**Bot:** `@Skye777_bot` (polling mode, ProtonVPN SG free server)

---

## The Problem

On every container start, Hermes fails to connect to Telegram with:

```
WARNING gateway.platforms.telegram: [Telegram] Connect attempt 1/8 failed: Timed out — retrying in 1s
ERROR gateway.run: ✗ telegram error: telegram connect timed out after 30s
WARNING gateway.run: Gateway started with no connected platforms — 1 platform(s) queued for retry
```

The gateway has a **30-second window** (`HERMES_GATEWAY_PLATFORM_CONNECT_TIMEOUT`) to bring all platforms online. Telegram fails to connect within that window and is demoted to a background retry queue.

---

## Root Cause

During the Telegram connect sequence, the gateway calls `bot.set_my_commands()` for each command scope (3 scopes: default, private, group). These calls have **no per-call timeout** in the upstream code.

When routed through the **ProtonVPN free Singapore server**, these API calls to `api.telegram.org` hang indefinitely — the request is sent but no response arrives. Each call waits up to 20s (`HERMES_TELEGRAM_HTTP_READ_TIMEOUT` default) before timing out.

**3 scopes × up to 20s each = up to 60s** — which always exceeds the 30s connect window.

This is specific to the VPN exit node. The Telegram API itself is reachable (polling works fine once past this step), but the `setMyCommands` endpoint appears to be congested or blocked on this particular SG free server.

---

## What Was Tried

| Approach | Result |
|---|---|
| `HERMES_TELEGRAM_HTTP_READ_TIMEOUT=5` | Breaks long-polling — bot receives no messages |
| `HERMES_GATEWAY_PLATFORM_CONNECT_TIMEOUT=120` | Gives more time but still hangs for 60s on startup |
| Running without any patches (clean image) | Confirmed: Telegram always fails on startup |
| `patch_telegram_model_picker.py` | Stale — upstream merged this fix; patch now causes build failure |

---

## Current State

- Container builds and runs cleanly (no patches applied)
- ProtonVPN connects successfully on startup
- Telegram **does not connect on startup** — enters retry loop
- All MCP servers (Serverless, Stitch, Minimax) configured but AWS env vars don't reach MCP subprocesses (no `patch_mcp_safe_env.py`)
- Dashboard accessible at `http://localhost:9119`

### Secondary Issues

| Issue | Impact | Fix |
|---|---|---|
| `iptables: command not found` in `start-protonvpn.sh` | Dashboard IP bypass fails (cosmetic — dashboard still works) | Change `iptables` → `/usr/sbin/iptables` in script |
| `patch_mcp_safe_env.py` not applied | AWS/MINIMAX/DEEPSEEK keys don't reach MCP subprocesses | Re-add patch to Dockerfile |

---

## The Fix

**File to create:** `patches/patch_telegram_setcommands_timeout.py`

**What it does:** Wraps each `bot.set_my_commands()` call in `asyncio.wait_for(..., timeout=5)` so each scope fails fast (5s) instead of hanging for 20s. Total worst-case time drops from 60s → 15s, which fits within the 30s connect window.

**Target file inside image:** `/opt/hermes/gateways/telegram/gateway.py`  
**Target pattern:** the 3 calls to `await self._bot.set_my_commands(...)` in the connect/setup method

### Also Needed

Re-add `patch_mcp_safe_env.py` to Dockerfile to allow AWS/MINIMAX keys to reach MCP subprocesses:

- **Target:** `_SAFE_ENV_KEYS = frozenset({...})` in `/opt/hermes/tools/mcp_tool.py`
- **What it adds:** `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_REGION`, `MINIMAX_API_KEY`, `DEEPSEEK_API_KEY` to the allowed-through env vars

---

## Build Notes

**Always build with:**
```bash
docker buildx build --platform linux/amd64 -t nousresearch/hermes-agent:latest --load .
```
Never use bare `docker build` on Apple Silicon — it produces an arm64 image that fails at runtime.

**Always pull a fresh base before building patches:**
```bash
docker pull --platform linux/amd64 nousresearch/hermes-agent:latest
```
The upstream image updates frequently — patch targets must be validated against the current image.

**Current base digest:** `sha256:31bd3fae34548b6b3d52bee0db805188892099fc9b44a8f4c111a24af62c5deb`

---

## Next Steps

1. **Create** `patches/patch_telegram_setcommands_timeout.py` with 5s per-scope timeout
2. **Verify** `patch_mcp_safe_env.py` target string matches current image (`frozenset` with 8 keys)
3. **Add both patches** to `Dockerfile` (COPY + RUN python)
4. **Rebuild:** `docker buildx build --platform linux/amd64 -t nousresearch/hermes-agent:latest --load .`
5. **Restart:** `docker compose down && docker compose up -d`
6. **(Optional)** Fix `iptables` path in `start-protonvpn.sh` as part of the same rebuild
