function logout --description 'Detach from tmux without terminating the session'
    if set -q TMUX
        command /usr/bin/tmux detach-client
    else
        exit
    end
end

# sshd refreshes this stable symlink on every agent-forwarded login. Keeping
# the path stable lets long-running tmux panes use the newest SSH connection.
set -l devimage_ssh_agent_socket /run/user/(id -u)/devimage-ssh-agent.sock
if test -S "$devimage_ssh_agent_socket"
    set -gx SSH_AUTH_SOCK "$devimage_ssh_agent_socket"
else
    set -e SSH_AUTH_SOCK
end
set -e devimage_ssh_agent_socket

if status is-interactive
    if test -d /coding
        cd /coding
    end

    if test (id -un) = user && not set -q TMUX
        exec /usr/bin/tmux new-session -A -s user -c /coding
    end
end
