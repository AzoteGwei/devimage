#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "usage: customize.sh ROOTFS" >&2
    exit 2
fi

if (( EUID != 0 )); then
    echo "customize.sh: must run as root during the image build" >&2
    exit 1
fi

readonly source_rootfs=$1

if [[ ! -d $source_rootfs ]]; then
    echo "customize.sh: rootfs directory does not exist: $source_rootfs" >&2
    exit 1
fi

if [[ -z $(find "$source_rootfs" -mindepth 1 \( -type f -o -type l \) -print -quit) ]]; then
    echo "customize.sh: rootfs contains no files: $source_rootfs" >&2
    exit 1
fi

# Overlay the requested files in this RUN so the customized image gains only
# one filesystem layer. The build context itself is mounted read-only.
cp -a -- "$source_rootfs/." /

shopt -s nullglob
host_keys=(/etc/ssh/ssh_host_*_key)
if (( ${#host_keys[@]} > 0 )); then
    chown root:root -- "${host_keys[@]}"
    chmod 0600 -- "${host_keys[@]}"

    for key in "${host_keys[@]}"; do
        /usr/bin/ssh-keygen -y -P '' -f "$key" > /dev/null
    done
fi

chown root:root /etc/ssh/sshd_config
chmod 0644 /etc/ssh/sshd_config
/usr/bin/sshd -t
