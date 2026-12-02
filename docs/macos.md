# macOS setup (Apple Silicon)

This launcher can build and start the XLeRobot simulation on an Apple Silicon
Mac. The ROS stack, Agent, Daemon, and simulator run in Docker Desktop. MuJoCo
opens as a native Mac window and reads the simulator state through a port bound
to `127.0.0.1`. This path has not yet had an end-to-end run on Mac hardware;
the rendering image and viewer are still experimental.

## Prerequisites

- Apple Silicon Mac with Docker Desktop running and a local Docker context.
- Docker Compose v2 with support for `!override` (v2.24.4 or newer).
- Git and Python 3.12. Install `curl` if you choose the optional Ringfour CLI.
- Enough free disk space for the ROS, Mesa, Agent, and Daemon image builds.

In Terminal, from the `hello-ringfour` checkout:

```sh
./hello-ringfour.sh doctor
./hello-ringfour.sh setup
```

The first setup fetches pinned source revisions, builds the Apple Silicon Mesa
rendering base and the three service images, then starts the robot. The Mesa
build can take a while. The launcher opens the native MuJoCo viewer after the
ROS camera, Agent, and Daemon are ready. The viewer's first launch creates a
Python environment under the pinned XLeRobotROS checkout and installs its
pinned MuJoCo and NumPy versions. Set `XLEROBOT_MAC_PYTHON` to a Python 3.12
executable if it is not named `python3.12` on your `PATH`.

Open <http://127.0.0.1:8083/> for the current pairing code, then add the robot
in [Ringfour Studio](https://studio.ringfour.eu). The viewer can be closed
without stopping the robot. Run `./hello-ringfour.sh viewer` to reopen it, or
`./hello-ringfour.sh stop` to stop the stack while keeping its data volumes.

## If something stalls

- Run `./hello-ringfour.sh logs robot --follow` to inspect simulator startup.
- Check `~/.local/state/hello-ringfour/viewer.log` if the Mac window does not
  appear. Run `./hello-ringfour.sh viewer` in Terminal to see the error directly.
- Check Docker Desktop's local context with `docker context show` if `doctor`
  cannot find its Unix socket. The launcher uses that socket for App management.
- If the viewer says the model or MuJoCo version differs, stop the stack and
  rerun `./hello-ringfour.sh start` so the pinned image and viewer use the same
  source revision.

The Mac renderer, RGB-D camera, binary scene loading, and native window still
need a hardware acceptance run. If that run finds a rendering failure, capture
the robot and viewer logs before changing the pinned versions.

