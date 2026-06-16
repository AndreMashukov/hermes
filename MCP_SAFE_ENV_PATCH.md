# MCP Safe Environment Patch — Problem & Status

**Date:** 2026-06-16  
**Patch file:** `patches/patch_mcp_safe_env.py`  
**Target inside image:** `/opt/hermes/tools/mcp_tool.py`

---

## The Problem

Hermes intentionally strips environment variables before launching MCP stdio subprocesses. Only a small hardcoded allowlist (`_SAFE_ENV_KEYS`) is forwarded to the child process env. Everything else — including all API keys and AWS credentials — is blocked.

This means the MCP servers configured in `data/config.yaml` under `env:` receive an empty environment (no `AWS_ACCESS_KEY_ID`, no `MINIMAX_API_KEY`, etc.), even though those values are correctly set in `docker-compose.yml` and available to the main gateway process.

**Affected MCP servers:**

| Server | Blocked vars | Symptom |
|---|---|---|
| `serverless` | `AWS_REGION`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | Authentication errors, no AWS access |
| `minimax-search` | `MINIMAX_API_KEY` | API key missing / unauthorized |
| (any future) | `DEEPSEEK_API_KEY` | Same |

---

## Root Cause

In `/opt/hermes/tools/mcp_tool.py`, around line 268, there is:

```python
_SAFE_ENV_KEYS = frozenset({
    "PATH", "HOME", "USER", "LANG", "LC_ALL", "TERM", "SHELL", "TMPDIR",
})
```

When Hermes forks a MCP stdio subprocess, it builds the child env by filtering the parent env through this set. Any key not in `_SAFE_ENV_KEYS` is dropped — including all secrets and provider credentials.

The `env:` block in `config.yaml` is only for *defining* what to pass; the subprocess still only receives keys that survive this filter.

---

## The Fix

`patches/patch_mcp_safe_env.py` extends `_SAFE_ENV_KEYS` with the additional keys needed by the configured MCP servers:

**Before (upstream default):**
```python
_SAFE_ENV_KEYS = frozenset({
    "PATH", "HOME", "USER", "LANG", "LC_ALL", "TERM", "SHELL", "TMPDIR",
})
```

**After (patched):**
```python
_SAFE_ENV_KEYS = frozenset({
    "PATH", "HOME", "USER", "LANG", "LC_ALL", "TERM", "SHELL", "TMPDIR",
    # Provider API keys needed by MCP stdio servers
    "MINIMAX_API_KEY", "MINIMAX_MODEL",
    "DEEPSEEK_API_KEY",
    # AWS credentials for Serverless Framework MCP
    "AWS_REGION", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY",
})
```

The patch script:
1. Reads `mcp_tool.py` from the container image
2. Finds the exact `frozenset` literal (fails loudly if not found)
3. Replaces it with the extended version
4. Writes the file back

---

## Current Status

**Applied at build time** via `Dockerfile` (alongside the Telegram setcommands patch):

```dockerfile
COPY patches/patch_mcp_safe_env.py /tmp/patch_mcp_safe_env.py
RUN /opt/hermes/.venv/bin/python /tmp/patch_mcp_safe_env.py
```

The patch script is **idempotent**: it no-ops if required keys are already present, and fails with a clear message if upstream changes the frozenset shape.

The Dockerfile pins the upstream base image by digest so rebuilds always patch a clean upstream layer, not the locally tagged custom image.

---

## Important: Patch Target Stability

The `_SAFE_ENV_KEYS` target string must match exactly what is in the current upstream image. The upstream image (`nousresearch/hermes-agent:latest`) updates frequently.

**Known good target** for digest `sha256:31bd3fae34548b6b3d52bee0db805188892099fc9b44a8f4c111a24af62c5deb`:
```
_SAFE_ENV_KEYS = frozenset({
    "PATH", "HOME", "USER", "LANG", "LC_ALL", "TERM", "SHELL", "TMPDIR",
})
```

If the image is re-pulled and the build fails with `Patch target not found`, inspect the current value:
```bash
docker run --rm nousresearch/hermes-agent:latest \
  grep -A5 "_SAFE_ENV_KEYS" /opt/hermes/tools/mcp_tool.py
```
Then update the `old` string in `patch_mcp_safe_env.py` accordingly.

**Note:** A previous patch (`patch_telegram_model_picker.py`) failed this way — the upstream merged that fix and the old target string no longer existed, causing build failure. Always validate patch targets after pulling a new base image.

---

## Contrast with `config.yaml` `env:` block

The `env:` block under each MCP server in `data/config.yaml` is **not** sufficient on its own. It only declares which environment variables to forward — but those vars are still filtered through `_SAFE_ENV_KEYS` before reaching the subprocess.

Both are required:
- `config.yaml` `env:` → declares the variable names to pass
- `_SAFE_ENV_KEYS` patch → allows those names through the filter

---

## Next Steps

1. ~~Add patch back to `Dockerfile`~~ **Done** — see Current Status above
2. Rebuild after upstream image updates: `docker buildx build --platform linux/amd64 -t nousresearch/hermes-agent:latest --load .`
3. Restart: `docker compose down && docker compose up -d`
4. Verify MCP registration in logs: all three servers (`minimax-search`, `serverless`, `stitch`) should register tools without auth errors
5. Ensure provider keys are non-empty in **`data/.env`** (not just `docker-compose.yml`) — Hermes loads `/opt/data/.env` at startup and it can override Docker-injected values if set to empty

See also [TELEGRAM_CONNECT_ISSUE.md](TELEGRAM_CONNECT_ISSUE.md) for the Telegram connect patch.
