#!/bin/sh
# installed by herdr
# managed by herdr; reinstalling or updating the integration overwrites this file.
# add custom hooks beside this file instead of editing it.
# HERDR_INTEGRATION_ID=kiro
# HERDR_INTEGRATION_VERSION=1

set -eu

[ "${HERDR_ENV:-}" = "1" ] || exit 0
[ -n "${HERDR_SOCKET_PATH:-}" ] || exit 0
[ -n "${HERDR_PANE_ID:-}" ] || exit 0
command -v python3 >/dev/null 2>&1 || exit 0

python3 - <<'PY'
import json
import os
import random
import socket
import time
from pathlib import Path

source = "herdr:kiro"
pane_id = os.environ.get("HERDR_PANE_ID")
socket_path = os.environ.get("HERDR_SOCKET_PATH")

if not pane_id or not socket_path:
    raise SystemExit(0)

# Locate the kiro sessions directory
kiro_home = os.environ.get("KIRO_HOME") or os.path.join(Path.home(), ".kiro")
sessions_dir = os.path.join(kiro_home, "sessions")
if not os.path.isdir(sessions_dir):
    raise SystemExit(0)

# Find the most recently modified session.json across all workspace hashes
latest_session_id = None
latest_mtime = 0

for workspace_hash in os.listdir(sessions_dir):
    workspace_dir = os.path.join(sessions_dir, workspace_hash)
    if not os.path.isdir(workspace_dir):
        continue
    for session_name in os.listdir(workspace_dir):
        session_file = os.path.join(workspace_dir, session_name, "session.json")
        if not os.path.isfile(session_file):
            continue
        try:
            mtime = os.path.getmtime(session_file)
            if mtime > latest_mtime:
                latest_mtime = mtime
                with open(session_file, encoding="utf-8") as f:
                    data = json.load(f)
                sid = data.get("id")
                if isinstance(sid, str) and sid:
                    latest_session_id = sid
        except Exception:
            continue

if not latest_session_id:
    raise SystemExit(0)

request = {
    "id": f"{source}:{int(time.time() * 1000)}:{random.randrange(1_000_000):06d}",
    "method": "pane.report_agent_session",
    "params": {
        "pane_id": pane_id,
        "source": source,
        "agent": "kiro",
        "agent_session_id": latest_session_id,
        "seq": time.time_ns(),
    },
}

try:
    client = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    client.settimeout(0.5)
    client.connect(socket_path)
    client.sendall((json.dumps(request) + "\n").encode("utf-8"))
    try:
        client.recv(4096)
    except Exception:
        pass
    client.close()
except Exception:
    pass
PY
