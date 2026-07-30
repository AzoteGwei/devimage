#!/usr/bin/env bash
set -euo pipefail

readonly sshd_runtime_dir=/run/sshd

mkdir -p "${sshd_runtime_dir}"
chmod 0755 "${sshd_runtime_dir}"

/usr/local/bin/devimage-chezmoi --all

# Refuse to start with an invalid configuration instead of leaving the
# container running without a reachable SSH service.
/usr/bin/sshd -t

/usr/bin/sshd -e

cd /coding

readonly tmux=(/usr/bin/sudo --user=user --set-home /usr/bin/tmux)

if ! "${tmux[@]}" has-session -t user 2>/dev/null; then
    "${tmux[@]}" new-session -d -s user -c /coding
fi

if [[ -t 0 && -t 1 ]]; then
    "${tmux[@]}" attach-session -t user || true
fi

# Keep PID 1 independent from any SSH or console tmux client. The wait ends
# only if the tmux server/session is explicitly terminated.
exec "${tmux[@]}" wait-for container-stop
