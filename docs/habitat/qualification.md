# Habitat 003 qualification

**Disposition: Experimental / Draft / HOLD.** No mainline merge, physical backend qualification or owner hardware acceptance is implied.

## Exact-source evidence

| Evidence | Source | Result |
|---|---|---|
| Shared baseline | fec78b6c98a73dccdd9aba3788146ea461a96e4c; tree cb54ad3a2e657c4a6f86ae836f1ad038da82a2b5 | Existing Windows/Linux foundation CI passed before work. |
| First cumulative portable checkpoint | 3f001702e60efd83f8e67861be93d5c34a721538; tree 182b9b2ad6667334435adc4960f56a0e9501dc4e | [Run 48682515107](https://github.com/techrote/ENTROPY-STATION/actions/runs/48682515107): Windows 2025 and Ubuntu 24.04 passed 1,305 habitat assertions each, foundation/import/scene checks, and fresh portable launches. Both evaluator artifacts published. |
| Refined eight-suite product | e85567d93cdefe1429dbc4ec52303868e61dc7d9; tree 2577b9bdd1e8e892158df1b80087cb0de5a665b0 | **1,611 Linux headless assertions passed**, plus foundation/import/scene checks. Exact receipt: [cumulative-linux-e85567d.json](cumulative-linux-e85567d.json). |
| Rendered controls and placement view | 4583fbb7a1a11723a253fafdb9e437919e7cbbfe | Actual arrival and completed refuge captured at 1920×1080. Compatibility/Mesa llvmpipe software; 149 integrated checks including four capture checks. [Receipt](software-render-receipt.json). |
| Independent cumulative save boundary | dd109f35976dc955c90265104ed811108662b68e | 88 independent boundary assertions and a separate 19-check actual salvage/mass/save probe passed. |
| Independent extracted Linux portable | dd109f35976dc955c90265104ed811108662b68e | 146 manifest files verified, executable modes preserved, shipped launcher started from another directory with exit 0 and empty stderr. |

The final evaluator identifies its own exact source commit/tree, engine hashes, platform, commands and per-suite results in **qualification.json**. Its enclosing Actions run is linked from the [draft PR](https://github.com/techrote/ENTROPY-STATION/pull/3). Earlier checkpoint results are not inherited proof for later source; the workflow reruns the complete suite before each portable publication.

The local source identities cited above are recoverable from the [source checkpoint bundle](recovery/README.md). Authenticated GitHub publication used a new commit identity while verifying equality of the complete selected Git tree; no identity was silently substituted in the receipts.

## Refined functional matrix

| Suite | Assertions passed | What it establishes |
|---|---:|---|
| Infrastructure | 251 | Gas/energy balances, analytical flow reference, stable bounds, thermal exchange, electrical dispatch, finite storage/coolant, fires, radiation, structures, corruption and command replay. |
| World | 361 | Deterministic seeded worlds, hierarchy/IDs, connected pressure/traversal topology, alternate paths, required resources, mounts, namespaces and schema boundaries. |
| Persistence and streaming | 102 | Actual file publication, interruption, corruption/recovery, incompatible versions/content, revision conflicts, residency, coupled groups and retained reconciliation debt. |
| Gameplay | 253 | Finite resources and journals, suit accounting, repairs, knowledge, construction, autonomous observation, clock consistency and confirmed impact fences. |
| Integrated restoration expedition | 145 | Actual world/physics/gameplay/UI composition, spatial hatches, real restoration, shelter, queued-time save/resume and accessible settings/hotkeys. |
| Independent world integration edges | 88 | Rejection of individually valid but mutually inconsistent graphs, components, clocks, poses, generations and replay fences, without changing live state. |
| Actual failure and recovery | 163 | Real coolant exhaustion and thermal trip, robot intervention, fault persistence, finite recovery and every recovery action exposed in the current-room interface. |
| UI-driven player construction | 248 | Actual action signals, finite cache/shelter/beacon build, mass transfers, live warnings, suit servicing, actual saves, safe first-choice mounts and fresh/expired real defence intents. |
| **Total** | **1,611** | Refined product's Linux headless receipt; each platform's release receipt independently reports its executed counts. |

The runner also validates the shared foundation, imports resources, runs the foundation smoke and opens the standalone habitat scene. Packaging separately imports a fresh copy, opens it, removes only editor UI state and opens the exact final file set. Any runtime ERROR marker fails qualification even if Godot exits zero.

## Numerical findings

| Actual experiment | Measured result | Interpretation |
|---|---|---|
| Analytical adiabatic draining tank | Relative mole error approximately 2.2781×10⁻⁸ in the initial qualified reference | Agreement with the declared ideal-gas/choked-flow approximation, not a real nozzle validation. |
| Main connected restoration route | Refuge 87,997.661 Pa; oxygen partial pressure 18,479.509 Pa; gas 300.0033 K at 159.2 s | Real finite air transfer plus finite hull heat exchange meets unchanged shelter thresholds. |
| Main route conservation | Mass residual 9.09×10⁻¹³ kg; energy residual −5.72×10⁻⁶ J | Numerical closure against explicit external ledgers, not bounds on model realism. |
| Failed-coolant route | Robot isolation at 381.4 s, thermal trip at 381.5 s and 365.0308 K | Autonomous action and protection derive from actual machine state. |
| Emergency cooling | 27 s; 21,600 J battery expenditure; generator 332.5895 K | Finite reserve power cools below the 335 K reset threshold. |
| Recovered failed world | Refuge 89,286.689 Pa, oxygen 18,750.205 Pa, 293.6304 K at 578.2 s | A saved/reloaded failure remains recoverable with finite supplies. |
| Recovered route conservation | Mass residual −2.73×10⁻¹² kg; energy residual 9.54×10⁻⁷ J | Closed numerical accounting including the 20 kg external coolant transaction. |
| Explorer total mass | 103.3 kg → 107.1 kg after the actual 3.8 kg workshop salvage | Inventory changes from 3.3 to 7.1 kg above the provisional 100 kg person/suit. Both accounts agree through a real save/load. |
| Construction route | Cache, shelter and powered beacon persist; one alloy remains; beacon uses 20 J over 10 s | Real action parameters and finite resources drive the installations. |

Exact histories, input assumptions and complete outputs are retained in the subsystem receipts. The main, failure and construction routes use different hatch schedules; their final values are not supposed to coincide.

## Performance experiment

An isolated dormant-state probe identified repeated clearing of every compartment's fire output and repeated calculation of static radiation fields. The selected correction updates actual fire-bearing rooms and recomputes static radiation only when configuration or shielding changes. Restore still canonicalizes all hazard outputs once.

| Sealed compartments, no links or machines | Before median ms/0.1-second model step | After |
|---:|---:|---:|
| 10 | 0.01020 | 0.01168 |
| 1,000 | 0.77092 | 0.01154 |
| 10,000 | 10.36264 | 0.00616 |

The small-case adverse timing remains visible. These are short shared-executor samples isolating one unnecessary scan. They exclude construction, snapshots, active network work and rendering, and they do **not** qualify enormous active orbitals or hardware FPS. The real recovery trace remained unchanged after the correction. Raw trials, source identities and reproducible probe: [dormant_activity_receipt.json](dormant_activity_receipt.json), tests/habitat/profile_dormant.gd.

No initial shader-compilation optimisation was treated as the principal engineering objective. Sustained owner hardware frame pacing remains a later physical evaluation gate.

## Adverse findings and their corrections

| Finding retained | Correction |
|---|---|
| JSON reload compared integer and floating-point representations too strictly | Numeric semantic equality preserves the same finite values while counted resources remain integral. |
| Native Godot StringName keys caused valid gameplay/infrastructure snapshots to be refused | Portable string-like keys are accepted; arbitrary engine objects remain rejected. |
| Gameplay could reject after a physical step had already advanced | The integrated step restores both authorities and retains queued time. |
| Individually finite extreme numbers overflowed derived energy | Derived and aggregate extensive quantities are validated before adoption or mutation. |
| A pressure-restored refuge remained too hot after compressed-air filling | Added an explicit finite 12 MJ/K hull and 4,800 W/K coupling. Safety thresholds were not relaxed and no temperature was reset. |
| Valid components could be restored against a different world topology or stale replay fence | Parent adoption cross-checks immutable references, identity generations, clocks, mass and journal custody. Mutable live routing remains allowed. |
| A full resource journal could reject payment after a physical mutation | Payment/journal capacity is checked before external mutation; resource-free emergency controls remain usable. |
| Queued defence intents could outlive the actual encounter | Aim requests carry 120-tick expiry, are discarded when stale, and require separate physically confirmed impacts. |
| The only shelter berth could be consumed by the first offered cache/beacon | Content revision 3 reserves the berth; named utility mounts and real first-choice UI regressions preserve the foothold route. |
| Survival alarms were computed but not shown | Persistent field-instrument warnings now display actual atmosphere/radiation/suit conditions. |
| Linux artifact ZIP permissions could remove executable modes | The Linux evaluator is a tar archive; fresh extraction and the shipped launcher were independently tested. |
| Reused packaging directories or removed import caches could invalidate final launch claims | Fresh staging, selected Git object bytes, retained imported resources and a final-file-set launch are enforced. |

The machine-readable adverse receipts are retained beside their corrected results. A passing successor does not erase the earlier failure or change which source produced it.

## Rendered reference

These are captures of the real survey application and actual completed restoration scenario. The presentation is original layered placeholder content plus survey overlays.

![Restored refuge with the actual shelter and instruments](images/restored-refuge.png)

![Explored district with actual pressure measurements](images/district-chart.png)

The software driver reported that changing V-sync was unsupported. Both capture commands exited 0, with no engine error markers; that driver warning is preserved in the receipt. No accelerated GPU timing or 60–120 FPS claim is made.

## Remaining limits

- The physical model is a conservative, lumped graph approximation. It is not CFD, a full circuit/pipe-pressure solver, combustion toxicology, finite-element mechanics or spectrum-dependent radiation transport.
- The actual playable instance has ten sectors and three construction traditions. Hierarchical/namespaced extension interfaces are present; a colossal populated orbital is not yet qualified.
- The survey avatar and installed objects have persistent geometry/mass records but no rigid-body authority. Physical movement, attachment, collision and spacecraft operation await mission 001.
- NPC movement is compartment-level decision-making. Security requests an attack; physical projectile and hit resolution remain external.
- The suit remains sealed. Open-helmet ambient respiration is not implemented.
- Beacon dissipation is recorded, but its small 2 W heat contribution is not injected into the compartment thermal network.
- The experimental resource journal admits at most 9,999 transfers after initial provisioning. There is no unqualified journal compaction.
- Saves qualify one synchronous writer and process interruption. Sudden power loss, directory fsync and concurrent independent writers are not established.
- Older occupied shelter mounts retain their saved content. No silent relocation or speculative migration is performed.
- Final layered visual fidelity and Windows owner hardware gameplay remain independent convergence gates.

Those boundaries are part of the delivered contract. They are not represented as complete physics or production acceptance.
