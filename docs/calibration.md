⬅️ Back to [Home](index.md)

# Calibration Workflow (RGB + Stereo Event Cameras)

Camera mapping:
- **cam0**: RGB camera
- **cam1**: left event camera (reconstructed frames)
- **cam2**: right event camera (reconstructed frames)

Tools:
- **e2calib** ([uzh-rpg/e2calib](https://github.com/uzh-rpg/e2calib)) — converts event streams to intensity-like frames
- **Kalibr** — multi-camera calibration

---

## Prerequisites

- ROS Noetic sourced (native or Docker)
- `e2calib` cloned at `~/event_camera/e2calib` (`git clone https://github.com/uzh-rpg/e2calib.git ~/event_camera/e2calib`)
- Kalibr Docker image built (`kalibr:latest`) or Kalibr workspace sourced
- Checkerboard target YAML (e.g., `checkerboard_8x6_5cm.yaml`)

---

## Set up a working directory

All steps below use `$CALIB_DIR`. Set this once:

```bash
export CALIB_DIR=~/event_camera/calibration_data/RGB_stereo_event
mkdir -p $CALIB_DIR/reconstructed_event_images
```

---

## Step 1 — Record a Calibration Bag

Keep cameras stationary. Move the checkerboard slowly to cover the full field of view — corners, near/far, different orientations.

```bash
rosbag record \
  /dvxplorer_left/events \
  /dvxplorer_right/events \
  /rgb/image_raw \
  --output-name $CALIB_DIR/events_only.bag
```

---

## Step 2 — Convert Event Topics to H5

> If you have a ROS2 workspace sourced (e.g. ROS2 Humble + colcon workspaces), its packages get prepended to `PYTHONPATH` and shadow the pip-installed ROS1 `rospy`/`rosbag` that `convert.py` needs (specifically `rosgraph_msgs`, causing `ImportError: cannot import name 'Log'`). Clear `PYTHONPATH` for this command to avoid the conflict. `convert.py` also needs `tqdm` (`pip3 install --user tqdm`) even though it's not in `requirements.txt`.

```bash
cd ~/event_camera/e2calib

PYTHONPATH= python3 python/convert.py \
  --topic /dvxplorer_left/events \
  $CALIB_DIR/events_only.bag \
  --output_file $CALIB_DIR/events_left.h5

PYTHONPATH= python3 python/convert.py \
  --topic /dvxplorer_right/events \
  $CALIB_DIR/events_only.bag \
  --output_file $CALIB_DIR/events_right.h5
```

---

## Step 3 — Reconstruct Event Frames

```bash
# Right camera → cam2
python python/offline_reconstruction.py \
  --h5file $CALIB_DIR/events_right.h5 \
  --freq_hz 5 \
  --output_folder $CALIB_DIR/reconstructed_event_images \
  --use_gpu
mv $CALIB_DIR/reconstructed_event_images/e2calib $CALIB_DIR/reconstructed_event_images/cam2

# Left camera → cam1
python python/offline_reconstruction.py \
  --h5file $CALIB_DIR/events_left.h5 \
  --freq_hz 5 \
  --output_folder $CALIB_DIR/reconstructed_event_images \
  --use_gpu
mv $CALIB_DIR/reconstructed_event_images/e2calib $CALIB_DIR/reconstructed_event_images/cam1
```

> Remove `--use_gpu` if no GPU is available. Adjust `--freq_hz` based on checkerboard motion speed — 5 Hz works well for slow movements.

---

## Step 4 — Extract RGB Frames

```bash
PYTHONPATH= python3 scripts/extract_rgb_img_from_bag.py \
  --topic /rgb/image_raw \
  --bag $CALIB_DIR/events_only.bag \
  --output_file $CALIB_DIR/reconstructed_event_images/cam0
```

> Same `PYTHONPATH=` rule as event conversion (see [e2calib docs](https://github.com/uzh-rpg/e2calib)): needed if a ROS2 workspace is sourced, so pip's ROS1 `rosbag` loads instead of colliding with ROS2 packages. Run outside any conda env — this needs the system `rosbag`/`cv2`, not conda packages.

---

## Step 5 — Create Image Bag for Kalibr

Best done inside the Kalibr Docker container rather than a native Kalibr workspace — avoids ROS distro/dependency conflicts entirely.

```bash
docker run -it --rm -v $CALIB_DIR/reconstructed_event_images:/data kalibr:latest

# Inside the container:
rosrun kalibr kalibr_bagcreater --folder /data/ --output-bag /data/images.bag
```

The folder must contain subfolders named `cam0/`, `cam1/`, `cam2/` with images inside.

---

## Step 6 — Run Kalibr Calibration

Same container, with the checkerboard YAML also mounted in (or copied into `$CALIB_DIR` beforehand so it's under `/data`):

```bash
rosrun kalibr kalibr_calibrate_cameras \
  --target /data/checkerboard_8x6_5cm.yaml \
  --models pinhole-radtan pinhole-radtan pinhole-radtan \
  --topics /cam0/image_raw /cam1/image_raw /cam2/image_raw \
  --bag /data/images.bag \
  --bag-freq 5.0 \
  --verbose
```

### Distortion model note

Depending on the DVXplorer lens, try `omni-radtan` instead of `pinhole-radtan` if residuals are high or calibration fails consistently.

---

## Troubleshooting

### Kalibr "Optimization failed"

Increase `timeOffsetPadding` in `kalibr_calibrate_imu_camera.py`. Higher value = more robust but slower. Too low causes the optimizer to cross knot boundaries.

### High reprojection error on event cameras

- Ensure `--freq_hz` is low enough that checkerboard corners are sharp in reconstructed frames
- Check that cam1/cam2 folders contain enough images with visible corners

---

## RealSense + EVK4

Camera mapping: **cam0** = RealSense colour (D435i / D455), **cam1** = EVK4 (reconstructed frames).
Below, `$CAM` is the model name the recorder detected (`d435i`, `d455`, …): it is in the folder name,
the bag name and the topic.

### Is hardware sync needed?

Not for intrinsics/extrinsics. Kalibr pairs images by timestamp, so both cameras only need the
**same clock**, and the board must not move much within the residual sync error:

- The recorder maps EVK4 device time onto host time (software sync, a few ms error); the RealSense
  bag is on host time too. Events are reconstructed exactly at the RealSense frame times (below).
- Move the board **slowly**, or pause at each pose — then a few ms of offset is irrelevant.
- RealSense fps is free to choose (15/30). It doesn't affect accuracy, only how many frames you get;
  15 fps is plenty. Keep exposure short (auto-exposure off) to avoid motion blur.
- **D435i colour is rolling shutter:** rows are exposed at different times, so a moving board
  distorts. Hold the board still at each pose (stop-and-go), not continuous motion.
- Hardware sync (RealSense sync pin → EVK4 trigger-in) only matters for sub-ms alignment of moving
  scenes, e.g. later data fusion — not for calibration. Camera–IMU calibration is the exception
  where time offset matters, and Kalibr estimates it there anyway.

### 1 — Record

Inside the `camera_driver` container (cameras fixed, board moved slowly across the full FOV of both):

```bash
rosrun rgb_event_camera_system record_calib_realsense_evk4.sh 15
export CAM=d435i                                            # model the recorder detected
export CALIB_DIR=/mnt/1tb/calibration/calib_${CAM}_evk4_<timestamp>   # printed at the end (/calib/... in the container)
```

### 2 — Extract RealSense frames → cam0

```bash
mkdir -p $CALIB_DIR/images
python3 scripts/extract_rgb_img_from_bag.py \
  --topic /$CAM/color/image_raw --bag $CALIB_DIR/$CAM.bag --output_file $CALIB_DIR/images/cam0
```

### 3 — Reconstruct EVK4 frames at the RealSense timestamps → cam1

```bash
# RealSense frame times (us) that fall inside the EVK4 recording
python3 -c "
import h5py, os, sys
d = sys.argv[1]; t = h5py.File(d + '/events_evk4.h5')['t']; t0, t1 = t[0], t[-1]
ts = sorted(int(f[:-4]) // 1000 for f in os.listdir(d + '/images/cam0'))
open(d + '/cam0_ts.txt', 'w').write('\n'.join(str(x) for x in ts if t0 < x < t1))
" $CALIB_DIR

cd ~/event_camera/e2calib
python python/offline_reconstruction.py \
  --h5file $CALIB_DIR/events_evk4.h5 --height 720 --width 1280 \
  --timestamps_file $CALIB_DIR/cam0_ts.txt \
  --output_folder $CALIB_DIR/images --use_gpu
mv $CALIB_DIR/images/e2calib $CALIB_DIR/images/cam1
```

### 4 — Subsample matched pairs

Don't use Kalibr's `--bag-freq`: it thins out each camera separately, so the remaining frames
no longer match in time ("Cameras are not connected through mutual observations"). Keep every
4th matched pair instead (hardlinks, no extra disk):

```bash
mkdir -p $CALIB_DIR/kalibr && cp ~/eventrec/calib_board/aprilgrid_6x6_88mm.yaml $CALIB_DIR/kalibr/
python3 - $CALIB_DIR <<'PY'
import os, sys
d = sys.argv[1]; src, dst = d + '/images', d + '/kalibr/pairs'
cam0 = {f[:16]: f for f in os.listdir(src + '/cam0')}            # key: microseconds
pairs = sorted((f, cam0[f[:16]]) for f in os.listdir(src + '/cam1') if f[:16] in cam0)
for c in ('cam0', 'cam1'): os.makedirs(f'{dst}/{c}', exist_ok=True)
for f1, f0 in pairs[::4]:
    for c, f in (('cam0', f0), ('cam1', f1)):
        p = f'{dst}/{c}/{f}'; os.path.exists(p) or os.link(f'{src}/{c}/{f}', p)
print(len(pairs[::4]), 'pairs kept')
PY
```

### 5 — Kalibr

The `kalibr:latest` entrypoint ignores commands, so override it:

```bash
docker run --rm -v $CALIB_DIR/kalibr:/data --entrypoint bash kalibr:latest -c '
  source /catkin_ws/devel/setup.bash && cd /data && export KALIBR_MANUAL_FOCAL_LENGTH_INIT=0
  rosrun kalibr kalibr_bagcreater --folder /data/pairs --output-bag /data/pairs.bag
  rosrun kalibr kalibr_calibrate_cameras --target /data/aprilgrid_6x6_88mm.yaml \
    --models pinhole-radtan pinhole-radtan --topics /cam0/image_raw /cam1/image_raw \
    --bag /data/pairs.bag --dont-show-report'
```

Result: `kalibr/pairs-camchain.yaml` (intrinsics + `T_cn_cnm1`), report in `pairs-report-cam.pdf`.
Aim for reprojection error below ~0.5 px (RealSense) / ~1 px (EVK4). Higher → hold the board still
at each pose, fill the EVK4's narrow view, and cover the image corners.
