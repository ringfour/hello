# hello-ringfour — implementation handover

## Goal

Create Ringfour's small, interactive entry point for getting a supported robot into Studio and running a first App.

Launch with XLeRobot simulation on WSL. The Apple Silicon macOS path is implemented and awaits a hardware acceptance run. Add physical XLeRobot after the stock hardware integration is validated. Target the vanilla kit available for purchase.

With prerequisites installed, a new user should reach their first successful App result in Logbook within 15 minutes. Measure this during validation before publishing the claim. Local image build time depends on the host and source download time depends on the connection.

This document specifies proposed behavior. Build the Robot, Agent and Daemon images locally from pinned public source commits. Pin the public SDK wheel by SHA-256 for the Agent build. Exact tutorial revision IDs must be supplied before release.

## Product boundaries

hello-ringfour owns environment selection, release pins, the Ringfour Compose overlay, the XLeRobot Agent profile, prerequisite checks, pairing guidance and lifecycle commands.

XLeRobotROS owns the robot Compose files, simulation, robot descriptions, world assets, hardware drivers, ROS launch files, RTAB-Map, Nav2 and the viewer. Ringfour Agent reads the profile and bridges ROS into SDK capabilities. Daemon owns enrollment and App execution. Studio owns account/workspace selection and App operation.

The launcher clones XLeRobotROS, ringfour-agent and ringfour-platform into its own local cache and checks out their pinned commits. The XLeRobotROS checkout supplies Compose files, host viewer tooling and the source for the robot image. Initialize its pinned submodules recursively before building. The local robot image contains ROS, the simulator and its assets. The Agent build downloads and verifies the released SDK wheel. Use the public Ringfour API and Studio.

Ship one local robot environment initially. Keep the robot picker simple, with XLeRobot as its only available option. Additional robot support, a plugin framework, fleet management and new platform functionality are outside this work.

## Entry point and commands

The initial README flow is:

```sh
git clone https://github.com/ringfour/hello-ringfour.git
cd hello-ringfour
./hello-ringfour.sh
```

Implement a Bash entry point compatible with the Bash shipped on macOS. Use Docker Compose v2 and small shell helpers. Avoid adding a host Python dependency for the core setup.

| Command | Behavior |
| --- | --- |
| No argument | First-run setup, or a small menu for an existing environment |
| `setup` | Resume incomplete setup using saved selections |
| `start` | Start the selected environment using its saved version pins |
| `stop` | Stop any managed App through the existing Daemon lifecycle, then stop the environment and viewer |
| `status` | Show service state, pairing guidance and local status/Studio links |
| `logs [service]` | Show bounded recent logs, with an option to follow |
| `viewer` | Open or reconnect the upstream viewer without restarting ROS |
| `doctor` | Run prerequisite and integration checks with remedies |

Use the same project identity and Compose configuration for every command, regardless of the caller's working directory. Reject concurrent setup mutations with an actionable message.

A returning user sees the selected robot and mode, followed by Start, Open viewer, Status, Logs and Stop. Do not repeat installation prompts or replace their configuration.

## First-run interaction

### 1. Choose the environment

Ask:

- Which robot? XLeRobot.
- Simulation or physical hardware?
- Install the Ringfour CLI? Default yes.
- Set up the tutorial Apps? Default yes.

Until physical hardware passes validation, label it as unavailable and explain briefly. Do not lead users through a setup that cannot finish. The same rule applies to unverified operating systems and architectures.

Explain that the optional CLI provides terminal access and App development commands. Studio onboarding works without it.

### 2. Check prerequisites

Detect OS, architecture and Docker context. Confirm Docker Engine access and Compose v2, access to the public source and SDK release, sufficient image storage and the selected graphics path. Check that the pinned source checkouts and robot submodules are complete before building.

On Windows, run from the WSL shell. Check Docker Desktop's WSL integration and the WSLg/GPU devices needed by the pinned robot image. Give a specific remedy when a check fails.

Check the active Docker context before starting anything. Reject remote engines for the initial release because graphics mounts, local viewer connections and device paths assume a local engine.

Reuse an existing compatible CLI. Installing or replacing a CLI requires the user's answer to the installation prompt. Use Ringfour's released installer mechanism and verified release artifacts, with a tested version recorded in the release pins. Explain any installer prerequisites before downloading them. Do not install Docker, change system groups or alter graphics configuration silently.

