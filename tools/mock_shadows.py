#!/usr/bin/env python3
"""Pretend to be TouchDesigner: send fake shadows to the game over UDP.

Lets you test the whole UDP path without a camera or projector.
Run the game, then:   python3 tools/mock_shadows.py
Standard library only. Ctrl+C to stop.
"""
import argparse
import math
import socket
import time

W, H = 160, 90


def make_mask(t: float) -> bytearray:
    m = bytearray(W * H)

    def rect(x0, y0, x1, y1):
        for y in range(max(0, y0), min(H, y1)):
            for x in range(max(0, x0), min(W, x1)):
                m[y * W + x] = 1

    rect(0, 82, 160, 90)            # turntable base: a floor
    rect(28, 66, 44, 82)            # a block
    rect(64, 50, 74, 82)            # a tall block
    rect(84, 56, 120, 59)           # a chopstick lying across
    bob = int(12 * math.sin(t))     # a "hand" moving up and down
    rect(128, 52 + bob, 150, 57 + bob)
    return m


def pack(mask: bytearray) -> bytes:
    """Same layout as numpy.packbits: row-major, most significant bit first."""
    out = bytearray(W * H // 8)
    for i, v in enumerate(mask):
        if v:
            out[i >> 3] |= 0x80 >> (i & 7)
    return bytes(out)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=9001)
    ap.add_argument("--fps", type=float, default=30.0)
    ap.add_argument("--seconds", type=float, default=0, help="stop after this long (0 = forever)")
    args = ap.parse_args()

    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    start = time.time()
    print(f"Sending fake shadows to {args.host}:{args.port} at {args.fps:g} fps. Ctrl+C to stop.")
    try:
        while True:
            t = time.time() - start
            if args.seconds and t > args.seconds:
                break
            sock.sendto(pack(make_mask(t)), (args.host, args.port))
            time.sleep(1.0 / args.fps)
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
