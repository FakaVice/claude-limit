#!/usr/bin/env python3
"""Hook de Claude Code (Notification y PermissionRequest) para Claude Limit.

Anota el aviso (sesión y contexto) en events.jsonl para que la app lo muestre.
En PermissionRequest espera unos segundos por si pulsas "Denegar". Este script
SOLO puede denegar: nunca aprueba. En cualquier otro caso no imprime nada y
Claude muestra su diálogo de permiso de siempre.
"""
import glob
import json
import os
import re
import subprocess
import sys
import time
import uuid

DIR = os.path.expanduser("~/Library/Application Support/ClaudeUsage")
EVENTS = os.path.join(DIR, "events.jsonl")
DECISIONS = os.path.join(DIR, "decisions")
SESSIONS = os.path.expanduser("~/Library/Application Support/Claude/claude-code-sessions")
WAIT = 18  # segundos; el aviso dura menos


SECRETS = [
    re.compile(r"(sk-[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_\w{20,}|AKIA[0-9A-Z]{16})"),
    re.compile(r"(?i)(bearer\s+)[A-Za-z0-9._~+/=-]{8,}"),
    re.compile(r"(?i)((?:token|secret|password|passwd|api[_-]?key)[\w-]*\s*[=:]\s*)(\"[^\"]*\"|'[^']*'|\S+)"),
]


def redact(text):
    """Oculta lo que parezca una clave antes de guardarlo o mostrarlo."""
    text = SECRETS[0].sub("•••", str(text))
    for pattern in SECRETS[1:]:
        text = pattern.sub(r"\1•••", text)
    return text


def session_info(cli_id):
    """(id de la sesión en la app de Claude, título) a partir del id de Claude Code."""
    if cli_id:
        for path in glob.glob(os.path.join(SESSIONS, "**", "local_*.json"), recursive=True):
            try:
                with open(path) as f:
                    d = json.load(f)
            except Exception:
                continue
            if d.get("cliSessionId") == cli_id:
                return d.get("sessionId"), d.get("title")
    return None, None


def context(tool, tool_input):
    if not isinstance(tool_input, dict):
        return tool
    for key in ("command", "file_path", "url", "path", "query", "description"):
        if tool_input.get(key):
            return f"{tool}: {redact(' '.join(str(tool_input[key]).split()))}"[:300]
    return tool


def app_running():
    return subprocess.run(["/usr/bin/pgrep", "-x", "ClaudeLimit"], stdout=subprocess.DEVNULL).returncode == 0


def main():
    try:
        data = json.load(sys.stdin)
    except Exception:
        data = {}
    if not isinstance(data, dict):
        data = {}

    event = data.get("hook_event_name", "Notification")
    cwd = data.get("cwd") or os.getcwd()
    session, title = session_info(data.get("session_id"))
    request = uuid.uuid4().hex
    if event == "PermissionRequest":
        detail = context(data.get("tool_name", "herramienta"), data.get("tool_input"))
    else:
        detail = redact(data.get("message") or "Claude necesita tu atención")

    entry = {
        "ts": time.time(),
        "id": request,
        "event": event,
        "session": session,
        "title": title or os.path.basename(cwd.rstrip("/")) or "Claude",
        "message": detail,
    }
    os.makedirs(DECISIONS, exist_ok=True)
    fd = os.open(EVENTS, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
    with os.fdopen(fd, "a") as f:
        f.write(json.dumps(entry, ensure_ascii=False) + "\n")

    if event != "PermissionRequest" or not app_running():
        return
    answer = os.path.join(DECISIONS, request)
    end = time.time() + WAIT
    while time.time() < end:
        if os.path.exists(answer):
            with open(answer) as f:
                choice = f.read().strip()
            os.remove(answer)
            if choice == "deny":
                print(json.dumps({"hookSpecificOutput": {
                    "hookEventName": "PermissionRequest",
                    "decision": {"behavior": "deny", "message": "Denegado por el usuario desde el notch."},
                }}))
            return
        time.sleep(0.2)


if __name__ == "__main__":
    main()
