# Swift 1.5 vs Qwen3.8-27B on 4× V100: measured comparison

Both models are Qwen3.8-27B-family NVFP4 checkpoints served with the identical 1Cat-vLLM 1.5.1 TP4 profile in
[`scripts/launch_27b_tp4.sh`](scripts/launch_27b_tp4.sh), with the same DFlash2 drafter, on four V100-SXM2-32GB cards on one NVLink board for the speed tests. Two Qwen drafting runs used two cards and are excluded from the wall-time comparison.

- **Swift 1.5:** `ukisai/Swift-1.5-Qwen3.8-27b-NVFP4`, revision `25482027debd5485e8108897ba9fed8d3ba16595` (UkisAI's
  official ModelOpt mixed-precision export: NVFP4 MLP, FP8 attention; post-training quantization).
- **Qwen baseline:** `QUASAR-QAT/Qwen3.8-27B-QUASAR-NVFP4`, revision `15d2e47bffe5d8ad23928879f8f7d2f74909e259`
  (quantization-aware-trained NVFP4 of `Qwen/Qwen3.8-27B`).
- **Drafter:** `incoai/Qwen3.8-27B-DFlash2`, revision `dedf8df68adfb1afeaf7b7480c0a0243108177b4`, 7 probabilistic drafts.

## 1. Raw serving speed (synthetic prompts, one request at a time, both at 180 W / 1477 MHz)

| | Swift 1.5 | Qwen3.8-27B QUASAR |
|---|---:|---:|
| Decode, ~12K-token prompt | 247.7 tok/s | 247.9 tok/s |
| Decode, ~96K-token prompt | 203.5 tok/s | 216.6 tok/s |
| Time to first token, ~96K-token prompt | 41.6 s | 35.1 s |
| DFlash2 mean acceptance length (synthetic, short / long prompt) | 5.36 / 5.31 | 4.58 / 4.92 |

At short context the two decode rates differed by 0.2 tok/s. At long context Swift took about 18% longer to return the first token and decoded about 6% more slowly.

## 2. DFlash2 acceptance on a real legal-drafting workload

vLLM speculative-decoding metrics, every 10-second interval, weighted:

| Server | Mean acceptance length | Draft acceptance |
|---|---:|---:|
| Swift 1.5 | 3.84 | 40.5% |
| Qwen3.8-27B QUASAR (three windows) | 3.69–3.79 | 38.4–39.8% |

The synthetic advantage in §1 does not carry over to real work: on legal drafting the two are about equal.

## 3. Blind A/B on family-law drafting tasks

Six family-law drafting tasks (an answer and counterclaim, a motion, an affidavit, discovery responses, a temporary
order and a consent order) ran through the same drafting pipeline (draft, three reviews, revise) with the same sampler and
prompts. Each output was graded blind against the document the attorney actually filed and given a verdict (minor
edits, major rework, or failed).

| Measure | Swift 1.5 | Qwen3.8-27B QUASAR |
|---|---:|---:|
| Verdicts vs Qwen | **4 tied, 2 better, 0 worse** | — |
| Factual faults per task | One task had 1 for Swift and 6 for Qwen. The original report puts the other five within one of Qwen. | — |
| Completion tokens, six tasks | **583k (−52%)** | 1,203k |
| Reasoning time, six tasks | **7,106 s (−50%)** | 14,254 s |
| Wall time, critical path, four tasks on four cards | **−34% to −59% (mean −49%)** | baseline |

The two "better" results: one task built a complete document where both Qwen runs failed a structural check, and one
went from major rework to minor edits.

The Swift runs used fewer tokens and less reasoning time. They also ran under higher power and clock limits. This test cannot separate the effects of those differences.

The Swift drafts contained more requests for confirmation and more placeholders in discovery responses.

## Caveats (read before relying on these numbers)

- **Small sample.** Six tasks are too few to draw a general conclusion about drafting quality.
- **Power and clock limits.** Qwen ran at 160 W and 1,200 MHz. Swift ran at 180 W and 1,425 MHz. These times are observations under those settings. The original estimate of at least 21% faster assumed a 20% allowance for power.
- **Two of the six Qwen runs** were on a different 2-card host, so only their token counts compare (−51% and −60%).
- **Quantization differs:** Swift's 4-bit is post-training quantization; the Qwen baseline is quantization-aware
  trained. This compares the two checkpoints you can actually download, which is the comparison that matters in practice.
- Measured on owned hardware in October 2026 with 1Cat-vLLM 1.5.1; other drivers, toolkits or clocks will differ.
