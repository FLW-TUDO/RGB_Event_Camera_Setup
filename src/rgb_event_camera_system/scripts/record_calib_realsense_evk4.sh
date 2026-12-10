#!/usr/bin/env bash
# Calibration recording for a RealSense (colour) + Prophesee EVK4, INSIDE the camera_driver container.
# The RealSense model is detected over USB (D455 / D435i / D435) and used as the name <cam>:
#   colour      -> ${OUT}/<cam>.bag          (/<cam>/color/image_raw)
#   EVK4 events -> ${OUT}/events_evk4.h5     (e2calib format, host-clock timestamps)
#
# Usage: rosrun rgb_event_camera_system record_calib_realsense_evk4.sh [fps] [--no-view]
#   fps: 15 (default) or 30; also 6 (D435i) / 5 (D455)
#   RS_EXPOSURE (0.1 ms units, default 100 = 10 ms), RS_GAIN (0-128, default 64); auto-exposure is off
#   DEPTH=true also records aligned depth (+ camera_info, tf_static); IR projector off by default (RS_EMITTER=1 turns it on)
#   OUT_ROOT / PREFIX choose the output folder (default ${CALIB_DIR:-/calib}/calib_<cam>_evk4_<time>)
# Press ENTER to start recording, Ctrl-C to stop.

set -e
FPS="${1:-15}"
VIEW=true
for a in "$@"; do [ "$a" = "--no-view" ] && VIEW=false; done
[ -n "$DISPLAY" ] || VIEW=false

# USB product id -> model name (used for topic namespace, bag and folder names)
CAM=""
lsusb | grep -q "8086:0b5c" && CAM=d455
lsusb | grep -q "8086:0b3a" && CAM=d435i
lsusb | grep -q "8086:0b07" && CAM=d435
[ -n "$CAM" ] || { echo "ERROR: no RealSense D455/D435i/D435 found (lsusb 8086:0b5c/0b3a/0b07)"; exit 1; }
lsusb | grep -q -E "04b4:00f[45]" || { echo "ERROR: EVK4 not found (lsusb 04b4:00f4/00f5)"; exit 1; }

DEPTH="${DEPTH:-false}"
OUT="${OUT_ROOT:-${CALIB_DIR:-/calib}}/${PREFIX:-calib}_${CAM}_evk4_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$OUT"
HERE="$(cd "$(dirname "$0")" && pwd)"

echo "============================================"
echo " Recording: ${CAM} @ ${FPS} fps (exposure ${RS_EXPOSURE:-100} x0.1ms, depth ${DEPTH}) + EVK4"
echo "  Output: ${OUT}"
echo "============================================"

roscore & ROSCORE_PID=$!
sleep 2
roslaunch rgb_event_camera_system realsense.launch camera:="$CAM" fps:="$FPS" view:="$VIEW" \
    exposure:="${RS_EXPOSURE:-100}" gain:="${RS_GAIN:-64}" \
    depth:="$DEPTH" emitter:="${RS_EMITTER:-0}" & LAUNCH_PID=$!

cleanup() {
    trap - INT TERM
    echo; echo "Stopping..."
    kill -INT $BAG_PID $EVK_PID 2>/dev/null || true
    wait $BAG_PID $EVK_PID 2>/dev/null || true   # let EVK4 finish writing its time offset
    kill $LAUNCH_PID 2>/dev/null || true; sleep 2
    kill $ROSCORE_PID 2>/dev/null || true; wait 2>/dev/null || true
    [ -n "${HOST_UID:-}" ] && chown -R "${HOST_UID}:${HOST_GID}" "$OUT" 2>/dev/null || true
    echo "Saved: ${OUT}/${CAM}.bag  ${OUT}/events_evk4.h5"
    exit 0
}
trap cleanup INT TERM

sleep 5
echo; echo "${CAM} streaming. Press ENTER to start recording (EVK4 opens then)."
read -r

EVK_ARGS=""; [ "$VIEW" = false ] && EVK_ARGS="--no-view"
python3 "$HERE/evk4_record_h5.py" "$OUT/events_evk4.h5" $EVK_ARGS & EVK_PID=$!
TOPICS="/$CAM/color/image_raw /$CAM/color/camera_info /rosout"
[ "$DEPTH" = true ] && TOPICS="$TOPICS /$CAM/aligned_depth_to_color/image_raw /$CAM/aligned_depth_to_color/camera_info /tf_static"
rosbag record --output-name="$OUT/$CAM" --buffsize=4096 --lz4 $TOPICS & BAG_PID=$!
wait $BAG_PID; cleanup
