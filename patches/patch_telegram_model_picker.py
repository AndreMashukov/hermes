from pathlib import Path
import os


TARGET = Path(os.environ.get("HERMES_TELEGRAM_PY", "/opt/hermes/gateway/platforms/telegram.py"))


def replace_once(text: str, old: str, new: str) -> str:
    if old not in text:
        raise SystemExit(f"Patch target not found in {TARGET}: {old[:80]!r}")
    return text.replace(old, new, 1)


text = TARGET.read_text()

text = replace_once(
    text,
    "        # Interactive model picker state per chat\n"
    "        self._model_picker_state: Dict[str, dict] = {}\n",
    "        # Interactive model picker state per picker message. Telegram forum\n"
    "        # topics share a parent chat_id, so chat_id alone is not unique.\n"
    "        self._model_picker_state: Dict[str, dict] = {}\n",
)

text = replace_once(
    text,
    "            # Store picker state keyed by chat_id\n"
    "            self._model_picker_state[str(chat_id)] = {\n",
    "            # Store picker state keyed by the picker message. Telegram topics\n"
    "            # in the same group share chat_id, so this prevents topic collisions.\n"
    "            state_key = f\"{chat_id}:{msg.message_id}\"\n"
    "            self._model_picker_state[state_key] = {\n",
)

text = replace_once(
    text,
    "        state = self._model_picker_state.get(chat_id)\n"
    "        if not state:\n"
    "            await query.answer(text=\"Picker expired — use /model again.\")\n"
    "            return\n",
    "        query_message = getattr(query, \"message\", None)\n"
    "        query_message_id = getattr(query_message, \"message_id\", None)\n"
    "        state_key = f\"{chat_id}:{query_message_id}\" if query_message_id is not None else chat_id\n"
    "        state = self._model_picker_state.get(state_key)\n"
    "        if not state:\n"
    "            # Backward compatibility for picker messages created before this patch.\n"
    "            state = self._model_picker_state.get(chat_id)\n"
    "            state_key = chat_id\n"
    "        if not state:\n"
    "            await query.answer(text=\"Picker expired — use /model again.\")\n"
    "            return\n",
)

text = replace_once(
    text,
    "            # Clean up state\n"
    "            self._model_picker_state.pop(chat_id, None)\n",
    "            # Clean up state\n"
    "            self._model_picker_state.pop(state_key, None)\n"
    "            self._model_picker_state.pop(chat_id, None)\n",
)

text = replace_once(
    text,
    "        elif data == \"mx\":\n"
    "            # --- Cancel ---\n"
    "            self._model_picker_state.pop(chat_id, None)\n"
    "            await query.edit_message_text(\n",
    "        elif data == \"mx\":\n"
    "            # --- Cancel ---\n"
    "            self._model_picker_state.pop(state_key, None)\n"
    "            self._model_picker_state.pop(chat_id, None)\n"
    "            await query.edit_message_text(\n",
)

TARGET.write_text(text)
print(f"Patched Telegram model picker state keys in {TARGET}")
