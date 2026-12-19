"""Compare views of a single NumPy allocation with the MoonBit CLI.

Run from a checkout with Python 3.10+, NumPy and moon on PATH.
No absolute addresses, array contents or Python objects go to the CLI.
"""

import argparse
import json
import subprocess
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]


def offset(base, view):
    return view.ctypes.data - base.ctypes.data


def descriptor(base, view):
    shape = ",".join(map(str, view.shape))
    steps = ",".join(map(str, view.strides))
    return f"{shape}:{steps}:{offset(base, view)}:{view.itemsize}"


def contains(base, view, coordinate, byte):
    index = list(map(int, coordinate))
    if len(index) != view.ndim or any(
        i < 0 or i >= n for i, n in zip(index, view.shape)
    ):
        return False
    first = offset(base, view) + sum(i * s for i, s in zip(index, view.strides))
    return first <= byte < first + view.itemsize


def compare(base, label, left, right, backend):
    # Both arrays below are constructed from base. Comparing unrelated
    # allocations by relative offset would produce meaningless results.
    command = [
        "moon", "run", "cmd/main", "--target", backend, "--", str(base.nbytes),
        descriptor(base, left), descriptor(base, right),
    ]
    result = subprocess.run(command, cwd=ROOT, check=True, capture_output=True, text=True)
    report = json.loads(result.stdout)
    for side in ("left", "right"):
        if report[side]["out_of_bounds"] is not None:
            raise ValueError(f"{label} unexpected bounds violation on {side}")
    expected = "overlap" if np.shares_memory(left, right) else "disjoint"
    between = report["between"]
    if expected != between["status"]:
        raise ValueError(f"{label} expected {expected}, got {between}")
    if expected == "overlap":
        for side, view in [("left", left), ("right", right)]:
            if not contains(base, view, between[side], int(between["byte"])):
                raise ValueError(f"{label} invalid {side} coordinate in {between}")
    print(label, json.dumps(between))


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--target", choices=["wasm-gc", "js"], default="wasm-gc")
    backend = args.parse_args().target
    storage = np.arange(512, dtype=np.uint8)
    image = storage.view(np.uint32).reshape(8, 16)
    for name, a, b in [
        ("even and odd pixels", image[:, ::2], image[:, 1::2]),
        ("transposed crop", image[2:6, 3:9].T, image[5:, 8:]),
        ("backward rows", image[::-2, :4], image[1::2, 3:7]),
        ("shared input", np.broadcast_to(image[0, :4], (8, 4)), image[:, 2:3]),
        ("empty crop", image[2:2, :], image),
        ("one byte in common", image[0, ::2], storage[19:21].view(np.uint16)),
        ("inside a gap", image[0, ::2], storage[20:22].view(np.uint16)),
    ]:
        compare(storage, name, a, b, backend)


if __name__ == "__main__":
    main()