No unexplained CPU/RAM minimums. Derive published requirements from the tested environment. Show source download and image build progress; distinguish a slow build or download from a stalled startup.

### 3. Build and start

Save the selected mode, stable Compose project name and exact release pins before starting services. Fetch the pinned XLeRobotROS checkout and its submodules, Agent source and Daemon source on first setup. Build each image locally, tag it with its pinned source revision and reuse it on subsequent starts. The Agent Dockerfile verifies the pinned SDK wheel checksum before installation.

Start the robot stack, Agent and Daemon. Run RTAB-Map and Nav2 using the tested XLeRobot default configuration. Preserve the upstream kinetic model and world.

Show distinct progress states for fetching source, building each image, starting ROS, connecting the Agent and waiting for pairing. Running containers alone do not mean the robot is ready.

Use bounded waits with a remedy and a resume command. A timeout preserves completed work. Ctrl-C exits setup without deleting data or abandoning hidden helper processes.

### 4. Open the simulation viewer

Reuse XLeRobot's viewer implementation and release-matched assets.

On WSL, let the upstream container viewer open through WSLg. Avoid starting another viewer. If the window is closed, `viewer` must reopen it without resetting simulation or enrollment.

On macOS, `./hello-ringfour.sh viewer` calls the local `mac/viewer.sh` wrapper with the pinned XLeRobotROS checkout, runtime directory and forwarded loopback port. The wrapper manages the Python 3.12 environment in the pinned checkout and runs the custom GLFW viewer with regular Python so its window is created on the macOS main thread. The simulator writes `scene.mjb` at startup. The native viewer loads it on attach and receives live state over the existing local stream. Keep setup and prerequisites in `docs/macos.md`.

The viewer is optional for robot operation. Closing it leaves ROS, Agent and Daemon running. Report viewer failure separately from robot-stack failure.

### 5. Pair with Studio

Use the Daemon's existing pairing flow.

Show its current pairing code and expiry, alongside https://studio.ringfour.eu. Tell the user to sign in, add the robot, enter the code, choose their workspace and name the robot.

Use the existing Daemon pairing log and read-only status page. Do not create another enrollment client, scrape Studio or expose the pending credential secret. Bind the local status page to loopback.

An expired code is replaced by the Daemon. Display the new code rather than replaying an expired one from old logs. Pairing interrupted by network loss must resume.

The existing status page is HTML. The initial launcher can direct the user there and into Studio rather than inventing a machine-readable status API. Automated confirmation may use existing supported interfaces. Do not make a new platform endpoint a dependency.

### 6. Prepare tutorials

Keep a tiny release-pinned tutorial list. Camera Bot is the required first App. Add other Apps only when published, compatible and individually validated.

When the user selected tutorials:

- With an authenticated CLI, offer to install the pinned revisions into the workspace and robot the user confirms. Reuse existing import/install commands and wait for device acknowledgement.
- With an installed CLI that is signed out, offer normal CLI login or the Studio path.
- Without the CLI, give the exact App name/revision and a short Studio installation checklist.

Robot pairing credentials do not authorize workspace App installation. Never infer authorization from pairing or silently select the first workspace.

Check existing installations before installing. Rerunning setup must preserve configuration and avoid duplicate installations or unrequested revision changes.

An accepted install request is still pending until the Daemon acknowledges it. If installation fails, keep the robot usable and provide a retry path.

On WSL/headless Linux, CLI login currently requires a working Secret Service keyring and D-Bus session. If unavailable, explain the requirement and continue through Studio. Do not add plaintext token storage to the launcher.

### 7. Let the user make the first run

End setup with a short, concrete task:

1. Open the robot in Studio.
2. Install Camera Bot if it is not already installed.
3. Select the available camera and configure a small capture using the App's actual settings.
4. Start the run.
5. Open Logbook and inspect the captured image.

The user chooses the settings and starts the App. The launcher never automatically starts tutorial Apps or moves the robot.

Do not require navigation or an exploration run before the first camera capture. RTAB-Map and Nav2 remain available for later Apps.

## Repository contents

Keep this compact. A suitable layout is:

