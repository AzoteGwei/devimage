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

/usr/bin/sshd -e

cd /coding

readonly tmux=(/usr/bin/sudo --user=user --set-home /usr/bin/tmux)

if ! "${tmux[@]}" has-session -t user 2>/dev/null; then
    "${tmux[@]}" new-session -d -s user -c /coding
fi

# Keep PID 1 independent from SSH and console clients. Interactive clients
# attach through fish, while the entrypoint only owns the server lifecycle.
exec "${tmux[@]}" wait-for container-stop
