#!/usr/bin/env python3
"""Compare two Linux kernel Module.symvers files.

Every symbol exported by the baseline kernel must keep the same CRC in the
patched kernel, otherwise prebuilt vendor modules refuse to load.
New symbols are fine. Missing or changed symbols are ABI breaks.
"""
import sys


def load(path):
    syms = {}
    with open(path, "r", errors="replace") as f:
        for line in f:
            p = line.split()
            if len(p) >= 2 and p[0].startswith("0x"):
                syms[p[1]] = p[0].lower()
    return syms


def main():
    if len(sys.argv) != 3:
        print("usage: verify-symvers.py BASELINE.symvers PATCHED.symvers")
        return 2
    base = load(sys.argv[1])
    patched = load(sys.argv[2])
    common = set(base) & set(patched)
    changed = sorted(s for s in common if base[s] != patched[s])
    missing = sorted(set(base) - set(patched))
    new = sorted(set(patched) - set(base))

    print(f"baseline symbols : {len(base)}")
    print(f"patched symbols  : {len(patched)}")
    print(f"common symbols   : {len(common)}")
    print(f"new symbols      : {len(new)}")
    print(f"missing symbols  : {len(missing)}")
    print(f"changed CRCs     : {len(changed)}")

    for s in changed:
        print(f"  CRC CHANGED {s}: {base[s]} -> {patched[s]}")
    for s in missing:
        print(f"  MISSING {s} (baseline {base[s]})")
    for s in new[:40]:
        print(f"  new {s} = {patched[s]}")
    if len(new) > 40:
        print(f"  ... {len(new) - 40} more new symbols")

    if changed or missing:
        print("RESULT: FAIL (ABI break)")
        return 1
    print("RESULT: PASS (all baseline exported symbols unchanged)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
