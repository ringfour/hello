# hello-ringfour

Start an XLeRobot simulation, connect it to Ringfour, and run a first App from Studio.

## Current status

The WSL2 launcher and Compose integration are implemented for local testing.
It builds the Robot, Agent and Daemon images locally from pinned source. The
Agent build downloads and verifies the public SDK wheel. A fresh-user release
still needs an end-to-end run and a validated Camera Bot revision. The
15-minute first-App target has not been measured. See [the implementation
spec](specs.md).

## WSL2 setup

Install Docker Desktop with WSL integration, WSLg/GPU support, Git and curl.
Use a WSL2 shell with a local Docker context. The Robot, Agent and Daemon
images are built locally from pinned source commits. The Robot build also
fetches its pinned submodules; the Agent build fetches a public SDK wheel and
checks its SHA-256 before installation.

```sh
./hello-ringfour.sh doctor
./hello-ringfour.sh setup
```

The launcher saves choices under `~/.local/state/hello-ringfour` and source
under `~/.cache/hello-ringfour/`. It builds each image once per pinned source
revision. Its Compose project is always `hello-ringfour`, even
when run from another directory. The map, Agent state and Daemon identity live
in named Docker volumes and survive `stop` and `start`.

The source commits, local image tags and SDK wheel checksum live in
[versions.env](versions.env). `doctor` checks these pins and the WSL graphics
path. The Daemon receives a read-only Docker socket mount and
the socket's group ID so it can manage App containers. Only its read-only
status page is published to host loopback.

## Pairing and first App

After the services start, open <http://127.0.0.1:8083/> for the current
pairing code and status. Open <https://studio.ringfour.eu>, sign in, add the
robot, enter the code, choose your workspace and name the robot. The code
expires and the Daemon replaces it; use the current status page rather than
old log lines.

When Camera Bot has a validated revision, install it in Studio for the paired
robot. Select the available `head` camera, choose a small capture, start the
App yourself, then inspect the image in Logbook. The launcher never starts an
App automatically. Camera Bot remains a release blocker at present.

The optional CLI is installed only after you choose it during setup. Its
installer verifies the pinned release wheel checksum. CLI login on WSL needs a
working Secret Service keyring and D-Bus session; Studio works without CLI
login. See the [Platform CLI guide](https://github.com/ringfour/ringfour-platform/blob/main/apps/cli/README.md).

## Commands

| Command | Effect |
| --- | --- |
| `./hello-ringfour.sh` | First setup or a small menu for the saved environment |
| `./hello-ringfour.sh setup` | Resume setup |
| `./hello-ringfour.sh start` | Build missing images and start services |
| `./hello-ringfour.sh stop` | Stop active Apps through an authenticated CLI if possible, then stop services |
| `./hello-ringfour.sh status` | Show containers and local pairing/status link |
| `./hello-ringfour.sh logs [robot\|agent\|daemon] [--follow]` | Show the latest 100 log lines |
| `./hello-ringfour.sh viewer` | Reopen the WSL MuJoCo window without restarting ROS |
| `./hello-ringfour.sh doctor` | Check WSL, Docker, graphics and release pins |

If an App is active and the CLI is unavailable or signed out, `stop` leaves the
stack running. Stop the App in Studio and wait for acknowledgement, then retry.
Normal stop keeps all data volumes. Deleting an environment and its data is a
separate operation and is not implemented by this launcher.

Native Linux, macOS and physical XLeRobot are still unvalidated. See
[macOS](docs/macos.md) and [hardware](docs/hardware.md).

