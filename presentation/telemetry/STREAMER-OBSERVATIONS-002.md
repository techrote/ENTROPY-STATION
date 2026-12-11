# Sparse streamer reference qualification — ES-VISUAL-002

The benchmark records copied `EnvironmentStreamer.get_status()` observations
before and after each sustained scenario and before/after its shutdown transition
drain. The observations include request tickets, queued replacement state,
in-flight and high-water counts, prepared texture references, their logical RGBA8
byte estimate and the last metadata-only result. No texture or node reference is
retained in the benchmark report. These snapshots are sparse, not per-frame work.

**Qualified source:** game commit
`96feb5e6eb90a13025654f8044289028cd2ed849`, tree
`8d206ba5b88217dd0a61f1ce6e27ea7334d1936a`.

[Actual run 48698967659](https://github.com/techrote/ENTROPY-STATION/actions/runs/48698967659),
job `149693384204`, passed native import, 763 headless orchestration checks,
the 32-test analyzer integrity suite and complete canonical source verification.
All engine-aware gates reported zero script/shader/runtime errors.

The ordinary Balanced plan, three-profile sweep and cancellation during an
actual asynchronous handoff all completed their expected functional path.
Settled before/after observations and the final drained observation reported:

- Idle controller, no active ticket and no queued replacement.
- Zero in-flight requests, prepared texture references and prepared byte estimate.
- High-water requests within the configured concurrency bound, never above eight.
- Monotonic before/after observation timestamps.
- Complete indexed raw frame history despite the intentionally reduced test ring.

Evidence is preserved on branch
`work/visual-fx-streamer-evidence-002-48698967659`, under
`presentation/telemetry/evidence/streamer-48698967659/`.
The outer `qualification.json` binds the exact source; the nested
`orchestration/fx_benchmark_check.json` records all checks and child paths.
Each child retains its original index, raw chunks and logs.

This is **headless controller-reference and orchestration evidence**. These
status records are taken before the stage is destroyed. They do not establish GPU
driver residency reclamation, hardware throughput or absence of every possible
resource leak. The final rendered lifecycle campaign must compare the sparse
observations with complete raw phases and global rendering counters.

The dormant final-source workflow was subsequently expanded at commit
`1bccadfa17745fd5cc97f3242c9c192fdc8d5176` to 900 sustained seconds:
five selected environments × Full/Balanced/Performance, 60 seconds per unique pair.
It requires 15 boundary observations and complete raw history, retains all
profiles, and uses a 1,500-second process / 35-minute job limit. It does not run
until explicitly placed on the isolated selected-source campaign branch.
The portable evaluator's default 300-second Balanced plan is unchanged.
