#!/usr/bin/env bash
set -euo pipefail

checkout=$1
shift
cd "$checkout"
export PYTHONPATH="$checkout/tools${PYTHONPATH:+:$PYTHONPATH}"

viewer_env=$checkout/mac/.venv
if [[ ! -x $viewer_env/bin/mjpython ]]; then
    python_bin=${XLEROBOT_MAC_PYTHON:-python3.12}
    command -v "$python_bin" >/dev/null 2>&1 || {
        printf 'Install Python 3.12 or set XLEROBOT_MAC_PYTHON to its executable.\n' >&2
        exit 1
    }
    "$python_bin" -m venv "$viewer_env"
    "$viewer_env/bin/python" -m pip install -r mac/requirements-viewer.txt
fi

# This viewer creates its own GLFW window. Unlike mujoco.viewer.launch(), it
# must run on Python's main thread, which mjpython does not provide on macOS.
exec "$viewer_env/bin/python" -m xlerobot_viewer "$@"
