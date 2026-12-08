#!/usr/bin/env python3
"""
Record the Prophesee EVK4 (via eventcv) straight to an e2calib-format H5 (x, y, p, t[us]),
with timestamps shifted onto host wall-clock time so they line up with rosbag stamps
(e.g. the RealSense colour images). Skips the bag->H5 conversion step entirely.

Usage:
    evk4_record_h5.py OUT.h5 [--serial 00052259] [--no-view]
Stop with Ctrl-C (or SIGTERM).

ponytail: software time sync. offset = min over windows of (host_now - last_event_t), i.e. the
lowest-latency window wins; residual error is a few ms of USB latency. Fine for calibration with a
slowly moving / paused board. Hardware sync (EVK4 trigger-in) only if you need sub-ms alignment.
"""
import argparse
import signal
import time

import cv2
import eventcv as ecv
import h5py
import numpy as np

ap = argparse.ArgumentParser()
ap.add_argument("out")
ap.add_argument("--serial", default=None)
ap.add_argument("--no-view", action="store_true")
args = ap.parse_args()

stop = False
def _stop(*_):
    global stop
    stop = True
signal.signal(signal.SIGINT, _stop)
signal.signal(signal.SIGTERM, _stop)

f = h5py.File(args.out, "w")
ds = {k: f.create_dataset(k, shape=(0,), maxshape=(None,), dtype=dt, chunks=(1 << 20,))
      for k, dt in (("x", "u2"), ("y", "u2"), ("p", "u1"), ("t", "i8"))}
n = 0
offset_us = None
last_view = 0.0

with ecv.stream(serial=args.serial, dt_ms=10) as cam:
    print(f"[evk4] recording -> {args.out}  (Ctrl-C to stop)", flush=True)
    while not stop:
        win = cam.read(timeout_ms=200)
        if win is None:
            continue
        host_us = time.time() * 1e6
        a = win.numpy()  # N x 4 uint64: x, y, t[us, device clock], p
        if not len(a):
            continue
        cand = int(host_us) - int(a[-1, 2])
        offset_us = cand if offset_us is None else min(offset_us, cand)

        m = n + len(a)
        for k in ds:
            ds[k].resize((m,))
        ds["x"][n:m] = a[:, 0]
        ds["y"][n:m] = a[:, 1]
        ds["t"][n:m] = a[:, 2]
        ds["p"][n:m] = a[:, 3] > 0
        n = m

        if not args.no_view and host_us - last_view > 50e3:  # ~20 Hz preview
            w, h = win.sensor_size
            img = np.zeros((h, w), np.uint8)
            img[a[:, 1], a[:, 0]] = 255
            cv2.imshow("EVK4", img)
            cv2.waitKey(1)
            last_view = host_us

# Shift device time onto host wall-clock (same clock rosbag stamps with).
print(f"[evk4] {n} events, applying host offset {offset_us} us ...", flush=True)
step = 1 << 24
for i in range(0, n, step):
    ds["t"][i:i + step] = ds["t"][i:i + step] + offset_us
f["t"].attrs["host_offset_us"] = offset_us or 0
f.close()
print(f"[evk4] saved {args.out}", flush=True)
