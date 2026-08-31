ARG BASE_IMAGE=azotegwei/devimage:base
FROM ${BASE_IMAGE}

ARG GEO_MIRROR
ARG ARCHLINUXCN_SERVER
ARG NPM_MIRROR

RUN if [ -n "${GEO_MIRROR:-}" ] || [ -n "${ARCHLINUXCN_SERVER:-}" ] || [ -n "${NPM_MIRROR:-}" ]; then \
        GEO_MIRROR="${GEO_MIRROR:-US}" \
        ARCHLINUXCN_SERVER="${ARCHLINUXCN_SERVER:-https://repo.archlinuxcn.org/\$arch}" \
        NPM_MIRROR="${NPM_MIRROR:-https://registry.npmjs.org/}" \
        /usr/local/bin/devimage-configure-mirrors; \
    fi

RUN pacman -S --noconfirm --needed \
        python python-uv \
        qemu-emulators-full qemu-base gcc clang lld lldb gdb libc++ polly distcc \
        splint tcc sdcc musl binutils fasm nasm yasm make mtools meson ninja \
        rust cargo zig go base-devel \
    && pacman -Scc --noconfirm
