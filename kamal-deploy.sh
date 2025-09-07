#!/bin/bash
set -e

# -------------  defaults  -------------
SERVICE=""
ACCESSORY_MODE=""
TARGET=""
CONFIG_FILE="config/deploy.yml"
DOCKERFILE="./Dockerfile"
BUILD_CONTEXT=".."
# --------------------------------------

usage() {
  cat <<EOF
Usage: $0 [OPTIONS] <service-name>

Deploy a service using Docker and Kamal.

ARGUMENTS:
  <service-name>  Name of the service to deploy (required)

OPTIONS:
  -a, --accessory           Enable accessory mode (skips Kamal deploy)
  -t, --target   <stage>    Specify the target stage of the Dockerfile
  -f, --dockerfile <path>   Dockerfile to use (default: ./Dockerfile)
  -C, --build-context <dir> Build-context directory (default: ..)
  -c, --config   <path>     Kamal config file (default: config/deploy.yml)
  -h, --help                Show this help message and exit

EXAMPLES:
  $0 my-service
  $0 -f services/api/Dockerfile -C . my-service
  $0 -a -t production -C .. my-service
EOF
}

# ----------  argument parser  ----------
while [[ $# -gt 0 ]]; do
  case $1 in
    -a|--accessory) ACCESSORY_MODE="accessory"; shift ;;
    -t|--target)
      [[ -n "$2" && "$2" != -* ]] && { TARGET="$2"; shift 2; } ||
        { echo "Error: --target requires a value" >&2; exit 1; } ;;
    -f|--dockerfile)
      [[ -n "$2" && "$2" != -* ]] && { DOCKERFILE="$2"; shift 2; } ||
        { echo "Error: --dockerfile requires a path" >&2; exit 1; } ;;
    -C|--build-context)
      [[ -n "$2" && "$2" != -* ]] && { BUILD_CONTEXT="$2"; shift 2; } ||
        { echo "Error: --build-context requires a directory" >&2; exit 1; } ;;
    -c|--config)
      [[ -n "$2" && "$2" != -* ]] && { CONFIG_FILE="$2"; shift 2; } ||
        { echo "Error: --config requires a path" >&2; exit 1; } ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "Unknown option $1" >&2; exit 1 ;;
    *)
      [[ -z "$SERVICE" ]] && SERVICE="$1" ||
        { echo "Only one service name allowed" >&2; exit 1; }
      shift
      ;;
  esac
done

[[ -z "$SERVICE" ]] && { echo "Service name required" >&2; exit 1; }

# -------------  git check  -------------
if [[ -n "$(git status --porcelain)" ]]; then
  echo "Git checkout is not clean, aborting..." >&2
  git status --porcelain >&2
  exit 1
fi
COMMIT_ID=$(git rev-parse HEAD)
VERSION="${SERVICE}-${COMMIT_ID}"
# ---------------------------------------

# -------------  docker build  ----------
TARGET_ARG=()
[[ -n "$TARGET" ]] && TARGET_ARG=(--target "$TARGET")

echo "Building and uploading image…"
docker buildx build \
  --output=type=registry \
  --platform linux/amd64 \
  -t oguz211/r1:"$VERSION" \
  -t oguz211/r1:"${SERVICE}-latest" \
  --label service="$SERVICE" \
  --file "$DOCKERFILE" \
  "${TARGET_ARG[@]}" \
  "$BUILD_CONTEXT"
# ---------------------------------------

# -------------  kamal deploy  ----------
if [[ "$ACCESSORY_MODE" == "accessory" ]]; then
  echo "Accessory mode – skipping Kamal deploy"
else
  kamal deploy --skip-push -v --version="$VERSION" --config-file="$CONFIG_FILE"
fi
# ---------------------------------------