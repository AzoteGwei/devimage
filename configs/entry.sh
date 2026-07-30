#!/usr/bin/env bash
set -euo pipefail

readonly sshd_runtime_dir=/run/sshd
readonly root_runtime_dir=/run/user/0
readonly user_runtime_dir="/run/user/$(id -u user)"

mkdir -p "${sshd_runtime_dir}"
chmod 0755 "${sshd_runtime_dir}"
install --directory --owner=root --group=root --mode=0700 "${root_runtime_dir}"
install --directory --owner=user --group=user --mode=0700 "${user_runtime_dir}"

/usr/local/bin/devimage-chezmoi --all

# Refuse to start with an invalid configuration instead of leaving the
# container running without a reachable SSH service.
/usr/bin/sshd -t

cd /coding

readonly tmux=(/usr/bin/sudo --user=user --set-home /usr/bin/tmux)

if ! "${tmux[@]}" has-session -t user 2>/dev/null; then
    "${tmux[@]}" new-session -d -s user -c /coding
fi

sshd_pid=

shutdown() {
    trap - TERM INT

    if [[ -n ${sshd_pid} ]]; then
        kill -TERM "${sshd_pid}" 2>/dev/null || true
    fi
    "${tmux[@]}" kill-server 2>/dev/null || true

    if [[ -n ${sshd_pid} ]]; then
        wait "${sshd_pid}" 2>/dev/null || true
    fi
    exit 0
}

trap shutdown TERM INT

# Keep sshd attached to PID 1 so container stop signals can be forwarded and
# the daemon can be reaped. Interactive clients remain independent in tmux.
/usr/bin/sshd -D -e &
sshd_pid=$!

if wait "${sshd_pid}"; then
    sshd_status=0
else
    sshd_status=$?
fi

"${tmux[@]}" kill-server 2>/dev/null || true
exit "${sshd_status}"
