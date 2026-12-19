#!/usr/bin/env python3
"""Línea de estado de Claude Code que guarda los límites del plan para ClaudeUsage.

Claude Code envía por stdin un JSON con `rate_limits` (solo Pro/Max y tras la
primera respuesta de la sesión). Lo guardamos en limits.json y mostramos un
resumen corto en la línea de estado.
"""
import json
import os
import sys
import time

DIR = os.path.expanduser("~/Library/Application Support/ClaudeUsage")
LIMITS = os.path.join(DIR, "limits.json")


def main():
    try:
        data = json.load(sys.stdin)
    except Exception:
        data = {}

    rl = data.get("rate_limits") if isinstance(data, dict) else None
    rl = rl if isinstance(rl, dict) else {}
    windows = {}
    for key in ("five_hour", "seven_day"):
        w = rl.get(key)
        if isinstance(w, dict) and isinstance(w.get("used_percentage"), (int, float)):
            windows[key] = {
                "used_percentage": w.get("used_percentage"),
                "resets_at": w.get("resets_at"),
            }

    if windows:
        os.makedirs(DIR, exist_ok=True)
        out = dict(windows, updated=int(time.time()))
        tmp = LIMITS + ".tmp"
        with open(tmp, "w") as f:
            json.dump(out, f)
        os.replace(tmp, LIMITS)

    # Resumen para la línea de estado de Claude Code.
    fh = windows.get("five_hour", {}).get("used_percentage")
    sd = windows.get("seven_day", {}).get("used_percentage")
    parts = []
    if fh is not None:
        parts.append(f"5h {fh:.0f}%")
    if sd is not None:
        parts.append(f"7d {sd:.0f}%")
    print("Claude " + " · ".join(parts) if parts else "Claude")


if __name__ == "__main__":
    main()
