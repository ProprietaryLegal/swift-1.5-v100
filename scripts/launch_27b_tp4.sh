#!/usr/bin/env bash
# Serve a Qwen3.8-27B-family NVFP4 checkpoint (Swift 1.5 or Qwen3.8-27B QUASAR) with the DFlash2 drafter on
# four peer-connected V100-SXM2-32GB GPUs (TP4 inside one NVLink board), using the 1Cat-vLLM 1.5.1 wheel.
#
# The arguments are the 1Cat-vLLM 1.5.1 release 27B command (RELEASE_NOTES, "Installation and launch") with these
# departures, all measured on our hardware:
#   - 3 concurrent sequences instead of 4 (power headroom; see README "Power");
#   - compact grammar-constrained JSON (xgrammar, no whitespace) for structured outputs;
#   - a local copy of the pinned DFlash2 draft revision dedf8df6.
# Async scheduling and FULL_AND_PIECEWISE CUDA graphs come from the wheel's default policy; compile caching is on by
# default. Swift 1.5's ModelOpt mixed-precision export (NVFP4 MLP, FP8 attention) loads through 1Cat's exact-SM70
# TurboMind W4A16 / W8A16 paths, on by default; no conversion step is needed.
set -euo pipefail
cd "$(dirname "$0")/.."
die() { echo "launch_27b_tp4.sh: $*" >&2; exit 1; }
VENV=${ONECAT_VENV:-$PWD/.venv}
MODEL=${MODEL:-$PWD/models/Swift-1.5-Qwen3.8-27b-NVFP4}
DRAFT=${DRAFT:-$PWD/models/Qwen3.8-27B-DFlash2}
SERVED_NAME=${SERVED_NAME:-swift-1.5-27b}
HOST=${HOST:-127.0.0.1}
PORT=${PORT:-8000}
[ -x "$VENV/bin/vllm" ] || die "the engine is not installed in $VENV; run scripts/install.sh first"
for d in "$MODEL" "$DRAFT"; do [ -f "$d/config.json" ] || die "no model in $d; run scripts/install.sh, or set MODEL and DRAFT"; done
for d in "$MODEL" "$DRAFT"; do "$VENV/bin/python" - "$d" <<'PY' || die "weight files are missing in $d (named above); run scripts/install.sh again"; done
import json, os, sys
index = os.path.join(sys.argv[1], "model.safetensors.index.json")
need = sorted(set(json.load(open(index))["weight_map"].values())) if os.path.exists(index) else ["model.safetensors"]
gone = [f for f in need if not os.path.exists(os.path.join(sys.argv[1], f))]
sys.exit("missing: " + ", ".join(gone) if gone else 0)
PY
command -v nvidia-smi > /dev/null || die "nvidia-smi is missing: install an NVIDIA driver of branch 570 (570.124.06 or newer) or 580; 590 and later no longer support the V100"
# GPUS: four V100 on one NVLink board, by UUID or number. Unset: the first four cards that all reach each other by NVLink.
GPUS=${GPUS:-$("$VENV/bin/python" scripts/first_board.py)} || die "name four cards of one board in GPUS"
[[ "$GPUS" =~ ^[^,]+(,[^,]+){3}$ ]] || die "GPUS must be four cards with commas, it is '$GPUS'"
export CUDA_DEVICE_ORDER=PCI_BUS_ID
command -v "${CUDA_HOME:-/usr/local/cuda-12.8}/bin/nvcc" > /dev/null || die "no CUDA 12.8 compiler in ${CUDA_HOME:-/usr/local/cuda-12.8}; install NVIDIA's CUDA 12.8 toolkit (README, Install) or set CUDA_HOME"
[[ $("${CUDA_HOME:-/usr/local/cuda-12.8}/bin/nvcc" --version) == *"release 12."* ]] || die "the compiler in ${CUDA_HOME:-/usr/local/cuda-12.8} is not CUDA 12; CUDA 13 cannot compile for the V100"
command -v g++ > /dev/null || die "no C++ compiler (g++): sudo apt-get install -y build-essential"
"$VENV/bin/python" -c 'import socket, sys; h = sys.argv[1]; socket.create_server((h, int(sys.argv[2])), family=socket.AF_INET6 if ":" in h else socket.AF_INET)' "$HOST" "$PORT" 2> /dev/null ||
  die "port $PORT at $HOST is taken, or $HOST is not an address of this machine; set PORT or HOST"
export CUDA_VISIBLE_DEVICES="$GPUS" PYTHONNOUSERSITE=1 HF_HUB_OFFLINE=1
# The remaining TileLang JIT compiles with this toolkit's nvcc, g++, and the ninja that install.sh put into .venv.
export CUDA_HOME=${CUDA_HOME:-/usr/local/cuda-12.8}
export PATH="$VENV/bin:$CUDA_HOME/bin:$PATH"
exec vllm serve "$MODEL" \
  --host "$HOST" \
  --port "$PORT" \
  --dtype half \
  --tensor-parallel-size 4 \
  --attention-backend FLASH_ATTN_V100 \
  --kv-cache-dtype fp8_e4m3 \
  --max-model-len 262144 \
  --gpu-memory-utilization 0.8 \
  --max-num-batched-tokens 8192 \
  --max-num-seqs 3 \
  --block-size 2048 \
  --mamba-block-size 8192 \
  --enable-prefix-caching \
  --mamba-cache-mode align \
  --served-model-name "$SERVED_NAME" \
  --limit-mm-per-prompt '{"image":0,"video":0}' \
  --enable-auto-tool-choice \
  --tool-call-parser qwen3_coder \
  --reasoning-parser qwen3 \
  --structured-outputs-config '{"backend":"xgrammar","disable_any_whitespace":true}' \
  --default-chat-template-kwargs '{"enable_thinking":false}' \
  --seed 0 \
  --speculative-config "{\"method\":\"dflash\",\"model\":\"$DRAFT\",\"num_speculative_tokens\":7,\"kv_cache_dtype\":\"auto\",\"attention_backend\":\"FLASH_ATTN_V100\",\"draft_sample_method\":\"probabilistic\",\"enforce_eager\":false}" \
  --trust-remote-code \
  "$@"
