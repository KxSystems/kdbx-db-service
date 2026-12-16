#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
IMAGE=${ANALYTIC_IMAGE:-q-rte:local}
MODE=${1:-docker}
PROFILE=${MINIKUBE_PROFILE:-db-service-refarch}
VERSION=${RT_QPK_VERSION:-1.18.1}
URL=${RT_QPK_URL:-https://portal.dl.kx.com/assets/raw/rt}

case "$MODE" in
  docker|minikube|push) ;;
  *) echo "Usage: $0 [docker|minikube|push]" >&2; exit 2 ;;
esac
command -v docker >/dev/null
if [ "$MODE" = minikube ]; then command -v minikube >/dev/null; fi
if [ "$MODE" = push ] && [[ "$IMAGE" != */* ]]; then
  echo "Set ANALYTIC_IMAGE to a registry-qualified image name for push mode." >&2
  exit 1
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/q-rte-image.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/context/rt"
if [ -n "${RT_QPK_DIR:-}" ]; then
  rt_dir=$RT_QPK_DIR
else
  command -v curl >/dev/null
  command -v unzip >/dev/null
  echo "Downloading rt.qpk $VERSION"
  curl -fSL --retry 3 "$URL/$VERSION/rt.$VERSION.qpk" -o "$work/rt.qpk"
  unzip -q "$work/rt.qpk" -d "$work/unpacked"
  rt_dir="$work/unpacked/rt"
  if [ -f "$work/unpacked/startq.q" ]; then rt_dir="$work/unpacked"; fi
fi
if [ ! -f "$rt_dir/startq.q" ]; then
  echo "The RT package directory must contain startq.q: $rt_dir" >&2
  exit 1
fi
cp -R "$rt_dir/." "$work/context/rt/"
docker build --build-arg "KDBX_BASE_IMAGE=${KDBX_BASE_IMAGE:-portal.dl.kx.com/kxi-kdbx-base:1.19.3}" \
  -t "$IMAGE" -f "$ROOT/Dockerfile" "$work/context"

case "$MODE" in
  minikube)
    echo "Loading $IMAGE into Minikube profile '$PROFILE'"
    minikube -p "$PROFILE" image load --daemon "$IMAGE"
    normalized=$IMAGE
    if [[ "$IMAGE" != */* ]]; then normalized="docker.io/library/$IMAGE"; fi
    images=$(minikube -p "$PROFILE" image ls)
    if ! grep -Fqx "$IMAGE" <<<"$images" && ! grep -Fqx "$normalized" <<<"$images"; then
      echo "Image not found in Minikube after loading: $IMAGE" >&2
      exit 1
    fi
    ;;
  push) docker push "$IMAGE" ;;
esac
echo "Runtime image ready: $IMAGE"
