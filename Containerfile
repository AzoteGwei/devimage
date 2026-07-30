ARG BASE_IMAGE=archlinux:latest
ARG GEO_MIRROR=CN
ARG ARCHLINUXCN_SERVER=https://mirrors.ustc.edu.cn/archlinuxcn/\$arch
FROM ${BASE_IMAGE}

ARG GEO_MIRROR
ARG ARCHLINUXCN_SERVER

COPY --chown=root:root configs/ /tmp/image-configs/

RUN curl -fsSL "https://archlinux.org/mirrorlist/?country=$GEO_MIRROR&protocol=https&use_mirror_status=on" | sed -e 's/^#Server/Server/' -e '/^#/d' | tee /etc/pacman.d/mirrorlist && \
    printf '\n[archlinuxcn]\nServer = %s\n' "$ARCHLINUXCN_SERVER" | tee -a /etc/pacman.conf && \
    pacman-key --init && \
    pacman-key --populate archlinux && \
    pacman -Syyuu --noconfirm && \
    pacman -S --noconfirm --needed archlinuxcn-keyring && \
    pacman -S --noconfirm --needed openssh qemu-emulators-full qemu-base \
                          bash fish gcc clang lld lldb gdb libc++ polly zig distcc \
                          splint tcc sdcc git musl binutils fasm nasm yasm make sudo \
                          meson ninja zig python opencode python-uv nodejs pnpm yarn  \
                          base-devel yay tmux chezmoi openai-codex nano vim less kitty-terminfo && \
    useradd --uid 1000 --user-group --create-home --shell /usr/bin/fish user && \
    passwd --delete user && \
    passwd --delete root && \
    printf 'user ALL=(ALL:ALL) NOPASSWD: ALL\n' > /etc/sudoers.d/user && \
    chmod 0440 /etc/sudoers.d/user && \
    sudo --preserve-env=http_proxy,https_proxy --user=user yay -S --noconfirm --needed crush-bin && \
    chsh --shell /usr/bin/fish root && \
    install --directory --owner=root --group=root --mode=0755 /etc/ssh /etc/pam.d && \
    install --owner=root --group=root --mode=0755 /tmp/image-configs/entry.sh /entry.sh && \
    install --owner=root --group=root --mode=0755 /tmp/image-configs/usr/local/bin/devimage-chezmoi /usr/local/bin/devimage-chezmoi && \
    install --owner=root --group=root --mode=0755 /tmp/image-configs/usr/local/bin/ssh_public /usr/local/bin/ssh_public && \
    install --owner=root --group=root --mode=0755 /tmp/image-configs/usr/local/bin/tmux_prefix /usr/local/bin/tmux_prefix && \
    install --owner=root --group=root --mode=0644 /tmp/image-configs/etc/ssh/sshd_config /etc/ssh/sshd_config && \
    install --owner=root --group=root --mode=0755 /tmp/image-configs/etc/ssh/sshrc /etc/ssh/sshrc && \
    install --owner=root --group=root --mode=0644 /tmp/image-configs/etc/pam.d/sshd /etc/pam.d/sshd && \
    install --owner=root --group=root --mode=0644 /tmp/image-configs/etc/pam.d/chsh /etc/pam.d/chsh && \
    install --owner=root --group=root --mode=0644 /tmp/image-configs/etc/fish/conf.d/coding.fish /etc/fish/conf.d/coding.fish && \
    install --owner=root --group=root --mode=0644 /tmp/image-configs/etc/tmux.conf /etc/tmux.conf && \
    install --owner=root --group=root --mode=0600 /tmp/image-configs/etc/ssh/ssh_host_ed25519_key /etc/ssh/ssh_host_ed25519_key && \
    install --owner=root --group=root --mode=0600 /tmp/image-configs/etc/ssh/ssh_host_rsa_key /etc/ssh/ssh_host_rsa_key && \
    install --directory --owner=user --group=user --mode=0755 /coding && \
    rm -rf /tmp/image-configs

EXPOSE 16022

WORKDIR /coding
VOLUME [ "/coding" ]
ENTRYPOINT ["/entry.sh"]
