#!/usr/bin/env bash
# RGB-D + events recording (e.g. for Event6D), INSIDE the camera_driver container. Not hardware-synced:
# D455 and EVK4 share the host clock (software sync, a few ms).
#   ${OUT}/d455.bag        colour + depth aligned to colour (+ camera_info, tf_static)
#   ${OUT}/events_evk4.h5  EVK4 events (x, y, p, t[us] on host clock)
#
# Usage: rosrun rgb_event_camera_system record_rgbd_d455_evk4.sh [d455_fps] [--no-view]
#   Output: ${BAG_DIR:-/bags}/rgbd_d455_evk4_<time>/
#   IR projector is OFF by default: when on, ~90% of EVK4 events are its pattern (24.6 vs 1.8 Mev/s
#   measured). D455_EMITTER=1 turns it on (better depth on textureless surfaces, noisy events).
#   Same env knobs as record_calib_d455_evk4.sh (D455_EXPOSURE, D455_GAIN).
D455_EMITTER="${D455_EMITTER:-0}" DEPTH=true OUT_ROOT="${BAG_DIR:-/bags}" PREFIX=rgbd_d455_evk4 \
    exec "$(dirname "$0")/record_calib_d455_evk4.sh" "$@"
