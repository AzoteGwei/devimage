#!/usr/bin/env bash
set -euo pipefail

engine=${CONTAINER_ENGINE:-}
root_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
image_prefix=${IMAGE_PREFIX:-devimage}
target=${1:-all}

if [[ -z $engine ]]; then
    if command -v podman >/dev/null 2>&1; then engine=podman
    elif command -v docker >/dev/null 2>&1; then engine=docker
    else echo 'build.sh: podman or docker is required' >&2; exit 1; fi
fi

build() {
    local name=$1 file=$2 base=${3:-}
    local args=(-f "$root_dir/$file" -t "$image_prefix:$name")
    [[ -n $base ]] && args+=(--build-arg "BASE_IMAGE=$image_prefix:$base")
    for variable in GEO_MIRROR ARCHLINUXCN_SERVER NPM_MIRROR PASEO_VERSION; do
        if [[ -n ${!variable+x} ]]; then
            args+=(--build-arg "$variable=${!variable}")
        fi
    done
    "$engine" build "${args[@]}" "$root_dir"
}

case "$target" in
    base) build base Containerfile.base ;;
    base-zh) build base-zh Containerfile.base-zh base ;;
    python) build python Containerfile.python base ;;
    c) build c Containerfile.c base ;;
    systems) build systems Containerfile.systems base ;;
    full) build full Containerfile base ;;
    paseo-base) build paseo-base Containerfile.paseo-base base ;;
    paseo-base-zh) build paseo-base-zh Containerfile.paseo-base-zh paseo-base ;;
    paseo-full) build paseo-full Containerfile.paseo-full full ;;
    all)
        "$0" base && "$0" python && "$0" c && "$0" systems && "$0" full && \
            "$0" base-zh && "$0" paseo-base && "$0" paseo-base-zh && "$0" paseo-full
        ;;
    *) echo "usage: build.sh [all|base|base-zh|python|c|systems|full|paseo-base|paseo-base-zh|paseo-full]" >&2; exit 2 ;;
esac