| Path | Responsibility |
| --- | --- |
| `hello-ringfour.sh` | Command dispatch and interactive flow |
| `scripts/` | Small prerequisite, lifecycle and tutorial helpers |
| `compose.yaml` | Ringfour overlay for Agent, Daemon, robot networking and durable state |
| `robots/xlerobot/agent-profile.yaml` | SDK capability bindings for XLeRobot simulation |
| `versions.env` | Exact Robot, Agent and Daemon source commits, local image tags, SDK wheel checksum and CLI version |
| `tutorials.env` | Published tutorial revision IDs |
| `docs/macos.md` | Separate Mac setup and troubleshooting |
| `docs/hardware.md` | Stock-kit device configuration once validated |
| `README.md` | WSL quickstart, pairing, first App and lifecycle commands |
| `.gitignore` | Exclude local selections, runtime files and credentials |

Compose file order: XLeRobotROS base `docker-compose.yml`, the upstream host override where needed, upstream `docker-compose.maps.yml`, then hello-ringfour `compose.yaml`. Use the base configuration for WSL and the upstream Linux override once verified. The Mac launcher inserts `compose.macos.yaml` before `compose.yaml` to remove WSL devices and mounts, select the locally built Lighter rendering base, use Mesa llvmpipe for the container camera, and expose the viewer stream on loopback. It supports the selected local Docker Desktop or Lighter context; Lighter containers mount its guest `/var/run/docker.sock` for App management. Studio pairing and App execution still need a Mac hardware acceptance run.

Pass absolute Compose file paths, the XLeRobotROS checkout as the project directory, and the saved hello-ringfour project name. Compose resolves relative paths against the base, so use an absolute bind source for hello-ringfour's Agent profile. The Ringfour overlay assigns revision-specific local image tags; verify the merged config, including those tags, network, runtime directory and map mount. Build missing images from their pinned source checkouts, then start with `docker compose up -d --no-build` and no registry pull.

## Container and integration contract

Use three services initially.

| Service | Responsibility |
| --- | --- |
| Robot | ROS 2, simulation or validated hardware launch, mapping and navigation |
| Agent | XLeRobot capability profile and ROS bridge |
| Daemon | Pairing, platform connection, App containers and durable execution state |

Agent belongs to this robot environment and runs independently of individual Apps. SDK and Agent versions retain their independent release cycles.

The profile is Ringfour integration configuration. Keep it in hello-ringfour, versioned alongside the XLeRobotROS and Agent pins. Mount it read-only at `/etc/ringfour/profile.yaml`. It maps SDK capabilities to the robot's ROS topics, frames, actions and control groups. XLeRobotROS owns those ROS interfaces. When the physical kit is ready, reuse the same capability names and add a separate profile only where the ROS bindings differ.

Robot and Agent need matching ROS domain, middleware and container discovery configuration. Simulation Agent bindings must use simulation time where supported and required. Validate topic names, frames and actions against the locally built image from the pinned source commit.

The RGB-D capability must provide mutually consistent color, depth and calibration. The lean branch currently offers separate display and mapping image sizes. Choose a matched triplet for the Agent and verify capture/deprojection rather than combining them blindly.

Configure the Daemon with the public API URL, persistent data path, private Agent URL and existing App Engine settings. Attach dynamically created App containers to the exact engine-visible robot network configured in `RINGFOUR_APP_NETWORK`. Configure the private runtime callback URL so Apps can reach the Daemon.

Only the Daemon receives the Docker Engine socket. Handle its socket group permissions without changing socket permissions globally. Keep Agent/runtime listeners private. Publish only loopback status and viewer ports that are actually required. Explain Docker access briefly in the README.

## Versioning and persistence

Pin Robot, Agent and Daemon source by exact Git commit, plus the Agent's SDK wheel by its published SHA-256. Derive local image tags from those commits and build each image from the matching checkout. Keep Compose, viewer code, MuJoCo and model assets compatible by changing their robot pin together. Record the tested host architectures and renderer paths in the release pins.

Keep assets and compiled ROS packages in the robot image. The upstream Compose retains its local build configuration. The launcher builds all three images during setup, reuses them on normal starts, and rebuilds when a pinned source revision changes. Change the source and SDK pins together through a hello-ringfour release.

Persist Daemon identity/database, Agent audit state, map data and launcher selections. Preserve Daemon-managed App volumes and artifacts across normal lifecycle operations. Temporary model/stream files can be regenerated.

Enable the upstream map persistence override by default. Keep its volume under the same Compose project identity across checkout changes.

A normal restart never clears enrollment, reinstalls tutorials or changes App configuration. Saving a map does not by itself prove that relocalization and resumed navigation work. Validate that behavior separately.

