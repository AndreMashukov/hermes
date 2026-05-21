# MiniMax Provider — Issues & Resolutions

---

## Issue 1: Missing `anthropic` Package

### Symptom
```
ImportError: The 'anthropic' package is required for the Anthropic provider.
Install it with: pip install 'anthropic>=0.39.0'
```

### Why It Happens

MiniMax is not a native OpenAI-compatible provider in Hermes. Its plugin at
`/opt/hermes/plugins/model-providers/minimax/__init__.py` is defined as:

```python
minimax = ProviderProfile(
    name="minimax",
    api_mode="anthropic_messages",
    base_url="https://api.minimax.io/anthropic",
    ...
)
```

The `api_mode="anthropic_messages"` flag tells Hermes to use the **Anthropic
Messages API wire format** when communicating with MiniMax's endpoint. MiniMax
exposes an Anthropic-compatible endpoint at `https://api.minimax.io/anthropic`,
which accepts the exact same request/response schema as Anthropic's own API —
including the `anthropic-version` header, `content` block arrays, streaming
SSE format, and tool call structure.

Hermes implements this transport layer using the official `anthropic` Python
SDK (not a hand-rolled HTTP client), so the SDK must be installed even though
no Anthropic models are actually being used. The base Hermes Docker image does
not bundle `anthropic` because most providers use OpenAI-compatible mode.

### Why the Fix Must Be in the Dockerfile

The container is launched with `read_only: true` in `docker-compose.yml`, which
mounts the entire container filesystem as read-only. Any `pip install` attempted
at runtime fails with:

```
Failed to create directory: Read-only file system (os error 30)
```

The package must therefore be installed during the image build step.

### Fix

Added `'anthropic>=0.39.0'` to the existing `uv pip install` line in the
`Dockerfile`:

```dockerfile
uv pip install --python /opt/hermes/.venv python-telegram-bot 'anthropic>=0.39.0'
```

---

## Issue 2: MCP Stdio Subprocesses Cannot Access `MINIMAX_API_KEY`

### Symptom
The MiniMax Search MCP server (`minimax-coding-plan-mcp`) fails to start:

```
ValueError: MINIMAX_API_KEY environment variable is required
API Error: 2049 - invalid api key
```

This happens even though `docker compose exec hermes env | grep MINIMAX` shows
the key is correctly set in the container's main process environment.

### Why It Happens

Hermes launches MCP servers as **stdio subprocesses** — separate child
processes communicating over stdin/stdout. These subprocesses do **not**
inherit the full parent environment. Instead, Hermes builds a restricted
environment for them via `_build_safe_env()` in
`/opt/hermes/tools/mcp_tool.py`:

```python
_SAFE_ENV_KEYS = frozenset({
    "PATH", "HOME", "USER", "LANG", "LC_ALL", "TERM", "SHELL", "TMPDIR",
})

def _build_safe_env(user_env: Optional[dict]) -> dict:
    env = {}
    for key, value in os.environ.items():
        if key in _SAFE_ENV_KEYS or key.startswith("XDG_"):
            env[key] = value
    if user_env:
        env.update(user_env)
    return env
```

Only the eight keys in `_SAFE_ENV_KEYS` (plus any `XDG_*` vars) are forwarded.
Everything else — including all API keys — is deliberately stripped. This is a
security boundary: MCP servers are third-party code and should not have access
to credentials they don't explicitly need.

The `env_passthrough` config option that Hermes documents does **not** apply
here — it only controls which env vars reach cron worker threads and skill
scripts, not MCP stdio subprocesses.

The MCP server subprocess therefore starts with no `MINIMAX_API_KEY` in its
environment, causing the immediate `ValueError` on import.

### Why the Fix Must Be a Build-Time Patch

Again, the container filesystem is read-only, so `mcp_tool.py` cannot be
edited at runtime. The fix follows the same pattern as the existing
`patches/patch_telegram_model_picker.py` — a Python script that modifies the
source file in-place during `docker build`.

### Fix

**`patches/patch_mcp_safe_env.py`** (new file):

```python
text = replace_once(
    text,
    '_SAFE_ENV_KEYS = frozenset({\n'
    '    "PATH", "HOME", "USER", "LANG", "LC_ALL", "TERM", "SHELL", "TMPDIR",\n'
    '})',
    '_SAFE_ENV_KEYS = frozenset({\n'
    '    "PATH", "HOME", "USER", "LANG", "LC_ALL", "TERM", "SHELL", "TMPDIR",\n'
    '    # Provider API keys needed by MCP stdio servers\n'
    '    "MINIMAX_API_KEY", "MINIMAX_MODEL",\n'
    '    "DEEPSEEK_API_KEY",\n'
    '})',
)
```

**`Dockerfile`** — runs the patch at build time:

```dockerfile
COPY patches/patch_mcp_safe_env.py /tmp/patch_mcp_safe_env.py
RUN /opt/hermes/.venv/bin/python /tmp/patch_mcp_safe_env.py && \
    rm /tmp/patch_mcp_safe_env.py
```

Only the two provider keys actually required by the MCP servers are added.
Other secrets (GitHub token, Telegram token, etc.) remain blocked.

---

## Issue 3: `data/.env` Silently Clobbering the Container Environment

### Symptom
After the `_SAFE_ENV_KEYS` patch, the MCP server still returns:

```
API Error: 2049 - invalid api key
```

The key is present in `os.environ` of the main Hermes process, the patch
correctly forwards it to the subprocess — yet the subprocess receives an empty
string.

### Why It Happens

Hermes loads `/opt/data/.env` at gateway startup and **merges it into the
runtime environment**, with the file values taking precedence over anything
already in the environment. This file is the default configuration template
shipped with Hermes and is mounted from the host as a writable volume:

```yaml
volumes:
  - ./data:/opt/data
```

The template file (`./data/.env`) contains:

```ini
# MiniMax provides access to MiniMax models (global endpoint)
# Get your key at: https://www.minimax.io
# MINIMAX_API_KEY=
```

The line `# MINIMAX_API_KEY=` is commented out, but the load order is:

1. Docker injects `MINIMAX_API_KEY=sk-cp-...` into the container environment
   (from `docker-compose.yml` + host `.env`).
2. Hermes gateway starts and loads `/opt/data/.env`.
3. The commented-out entry is skipped — but if the key is accidentally
   uncommented with an empty value (`MINIMAX_API_KEY=`), it overwrites the
   Docker-injected value with an empty string.
4. `_build_safe_env()` then copies the now-empty value into the MCP subprocess
   environment.
5. The MCP server reads an empty key and the API call returns error 2049.

This is a subtle layering bug: the developer assumes the Docker environment
variable is canonical, but Hermes's own env file loader silently wins.

### Fix

Set the actual key directly in `./data/.env` (the host-side writable volume),
so it is consistent regardless of load order:

```ini
MINIMAX_API_KEY=sk-cp-<actual_key>
MINIMAX_MODEL=MiniMax-M2.7
```

Because `./data/` is a volume mount, this survives container rebuilds without
needing to be baked into the image. A gateway restart (not a full rebuild) is
sufficient to apply it.

