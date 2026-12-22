#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# fetch-artifacts.sh — 本机无 gh 时用 curl + GitHub REST 拉取 CI artifact / 日志
#
# 用法：
#   export GITHUB_TOKEN=...        # PAT，Actions:Read（fine-grained）或 repo（classic）
#   REPO=owner/OPAirDrop SHA=abc1234 bash kernel-ci/scripts/fetch-artifacts.sh
#   REPO=owner/OPAirDrop SHA=abc1234 PULL_LOG=1 bash kernel-ci/scripts/fetch-artifacts.sh
#
# 参考 amalor §3.2/§3.3：按 head_sha 过滤，不要拿最新 run 当自己的。
set -euo pipefail

REPO="${REPO:?set REPO=owner/name}"
SHA="${SHA:?set SHA=<7..40 char commit>}"
TOKEN="${GITHUB_TOKEN:?set GITHUB_TOKEN}"
OUT="${OUT:-$PWD/artifacts}"
API="https://api.github.com/repos/$REPO"

mkdir -p "$OUT"
H=(-H "Accept: application/vnd.github+json" -H "Authorization: Bearer $TOKEN")

echo "== runs for $SHA =="
curl -sS "${H[@]}" "$API/actions/runs?per_page=20" -o "$OUT/runs.json"
python3 - "$OUT/runs.json" "$SHA" <<'PY' > "$OUT/run_id.txt"
import json, sys
d = json.load(open(sys.argv[1])); t = sys.argv[2]
for r in d.get("workflow_runs", []):
    if r["head_sha"].startswith(t):
        print(r["id"]); break
PY
RID="$(cat "$OUT/run_id.txt")"
[ -n "$RID" ] || { echo "no run for $SHA"; exit 1; }
echo "run_id=$RID"

echo "== artifacts =="
curl -sS "${H[@]}" "$API/actions/runs/$RID/artifacts?per_page=50" -o "$OUT/artifacts.json"
python3 - "$OUT/artifacts.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
for a in d.get("artifacts", []):
    print(f"{a['id']}\t{a['name']}\t{a['size_in_bytes']}\t{a['created_at']}\texpired={a['expired']}")
PY
# 下载每个 artifact
python3 - "$OUT/artifacts.json" <<'PY' > "$OUT/art_ids.txt"
import json, sys
d = json.load(open(sys.argv[1]))
for a in d.get("artifacts", []):
    print(a["id"], a["name"])
PY
while read -r AID NAME; do
    [ -n "$AID" ] || continue
    echo "downloading $NAME ($AID)"
    curl -sSL "${H[@]}" "$API/actions/artifacts/$AID/zip" -o "$OUT/$NAME.zip"
done < "$OUT/art_ids.txt"

if [ "${PULL_LOG:-0}" = "1" ]; then
    echo "== jobs / logs =="
    curl -sS "${H[@]}" "$API/actions/runs/$RID/jobs?per_page=50" -o "$OUT/jobs.json"
    python3 - "$OUT/jobs.json" <<'PY' > "$OUT/job_ids.txt"
import json, sys
d = json.load(open(sys.argv[1]))
for j in d.get("jobs", []):
    print(j["id"], j["name"], j["conclusion"])
PY
    while read -r JID NAME CONC; do
        [ -n "$JID" ] || continue
        echo "log $NAME ($CONC)"
        curl -sSL "${H[@]}" "$API/actions/jobs/$JID/logs" -o "$OUT/job-$JID.log" || true
    done < "$OUT/job_ids.txt"
fi
echo "FETCH_DONE: $OUT"
