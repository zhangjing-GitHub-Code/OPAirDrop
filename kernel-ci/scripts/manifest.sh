#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# manifest.sh — 生成产物清单（vermagic / __versions 条数 / SHA256 / commit）
set -euo pipefail

OUT_DIR="${OUT_DIR:?set OUT_DIR}"
MANIFEST_JSON="$OUT_DIR/manifest.json"
MANIFEST_TXT="$OUT_DIR/manifest.txt"

python3 - "$OUT_DIR" "$MANIFEST_JSON" "$MANIFEST_TXT" <<'PY'
import hashlib, json, os, re, subprocess, sys, datetime

out_dir, mjson, mtxt = sys.argv[1:4]
meta = {
    "generated_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "github": {
        "sha": os.environ.get("GITHUB_SHA", ""),
        "ref": os.environ.get("GITHUB_REF", ""),
        "run_id": os.environ.get("GITHUB_RUN_ID", ""),
        "run_number": os.environ.get("GITHUB_RUN_NUMBER", ""),
    },
    "device_vermagic": os.environ.get("DEVICE_VERMAGIC", ""),
    "kernelrelease": os.environ.get("KERNELRELEASE", "6.1.118"),
    "modules": {},
}

def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()

def vermagic(path):
    out = subprocess.run(["strings", path], capture_output=True, text=True).stdout
    m = re.search(r"vermagic=([^\s]+)", out)
    return m.group(1) if m else ""

def modinfo(path, key):
    out = subprocess.run(["modinfo", path], capture_output=True, text=True).stdout
    for line in out.splitlines():
        if line.startswith(key + ":"):
            return line.split(":", 1)[1].strip()
    return ""

def versions_count(path):
    out = subprocess.run(["readelf", "-SW", path], capture_output=True, text=True).stdout
    for line in out.splitlines():
        if "__versions" in line:
            parts = line.split()
            try:
                size = int(parts[parts.index("__versions") + 4], 16)
                return size // 64
            except Exception:
                pass
    return 0

for name in sorted(os.listdir(out_dir)):
    if not name.endswith(".ko"):
        continue
    p = os.path.join(out_dir, name)
    meta["modules"][name] = {
        "sha256": sha256(p),
        "size": os.path.getsize(p),
        "vermagic": vermagic(p),
        "name": modinfo(p, "name"),
        "depends": modinfo(p, "depends"),
        "versions": versions_count(p),
    }

json.dump(meta, open(mjson, "w"), indent=2, ensure_ascii=False)

lines = [
    f"# kernel-sm8650 manifest  ({meta['generated_at']})",
    f"github.sha={meta['github']['sha']}",
    f"github.ref={meta['github']['ref']}",
    f"github.run_number={meta['github']['run_number']}",
    f"kernelrelease={meta['kernelrelease']}",
    f"device_vermagic={meta['device_vermagic']}",
    "",
]
for name, m in meta["modules"].items():
    lines += [
        f"[{name}]",
        f"  sha256={m['sha256']}",
        f"  size={m['size']}",
        f"  vermagic={m['vermagic']}",
        f"  depends={m['depends']}",
        f"  versions={m['versions']}",
    ]
open(mtxt, "w").write("\n".join(lines) + "\n")
print("\n".join(lines))
PY

(cd "$OUT_DIR" && sha256sum *.ko *.gz 2>/dev/null > SHA256SUMS) || true
echo "MANIFEST_DONE"
