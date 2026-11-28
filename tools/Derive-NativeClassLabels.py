"""Derive the engine-native ODF classLabel set from the installed game.

A classLabel normally names a parent ODF (`classLabel = "building"` ->
`building.odf`). Some labels are instead C++ class registrations in the engine
and ship with no ODF anywhere; treating those as missing parents rejects
legitimate Stock/VRV objects.

Derivation, in this order:
  1. Index every loose .odf under the Stock install and the VRV checkout.
  2. Keep labels for which no `<label>.odf` exists in that universe.
  3. Keep only labels that appear as a NUL-terminated ASCII string in
     `battlezone2.exe` (the engine class table).
  4. Report the rest separately: those are genuine unresolved inheritances.

The engine-string test is not a coincidence detector for ordinary labels: only
a few percent of ODF-backed labels match, while almost every parentless label
does.

Usage:
  py -3.11 tools/Derive-NativeClassLabels.py \
      --game-dir "V:/__STORE_V/_SOFT/Steam/steamapps/common/BZ2R" \
      --vrv-dir  "V:/___VAC/__K/__CODE/_MISC/_BZDECOMP/vrv"

Exit code 0 prints the verified GDScript constant; 2 reports a usage error.
"""
import argparse
import os
import re
import sys
from collections import Counter

LABEL_RE = re.compile(r'^\s*classLabel\s*=\s*"?([A-Za-z0-9_\-\.]+)"?', re.I)
SECTION_RE = re.compile(r"^\s*\[([^\]]+)\]")


def collect_odf_paths(roots):
    paths = []
    for root in roots:
        for dirpath, _dirnames, filenames in os.walk(root):
            for name in filenames:
                if name.lower().endswith(".odf"):
                    paths.append(os.path.join(dirpath, name))
    return paths


def read_class_label(path):
    section = ""
    try:
        with open(path, "r", encoding="latin-1") as handle:
            for line in handle:
                stripped = line.strip()
                if not stripped or stripped.startswith(";"):
                    continue
                section_match = SECTION_RE.match(stripped)
                if section_match:
                    section = section_match.group(1).lower()
                    continue
                if section == "gameobjectclass":
                    label_match = LABEL_RE.match(stripped)
                    if label_match:
                        return label_match.group(1).lower()
    except OSError:
        return None
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game-dir", required=True, help="Installed Battlezone Combat Commander directory")
    parser.add_argument("--vrv-dir", default="", help="Optional VRV reference checkout")
    parser.add_argument("--engine", default="", help="Engine executable (defaults to <game-dir>/battlezone2.exe)")
    args = parser.parse_args()

    engine_path = args.engine or os.path.join(args.game_dir, "battlezone2.exe")
    if not os.path.isfile(engine_path):
        print("Engine executable not found: %s" % engine_path, file=sys.stderr)
        return 2
    roots = [args.game_dir] + ([args.vrv_dir] if args.vrv_dir else [])

    odf_paths = collect_odf_paths(roots)
    if not odf_paths:
        print("No ODF files found under the supplied roots.", file=sys.stderr)
        return 2
    existing = {os.path.basename(path).lower() for path in odf_paths}
    labels = Counter()
    for path in odf_paths:
        label = read_class_label(path)
        if label:
            labels[label] += 1

    binary = open(engine_path, "rb").read()
    parentless = {label: count for label, count in labels.items() if (label + ".odf") not in existing}
    native = {}
    unresolved = {}
    for label, count in parentless.items():
        needle = label.encode("ascii", "ignore")
        if needle and (needle + b"\x00") in binary:
            native[label] = count
        else:
            unresolved[label] = count

    backed = [label for label in labels if (label + ".odf") in existing]
    coincidental = [label for label in backed if (label.encode() + b"\x00") in binary]

    print("# odf_files=%d distinct_labels=%d parentless=%d engine_verified=%d unresolved=%d"
          % (len(odf_paths), len(labels), len(parentless), len(native), len(unresolved)))
    print("# control: %d of %d ODF-backed labels also appear in the engine binary (%.1f%%)"
          % (len(coincidental), len(backed), 100.0 * len(coincidental) / max(1, len(backed))))
    print("const ENGINE_NATIVE_CLASS_LABELS := [")
    line = "\t"
    for label in sorted(native):
        entry = '"%s", ' % label
        if len(line) + len(entry) > 88:
            print(line.rstrip())
            line = "\t"
        line += entry
    if line.strip():
        print(line.rstrip())
    print("]")
    if unresolved:
        print("# unresolved (not an engine class, no parent ODF): %s"
              % ", ".join("%s(%d)" % (label, count) for label, count in sorted(unresolved.items())))
    return 0


if __name__ == "__main__":
    sys.exit(main())
