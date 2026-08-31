"""Patch Telegram connect to fail fast on set_my_commands when VPN exit nodes hang.

ProtonVPN free SG routes setMyCommands to api.telegram.org but responses never
arrive. Each scope waits for HERMES_TELEGRAM_HTTP_READ_TIMEOUT (default 20s).
Three scopes can exceed HERMES_GATEWAY_PLATFORM_CONNECT_TIMEOUT (30s).

Wrapping each call in asyncio.wait_for(..., 5) caps worst-case at 15s so
connect completes and polling can start; command menu registration is best-effort.
"""

from pathlib import Path
import os
import re

TARGET = Path(
    os.environ.get(
        "HERMES_TELEGRAM_PY",
        "/opt/hermes/plugins/platforms/telegram/adapter.py",
    )
)
LEGACY_TARGET = Path("/opt/hermes/gateway/platforms/telegram.py")


def replace_once(text: str, old: str, new: str) -> str:
    if old not in text:
        raise SystemExit(f"Patch target not found in {TARGET}: {old[:80]!r}")
    return text.replace(old, new, 1)


def ensure_asyncio_import(text: str) -> str:
    """Ensure `asyncio` is importable before injecting asyncio.wait_for()."""
    if re.search(r"^import asyncio\b", text, re.MULTILINE):
        return text

    first_import = re.search(r"^(?:import |from )", text, re.MULTILINE)
    if first_import:
        insert_at = first_import.start()
        return text[:insert_at] + "import asyncio\n" + text[insert_at:]

    return "import asyncio\n\n" + text


if not TARGET.exists() and LEGACY_TARGET.exists():
    TARGET = LEGACY_TARGET

if not TARGET.exists():
    print(f"Telegram adapter not found at {TARGET}; skipping set_my_commands patch")
    raise SystemExit(0)

text = TARGET.read_text()
if "_run_post_connect_housekeeping" in text and "set_my_commands" in text:
    print(
        f"Upstream already moved set_my_commands off the connect path in {TARGET}; "
        "still wrapping calls so VPN hangs fail fast"
    )
text = ensure_asyncio_import(text)

text = replace_once(
    text,
    "                        await self._bot.set_my_commands(bot_commands, scope=scope_cls())\n",
    "                        await asyncio.wait_for(\n"
    "                            self._bot.set_my_commands(bot_commands, scope=scope_cls()),\n"
    "                            timeout=5,\n"
    "                        )\n",
)

TARGET.write_text(text)
print(f"Patched set_my_commands timeout in {TARGET} (asyncio import verified)")
