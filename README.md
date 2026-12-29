# Swift 1.5 (Qwen3.8-27B family) on 4× V100: 1Cat-vLLM 1.5.1 serving recipe and A/B against Qwen

![Swift 1.5 27B on four V100s: the easy first build, with an unmodified engine release](docs/img/banner.png)

**October 2026 recipe.** Use the pinned 1Cat-vLLM 1.5.1 wheel on four V100s. Read the [Swift commercial-use limits](#licences) before installing. The installer downloads the weights separately.

<!-- pli:blurb:start -->

> Published by [PLI Labs](https://proprietarylegal.ai/labs.html), the open research arm of [Proprietary Legal Intelligence](https://proprietarylegal.ai). PLI builds AI systems around a legal organization's own work product, combining retrieval, staged workflows, validation, and attorney review. Visit [proprietarylegal.ai](https://proprietarylegal.ai) to explore our work and discuss what your organization needs.

<!-- pli:blurb:end -->

**Serving recipe and measurements, not model weights.** Swift 1.5 is a Qwen3.8-27B fine-tune by UkisAI. PLI Labs ran it on its
own V100-SXM2-32GB cards for legal drafting. This repository publishes the exact launch profile, the power settings it ran
under, and a measured comparison with the regular Qwen3.8-27B NVFP4 build on the same stack.

Hugging Face entry: https://huggingface.co/ProprietaryLegal/swift-1.5-27b-v100-serving

## What we got

- **Four ties and two wins for Swift.** Reviewers graded six family-law drafts blind against the attorney's filed documents. Swift used 52% fewer completion tokens and 50% less reasoning time.
- **About half the wall time.** On the four tasks where both models used four V100s, Swift’s critical-path time was 34–59% shorter (mean 49%). Swift had higher power and clock limits.
- **Short-context speed.** After about 12K tokens, Swift decoded at 247.7 tok/s and Qwen at 247.9 tok/s on four V100s.
- **Runs on the stock 1Cat-vLLM 1.5.1 wheel.** Swift's official ModelOpt mixed-precision export (NVFP4 MLP, FP8
  attention) loads through 1Cat's SM70 TurboMind paths with no conversion.

[Test setup and limits](COMPARISON.md)

## Hardware

- 4× NVIDIA V100-SXM2-32GB on one SXM2 board with a full NVLink mesh. Run tensor parallel 4 inside one board only; do not
  span boards with vLLM (board-to-board traffic is PCIe).
- Linux x86_64, CPython 3.12, GLIBC ≥ 2.38, an NVIDIA driver of branch 570 (570.124.06 or newer) or 580 (tested 580.173.02). Branch 590 and later no
  longer support the V100.
- A CUDA 12.8 toolkit (nvcc) and a C++ compiler: the wheel still compiles some TileLang kernels when the server starts. CUDA 13 cannot
  compile for the V100.

## Install

What Ubuntu 24.04 needs first, beside the NVIDIA driver:

```bash
sudo apt-get update && sudo apt-get install -y git curl python3.12-venv build-essential
# the CUDA 12.8 toolkit (5.4 GB) into /usr/local/cuda-12.8; --toolkit leaves the driver alone
curl -fLO https://developer.download.nvidia.com/compute/cuda/12.8.1/local_installers/cuda_12.8.1_570.124.06_linux.run
sudo sh cuda_12.8.1_570.124.06_linux.run --silent --toolkit
```

Then:

```bash
git clone https://github.com/ProprietaryLegal/swift-1.5-v100 && cd swift-1.5-v100
scripts/install.sh            # read the Swift licence first; see "Licences" below
```

On a fresh install the script checks for 50 GB free. The wheel and 23 files for the model and drafter total about 26 GB, plus Python dependencies. The script verifies the wheel and [listed files](scripts/models.sha256) by SHA-256 and resumes interrupted downloads.

- the engine, the 1Cat-vLLM 1.5.1 wheel from the [v1.5.1 release](https://github.com/1CatAI/1CatRT/releases/tag/v1.5.1) of what is now called 1CatRT (source `release/1.5.1`, commit
  `589a5d1e1a9ea7c42d533eed724a7d67c5f1779d`), sha256 `757f2200ba6bd20f7e3e5c8fc68c7e05461df6d284baf676ac0c16ce19434959`, into `.venv`, with the Python packages at the versions of
  [scripts/requirements.lock](scripts/requirements.lock);
- [ukisai/Swift-1.5-Qwen3.8-27b-NVFP4](https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-27b-NVFP4) at `25482027` and the drafter
  [incoai/Qwen3.8-27B-DFlash2](https://huggingface.co/incoai/Qwen3.8-27B-DFlash2) at `dedf8df6`, into `models/`.

To download the optional baseline, run `.venv/bin/hf download QUASAR-QAT/Qwen3.8-27B-QUASAR-NVFP4 --revision 15d2e47bffe5d8ad23928879f8f7d2f74909e259 --local-dir models/Qwen3.8-27B-QUASAR-NVFP4`.

## Launch

```bash
sudo scripts/set_v100_limits.sh            # optional, changes every V100 on the host
scripts/launch_27b_tp4.sh                  # stays in the foreground; Ctrl-C ends it
```

```bash
curl -s http://127.0.0.1:8000/v1/chat/completions -H 'Content-Type: application/json' \
  -d '{"model": "swift-1.5-27b", "messages": [{"role": "user", "content": "What is 17 * 23? Reply with the number only."}]}'
```

The launcher selects the first four 32 GB V100s that all reach each other by NVLink. On a mixed host set `GPUS` to four comma-separated UUIDs from one board. The automatic choice uses numbers from `nvidia-smi` and the launcher uses PCI bus order. `HOST`, `PORT`, `MODEL`,
`DRAFT` and `SERVED_NAME` can be set the same way. For the Qwen baseline, set
`MODEL=$PWD/models/Qwen3.8-27B-QUASAR-NVFP4 SERVED_NAME=qwen3.8-27b`; every other argument is identical. Extra arguments after
the script name go to `vllm serve` and override the script's own.

The launch arguments are the ones we served with. The December 24–25 installer, package list and automatic board selection were added after the October runs. The October measurements cover the launch profile.

The original setup took about 3.5 minutes to compile and start, and about 2 minutes to restart with a warm cache.
Check `GET /v1/sm70/acceleration` once it is up: the 27B NVFP4 + DFlash2 profile should report all acceleration paths
enabled.

## Profile and tuning notes

The launcher uses the 1Cat-vLLM 1.5.1 release profile with the two changes in bold and a local copy of the pinned drafter.

| Setting | Value | Why |
|---|---|---|
| Tensor parallel | 4, Flash-V100 attention | release profile |
| Target KV cache | `fp8_e4m3` | release profile; the long-context grouped-attention route engages only with E4M3. It rounds: the model comes without scales for it, and UkisAI recommends `--kv-cache-dtype auto`. Both sides of our comparison ran with E4M3 |
| Draft | DFlash2, 7 probabilistic tokens, FP16 draft KV | release profile |
| Context / prefill | 262,144 / 8,192 batched tokens | release profile |
| Concurrent sequences | **3** (release: 4) | power headroom on our circuit |
| Structured outputs | **xgrammar, no whitespace** | compact JSON for tool and schema-constrained calls |
| Thinking | off by default in the chat template | release profile; turn it on per request where reasoning helps |
| Memory fraction / blocks | 0.80; KV 2048, Mamba 8192; prefix caching; Mamba align | release profile |

Async scheduling, FULL_AND_PIECEWISE CUDA graphs and compile caching come from the wheel's default policy; no performance
environment variables are needed.

## Power

Under sustained load these cards are power-bound: the clock settles wherever the power limit allows. We run every card at
**180 W with a 1425 MHz graphics-clock ceiling** (`scripts/set_v100_limits.sh`, which leaves cards of other kinds alone), applied at boot. The October speed test used 180 W and 1,477 MHz. The drafting runs used 160 W and 1,200 MHz for Qwen and 180 W and 1,425 MHz for Swift.

Two fully loaded 4-card
boards drew about 1.4 kW of GPU power at peak in our measurements, so size the limits to your supply and
circuit, and bring boards up one at a time after any power loss.

## Licences

This repository (scripts and documentation) is Apache-2.0 ([LICENSE](LICENSE)); attributions are in [NOTICE](NOTICE). It
contains no model weights. The components it runs carry their own terms:

| Component | Licence | Notes |
|---|---|---|
| 1Cat-vLLM 1.5.1 | Apache-2.0 | https://github.com/1CatAI/1CatRT (formerly 1Cat-vLLM) |
| Qwen3.8-27B (base model) | Apache-2.0 | Alibaba Cloud |
| Qwen3.8-27B QUASAR NVFP4 | Apache-2.0 | baseline only |
| DFlash2 drafter | Apache-2.0 | incoai/Qwen3.8-27B-DFlash2 (mirror z-lab/Qwen3.8-27B-DFlash2) |
| **Swift 1.5** | **Swift Open License v1.0** (UkisAI) | **commercial use is licensed only below a revenue threshold; see below** |

Swift Open License v1.0, §5 (quoted): "(a) The rights granted under this License for Commercial Use are conditioned upon
You or Your Legal Entity not exceeding the Threshold. (b) Any Commercial Use of the Work or a Derivative Work by a Legal
Entity that exceeds the Threshold is not licensed under this License." The Threshold is "gross revenue of one million
United States dollars (US$1,000,000) or more, measured over the most recently completed fiscal year of You together with
every Legal Entity that controls, is controlled by, or is under common control with You." Entities above it can obtain a
separate "Swift Enterprise License" from UkisAI. Read the [full licence at the installed revision](https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-27b-NVFP4/blob/25482027debd5485e8108897ba9fed8d3ba16595/LICENSE) before use.

"Swift" and "UkisAI" are UkisAI's names, used here only to identify the model this recipe serves. PLI Labs is not
affiliated with UkisAI, Alibaba Cloud, 1CatAI or the DFlash authors.

## Limits

- Six tasks are a small sample; the comparison's caveats (a power-cap difference between arms, quantization
  method) are listed in [COMPARISON.md](COMPARISON.md).
- Legal outputs from any local model are drafts for attorney review.
- Measured October 2026 on owned hardware with 1Cat-vLLM 1.5.1; results on other drivers, toolkits or clocks will differ.

## Links

- https://proprietarylegal.com
- https://proprietarylegal.ai
- [PLI Labs hub repo](https://github.com/ProprietaryLegal/pli-labs) (V100 research index: research/v100)

<!-- pli:footer:start -->

---

## About PLI Labs

“Your proprietary work product is your proprietary intelligence.” PLI Labs is the open research arm of Proprietary Legal Intelligence. We publish legal model prunes, serving recipes for owned hardware, and open-source tools so readers can inspect our methods and test our claims before hiring us.

Founded by a practicing trial lawyer, PLI builds AI systems around a legal organization's own work product: retrieval, staged workflows, validation, and attorney review. The approach grew from systems running on live matters in a litigation practice. Our consulting work supports deployment through approved frontier APIs, private cloud, or open-weight models on hardware you own. Explore the research or contact us about your organization's work.

[Website](https://proprietarylegal.ai) · [PLI Labs](https://proprietarylegal.ai/labs.html) · [Research](https://proprietarylegal.ai/research/index.html) · [GitHub](https://github.com/ProprietaryLegal) · [Hugging Face](https://huggingface.co/ProprietaryLegal) · [Contact](https://proprietarylegal.ai/contact.html)

Proprietary Legal Intelligence LLC is a technology consultancy, not a law firm, and does not provide legal services or legal advice.

<!-- pli:footer:end -->
