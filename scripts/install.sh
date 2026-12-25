#!/usr/bin/env bash
# install.sh: the engine's wheel, checked by its sha256, into .venv, and the two model folders at fixed revisions into models/. About 35 GB.
# Start it again after a break: it goes on where it was. Read Swift's licence first (README, Licences): commercial use has a revenue limit.
set -euo pipefail
cd "$(dirname "$0")/.."
die() { echo "install.sh: $*" >&2; exit 1; }
for c in python3.12 curl sha256sum nvidia-smi; do command -v "$c" > /dev/null || die "$c is missing. Python 3.12: sudo apt-get install -y python3.12-venv; nvidia-smi comes with the NVIDIA driver (branch 570 or 580; 590 and later no longer support the V100)"; done
free=$(df -B1000000000 --output=avail . | tail -1 | tr -d ' ')
[ "$free" -ge 50 ] || [ -d models ] || die "50 GB of free space are needed here, there are $free"
wheel=1cat_vllm-1.5.1-cp312-cp312-linux_x86_64.whl sum=757f2200ba6bd20f7e3e5c8fc68c7e05461df6d284baf676ac0c16ce19434959
[ -f "$wheel" ] || { curl -fL --no-progress-meter -C - -o "$wheel.part" "https://github.com/1CatAI/1Cat-vLLM/releases/download/v1.5.1/$wheel"; mv "$wheel.part" "$wheel"; }
echo "$sum  $wheel" | sha256sum --quiet -c - || { rm "$wheel"; die "the wheel is not the published file; removed, start again"; }
.venv/bin/python -m pip --version > /dev/null 2>&1 || python3.12 -m venv .venv  # a half-made .venv, without pip, is made whole
[ -x .venv/bin/vllm ] || .venv/bin/python -m pip install --disable-pip-version-check "./$wheel"
hf() { .venv/bin/python -c 'import sys; from huggingface_hub import snapshot_download as d; print(d(sys.argv[1], revision=sys.argv[2], local_dir=sys.argv[3]))' "$@"; }
hf ukisai/Swift-1.5-Qwen3.8-27b-NVFP4 25482027debd5485e8108897ba9fed8d3ba16595 models/Swift-1.5-Qwen3.8-27b-NVFP4
hf incoai/Qwen3.8-27B-DFlash2 dedf8df68adfb1afeaf7b7480c0a0243108177b4 models/Qwen3.8-27B-DFlash2
echo "installed. Start the server: scripts/launch_27b_tp4.sh"
