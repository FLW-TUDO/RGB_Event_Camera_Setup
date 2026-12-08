#!/usr/bin/env bash
# RGB-D + events recording (e.g. for Event6D), INSIDE the camera_driver container. Not hardware-synced:
# RealSense and EVK4 share the host clock (software sync, a few ms). RealSense model auto-detected (<cam>).
#   ${OUT}/<cam>.bag       colour + depth aligned to colour (+ camera_info, tf_static)
#   ${OUT}/events_evk4.h5  EVK4 events (x, y, p, t[us] on host clock)
#
# Usage: rosrun rgb_event_camera_system record_rgbd_realsense_evk4.sh [fps] [--no-view]
#   Output: ${BAG_DIR:-/bags}/rgbd_<cam>_evk4_<time>/
#   IR projector is OFF by default: when on, ~90% of EVK4 events are its pattern (24.6 vs 1.8 Mev/s
#   measured with the D455). RS_EMITTER=1 turns it on (better depth on textureless surfaces, noisy events).
#   Same env knobs as record_calib_realsense_evk4.sh (RS_EXPOSURE, RS_GAIN).
RS_EMITTER="${RS_EMITTER:-0}" DEPTH=true OUT_ROOT="${BAG_DIR:-/bags}" PREFIX=rgbd \
    exec "$(dirname "$0")/record_calib_realsense_evk4.sh" "$@"
