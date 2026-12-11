# ES-PHYSICAL-005 authenticated intake

Experimental / Draft / HOLD. Main, the physical predecessor and mission 004's
dependencies are unchanged. Work starts at the selected application commit
`d8ffd76e46248f51ccffbf2d2e2f374ec29ae956`, authenticated against its Git tree
`2ee8ad6636bf8766c001bd63aed931f2b9ddea06` on 11 December 2026.

Exactly three actual specialists own collision, momentum/attachment and engine
compatibility/native delivery. The parent owns integration and qualification.

## Recovered evidence

- [Selected application](https://github.com/techrote/ENTROPY-STATION/pull/1):
  the live draft still selects d8ffd76; its ten jobs in run 48704051995 succeeded.
- [Native research](https://github.com/techrote/ENTROPY-STATION/tree/117959308538c42655174e1b36933e6f851061e1):
  the live experiment ref still resolves to this exact source. Later hit-confirmed
  gap/all-enabled experiments, not merely the early 207-check matrix, are the
  causal starting point. Existing failures remain historical evidence.
- Linux hit-gap-all artifact 16478664908 was re-downloaded and SHA-256 verified:
  `9ee023c6220212b271aa6e8c904664d8b118c43620143af776062946af505f8f`.
- Synchronized native probe artifact 16481612344 was independently recovered:
  `4a4aade4e206355023a9de2eb2d650f0d96683da3bac379924987f09f362d75c`.

The original patches, crate archives, original/resolved locks, features and raw
trajectories are preserved by those immutable artifact identities. New experiments
receive new source, build and evidence identities.

## Reproduced staging defect

An unchanged d8ffd76 local baseline passed actors 473/473, actor laboratory 15/15,
domains 275/275 and engine 26/26 before a concurrent installer opened the shared
Godot executable for writing. The subsequent launch failed with Linux
`OSError: [Errno 26] Text file busy`. This is an observed dependency staging race,
not evidence of a solver or actor timeout correction.

The installer now compares already extracted members with their authenticated
archive, keeps identical executable files, and publishes changed members with an
atomic replacement. Each downloader/extractor uses a unique temporary filename.
Three regression fixtures cover a real running executable, interrupted extraction
and concurrent installers. The existing 62 helper tests plus these three pass
locally. The original failure and an isolated unchanged-source retry are retained
outside the source checkout for the final source-bound evidence index.

## Candidate boundaries

The first application comparison workflow uses stock Godot 4.7.2/Rapier 0.36.1.
It reruns all original checks on the exact reference and current candidate, and
exports/runs fresh native products on Linux and Windows. Its checkpoint file is
an explicit CI trigger, avoiding repeated expensive runs for intermediate research
commits. Native physics and Godot 4.8 candidates remain independently qualified.

No native correction is selected by this intake checkpoint. The original 5 mm
collision and 0.001 kg m²/s angular-momentum bounds remain unchanged.
