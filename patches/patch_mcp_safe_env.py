"""Patch _SAFE_ENV_KEYS in mcp_tool.py to pass provider API keys to MCP stdio subprocesses.

MiniMax (and DeepSeek) MCP servers need their API keys at launch time.
Hermes deliberately strips secrets from the subprocess env — this patch
whitelists only the keys we need.

Idempotent: safe to re-run on an already-patched file or after upstream merges
equivalent keys.
"""

from pathlib import Path
import os
import re

TARGET = Path(os.environ.get("HERMES_MCP_TOOL_PY", "/opt/hermes/tools/mcp_tool.py"))

OLD_FROZENSET = (
    '_SAFE_ENV_KEYS = frozenset({\n'
    '    "PATH", "HOME", "USER", "LANG", "LC_ALL", "TERM", "SHELL", "TMPDIR",\n'
    '})'
)

NEW_FROZENSET = (
    '_SAFE_ENV_KEYS = frozenset({\n'
    '    "PATH", "HOME", "USER", "LANG", "LC_ALL", "TERM", "SHELL", "TMPDIR",\n'
    '    # Provider API keys needed by MCP stdio servers\n'
    '    "MINIMAX_API_KEY", "MINIMAX_MODEL",\n'
    '    "DEEPSEEK_API_KEY",\n'
    '    # AWS credentials for Serverless Framework MCP\n'
    '    "AWS_REGION", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY",\n'
    '})'
)

REQUIRED_KEYS = frozenset({
    "MINIMAX_API_KEY",
    "MINIMAX_MODEL",
    "DEEPSEEK_API_KEY",
    "AWS_REGION",
    "AWS_ACCESS_KEY_ID",
    "AWS_SECRET_ACCESS_KEY",
})


def replace_once(text: str, old: str, new: str) -> str:
    if old not in text:
        raise SystemExit(f"Patch target not found in {TARGET}: {old[:80]!r}")
    return text.replace(old, new, 1)


def _safe_env_keys(text: str) -> set[str]:
    match = re.search(
        r"_SAFE_ENV_KEYS = frozenset\(\{(.*?)\n\}\)",
        text,
        re.DOTALL,
    )
    if not match:
        raise SystemExit(f"Could not locate _SAFE_ENV_KEYS in {TARGET}")
    block = match.group(1)
    return set(re.findall(r'"([A-Z0-9_]+)"', block))


text = TARGET.read_text()
current_keys = _safe_env_keys(text)

if REQUIRED_KEYS.issubset(current_keys):
    print(f"_SAFE_ENV_KEYS already includes required MCP keys in {TARGET}")
elif OLD_FROZENSET in text:
    text = replace_once(text, OLD_FROZENSET, NEW_FROZENSET)
    TARGET.write_text(text)
    print(f"Patched _SAFE_ENV_KEYS in {TARGET}")
else:
    missing = sorted(REQUIRED_KEYS - current_keys)
    raise SystemExit(
        f"Cannot patch {TARGET}: upstream _SAFE_ENV_KEYS changed and is missing "
        f"{missing}. Inspect the file and update patches/patch_mcp_safe_env.py."
    )

final_keys = _safe_env_keys(TARGET.read_text())
if not REQUIRED_KEYS.issubset(final_keys):
    missing = sorted(REQUIRED_KEYS - final_keys)
    raise SystemExit(f"Patch verification failed; still missing keys: {missing}")

print(f"Verified MCP env keys in {TARGET}: {', '.join(sorted(REQUIRED_KEYS))}")
