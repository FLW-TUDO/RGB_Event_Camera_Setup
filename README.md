# RGB + Stereo Event Camera Setup (ROS Noetic)

Launch files, recording scripts, calibration workflow, and setup documentation for a synchronized RGB + stereo event camera system under ROS Noetic.

| Component | Model | Configuration |
|---|---|---|
| RGB camera | IDS UI304xCP-C | Monocular |
| Event cameras | iniVation DVXplorer | 2 × cameras, stereo pair |
| Event cameras | IDS UE-39B0XCP-E-GL | 2 × cameras, stereo pair |
| Event camera | Prophesee EVK4 | Single camera |
| Event camera | Prophesee EVK3-HD | Single camera |
| Event camera | iniVation DVXplorer | Single camera |
| Event camera | iniVation DAVIS346 | Single camera |
| Event camera | CenturyArks VGA | Single camera |
| RGB-D camera | Intel RealSense D455 / D435i | Colour + optional depth |


## Platform Support

| Platform | Native | Docker |
|----------|--------|--------|
| Ubuntu 20.04 — x86 (`amd64`) | Yes (ROS Noetic) | Yes |
| Ubuntu 22.04 — x86 (`amd64`) | No | Yes |
| Ubuntu 24.04 — x86 (`amd64`) | No | Yes |
| Jetson — Ubuntu 20.04 (`arm64`, JetPack 5) | Yes | Yes |
| Jetson — Ubuntu 22.04 (`arm64`, JetPack 6) | No | Yes |

Docker is the simpler path for any platform. Native installation requires Ubuntu 20.04.

## Quick Start

### Docker (recommended)

```bash
# Clone the camera driver setup repo
git clone git@github.com:FLW-TUDO/event_cam_setup.git
cd event_cam_setup

# Build the Docker image (auto-detects architecture)
./build_camera_driver.sh

# Start the container with camera access
./run_camera_driver.sh
```

### Native (Ubuntu 20.04 only)

See [docs/installation.md](docs/installation.md) for full native installation instructions covering ROS Noetic, DVXplorer drivers, and IDS camera setup.

---

## ROS Package Installation

This repository contains the ROS package `rgb_event_camera_system`. To use it with `roslaunch`:

```bash
# Create or use an existing catkin workspace
mkdir -p ~/catkin_ws/src
cd ~/catkin_ws/src

# Clone and symlink the package
git clone https://github.com/FLW-TUDO/RGB_Event_Camera_Setup.git
ln -s RGB_Event_Camera_Setup/src/rgb_event_camera_system .

# Build
cd ~/catkin_ws
catkin_make

# Source the workspace
source devel/setup.bash

# Verify the package is found
rospack find rgb_event_camera_system
```

To source the workspace automatically, add to `~/.bashrc`:

```bash
echo "source ~/catkin_ws/devel/setup.bash" >> ~/.bashrc
```

---

## Usage

### Launch RGB Camera

```bash
roslaunch rgb_event_camera_system RGB_event_cam_stereo.launch \
    left_dvx:=false right_dvx:=false view:=true
```

### Launch Event Cameras (Left + Right)

```bash
roslaunch rgb_event_camera_system RGB_event_cam_stereo.launch \
    rgb:=false view:=true
```

### Launch Full Rig (RGB + Stereo Events)

```bash
# With live preview windows
roslaunch rgb_event_camera_system RGB_event_cam_stereo.launch view:=true

# Headless (no GUI)
roslaunch rgb_event_camera_system RGB_event_cam_stereo.launch view:=false

# Custom exposure and gain
roslaunch rgb_event_camera_system RGB_event_cam_stereo.launch \
    rgb_exposure_us:=20000 rgb_gain:=1.5 view:=true

# Event-camera bias sensitivity (0=Very_Low … 4=Very_High, default 2)
roslaunch rgb_event_camera_system RGB_event_cam_stereo.launch bias_sensitivity:=3
```

To check exposure/gain/bias interactively without recording (auto-detects which
cameras are plugged in):

```bash
rosrun rgb_event_camera_system preview_exposure.sh [rgb_exposure_ms] [rgb_gain] [--bias 0-4]
```

### Launch Intel RealSense (D455 / D435i / D435)

Driver: `ros-noetic-realsense2-camera` (in the `camera_driver` Docker image). Colour only by
default, auto-exposure off, IR projector off (`emitter:=0`) so it doesn't trigger events on a nearby event camera.
`camera:=` sets the topic namespace — use the model name (`d455`, `d435i`, `d435`); the recording
scripts detect it automatically.

