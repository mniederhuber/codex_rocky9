#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="$SCRIPT_DIR/session.conf"
[[ -r "$CONFIG_FILE" ]] || { echo "Cannot read config: $CONFIG_FILE" >&2; exit 1; }

MODULES=()
SOFTWARE_DIRS=()
DATA_DIRS=()
R_USER_LIBRARY=""
PYTHON_USER_BASE=""
PYTHON_VENV=""
API_KEY_VARIABLE=""
PROJECT_READ_ONLY=true
# Config is trusted Bash code. Container and project paths must be absolute.
source "$CONFIG_FILE"
: "${CONTAINER:?Set CONTAINER in session.conf}"
: "${PROJECT:?Set PROJECT in session.conf}"
case "$PROJECT_READ_ONLY" in
    true) project_bind_mode=ro ;;
    false) project_bind_mode=rw ;;
    *) echo "PROJECT_READ_ONLY must be true or false." >&2; exit 1 ;;
esac
[[ "$CONTAINER" == /* ]] || { echo "CONTAINER must be an absolute path." >&2; exit 1; }
[[ "$PROJECT" == /* ]] || { echo "PROJECT must be an absolute path." >&2; exit 1; }
[[ -f "$CONTAINER" ]] || { echo "Missing image: $CONTAINER" >&2; exit 1; }
[[ -d "$PROJECT" ]] || { echo "Missing project: $PROJECT" >&2; exit 1; }

if [[ -n "$PYTHON_USER_BASE" && -n "$PYTHON_VENV" ]]; then
    echo "Choose PYTHON_USER_BASE or PYTHON_VENV, not both." >&2
    exit 1
fi
for folder in "${SOFTWARE_DIRS[@]}" "${DATA_DIRS[@]}" "$R_USER_LIBRARY" "$PYTHON_USER_BASE" "$PYTHON_VENV"; do
    [[ -n "$folder" ]] || continue
    [[ "$folder" == /* && -d "$folder" ]] || {
        echo "Bind folder must exist and use an absolute path: $folder" >&2
        exit 1
    }
done

module load apptainer
for module_name in "${MODULES[@]}"; do
    module load "$module_name"
done

mkdir -p "$PROJECT/.codex" "$PROJECT/codex-work"

# Copy settings only on first setup, preserving later project changes.
if [[ ! -f "$PROJECT/.codex/config.toml" ]]; then
    cp "$HOME/.codex/config.toml" "$PROJECT/.codex/config.toml"
fi

cd "$PROJECT"

export APPTAINERENV_CODEX_HOME="/codex-config"
export APPTAINERENV_PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH}"
export APPTAINERENV_LD_LIBRARY_PATH="${LD_LIBRARY_PATH:-}"
if [[ -n "$API_KEY_VARIABLE" ]]; then
    [[ -n "${!API_KEY_VARIABLE:-}" ]] || {
        echo "Export $API_KEY_VARIABLE before launching." >&2; exit 1;
    }
    export "APPTAINERENV_${API_KEY_VARIABLE}=${!API_KEY_VARIABLE}"
fi

bind_args=(
    --bind "$PROJECT:/workspace:$project_bind_mode"
    --bind "$PROJECT/codex-work:/workspace/codex-work:rw"
    --bind "$PROJECT/.codex:/codex-config"
)
for software_dir in "${SOFTWARE_DIRS[@]}"; do
    bind_args+=(--bind "$software_dir:$software_dir:ro")
done
for data_dir in "${DATA_DIRS[@]}"; do
    bind_args+=(--bind "$data_dir:$data_dir:ro")
done

if [[ -n "$R_USER_LIBRARY" ]]; then
    bind_args+=(--bind "$R_USER_LIBRARY:/user-libs/R:ro")
    export APPTAINERENV_R_LIBS_USER="/user-libs/R"
fi

if [[ -n "$PYTHON_USER_BASE" ]]; then
    bind_args+=(--bind "$PYTHON_USER_BASE:$PYTHON_USER_BASE:ro")
    export APPTAINERENV_PYTHONUSERBASE="$PYTHON_USER_BASE"
    export APPTAINERENV_PATH="${PYTHON_USER_BASE}/bin:${APPTAINERENV_PATH}"
fi

if [[ -n "$PYTHON_VENV" ]]; then
    # Preserve the original path for scripts and executable links.
    bind_args+=(--bind "$PYTHON_VENV:$PYTHON_VENV:ro")
    export APPTAINERENV_VIRTUAL_ENV="$PYTHON_VENV"
    export APPTAINERENV_PATH="${PYTHON_VENV}/bin:${APPTAINERENV_PATH}"
fi

# --containall gives this invocation private, ephemeral /tmp and /var/tmp
# and a minimal /dev. Explicit project/software/data binds still apply.
# also isolates processes, --cleanenv removes all host environment variables.
apptainer exec \
    --containall\
    --cleanenv \
    --no-home \
    --no-mount cwd \
    "${bind_args[@]}" \
    --pwd /workspace \
    "$CONTAINER" \
    codex --no-daemon
