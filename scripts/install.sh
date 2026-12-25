#!/usr/bin/env bash
# install.sh: the engine's wheel, checked by its sha256, into .venv, and the two model folders at fixed revisions into models/. About 35 GB.
# Start it again after a break: it goes on where it was. Read Swift's licence first (README, Licences): commercial use has a revenue limit.
set -euo pipefail
cd "$(dirname "$0")/.."
die() { echo "install.sh: $*" >&2; exit 1; }
again="the download did not come through (curl's reason is above); start again, it goes on where it stopped"
for c in python3.12 curl sha256sum nvidia-smi; do command -v "$c" > /dev/null || die "$c is missing. Python 3.12: sudo apt-get install -y python3.12-venv; nvidia-smi comes with the NVIDIA driver (branch 570 or 580; 590 and later no longer support the V100)"; done
free=$(df -B1000000000 --output=avail . | tail -1 | tr -d ' ')
[ "$free" -ge 50 ] || [ -d models ] || die "50 GB of free space are needed here, there are $free"
wheel=1cat_vllm-1.5.1-cp312-cp312-linux_x86_64.whl sum=757f2200ba6bd20f7e3e5c8fc68c7e05461df6d284baf676ac0c16ce19434959
[ -f "$wheel" ] || { curl -fL --no-progress-meter --connect-timeout 60 --speed-limit 1000 --speed-time 120 -C - -o "$wheel.part" "https://github.com/1CatAI/1CatRT/releases/download/v1.5.1/$wheel" || die "$again"; mv "$wheel.part" "$wheel"; }
echo "$sum  $wheel" | sha256sum --quiet -c - || { rm "$wheel"; die "the wheel is not the published file; removed, start again"; }
.venv/bin/python -m pip --version > /dev/null 2>&1 || python3.12 -m venv .venv  # a half-made .venv, without pip, is made whole
[ -x .venv/bin/vllm ] || .venv/bin/python -m pip install --disable-pip-version-check -c scripts/requirements.lock "./$wheel"
# fetch <folder> <repository> <revision>: every file of scripts/models.sha256 for that folder; a file broken off goes on where it was
fetch() {
  local sums sum f
  sums=$(grep "  $1/" scripts/models.sha256)
  mkdir -p "models/$1"
  while read -r sum f; do
    [ -f "models/$f" ] || { echo "models/$f"; curl -fL --connect-timeout 60 --speed-limit 1000 --speed-time 120 -C - -o "models/$f.part" "https://huggingface.co/$2/resolve/$3/${f#*/}" || die "$again"; mv "models/$f.part" "models/$f"; }
    echo "$sum  models/$f" | sha256sum --quiet -c - || { rm "models/$f"; die "models/$f is not the published file; removed, start again"; }
  done <<< "$sums"
}
fetch Swift-1.5-Qwen3.8-27b-NVFP4 ukisai/Swift-1.5-Qwen3.8-27b-NVFP4 25482027debd5485e8108897ba9fed8d3ba16595
fetch Qwen3.8-27B-DFlash2 incoai/Qwen3.8-27B-DFlash2 dedf8df68adfb1afeaf7b7480c0a0243108177b4
echo "installed. Start the server: scripts/launch_27b_tp4.sh"
