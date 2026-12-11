# ES-LAYERED-VISUAL-002 — benchmark and quality qualification

Disposition: experimental / draft / HOLD. These are acquisition, integrity and
visual correctness observations. The Windows 11 / Ryzen 5 5600X / TITAN RTX
60/120 FPS targets remain unqualified.

## Exact sources and evidence

| Observation | Exact source | Evidence |
| --- | --- | --- |
| Native Windows and Linux packages | `6b306695b6d14f1b36398491d625c2edb09b3386`, tree `51568b55fc83134e0a4ceaa0244a2f18b01dcb89` | [Run 48691930751](https://github.com/techrote/ENTROPY-STATION/actions/runs/48691930751) |
| Five-environment, ordinary balanced 30s benchmark | Same `6b306695` source | [Run 48691930742](https://github.com/techrote/ENTROPY-STATION/actions/runs/48691930742); rendered/functional gate passed, later gallery Python syntax failed |
| Whole-campaign analyzer, 31 synthetic integrity tests and actual `6b` archive | `2c087298e909baf4342de5d4d5eb32564df965ba`, production analyzer unchanged from `aa56e645` | [Successful run 48693633672](https://github.com/techrote/ENTROPY-STATION/actions/runs/48693633672) |
| Three-profile, 60s Ossuary sweep and matched images | `aa56e6450e2a9b214f7ed24c513d8cd09b61259d`, tree `fd1408dc46d90fb3a2c3feee8f168905b384c583`; artwork from `6b306695` | [Quality job 149674417711](https://github.com/techrote/ENTROPY-STATION/actions/runs/48693435727/job/149674417711) |
| Retained warmup/boundary correction: 32 analyzer tests and 563 headless orchestration checks | `90f3161d2a2f0bdce37e4ffafca4eb4601365ae7`, tree `31fd212bcc2f6bbcdf65c05630c1491302aaae6c` | [Successful run 48694503067](https://github.com/techrote/ENTROPY-STATION/actions/runs/48694503067) |

The independent quality job succeeded. Its containing run remains failed because
the first analyzer unit-test job contained a fixture construction defect. That
test was corrected and passed separately; the actual archive analysis passed on
both attempts. Do not relabel the containing run as wholly successful.

The quality evidence is under
[work/visual-quality-evidence-002-48693435727](https://github.com/techrote/ENTROPY-STATION/tree/work/visual-quality-evidence-002-48693435727/presentation/telemetry/evidence/quality-48693435727).
It includes the offline `index.html`, three actual PNGs, all raw chunks,
`quality_qualification.json`, and the exact pooled reports in `final-analysis/`.
Analyzer evidence is under
[work/visual-analyzer-evidence-002-48693633672](https://github.com/techrote/ENTROPY-STATION/tree/work/visual-analyzer-evidence-002-48693633672/presentation/telemetry/evidence/analyzer-48693633672).

## Matched visual comparison

All three observed images are actual 1920×1080 Forward+/Vulkan readbacks. The
camera, live actor and survey-light poses match. Particles continue to advance;
the different plume/spark silhouettes are not a deterministic pixel comparison.

| Profile | Particle slots | Local light slots | Fog volumes | Environmental layers | Unique textures | Logical RGBA8 texture bytes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Full | 408 | 1 | 1 | 5 | 21 | 172,181,408 |
| Balanced | 263 | 1 | 0 | 5 | 21 | 172,181,408 |
| Performance | 142 | 1 | 0 | 5 | 21 | 172,181,408 |

Effects were enabled throughout. No profile changed environmental source
resolution, layer count or loaded texture population. No per-layer full-resolution
SubViewport was allocated. Full used 2× MSAA and local volumetric atmosphere;
the other profiles retained spatial particles and dynamic lighting with their
documented budgets.

Visual inspection found consistent ancient architectural detail, dark foreground
ribs/cables, live-actor placement and readable local illumination across profiles.
Sparks and steam remain localized in the scene. The matched views preserve
the artwork's contrast; the full profile's atmosphere does not turn the entire
frame into uniform haze. These views do not replace the separate occlusion probes.

- [Full image](https://github.com/techrote/ENTROPY-STATION/blob/work/visual-quality-evidence-002-48693435727/presentation/telemetry/evidence/quality-48693435727/views/ossuary-full.png)
- [Balanced image](https://github.com/techrote/ENTROPY-STATION/blob/work/visual-quality-evidence-002-48693435727/presentation/telemetry/evidence/quality-48693435727/views/ossuary-balanced.png)
- [Performance image](https://github.com/techrote/ENTROPY-STATION/blob/work/visual-quality-evidence-002-48693435727/presentation/telemetry/evidence/quality-48693435727/views/ossuary-performance.png)

## Software timing observations and the adverse boundary

Renderer identity: llvmpipe (LLVM 20.1.2, 256 bits), CPU device type 4,
Vulkan API 1.4.318, X11, Godot 4.7.2, Linux. The source verified clean before and
after the observation. These timings characterize this software driver run;
they are not a hardware performance estimate.

The 60s requested sustained dwell was split equally over full, balanced and
performance. Captured wall duration was 62.506795s. All 240 serials survived in
four contiguous SHA256-bound chunks; the analyzer verified them independently.

| Profile | Sustained rows | Wall p50 ms | Wall p95 ms | Wall p99/max ms | GPU p95 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| Full | 66 | 303.390 | 310.408 | 313.284 | 299.415 |
| Balanced | 81 | 246.047 | 267.014 | 323.752 | 264.481 |
| Performance | 85 | 236.569 | 245.005 | 258.101 | 233.833 |

The first full-profile row has wall 1.641ms but GPU 12,568.761ms and render-CPU
2,959.960ms. The render APIs were still returning earlier warmup/compilation
work. Those values are preserved in the raw trace and exact analysis. Full's GPU
p99/max is consequently 12,568.761ms and is **not a steady rendering cost**. There
is no frame identifier joining those API timestamps to the current wall interval.

The correction starts capture before warmup and preserves separate
`initial_warmup`, `capture_boundary`, `transition`,
`transition_boundary`, `capture_export` and `sustained_motion` populations.
Eight actually drawn initial warmup frames, four capture-boundary frames and three
transition-boundary frames are conservative drainage policy. Headless tests record
zero rendered frames. No initial value is silently dropped, and exact wall/GPU
frame alignment is still not claimed.

The correction passed 563 actual headless orchestration checks, including default
and sweep paths, archive overwrite, cancellation and empty-plan rejection, with
zero engine errors. The analyzer passed 32 synthetic integrity cases and the
unchanged actual five-environment archive. These checks establish orchestration
and data interpretation. The corrected *rendered* boundary policy remains to be
observed in the parent's final-source 300s campaign; this report does not claim
that prospective run has occurred.

## Ordinary full-collection capture

The balanced `6b306695` 30s campaign completed all five distinct environments.
It retained 202 frames in six contiguous chunks and actual full-HD start/final
images. Capture wall duration was 76.136814s, including transitions and exports.
The exact whole-campaign wall p50/p95/p99/max was
376.220/405.144/411.576/444.109ms under software rendering.

Each environment has only 16–17 sustained rows because its dwell was six seconds.
Nearest-rank p95 and p99 therefore often equal the maximum. This short campaign
is useful for coverage and error detection, but it does not establish prolonged
resource stability. The prepared final-source campaign uses 300s total dwell,
about 60s per environment, with all transitions and resource counters retained.

## Native package and startup corrections

Windows native qualification and fresh extraction passed at `6b306695`:
625 benchmark-orchestration checks, all complete/single-quality/cancel cases
exit 0, zero engine errors, 823 extracted files / 562,579,939 bytes verified.
Linux passed 553 such checks and verified 822 files / 527,915,280 bytes.
Different check counts reflect captured frame/chunk populations, not different
assertion requirements. Both are explicitly native headless functionality and
packaging evidence, not hardware-rendered measurements.

Two earlier startup defects remain documented in their original evidence:

- The ordinary non-sweep CLI used an untyped conditional array in a typed
  `Array[String]` assignment. Run 48685014825 timed out after startup errors;
  it contains no usable benchmark timing. Explicit typed construction and
  an empty-plan guard were added and tested.
- Windows generated-fixture inheritance used an absolute drive path. Godot
  reported an unavailable external parser and unset target type. The original
  log is preserved at commit
  [41101b061cfb8a36947c851af1f361461b1adaa4](https://github.com/techrote/ENTROPY-STATION/blob/41101b061cfb8a36947c851af1f361461b1adaa4/art_source/evidence/windows-import-48690618080/previous-windows/native-evidence/benchmark-orchestration/complete.log).
  Stable `res://` inheritance, portable CLI paths and preserved error tails
  corrected the cause; the native successor above validates it.

The first analyzer integrity run had one negative-fixture CSV-header error before
the analyzer was invoked for that case. A canonical CSV schema fixed the fixture.
All 31 tests then passed, including corruption, missing history, duplicate
serials/contexts, source changes, null timestamps, partial capture status and
exact pooled quantiles. Actual `6b` analysis passed before and after that fix.

## Final-source lifecycle recipe

Do not run this against superseded artwork. Once the parent selects and imports
the final collection, use the prepared
`sustained-workflow.template.yml` on an isolated source branch, or run:

```sh
xvfb-run -a -s "-screen 0 1920x1080x24" "$ES_GODOT" \
  --audio-driver Dummy --path . --rendering-method forward_plus \
  --rendering-driver vulkan --resolution 1920x1080 --disable-vsync \
  --script res://presentation/telemetry/exhibition_benchmark.gd -- \
  --seconds=300 --warmup=5 --quality=balanced --environment=all \
  --output="$PWD/out/sustained-evidence/benchmark"
```

The template pins the software ICD, imports with the pinned engine, records clean
source hashes, preserves log errors/adverse results, checks all five completed
60s dwells and actual image dimensions, and recomputes exact whole-campaign
statistics. Resource counters are engine estimates; driver caching/residency is
not inferred from them. The run is lifecycle qualification and remains separate
from the owner's hardware acceptance.
