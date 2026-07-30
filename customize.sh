#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "usage: customize.sh CUSTOMIZE_DIR" >&2
    exit 2
fi

if (( EUID != 0 )); then
    echo "customize.sh: must run as root during the image build" >&2
    exit 1
fi

if [[ ! -e /run/.containerenv && ! -e /.dockerenv ]]; then
    echo "customize.sh: the current environment does not appear to be a container; refusing to modify the host" >&2
    exit 1
fi

readonly source_customize=$1

# BEGIN CUSTOMIZE SETTINGS
# Prefix format: <prefix><r|u><four-digit mode><real filename>.
readonly permission_prefix=__P
# List absolute paths from the base image that this customization must remove.
readonly delete_paths=()
# END CUSTOMIZE SETTINGS

# BEGIN CUSTOMIZE COMMANDS
# Add deterministic image customization commands here. They run after the
# file overlay, filename permissions, and delete_paths have been applied.
run_custom_commands() {
    :
}
# END CUSTOMIZE COMMANDS

if [[ ! -d $source_customize ]]; then
    echo "customize.sh: customize directory does not exist: $source_customize" >&2
    exit 1
fi

if [[ ! $permission_prefix =~ ^[[:alnum:]_.-]+$ ]]; then
    echo "customize.sh: permission_prefix may only contain letters, digits, dot, underscore, and hyphen" >&2
    exit 1
fi

if [[ -z $(find "$source_customize" -mindepth 1 \( -type f -o -type l \) -print -quit) ]]; then
    echo "customize.sh: customize directory contains no files: $source_customize" >&2
    exit 1
fi

# Report additions and replacements before copying. Permission markers are
# resolved to their final filenames so the output describes the resulting
# image rather than the temporary marker path.
while IFS= read -r -d '' source; do
    relative=${source#"$source_customize"/}
    source_name=${source##*/}
    target_relative=$relative

    if [[ -f $source && $source_name == "$permission_prefix"* ]]; then
        marker_spec=${source_name#"$permission_prefix"}
        if [[ ! $marker_spec =~ ^([ru])([0-7]{4})(.+)$ ]]; then
            echo "customize.sh: invalid permission marker: $source_name" >&2
            exit 1
        fi
        target_name=${BASH_REMATCH[3]}
        if [[ $relative == */* ]]; then
            target_relative=${relative%/*}/$target_name
        else
            target_relative=$target_name
        fi
    fi

    target=/$target_relative
    if [[ -e $target || -L $target ]]; then
        printf 'customize.sh: overwrite: %s\n' "$target"
    else
        printf 'customize.sh: add: %s\n' "$target"
    fi
done < <(find "$source_customize" -mindepth 1 \( -type f -o -type l \) -print0)

# Overlay the requested files in this RUN so the customized image gains only
# one filesystem layer. The build context itself is mounted read-only.
cp -a -- "$source_customize/." /

# A marked file is installed under its real name with the requested ownership
# and mode. With the default prefix, __Pr0644motd becomes root:root mode 0644.
while IFS= read -r -d '' marker; do
    marker_name=${marker##*/}
    marker_spec=${marker_name#"$permission_prefix"}
    if [[ $marker_spec =~ ^([ru])([0-7]{4})(.+)$ ]]; then
        owner_code=${BASH_REMATCH[1]}
        mode=${BASH_REMATCH[2]}
        target_name=${BASH_REMATCH[3]}
        relative=${marker#"$source_customize"/}
        if [[ $relative == */* ]]; then
            target_relative=${relative%/*}/$target_name
        else
            target_relative=$target_name
        fi
        target=/${target_relative}
        mkdir -p -- "${target%/*}"
        mv -T -- "/${relative}" "$target"
        if [[ $owner_code == r ]]; then
            chown root:root -- "$target"
            owner=root:root
        else
            chown user:user -- "$target"
            owner=user:user
        fi
        chmod "$mode" -- "$target"
        printf 'customize.sh: permissions: %s -> %s %s\n' "$target" "$owner" "$mode"
    else
        echo "customize.sh: invalid permission marker: $marker_name" >&2
        exit 1
    fi
done < <(find "$source_customize" -type f -name "${permission_prefix}*" -print0)

for path in "${delete_paths[@]}"; do
    if [[ $path != /* || $path == / ]]; then
        echo "customize.sh: delete path must be an absolute non-root path: $path" >&2
        exit 1
    fi
    if [[ -d $path && ! -L $path ]]; then
        printf 'customize.sh: remove directory: %s\n' "$path"
    elif [[ -e $path || -L $path ]]; then
        printf 'customize.sh: remove file: %s\n' "$path"
    else
        printf 'customize.sh: remove skipped (not found): %s\n' "$path"
    fi
    rm -rf -- "$path"
done

run_custom_commands

shopt -s nullglob
host_keys=(/etc/ssh/ssh_host_*_key)
if (( ${#host_keys[@]} > 0 )); then
    chown root:root -- "${host_keys[@]}"
    chmod 0600 -- "${host_keys[@]}"

    for key in "${host_keys[@]}"; do
        printf 'customize.sh: permissions: %s -> root:root 0600\n' "$key"
        /usr/bin/ssh-keygen -y -P '' -f "$key" > /dev/null
    done
fi

chown root:root /etc/ssh/sshd_config
chmod 0644 /etc/ssh/sshd_config
printf 'customize.sh: permissions: /etc/ssh/sshd_config -> root:root 0644\n'
/usr/bin/sshd -t
