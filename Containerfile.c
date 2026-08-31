ARG BASE_IMAGE=azotegwei/devimage:base
FROM ${BASE_IMAGE}
RUN pacman -S --noconfirm --needed \
        gcc clang lld lldb gdb libc++ polly distcc \
        splint tcc sdcc musl binutils fasm nasm yasm make mtools \
        meson ninja qemu-emulators-full qemu-base base-devel \
    && pacman -Scc --noconfirm
