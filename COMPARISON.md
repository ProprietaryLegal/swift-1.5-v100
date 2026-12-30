# Swift 1.5 on four V100s in October 2026

The [launch profile](scripts/launch_27b_tp4.sh) used 1Cat-vLLM 1.5.1 and four V100-SXM2-32GB cards on one NVLink board.

- **Swift 1.5:** `ukisai/Swift-1.5-Qwen3.8-27b-NVFP4`, revision `25482027debd5485e8108897ba9fed8d3ba16595` (UkisAI's
  official ModelOpt mixed-precision export: NVFP4 MLP, FP8 attention; post-training quantization).
- **Drafter:** `incoai/Qwen3.8-27B-DFlash2`, revision `dedf8df68adfb1afeaf7b7480c0a0243108177b4`, 7 probabilistic drafts.

## Serving speed

One synthetic request at a time, with each card at 180 W and 1,477 MHz.

| Test | Swift 1.5 |
|---|---:|
| Decode, ~12K-token prompt | 247.7 tok/s |
| Decode, ~96K-token prompt | 203.5 tok/s |
| Time to first token, ~96K-token prompt | 41.6 s |
| DFlash2 mean acceptance length (synthetic, short / long prompt) | 5.36 / 5.31 |

## Draft acceptance on legal work

vLLM speculative-decoding metrics, every 10-second interval, weighted:

| Server | Mean acceptance length | Draft acceptance |
|---|---:|---:|
| Swift 1.5 | 3.84 | 40.5% |

## Drafting tasks

Six family-law drafting tasks (an answer and counterclaim, a motion, an affidavit, discovery responses, a temporary
order and a consent order) ran through the same drafting pipeline (draft, three reviews, revise) with the same sampler and
prompts. Each output was graded blind against the document the attorney actually filed and given a verdict (minor
edits, major rework, or failed).

The six tasks used about 583,000 completion tokens and 7,106 seconds of reasoning. Discovery responses included placeholders and requests for confirmation.

## Caveats (read before relying on these numbers)

- **Small sample.** Six tasks are too few to draw a general conclusion about drafting quality.
- **Power and clock limits.** The drafting runs used 180 W and 1,425 MHz.
- Measured on owned hardware in October 2026 with 1Cat-vLLM 1.5.1; other drivers, toolkits or clocks will differ.