```bash
roslaunch rgb_event_camera_system realsense.launch camera:=d435i view:=true            # 1280x720 @ 30 fps
roslaunch rgb_event_camera_system realsense.launch camera:=d435i fps:=15 depth:=true   # + aligned depth
rostopic hz /d435i/color/image_raw
```

Auto-exposure is **off** by default; set `exposure:=` (units of 0.1 ms, default 100 = 10 ms) and
`gain:=` (0–128, default 64), or `auto_exposure:=true`. Fine-tune live with
`rosrun rqt_reconfigure rqt_reconfigure` (`/<camera>/rgb_camera`).

| Model | Colour shutter | Colour fps at 1280x720 | Note |
|---|---|---|---|
| D455 | global | 5 / 15 / 30 | best for calibration with a moving board |
| D435i | **rolling** | 6 / 15 / 30 | hold the board still at each pose when calibrating |

**RealSense Viewer (host, not Docker):** built from source in `~/eventrec/librealsense` (v2.59.2,
libusb backend — no kernel patches needed): `realsense-viewer`. Close it before starting a
recording; only one program can open the camera. Don't accept firmware updates it offers unless
needed — the Docker driver is librealsense 2.50.

### Check Topics

```bash
rostopic list
# Expected:
#   /rgb/image_raw              — RGB camera (25 fps)
#   /dvxplorer_left/events      — Left event camera
#   /dvxplorer_left/imu         — Left DVX IMU
#   /dvxplorer_right/events     — Right event camera
#   /dvxplorer_right/imu        — Right DVX IMU

rostopic hz /rgb/image_raw /dvxplorer_left/events
```

### RGB Camera Parameters

| Parameter | Default | Range | Notes |
|-----------|---------|-------|-------|
| `rgb_exposure_us` | 20000 | 26 -- 39840 | Exposure in microseconds (max ~40 ms at 25 fps) |
| `rgb_gain` | 1.0 | 1.0 -- 24.0 | Higher gain = brighter but more noise |
| `rgb_gamma` | 2.2 | 1.0+ | 1.0 = linear/dark, 2.2 = sRGB-like/natural |

---

## Recording

### Native (on Jetson or Ubuntu 20.04 host)

```bash
# Usage: record.sh [exposure_ms] [duration_s] [label]
rosrun rgb_event_camera_system record.sh 20 30 my_recording
rosrun rgb_event_camera_system record.sh 5           # 5 ms, unlimited
```

### Docker (inside container)

```bash
./scripts/record_docker.sh 20 30 my_recording
./scripts/record_docker.sh 25 60 indoor --preview
RGB_GAIN=2.0 ./scripts/record_docker.sh 15 30 fast_pass
```

Bags are saved to `~/bags/` on the host (native) or `/bags/` in the container.

### Calibration recording: RealSense + Prophesee EVK4 (Docker)

1. On the host, check the SharedSSD is mounted (otherwise recordings fill the system disk), then
   start the container:
   ```bash
   df -h /mnt/1tb                         # must show /dev/nvme0n1p2, not the root disk
   cd ~/eventrec/event_cam_setup
   ./run_camera_driver.sh /mnt/1tb/bags   # /calib = /mnt/1tb/calibration, /bags = /mnt/1tb/bags
   ```
2. Inside the container, start the recorder. It detects the RealSense model and the EVK4, starts the
   colour stream and waits:
   ```bash
   rosrun rgb_event_camera_system record_calib_realsense_evk4.sh 15            # 15 fps
   RS_EXPOSURE=50 RS_GAIN=80 rosrun rgb_event_camera_system record_calib_realsense_evk4.sh 15   # 5 ms
   ```
3. Press **ENTER** to start recording (the EVK4 opens and a preview window appears), move the board
   slowly through the view of both cameras, then **Ctrl-C** to stop. The output folder is printed.

Writes to `$CALIB_DIR/calib_<cam>_evk4_<timestamp>/` (`/calib` in the container), `<cam>` = `d435i`, `d455`, …:

| File | Content |
|------|---------|
| `<cam>.bag` | `/<cam>/color/image_raw` (`rgb8`, 1280x720) + `camera_info` |
| `events_evk4.h5` | EVK4 events in e2calib format (`x, y, p, t[us]`), timestamps on host clock |

