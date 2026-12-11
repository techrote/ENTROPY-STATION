# Actual ES-003 runtime data boundary qualification

**Result:** passed as an isolated headless data-boundary qualification.
Cumulative gameplay integration, physical-body integration and hardware-rendered
performance remain unqualified.

The authenticated ES-003 simulator was executed in a temporary minimal Godot
project outside the product checkout. It emitted real pressure-flow requests and
completed machine states. ENTROPY STATION's presentation adapter and SpatialFX
consumed those outputs. The simulator was not copied into the product or an
evidence commit, and the temporary project was deleted afterward.

## Exact source and evidence

- Product test source:
  `d4b2426662f3933f3e967a4d6cc5a6501c5bab94`,
  tree `739b552c625027cb26eb9074f9a9a40b674c5863`.
- Reviewed adapter parent:
  `3dfac64255094ea8e5cdcc1237974f82d918414f`;
  adapter blob `a2db5b99f1caf910d7e017e5ec3ab057f4b58cd3`,
  SHA256 `7f262f17571e15f506075e83c87f98415789d49cdb71289454c29b4f75dadcbf`.
- Habitat donor:
  `12ad0396b05654d37366b87aebfe781201632dbc`.
- Engine: Godot 4.7.2 stable, official
  `ed1daf0bf001b61586d9930840f2f1394092c079`; headless display.
- [Successful run 48695704143](https://github.com/techrote/ENTROPY-STATION/actions/runs/48695704143),
  job 149682159312.
- [Preserved source identities, actual runtime data and logs](https://github.com/techrote/ENTROPY-STATION/tree/work/visual-sibling-runtime-evidence-002-48695704143/presentation/fx/evidence/runtime-boundary-48695704143).

Only these two donor dependencies were staged:

| Donor path | Exact Git blob | Bytes | SHA256 |
| --- | --- | ---: | --- |
| simulation/habitat/habitat_simulation.gd | `a955a1bf49b18ba9a210a849320cd08f4b3f7edc` | 50,723 | `3b4f2e2c57f42dc6ea6bd9fecbb9e42b48c26c24d72bb081b5e72670c59a3c36` |
| simulation/habitat/gas_physics.gd | `6a08e7eae4d115eaa44368b7913a085ffac52469` | 5,437 | `c2578e1c5bbc2437e3193c9a903f8a6b03311bf15311d1c46302ebb523d761db` |

Git object identities were checked against canonical blob bytes, then independent
SHA256s were recorded. The test checked every staged file before execution, the
wrapper checked its bytes afterward, and the complete product working/index
content remained identical to its committed source.

## What actually ran

The fixture supplied two 100 m³ compartments at 293.15 K, a 0.002 m² open
connection, one finite circuit, a generator and a 40 W load. These are authored
test inputs; the resulting pressure, mass-flow and machine-state values came from
the exact donor implementation.

After three actual 0.1-second infrastructure steps, upstream pressure changed
from 109,682.312243 Pa to 109,568.590904 Pa and downstream pressure rose. The
simulator emitted the following immutable nested envelopes:

| Canonical tick | Sequence | Generation | Payload pressure difference Pa | Payload mass flow kg/s |
| ---: | ---: | ---: | ---: | ---: |
| 6 | 1 | 0 | 98,714.081019 | 0.320178206 |
| 12 | 2 | 0 | 98,638.236688 | 0.320083320 |
| 18 | 3 | 0 | 98,562.422373 | 0.319988467 |

The adapter read `connection_id` and `pressure_delta_pa` from `payload`,
preserved canonical tick/sequence/generation, and produced spatial visual
requests. Presentation position and direction came from an explicitly authored
aperture binding, not inferred pressure geometry. The physical force upper bound
was not forwarded as an applied result.

The actual machine state initially reported `power_fraction=1`. An accepted
donor shutdown command changed it to zero; the bound light followed that state.
Completed donor ticks were used with explicitly labelled probe-local transport
sequences for the state adapter. Closing the actual graph connection stopped new
flow requests; reopening it produced fresh runtime data for pool-reuse testing.

## Verified behavior and limits

The existing expanded FX suite passed **440 checks**. The separate actual-donor
probe passed **71 checks**. Product import, isolated import and both runtime
scripts exited zero with no script, shader or resource errors.

The actual probe verified:

- Each pressure event was accepted once; duplicate sequence and retired
  generation replays were rejected.
- Adapter output mutation could not modify the donor envelope, authored binding
  or already-created effect position.
- Routing and visual-clock advancement did not mutate the authoritative habitat
  snapshot or advance its simulation time.
- Actual machine power and shutdown state controlled the bound light; an older
  machine generation could not relight it.
- Four pressure transients retired; a later actual request reused a pooled slot.
- Visual unload released effect nodes; reload preserved the source replay fences.
- Staged source bytes remained unchanged, the temporary project was removed, and
  no donor solver appeared in the product source or evidence commit.

The initial three pressure events used 192 particle slots and one local light,
within the balanced profile's 3,072-particle/eight-light budgets. The fixture
did not exercise a GPU or inspect rendered pixels. Existing rendered occlusion
and quality evidence remain separate.

This qualifies the observed runtime data interface at the recorded revisions.
It does not qualify mission 001 body forces, a shared game clock, cumulative
world save/restore, habitat-to-art geometry replacement, a full combined play
session, or the scientific accuracy of the donor's numerical solver.

## Reproduction

From a clean source checkout containing the probe and reviewed adapter:

```sh
git fetch --depth=1 origin 12ad0396b05654d37366b87aebfe781201632dbc
python3 tests/visual/fx_actual_habitat_stage.py \
  --godot /absolute/path/to/godot --output /absolute/path/to/runtime-boundary-evidence
```

The stager refuses to place the temporary donor project inside the product
checkout. It authenticates only the two pinned donor files, copies the exact
product FX scripts/shaders and probe from committed blobs, runs the minimal
project, retains identities/logs/runtime observations, and removes the staging
directory. No sibling branch is written.

Primary evidence files are `actual-runtime/staging_identity.json`,
`actual-runtime/runtime/actual_habitat_boundary.json`, and
`actual-runtime/qualification.json`; the outer `qualification.json` also
records the product import and expanded adapter smoke gate.