For v1, update through a documented new hello-ringfour release with reviewed pins. Keep the project identity and data volumes stable. Avoid implementing another updater. Document any migration restriction before releasing incompatible pins.

Document environment removal separately, with explicit confirmation for data deletion and exact project ownership checks. Stop/remove managed App containers through the supported Daemon lifecycle before network teardown. Never run global Docker pruning. Explain that local deletion and removing a robot from Studio are separate actions.

## Diagnostics and docs

Every failure should identify the failed step, what remains running and the next useful command.

Cover Docker stopped, permissions, source or SDK download failure, image build failure, unsupported architecture, graphics failure, Agent/ROS discovery failure, backend outage, expired pairing and App installation failure. Show bounded relevant logs without printing credentials.

Distinguish services running, robot capabilities available, enrollment complete, platform connected and tutorial installed. If a state cannot be verified through existing interfaces, say where the user can check it.

Keep the README focused on prerequisites, setup, pairing, first App, stop/start and troubleshooting. Keep Mac details in `docs/macos.md`. The Mac launcher uses the native viewer and Lighter image; label their hardware validation status accurately.

Keep experimental notes, proof, benchmark records and discarded approaches in an archive outside this repository. Public docs contain only current instructions and concise, substantiated requirements.

## Implementation order

1. Validate local Robot, Agent and Daemon image builds and record their source commits and the SDK wheel checksum.
2. Wire the pinned checkouts and robot submodules, Compose overlay and Agent profile. Validate networking, capabilities and persistent volumes on WSL.
3. Implement setup, doctor, start/stop, status/logs and repeatable pairing guidance.
4. Integrate optional CLI installation and tutorial preparation using existing authenticated interfaces.
5. Validate Camera Bot through Studio and Logbook, including stop/start and interrupted setup.
6. Finish the README and perform a fresh-user WSL walkthrough.
7. Validate macOS and write its separate guide. Validate stock physical hardware before enabling its picker option.

## Acceptance criteria

- A fresh WSL user can follow the README. Setup fetches the pinned public checkouts, robot submodules and SDK wheel, then builds all three images locally without a registry login.
- Setup asks about the CLI and tutorial Apps. Declining either still allows enrollment and a first Studio run.
- The simulated robot appears in the viewer, reports the expected capabilities and can be paired into the chosen workspace.
- Camera Bot installs, runs by explicit user action and produces a visible Logbook artifact.
- Closing/reopening the viewer leaves simulation and enrollment intact.
- Stop/start preserves identity, App installations/configuration, artifacts and saved map data.
- Setup interrupted during fetch, build, pairing or tutorial installation resumes without duplicate robots or installations.
- An active App is handled correctly during stop, with its final state/evidence retained.
- Unsupported host paths fail early with a specific remedy.
- Core scripts pass shell syntax checks and ShellCheck. Compose configurations resolve using release pins. Exercise the failure/resume paths above without building a large bespoke test framework.
- Record cold source-download and image-build timings and cached-start timing during the fresh-user walkthrough. Publish the 15-minute claim only after the full first-App path passes.
- WSL is validated first. macOS and physical hardware receive separate acceptance runs.

## Source interfaces checked

- [XLeRobot lean Compose](https://github.com/cristidragomir97/XLeRobotROS/blob/23945385f408ca64604ed8db3c535965afcb2a3a/docker-compose.yml)
- [Upstream macOS status and launcher](https://github.com/cristidragomir97/XLeRobotROS/blob/23945385f408ca64604ed8db3c535965afcb2a3a/docs/macos.md)
- [Agent profile mount](https://github.com/ringfour/ringfour-agent#readme)
- [Docker Compose file merging and paths](https://docs.docker.com/compose/how-tos/multiple-compose-files/merge/)
- [Ringfour CLI commands and login requirements](https://github.com/ringfour/ringfour-platform/blob/7935fd42637509e724be027db6317abcf63e3214/apps/cli/README.md)
- [Daemon integration contract](https://github.com/ringfour/ringfour-platform/blob/7935fd42637509e724be027db6317abcf63e3214/apps/daemon/README.md)
- [Existing pairing flow](https://github.com/ringfour/ringfour-platform/blob/7935fd42637509e724be027db6317abcf63e3214/apps/daemon/src/ringfour_daemon/pairing.py)
- [Existing read-only status page](https://github.com/ringfour/ringfour-platform/blob/7935fd42637509e724be027db6317abcf63e3214/apps/daemon/src/ringfour_daemon/status_page.py)

