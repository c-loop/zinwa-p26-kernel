#!/usr/bin/env python3
"""Check prebuilt vendor .ko files against a kernel Module.symvers.

For every module, read its __versions section with
`modprobe --dump-modversions` and compare each required symbol CRC with the
CRC exported by the rebuilt kernel. Also print each module's vermagic.

Symbols that are not in Module.symvers may be exported by another vendor
module; those are reported separately instead of treated as hard failures.
"""
import os
import subprocess
import sys


def load_symvers(path):
    syms = {}
    with open(path, "r", errors="replace") as f:
        for line in f:
            p = line.split()
            if len(p) >= 2 and p[0].startswith("0x"):
                syms[p[1]] = p[0].lower()
    return syms


def dump_versions(ko):
    try:
        out = subprocess.check_output(
            ["modprobe", "--dump-modversions", ko],
            stderr=subprocess.DEVNULL, text=True)
    except Exception as e:
        return None, str(e)
    req = {}
    for line in out.splitlines():
        p = line.split()
        if len(p) >= 2 and p[0].startswith("0x"):
            req[p[1]] = p[0].lower()
    return req, None


def vermagic(ko):
    try:
        return subprocess.check_output(
            ["modinfo", "-F", "vermagic", ko],
            stderr=subprocess.DEVNULL, text=True).strip()
    except Exception:
        return "?"


def main():
    if len(sys.argv) < 3:
        print("usage: verify-vendor-modules.py MODULE.symvers MODULE_DIR [MODULE_DIR...]")
        return 2
    syms = load_symvers(sys.argv[1])
    kos = []
    for root in sys.argv[2:]:
        for dirpath, _, files in os.walk(root):
            for f in files:
                if f.endswith(".ko"):
                    kos.append(os.path.join(dirpath, f))
    kos.sort()
    print(f"kernel exported symbols: {len(syms)}")
    print(f"vendor modules         : {len(kos)}")

    bad = 0
    unknown = 0
    checked = 0
    for ko in kos:
        req, err = dump_versions(ko)
        if req is None:
            print(f"SKIP {ko}: {err}")
            continue
        mod_bad = []
        mod_unknown = []
        for s, crc in req.items():
            if s in syms:
                checked += 1
                if syms[s] != crc:
                    mod_bad.append((s, crc, syms[s]))
            else:
                mod_unknown.append(s)
        if mod_bad or mod_unknown:
            print(f"\n{os.path.relpath(ko)}")
            print(f"  vermagic: {vermagic(ko)}")
            for s, want, got in mod_bad:
                print(f"  CRC MISMATCH {s}: module wants {want}, kernel has {got}")
            if mod_unknown:
                print(f"  symbols not exported by vmlinux ({len(mod_unknown)}): "
                      + ", ".join(mod_unknown[:12])
                      + (" ..." if len(mod_unknown) > 12 else ""))
        bad += len(mod_bad)
        unknown += len(mod_unknown)

    print(f"\nchecked symbol references: {checked}")
    print(f"CRC mismatches           : {bad}")
    print(f"references to module-only symbols: {unknown}")
    if bad:
        print("RESULT: FAIL (vendor module CRC mismatch)")
        return 1
    print("RESULT: PASS (no CRC mismatch against vmlinux exports)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
