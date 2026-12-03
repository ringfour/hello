# macOS setup (Apple Silicon)

This launcher can build and start the XLeRobot simulation on an Apple Silicon
Mac. The ROS stack, Agent, Daemon, and simulator run in the selected local Docker
engine. MuJoCo opens as a native Mac window and reads the simulator state through
a port bound
to `127.0.0.1`. The container uses Mesa's software renderer for its RGB-D
camera on macOS, so rendering uses CPU time. Studio pairing and App execution
still need a full end-to-end acceptance run on Mac hardware.

## Prerequisites

- Apple Silicon Mac with Docker Desktop or Lighter running and its local Docker
  context selected. Run `lighter start` to start Lighter and select its context.
- Docker Compose v2 with support for `!override` (v2.24.4 or newer).
- Git and Python 3.12. Install `curl` if you choose the optional Ringfour CLI.
- Enough free disk space for the ROS, Mesa, Agent, and Daemon image builds.

In Terminal, from the `hello-ringfour` checkout:

```sh
./hello-ringfour.sh doctor
./hello-ringfour.sh setup
```

Docker Desktop and Lighter keep separate images, containers, and volumes. The
first start in either engine builds the pinned images there. Use `docker context
show` to check which engine the launcher will use.

The first setup fetches pinned source revisions, builds the Apple Silicon Mesa
rendering base and the three service images, then starts the robot. The Mesa
build can take a while. The launcher opens the native MuJoCo viewer after the
ROS camera, Agent, and Daemon are ready. The viewer's first launch creates a
Python environment under the pinned XLeRobotROS checkout and installs its
pinned MuJoCo and NumPy versions. The local launcher runs that viewer with
regular Python so GLFW creates its window on the macOS main thread. Set
`XLEROBOT_MAC_PYTHON` to a Python 3.12 executable if it is not named
`python3.12` on your `PATH`.

Open <http://127.0.0.1:8083/> for the current pairing code, then add the robot
in [Ringfour Studio](https://studio.ringfour.eu). The viewer can be closed
without stopping the robot. Run `./hello-ringfour.sh viewer` to reopen it, or
`./hello-ringfour.sh stop` to stop the stack while keeping its data volumes.

## If something stalls

- Run `./hello-ringfour.sh logs robot --follow` to inspect simulator startup.
- Check `~/.local/state/hello-ringfour/viewer.log` if the Mac window does not
  appear. Run `./hello-ringfour.sh viewer` in Terminal to see the error directly.
- Check the local context with `docker context show` if `doctor` cannot find
  its Unix socket. For Lighter, run `lighter start`. The launcher uses the
  selected engine's socket for App management.
- If the viewer says the model or MuJoCo version differs, stop the stack and
  rerun `./hello-ringfour.sh start` so the pinned image and viewer use the same
  source revision.

The Mac RGB-D camera, binary scene loading, and native window have passed a
local startup check. Pairing and App execution still need a hardware acceptance
run. If that run finds a rendering failure, capture the robot and viewer logs
before changing the pinned versions.

