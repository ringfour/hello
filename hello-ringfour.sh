#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
STATE_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/hello-ringfour
CACHE_DIR=${XDG_CACHE_HOME:-$HOME/.cache}/hello-ringfour
STATE_FILE=$STATE_DIR/selection.env
CHECKOUT=$CACHE_DIR/xlerobotros
AGENT_CHECKOUT=$CACHE_DIR/ringfour-agent
DAEMON_CHECKOUT=$CACHE_DIR/ringfour-platform
PROJECT=hello-ringfour
LOCK_DIR=$STATE_DIR/setup.lock
HOST_OS=$(uname -s)

say() { printf '%s\n' "$*"; }
fail() { printf 'hello-ringfour: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || fail "Missing $1. Install it, then run ./hello-ringfour.sh doctor."; }

load_pins() {
    # These files ship with the launcher or belong to this user; never fetch
    # shell configuration from the network.
    # shellcheck source=versions.env
    source "$ROOT/versions.env"
    if [[ -f $STATE_DIR/versions.override.env ]]; then
        # shellcheck source=/dev/null
        source "$STATE_DIR/versions.override.env"
    fi
    HELLO_RINGFOUR_ROBOT_IMAGE=$XLEROBOT_IMAGE
    HELLO_RINGFOUR_PROFILE=$ROOT/robots/xlerobot/agent-profile.yaml
    HELLO_RINGFOUR_PROFILE_REVISION=$(git hash-object -- "$HELLO_RINGFOUR_PROFILE")
    HELLO_RINGFOUR_NETWORK=${PROJECT}_robot
    export HELLO_RINGFOUR_ROBOT_IMAGE HELLO_RINGFOUR_PROFILE HELLO_RINGFOUR_NETWORK
    export HELLO_RINGFOUR_PROFILE_REVISION
    export RINGFOUR_AGENT_IMAGE RINGFOUR_DAEMON_IMAGE
}

load_selection() {
    [[ -f $STATE_FILE ]] || fail "No saved setup. Run ./hello-ringfour.sh setup first."
    # shellcheck source=/dev/null
    source "$STATE_FILE"
    [[ ${ROBOT:-} == xlerobot && ${MODE:-} == simulation ]] || fail "Saved selection is unsupported. Run ./hello-ringfour.sh setup."
}

socket_group() {
    local context endpoint client_socket
    context=$(docker context show)
    endpoint=$(docker context inspect --format '{{.Endpoints.docker.Host}}' "$context")
    client_socket=${DOCKER_HOST:-$endpoint}
    [[ $client_socket == unix://* ]] || fail "Select a local Unix Docker context."
    client_socket=${client_socket#unix://}
    [[ -S $client_socket ]] ||
        fail "Docker socket $client_socket is missing for context $context. If using Lighter, run lighter start."
    if [[ $HOST_OS == Darwin && $context == lighter && $client_socket == "$HOME/.lighter/docker.sock" ]]; then
        # Lighter's Mac socket is a client endpoint. Containers mount the guest
        # socket, owned by root:docker (GID 101 in Lighter's Alpine guest).
        HELLO_RINGFOUR_ENGINE_SOCKET=/var/run/docker.sock
        HELLO_RINGFOUR_ENGINE_GID=101
    elif [[ $HOST_OS == Darwin ]]; then
        # Docker Desktop presents this bind mount as a root:root proxy socket
        # inside Linux containers, regardless of the Mac socket's group.
        HELLO_RINGFOUR_ENGINE_SOCKET=$client_socket
        HELLO_RINGFOUR_ENGINE_GID=0
    else
        HELLO_RINGFOUR_ENGINE_SOCKET=$client_socket
        HELLO_RINGFOUR_ENGINE_GID=$(stat -c %g "$client_socket")
    fi
    export HELLO_RINGFOUR_ENGINE_SOCKET HELLO_RINGFOUR_ENGINE_GID
}

check_host() {
    need git
    need docker
    docker compose version >/dev/null 2>&1 || fail "Docker Compose v2 is required. Enable the Docker Compose plugin."
    docker info >/dev/null 2>&1 || fail "Docker Engine is unavailable. Start the selected local engine (for Lighter, run lighter start)."
    local endpoint
    endpoint=$(docker context inspect --format '{{.Endpoints.docker.Host}}' "$(docker context show)")
    [[ $endpoint == unix://* && ${DOCKER_HOST:-} != tcp://* && ${DOCKER_HOST:-} != ssh://* ]] ||
        fail "The current Docker context is remote ($endpoint). Select a local Docker Engine."
    if [[ $HOST_OS == Darwin ]]; then
        [[ $(uname -m) == arm64 ]] || fail "The Mac renderer currently requires Apple Silicon (arm64)."
        local compose_version major minor patch
        compose_version=$(docker compose version --short)
        compose_version=${compose_version#v}
        IFS=. read -r major minor patch <<< "$compose_version"
        [[ $major =~ ^[0-9]+$ && $minor =~ ^[0-9]+$ && $patch =~ ^[0-9]+$ ]] ||
            fail "Could not read the Docker Compose version. Update Docker Compose."
        (( major > 2 || (major == 2 && (minor > 24 || (minor == 24 && patch >= 4))) )) ||
            fail "Docker Compose 2.24.4 or newer is required for the Mac overlay. Update Docker Compose."
        need "${XLEROBOT_MAC_PYTHON:-python3.12}"
        [[ -z ${DOCKER_HOST:-} || $DOCKER_HOST == unix://* ]] || fail "Select a local Unix Docker socket."
        DOCKER_DEFAULT_PLATFORM=linux/arm64
        export DOCKER_DEFAULT_PLATFORM
    else
        [[ $HOST_OS == Linux && -r /proc/version &&
           $(tr '[:upper:]' '[:lower:]' </proc/version) == *microsoft* ]] ||
            fail "This release supports WSL2 x86-64 and Apple Silicon macOS."
        [[ $(uname -m) == x86_64 ]] || fail "The WSL2 renderer requires x86-64."
        [[ -e /dev/dxg ]] || fail "WSLg GPU device /dev/dxg is missing. Update WSL and enable GPU support."
        [[ -d /usr/lib/wsl/lib ]] || fail "WSL graphics libraries are missing at /usr/lib/wsl/lib."
        [[ -n ${DISPLAY:-} && -d /tmp/.X11-unix ]] || fail "WSLg display is unavailable. Start a WSLg session and check DISPLAY."
    fi
    socket_group
}

compose_files() {
    local base=$CHECKOUT/docker-compose.yml
    local maps=$CHECKOUT/docker-compose.maps.yml
    if [[ ! -f $base ]]; then
        base=$CHECKOUT/docker/compose.yml
        maps=$CHECKOUT/docker/compose.maps.yml
    fi
    [[ -f $base && -f $maps ]] || fail "Pinned XLeRobot checkout has no supported Compose files. Run setup again."
    COMPOSE_ARGS=(-p "$PROJECT" --project-directory "$CHECKOUT" -f "$base" -f "$maps")
    if [[ $HOST_OS == Darwin ]]; then
        HELLO_RINGFOUR_RUNTIME_DIR=$CHECKOUT/.runtime/lean
        HELLO_RINGFOUR_ROBOT_SOURCE=$CHECKOUT
        HELLO_RINGFOUR_RENDERING_IMAGE=hello-ringfour/rendering:${XLEROBOT_COMMIT:0:12}
        export HELLO_RINGFOUR_RUNTIME_DIR HELLO_RINGFOUR_ROBOT_SOURCE HELLO_RINGFOUR_RENDERING_IMAGE
        mkdir -p "$HELLO_RINGFOUR_RUNTIME_DIR"
        COMPOSE_ARGS+=(-f "$ROOT/compose.macos.yaml")
    fi
    socket_group
    COMPOSE_ARGS+=(-f "$ROOT/compose.yaml")
}

dc() { docker compose "${COMPOSE_ARGS[@]}" "$@"; }

ensure_checkout() {
    ensure_source "$XLEROBOT_REPO" "$XLEROBOT_COMMIT" lean "$CHECKOUT" docker/Dockerfile
    say "Fetching pinned robot submodules…"
    git -C "$CHECKOUT" submodule update --init --recursive
    [[ -f $CHECKOUT/dependencies/lekiwi_ros2/modules/sts_hardware_interface/package.xml ]] ||
        fail "The pinned STS dependency is incomplete. Check network access and rerun setup."
    compose_files
}

ensure_source() {
    local repo=$1 commit=$2 branch=$3 path=$4 marker=$5
    need git
    mkdir -p "$CACHE_DIR"
    if [[ ! -d $path/.git ]]; then
        say "Fetching ${repo}…"
        git clone --no-checkout --depth 1 --branch "$branch" "$repo" "$path"
    fi
    if [[ $(git -C "$path" rev-parse HEAD 2>/dev/null || true) != "$commit" || ! -f $path/$marker ]]; then
        git -C "$path" fetch --depth 1 origin "$commit"
        git -C "$path" checkout --detach "$commit"
    fi
    [[ $(git -C "$path" rev-parse HEAD) == "$commit" && -f $path/$marker ]] ||
        fail "Source checkout $path is incomplete or at the wrong revision."
}

check_pins() {
    local value
    [[ $RINGFOUR_PLATFORM_RELEASE =~ ^main-[0-9]+-[0-9]+$ &&
       $RINGFOUR_CLI_RELEASE == "$RINGFOUR_PLATFORM_RELEASE" ]] ||
        fail "The Daemon and CLI must use one complete Platform release."
    for value in "$XLEROBOT_COMMIT" "$RINGFOUR_AGENT_COMMIT" "$RINGFOUR_DAEMON_COMMIT"; do
        [[ $value =~ ^[0-9a-f]{40}$ ]] || fail "A source commit in versions.env is not a full Git SHA."
    done
    [[ $RINGFOUR_SDK_WHEEL_SHA256 =~ ^[0-9a-f]{64}$ ]] || fail "The SDK wheel checksum is invalid."
    [[ -n $XLEROBOT_IMAGE && -n $RINGFOUR_AGENT_IMAGE && -n $RINGFOUR_DAEMON_IMAGE ]] ||
        fail "A local image tag is missing from versions.env."
    [[ $XLEROBOT_IMAGE == *:${XLEROBOT_COMMIT:0:12} &&
       $RINGFOUR_AGENT_IMAGE == *:${RINGFOUR_AGENT_COMMIT:0:12} &&
       $RINGFOUR_DAEMON_IMAGE == *:${RINGFOUR_DAEMON_COMMIT:0:12} ]] ||
        fail "A local image tag does not match its pinned source commit."
}

build_integrations() {
    ensure_source "$RINGFOUR_AGENT_REPO" "$RINGFOUR_AGENT_COMMIT" main "$AGENT_CHECKOUT" docker/Dockerfile
    ensure_source "$RINGFOUR_DAEMON_REPO" "$RINGFOUR_DAEMON_COMMIT" main "$DAEMON_CHECKOUT" apps/daemon/Dockerfile
    if docker image inspect "$RINGFOUR_AGENT_IMAGE" >/dev/null 2>&1; then
        [[ $(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$RINGFOUR_AGENT_IMAGE") == "$RINGFOUR_AGENT_COMMIT" ]] ||
            fail "Cached Agent tag does not match its pinned source commit. Inspect or remove that tag before retrying."
    else
        say "Building the Agent image locally with the verified public SDK wheel…"
        docker build --build-arg "SDK_WHEEL_SHA256=$RINGFOUR_SDK_WHEEL_SHA256" \
            --label "org.opencontainers.image.revision=$RINGFOUR_AGENT_COMMIT" \
            -f "$AGENT_CHECKOUT/docker/Dockerfile" -t "$RINGFOUR_AGENT_IMAGE" "$AGENT_CHECKOUT" ||
            fail "Agent image build failed. Check the SDK release download and retry setup."
    fi
    if docker image inspect "$RINGFOUR_DAEMON_IMAGE" >/dev/null 2>&1; then
        [[ $(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$RINGFOUR_DAEMON_IMAGE") == "$RINGFOUR_DAEMON_COMMIT" ]] ||
            fail "Cached Daemon tag does not match its pinned source commit. Inspect or remove that tag before retrying."
    else
        say "Building the Daemon image locally…"
        docker build --label "org.opencontainers.image.revision=$RINGFOUR_DAEMON_COMMIT" \
            -f "$DAEMON_CHECKOUT/apps/daemon/Dockerfile" -t "$RINGFOUR_DAEMON_IMAGE" \
            "$DAEMON_CHECKOUT/apps/daemon" || fail "Daemon image build failed. Retry setup after fixing the build error."
    fi
}

build_robot() {
    if [[ $HOST_OS == Darwin ]] && ! docker image inspect "$HELLO_RINGFOUR_RENDERING_IMAGE" >/dev/null 2>&1; then
        say "Building the Apple Silicon rendering base image. This can take a while…"
        docker build --platform linux/arm64 --target lighter -f "$CHECKOUT/docker/rendering/Dockerfile" \
            -t "$HELLO_RINGFOUR_RENDERING_IMAGE" "$CHECKOUT" ||
            fail "Rendering image build failed. Inspect the output and rerun setup."
    fi
    if ! docker image inspect "$HELLO_RINGFOUR_ROBOT_IMAGE" >/dev/null 2>&1; then
        say "Building the XLeRobot image locally. This first build can take a while…"
        dc build robot || fail "Robot image build failed. Inspect the output and rerun setup."
    fi
}

wait_for_service() {
    local service=$1 attempts=30
    while (( attempts > 0 )); do
        [[ -n $(dc ps -q "$service") ]] && return 0
        sleep 2
        attempts=$((attempts - 1))
    done
    fail "$service did not start within 60 seconds. Run ./hello-ringfour.sh logs $service."
}

wait_for_readiness() {
    local attempt
    say "Waiting for the ROS camera and simulator clock…"
    for ((attempt=0; attempt<90; attempt++)); do
        if dc exec -T robot bash -lc \
            'source /opt/ros/jazzy/setup.bash; source /opt/xlerobot_ws/install/setup.bash; timeout 5 ros2 topic list | grep -Fxq /camera/mapping/image_raw' \
            >/dev/null 2>&1; then break; fi
        sleep 2
    done
    (( attempt < 90 )) || fail "ROS camera did not become available. Run ./hello-ringfour.sh logs robot. Services remain running."
    say "ROS camera available. Waiting for Agent and Daemon…"
    for ((attempt=0; attempt<45; attempt++)); do
        if dc exec -T daemon /app/.venv/bin/python -c \
            'import socket,urllib.request; socket.create_connection(("agent",10101),2).close(); urllib.request.urlopen("http://127.0.0.1:8081/health/ready",timeout=2).close()' \
            >/dev/null 2>&1; then break; fi
        sleep 2
    done
    (( attempt < 45 )) || fail "Agent or Daemon did not become ready. Run ./hello-ringfour.sh logs agent or logs daemon. Services remain running."
}

start_stack() {
    load_pins
    load_selection
    check_host
    check_pins
    ensure_checkout
    dc config --quiet || fail "Merged Compose configuration is invalid."
    build_integrations
    build_robot
    say "Starting ROS, Agent and Daemon…"
    dc up -d --no-build
    wait_for_service robot
    wait_for_service agent
    wait_for_service daemon
    wait_for_readiness
    say "Local robot and Daemon are ready. Pairing and platform connection may still be pending."
    say "Pairing and App status: http://127.0.0.1:8083/"
    say "Studio: https://studio.ringfour.eu"
    say "Run ./hello-ringfour.sh status or ./hello-ringfour.sh logs if startup stalls."
    if [[ $HOST_OS == Darwin ]]; then
        start_mac_viewer
    fi
}

start_mac_viewer() {
    [[ -f $CHECKOUT/tools/xlerobot_viewer/__main__.py ]] || fail "Pinned XLeRobot checkout has no macOS viewer."
    mkdir -p "$STATE_DIR"
    nohup "$ROOT/mac/viewer.sh" "$CHECKOUT" --runtime "$HELLO_RINGFOUR_RUNTIME_DIR" \
        --host 127.0.0.1 --port 8765 > "$STATE_DIR/viewer.log" 2>&1 < /dev/null &
    say "Starting the Mac MuJoCo viewer. If it does not open, see $STATE_DIR/viewer.log."
}

save_selection() {
    mkdir -p "$STATE_DIR"
    umask 077
    local tmp=$STATE_FILE.tmp.$$
    { printf 'ROBOT=%q\n' "$ROBOT"; printf 'MODE=%q\n' "$MODE";
      printf 'INSTALL_CLI=%q\n' "$INSTALL_CLI";
      printf 'SETUP_TUTORIALS=%q\n' "$SETUP_TUTORIALS"; } > "$tmp"
    mv "$tmp" "$STATE_FILE"
}

ask_yes_no() {
    local answer
    read -r -p "$1 [Y/n] " answer || true
    case $answer in n|N|no|NO) printf no;; *) printf yes;; esac
}

setup() {
    acquire_lock
    if [[ ! -f $STATE_FILE ]]; then
        say "Robot: XLeRobot simulation. Physical hardware is not validated yet."
        ROBOT=xlerobot MODE=simulation
        INSTALL_CLI=$(ask_yes_no "Install the optional Ringfour CLI for terminal/App development?")
        SETUP_TUTORIALS=$(ask_yes_no "Set up tutorial App guidance?")
        save_selection
    fi
    start_stack
    if [[ $INSTALL_CLI == yes ]]; then
        "$ROOT/scripts/install-cli.sh" "$RINGFOUR_CLI_RELEASE"
    fi
    if [[ $SETUP_TUTORIALS == yes ]]; then
        # shellcheck source=tutorials.env
        source "$ROOT/tutorials.env"
        if [[ -n ${CAMERA_BOT_REVISION:-} ]]; then
            say "Camera Bot revision: $CAMERA_BOT_REVISION. Install it in Studio for your chosen robot/workspace."
        else
            say "Camera Bot has no validated published revision yet. Check Studio for its release."
        fi
    fi
}

acquire_lock() {
    mkdir -p "$STATE_DIR"
    if ! mkdir "$LOCK_DIR" 2>/dev/null; then
        fail "Another lifecycle command is in progress, or $LOCK_DIR is stale. Check before removing that lock."
    fi
    trap 'rmdir "$LOCK_DIR" 2>/dev/null || true' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
}

status() {
    load_pins
    load_selection
    compose_files
    dc ps
    if [[ -z $(dc ps -q) ]]; then
        say "No Hello Ringfour services are running in Docker context $(docker context show)."
        return
    fi
    if [[ -z $(dc ps -q daemon) ]]; then
        say "Daemon is not running; the pairing page is unavailable."
        return
    fi
    say "Pairing and local status: http://127.0.0.1:8083/"
    say "Studio: https://studio.ringfour.eu"
}

logs() {
    load_pins
    load_selection
    compose_files
    local service=${1:-} follow=${2:-}
    if [[ $service == --follow ]]; then service=; follow=--follow; fi
    [[ -z $service || $service == robot || $service == agent || $service == daemon ]] ||
        fail "Service must be robot, agent or daemon."
    if [[ $follow == --follow ]]; then dc logs --tail 100 --follow ${service:+$service};
    else dc logs --tail 100 ${service:+$service}; fi
}

viewer() {
    load_pins
    load_selection
    compose_files
    [[ -n $(dc ps -q robot) ]] || fail "Robot is stopped. Run ./hello-ringfour.sh start."
    if [[ $HOST_OS == Darwin ]]; then
        "$ROOT/mac/viewer.sh" "$CHECKOUT" --runtime "$HELLO_RINGFOUR_RUNTIME_DIR" \
            --host 127.0.0.1 --port 8765
    else
        dc exec -d -T robot python -m xlerobot_viewer --runtime /run/xlerobot --host 127.0.0.1 --port 8765 --timeout 30
        say "Requested a new MuJoCo window in the running robot container."
    fi
}

stop_stack() {
    load_pins
    load_selection
    compose_files
    # An active App must receive a real app.stop operation through the Platform
    # and Daemon. Keep the robot network up until the Daemon observes it.
    if [[ -n $(dc ps -q daemon) ]]; then
        local active
        active=$(dc exec -T daemon /app/.venv/bin/python -c \
            'import sqlite3; c=sqlite3.connect("/data/ringfour.db"); [print(i+"\t"+r) for i,r in c.execute("select installation_id,run_id from app_runs where state in (\"accepted\",\"starting\",\"running\")")]' 2>/dev/null) ||
            fail "Could not verify whether an App is active. Check Studio before stopping."
        if [[ -n $active ]]; then
            command -v ringfour-cli >/dev/null 2>&1 ||
                fail "An App is active. Stop it in Studio and wait for acknowledgement, or install and sign in to ringfour-cli."
            local installation run
            while IFS=$'\t' read -r installation run; do
                [[ -n $installation && -n $run ]] || continue
                ringfour-cli app stop "$installation" --run "$run" ||
                    fail "Could not request App stop through the authenticated CLI. Check Studio; the stack is still running."
            done <<< "$active"
            local attempt
            for ((attempt=0; attempt<60; attempt++)); do
                active=$(dc exec -T daemon /app/.venv/bin/python -c \
                    'import sqlite3; c=sqlite3.connect("/data/ringfour.db"); print(c.execute("select count(*) from app_runs where state in (\"accepted\",\"starting\",\"running\")").fetchone()[0])' 2>/dev/null) ||
                    fail "Lost Daemon status while waiting for App stop. The stack is still running."
                [[ $active == 0 ]] && break
                sleep 1
            done
            [[ $active == 0 ]] || fail "App stop was not acknowledged within 60 seconds. The stack remains running."
        fi
        local pending
        pending=$(dc exec -T daemon /app/.venv/bin/python -c \
            'import sqlite3; c=sqlite3.connect("/data/ringfour.db"); print(c.execute("select count(*) from app_engine_intents where phase not in (\"removed\",\"terminal\")").fetchone()[0])' 2>/dev/null) ||
            fail "Could not verify managed App containers. The stack remains running."
        [[ $pending == 0 ]] || fail "$pending App container operation(s) are still pending. Retry stop after they finish."
    fi
    dc down
    say "Environment stopped; data volumes and map remain."
}

doctor() {
    load_pins
    check_host
    say "$HOST_OS, Docker Engine and Compose: available."
    check_pins
    if [[ -f $STATE_FILE ]]; then load_selection; say "Saved environment: $ROBOT $MODE."; fi
    say "Pinned Robot: $XLEROBOT_COMMIT"
    say "Pinned Agent: $RINGFOUR_AGENT_COMMIT (SDK wheel SHA-256 checked by its build)"
    say "Pinned Platform release: $RINGFOUR_PLATFORM_RELEASE (Daemon $RINGFOUR_DAEMON_COMMIT; optional CLI from the same release)"
    say "Local status after start: http://127.0.0.1:8083/"
}

menu() {
    if [[ ! -f $STATE_FILE ]]; then setup; return; fi
    load_selection
    say "Saved environment: XLeRobot simulation"
    say "1) Start  2) Open viewer  3) Status  4) Logs  5) Stop"
    local choice
    read -r -p 'Choose [1-5]: ' choice || return 0
    case $choice in 1) acquire_lock; start_stack;; 2) viewer;; 3) status;; 4) logs;; 5) acquire_lock; stop_stack;; *) fail "Choose 1 to 5.";; esac
}

case ${1:-} in
    '') menu;;
    setup) setup;;
    start) acquire_lock; start_stack;;
    stop) acquire_lock; stop_stack;;
    status) status;;
    logs) shift; logs "$@";;
    viewer) viewer;;
    doctor) doctor;;
    *) fail "Usage: ./hello-ringfour.sh [setup|start|stop|status|logs [service] [--follow]|viewer|doctor]";;
esac