Then process it with [docs/calibration.md](docs/calibration.md#realsense--evk4).

### RGB-D + events recording: RealSense (colour + depth) + EVK4 (Docker)

For RGB-D + event datasets (e.g. Event6D). Not hardware-synced: both share the host clock (a few ms).
Start the container as in step 1 above, then:

```bash
rosrun rgb_event_camera_system record_rgbd_realsense_evk4.sh 15    # ENTER starts, Ctrl-C stops
RS_EMITTER=1 rosrun rgb_event_camera_system record_rgbd_realsense_evk4.sh 15   # IR projector on
```

Writes to `$BAG_DIR/rgbd_<cam>_evk4_<timestamp>/` (`/bags` in the container):

| File | Content |
|------|---------|
| `<cam>.bag` | `/<cam>/color/image_raw`, `/<cam>/aligned_depth_to_color/image_raw` (16-bit mm, aligned to colour), both `camera_info`, `/tf_static` |
| `events_evk4.h5` | EVK4 events (`x, y, p, t[us]`), timestamps on host clock |

The IR projector is **off** by default (all scripts, `emitter:=0`): when on, about 90 % of EVK4 events are its dot
pattern (24.6 vs 1.8 M events/s measured with the D455). Without it, depth is weaker on textureless
surfaces. About 35 MB/s of bag at 15 fps — use `/bags` on the SharedSSD.

`run_camera_driver.sh` mounts this package into the container (`SETUP_PKG`, default
`~/eventrec/RGB_Event_Camera_Setup/src/rgb_event_camera_system`), so `rosrun` finds it.
The EVK4 is read through eventcv (no ROS driver) and written straight to H5, so the bag → H5
conversion step is skipped.

### Recorded Topics

| Topic | Type | Description |
|-------|------|-------------|
| `/rgb/image_raw` | `sensor_msgs/Image` | RGB camera (25 fps) |
| `/dvxplorer_left/events` | `dvs_msgs/EventArray` | Left event camera |
| `/dvxplorer_left/imu` | `sensor_msgs/Imu` | Left DVX IMU |
| `/dvxplorer_right/events` | `dvs_msgs/EventArray` | Right event camera |
| `/dvxplorer_right/imu` | `sensor_msgs/Imu` | Right DVX IMU |

---

## Visualization

Works on any machine with Docker — no ROS host installation needed:

```bash
./scripts/visualize_bag.sh ~/bags/my_recording.bag
# Opens RViz with RGB and event stream panels (red=ON, blue=OFF)
# Stop: docker stop ros_viz
```

### Export Bag to Video

```bash
./scripts/export_bag_video.sh ~/bags/my_recording.bag ./export 1.5
# Exports rgb.mp4 and events_left.mp4 (1.5x brightness)
```

### Preview Jetson Cameras from PC

```bash
./scripts/preview_jetson.sh <jetson_ip> [pc_ip]
# Opens RViz on PC subscribing to Jetson's ROS master
```

---

## Calibration

Multi-camera calibration using e2calib (event-to-frame reconstruction) and Kalibr:

1. Record a calibration bag with a checkerboard visible to all cameras
2. Convert event topics to H5
3. Reconstruct event frames with e2calib
4. Extract RGB frames
5. Run Kalibr multi-camera calibration

See [docs/calibration.md](docs/calibration.md) for the full step-by-step workflow.

---

## Troubleshooting

Common issues and fixes:

- IDS camera not detected (uEye daemon, GenTL path, USB hub LPM resets, half-configured package)
- DVXplorer not detected (libcaer, serial numbers, USB)
- Missing ROS topics (workspace sourcing, ROS_MASTER_URI)
- Rosbag buffer overflow
- RViz shows "No Image"
- Kalibr optimization failures
- e2calib GPU out of memory

See [docs/troubleshooting.md](docs/troubleshooting.md).

---

## Documentation

| Document | Content |
|----------|---------|
| [Installation](docs/installation.md) | Docker and native setup (ROS, DVXplorer, IDS camera) |
| [ROS Workspace & Recording](docs/ros-workspace.md) | Workspace layout, launching, recording |
| [Calibration Workflow](docs/calibration.md) | RGB + stereo event camera calibration with e2calib + Kalibr |
| [Troubleshooting](docs/troubleshooting.md) | Common issues and fixes |

---

## Repository Scope

This repository provides the **generic setup, launch, and recording infrastructure** for an RGB + stereo event camera system.

**Included:** ROS launch files, recording/visualization scripts, Docker workflow, driver installation docs, calibration workflow, troubleshooting.

**Not included:** Experiment protocols, data annotation pipelines, dataset formats, object detection models, research results, recorded data, or analysis scripts. Research-specific tooling is maintained separately.

---

## Contributors

- Lokeshwaran Manohar — current maintainer
- Shrutarv Awasthi
- Anas Gouda

---

## License

MIT — see [LICENSE](LICENSE).
