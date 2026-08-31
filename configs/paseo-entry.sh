#!/usr/bin/env bash
set -euo pipefail

readonly server_entry_file=/etc/paseo-server-entry
if [[ ! -s $server_entry_file ]]; then
    echo "paseo-entry: missing paseo server entrypoint" >&2
    exit 1
fi

/entry.sh &
devimage_pid=$!

server_entry=$(<"$server_entry_file")
sudo --user=user --set-home env HOME=/home/user \
    PASEO_HOME="${PASEO_HOME:-/home/user/.paseo}" \
    PASEO_LISTEN="${PASEO_LISTEN:-0.0.0.0:6767}" \
    PASEO_WEB_UI_ENABLED="${PASEO_WEB_UI_ENABLED:-true}" \
    PASEO_LOG_FORMAT="${PASEO_LOG_FORMAT:-json}" \
    PASEO_LOG_LEVEL="${PASEO_LOG_LEVEL:-info}" \
    CLAUDE_CONFIG_DIR="${CLAUDE_CONFIG_DIR:-/home/user/.claude}" \
    CODEX_HOME="${CODEX_HOME:-/home/user/.codex}" \
    XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-/home/user/.config}" \
    XDG_DATA_HOME="${XDG_DATA_HOME:-/home/user/.local/share}" \
    XDG_STATE_HOME="${XDG_STATE_HOME:-/home/user/.local/state}" \
    XDG_CACHE_HOME="${XDG_CACHE_HOME:-/home/user/.cache}" \
    ONNXRUNTIME_NODE_INSTALL="${ONNXRUNTIME_NODE_INSTALL:-skip}" \
    node "$server_entry" &
paseo_pid=$!

shutdown() {
    trap - TERM INT
    kill -TERM "$devimage_pid" "$paseo_pid" 2>/dev/null || true
    wait "$devimage_pid" 2>/dev/null || true
    wait "$paseo_pid" 2>/dev/null || true
    exit 0
}
trap shutdown TERM INT

while kill -0 "$devimage_pid" 2>/dev/null && kill -0 "$paseo_pid" 2>/dev/null; do
    sleep 1
done

if ! kill -0 "$devimage_pid" 2>/dev/null; then
    kill -TERM "$paseo_pid" 2>/dev/null || true
else
    kill -TERM "$devimage_pid" 2>/dev/null || true
fi
wait "$devimage_pid" 2>/dev/null || devimage_status=$?
wait "$paseo_pid" 2>/dev/null || paseo_status=$?
exit "${devimage_status:-${paseo_status:-0}}"
