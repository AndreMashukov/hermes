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
    '    "Z_AI_API_KEY", "GLM_API_KEY", "ZAI_API_KEY", "GLM_BASE_URL",\n'
    '    # AWS credentials for Serverless Framework MCP\n'
    '    "AWS_REGION", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY",\n'
    '    # Serverless Framework v4\n'
    '    "SERVERLESS_ACCESS_KEY", "SERVERLESS_LICENSE_KEY",\n'
    '})'
)

REQUIRED_KEYS = frozenset({
    "MINIMAX_API_KEY",
    "MINIMAX_MODEL",
    "DEEPSEEK_API_KEY",
    "Z_AI_API_KEY",
    "GLM_API_KEY",
    "ZAI_API_KEY",
    "GLM_BASE_URL",
    "AWS_REGION",
    "AWS_ACCESS_KEY_ID",
    "AWS_SECRET_ACCESS_KEY",
    "SERVERLESS_ACCESS_KEY",
    "SERVERLESS_LICENSE_KEY",
})

EXTRA_KEY_LINES = {
    "MINIMAX_API_KEY": '    "MINIMAX_API_KEY", "MINIMAX_MODEL",',
    "MINIMAX_MODEL": '    "MINIMAX_API_KEY", "MINIMAX_MODEL",',
    "DEEPSEEK_API_KEY": '    "DEEPSEEK_API_KEY",',
    "Z_AI_API_KEY": '    "Z_AI_API_KEY", "GLM_API_KEY", "ZAI_API_KEY", "GLM_BASE_URL",',
    "GLM_API_KEY": '    "Z_AI_API_KEY", "GLM_API_KEY", "ZAI_API_KEY", "GLM_BASE_URL",',
    "ZAI_API_KEY": '    "Z_AI_API_KEY", "GLM_API_KEY", "ZAI_API_KEY", "GLM_BASE_URL",',
    "GLM_BASE_URL": '    "Z_AI_API_KEY", "GLM_API_KEY", "ZAI_API_KEY", "GLM_BASE_URL",',
    "AWS_REGION": '    "AWS_REGION", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY",',
    "AWS_ACCESS_KEY_ID": '    "AWS_REGION", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY",',
    "AWS_SECRET_ACCESS_KEY": '    "AWS_REGION", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY",',
    "SERVERLESS_ACCESS_KEY": '    "SERVERLESS_ACCESS_KEY", "SERVERLESS_LICENSE_KEY",',
    "SERVERLESS_LICENSE_KEY": '    "SERVERLESS_ACCESS_KEY", "SERVERLESS_LICENSE_KEY",',
}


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


def _append_missing_keys(text: str, missing: set[str]) -> str:
    lines_to_add: list[str] = []
    added: set[str] = set()
    for key in sorted(missing):
        line = EXTRA_KEY_LINES.get(key)
        if line and line not in added:
            lines_to_add.append(line)
            added.add(line)

    if not lines_to_add:
        raise SystemExit(f"No insertion template for missing keys: {sorted(missing)}")

    insertion = "\n".join(lines_to_add) + "\n"
    marker = "\n})\n\n_SAFE_ENV_KEYS_CASE_INSENSITIVE"
    if marker not in text:
        raise SystemExit(f"Could not find insertion point in {TARGET}")
    return text.replace(marker, f"\n{insertion}}}\n\n_SAFE_ENV_KEYS_CASE_INSENSITIVE", 1)


text = TARGET.read_text()
current_keys = _safe_env_keys(text)
missing = REQUIRED_KEYS - current_keys

if not missing and OLD_FROZENSET not in text:
    print(f"_SAFE_ENV_KEYS already includes required MCP keys in {TARGET}")
elif OLD_FROZENSET in text:
    text = replace_once(text, OLD_FROZENSET, NEW_FROZENSET)
    TARGET.write_text(text)
    print(f"Patched _SAFE_ENV_KEYS in {TARGET}")
elif missing:
    text = _append_missing_keys(text, missing)
    TARGET.write_text(text)
    print(f"Appended missing MCP env keys to {TARGET}: {', '.join(sorted(missing))}")
else:
    print(f"_SAFE_ENV_KEYS already includes required MCP keys in {TARGET}")

final_keys = _safe_env_keys(TARGET.read_text())
if not REQUIRED_KEYS.issubset(final_keys):
    still_missing = sorted(REQUIRED_KEYS - final_keys)
    raise SystemExit(f"Patch verification failed; still missing keys: {still_missing}")

print(f"Verified MCP env keys in {TARGET}: {', '.join(sorted(REQUIRED_KEYS))}")
