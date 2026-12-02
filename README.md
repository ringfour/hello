Hello, Ringfour 👋
Meet your first Ringfour robot. It’s an XLeRobot with two arms, a camera and a furnished apartment to explore. Start it in MuJoCo, give it a name in Studio, and use it to try out robot Apps.

You can do this with a laptop and a terminal.
[!NOTE]
This is a preview for Windows with WSL 2 on x86-64 and Apple Silicon macOS. The Mac renderer and viewer still need a hardware acceptance run. You can try the simulator and Studio pairing today. The Camera Bot walkthrough is waiting on a validated App release.

1. Start the robot
On Windows, you’ll need WSL 2 with WSLg and GPU support, Docker Desktop running with WSL integration enabled for your distro, and Git. On Apple Silicon macOS, you’ll need Docker Desktop, Git, and Python 3.12; see the [Mac setup guide](docs/macos.md). Install curl if you want the optional Ringfour CLI.

Run this in your WSL terminal or Mac Terminal:
git clone https://github.com/ringfour/hello.git
cd hello
./hello-ringfour.sh
The launcher asks whether to install the Ringfour CLI and show tutorial App guidance. The CLI is handy if you want to build Apps or work from the terminal. You can do the rest of this walkthrough in Studio.

The first startup builds the images locally, so give it some time. Later starts reuse them. Look for the MuJoCo window on your desktop.
2. Give it a name
1. Open the local robot page and copy the pairing code.
2. Sign in to Ringfour Studio and add a robot to your workspace.
3. Enter the code, give your XLeRobot a name, and open it in Studio to see what it can do.
If the code expires, refresh the local page for the current one.
3. Take a picture 📸
Once the Camera Bot tutorial is available, install it on your XLeRobot in Studio. Select the head camera, choose a small capture, and hit Run. Open Logbook to see the photo your robot took.
Come back anytime
Run ./hello-ringfour.sh again to open the menu. You can also run these commands directly:
Command	What it does
./hello-ringfour.sh start	Bring the robot back online
./hello-ringfour.sh stop	Shut down the stack
./hello-ringfour.sh viewer	Reopen MuJoCo without restarting the robot
./hello-ringfour.sh status	Check the containers and find the pairing page


Your enrollment and saved map survive a normal stop and restart. If an App is still running and the launcher can’t stop it, stop the App in Studio and wait for it to finish stopping before retrying.
Stuck?
- Setup won’t start. Run ./hello-ringfour.sh doctor to check your host, Docker and the release pins. After fixing the problem, run ./hello-ringfour.sh setup to resume.
- The simulator stalls. Run ./hello-ringfour.sh logs robot --follow to see what the robot service is doing.
- On WSL, if a command asks for the Docker socket group ID, run this in the same shell, then retry:
  export HELLO_RINGFOUR_ENGINE_GID="$(stat -c '%g' /var/run/docker.sock)"
Curious what’s running?
XLeRobotROS provides the robot, ROS 2 Jazzy, MuJoCo, RTAB-Map and Nav2. The [Agent profile](robots/xlerobot/agent-profile.yaml) connects the robot’s ROS interfaces to Ringfour Apps. The Daemon handles pairing and App execution.

Native Linux and the [physical XLeRobot](docs/hardware.md) are outside the current launcher preview. See [the implementation spec](specs.md) for the next steps.
