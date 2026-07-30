function logout --description 'Detach from tmux without terminating the session'
    if set -q TMUX
        command /usr/bin/tmux detach-client
    else
        exit
    end
end

if status is-interactive
    if test -d /coding
        cd /coding
    end

    if test (id -un) = user && not set -q TMUX
        exec /usr/bin/tmux new-session -A -s user -c /coding
    end
end
