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
    os.environ.get("HERMES_TELEGRAM_PY", "/opt/hermes/gateway/platforms/telegram.py")
)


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


text = TARGET.read_text()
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
