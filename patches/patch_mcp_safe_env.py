"""Patch _SAFE_ENV_KEYS in mcp_tool.py to pass provider API keys to MCP stdio subprocesses.

MiniMax (and DeepSeek) MCP servers need their API keys at launch time.
Hermes deliberately strips secrets from the subprocess env — this patch
whitelists only the keys we need.
"""

from pathlib import Path
import os

TARGET = Path(os.environ.get("HERMES_MCP_TOOL_PY", "/opt/hermes/tools/mcp_tool.py"))


def replace_once(text: str, old: str, new: str) -> str:
    if old not in text:
        raise SystemExit(f"Patch target not found in {TARGET}: {old[:80]!r}")
    return text.replace(old, new, 1)


text = TARGET.read_text()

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
    '    # AWS credentials for Serverless Framework MCP\n'
    '    "AWS_REGION", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY",\n'
    '})',
)

TARGET.write_text(text)
print(f"Patched _SAFE_ENV_KEYS in {TARGET}")
