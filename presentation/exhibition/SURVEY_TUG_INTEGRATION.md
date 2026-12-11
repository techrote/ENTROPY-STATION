# Survey tug integration in the exhibition

The exhibition configures the original survey tug only for `es:orbital_approach`. All other environments retire its live model, presenter and exhaust regions. One small controller remains to retain bounded replay fences. Invalid manifest requests leave the current scene and craft unchanged.

The scene supplies a rigid art-to-sector Transform3D reconstructed from the compositor's transformed origin and three unit axes. The visual fixture route uses that calibration. External completed hull poses already use sector metres and are forwarded unchanged, without applying artwork projection again.

The tug's automatic presentation is disabled. The exhibition calls `advance_presentation(delta)` exactly once per unpaused process update, independently of the humanoid actor's mock flag. Consequently the benchmark can disable its actor mock without disabling the tug or advancing it twice. Pause stops the route's fixture clock and manual presenter update.

Requested quality and Effects state are forwarded separately from effective Lit visibility. Effects-off preserves the complete hull while suppressing dedicated particles, lamp, nozzle cores and luminous lamp material. Every non-Lit inspection hides the craft and its dedicated effects. Pending controls remain intact when returning to Lit. There are no new simulation bodies or authoritative forces.

## Coordinator API

`configure_survey_tug_source(sector_id, expected_entity, thruster_ids={})` explicitly binds an external sector, vessel and optional main/trim actuator aliases. It is available only while the selected exterior is active. A coordinator supplies the actual actuator IDs; the exhibition does not guess them or infer a sector from the first packet. The visual fixture remains until a valid completed record is accepted. Invalid source configuration is rejected before replacing the current fixture.

`submit_survey_tug_snapshot(record, completed_tick, sequence)` accepts the inspected hull-basis spacecraft snapshot shape. The controller validates sector/domain, identity, complete pose, actual actuations and replay fences before handing off the fixture. Principal-axis persistent records, malformed packets, duplicate/stale transport and unsupported bindings are rejected. This API consumes completed data and does not invoke or own physics.

`get_survey_tug_statistics() -> Dictionary` exposes the dedicated model, pose and exhaust statistics separately from environment compositor and FX counters. Inactive environments return the retired state with no model or nozzle resources. The visual lab queries it sparsely; the benchmark may add it to sparse scenario receipts. The per-frame path does not build a statistics tree. Telemetry context separately identifies `survey_tug_source_mode` and `survey_tug_simulation_authority=false`.

The source binding is scoped to the current exterior visit. Reentry restores the labelled fixture; explicit external rebinding is available again. Transport replay fences survive resource retirement.

## Focused qualification

The headless integration witness uses the actual exhibition to cover interior/exterior activation, one update with actor mocking disabled, pause, quality, Effects-off materials, neutral-map visibility, invalid manifests, a nonidentity camera-frame conversion, explicit source binding, invalid/stale transport, canonical hull poses and repeated resource retirement.

The actual Vulkan witness captures the selected full-HD exterior with the craft, Effects-off hull against an absent-craft control, normal-map inspection against a fully retired craft reference, Lit restoration, a constructed completed hull-basis record through the real API, and interior retirement. The boundary packet is test data, not a running physical solver.

Both tests use `ES_VISUAL_EVIDENCE_DIR` as an absolute output directory. Example cumulative commands:

~~~sh
ES_VISUAL_EVIDENCE_DIR=/absolute/evidence/tug-integration godot --headless --audio-driver Dummy --path . --script tests/visual/exhibition_tug_smoke.gd
ES_VISUAL_EVIDENCE_DIR=/absolute/evidence/tug-integration godot --audio-driver Dummy --path . --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 --script tests/visual/exhibition_tug_render.gd
~~~

The render script requires a real display surface and exits2/SKIP for a headless display. It writes unchanged PNG readbacks and a JSON receipt. Software Vulkan results qualify visual correctness only; the target-hardware and sustained campaign remain separate gates.


## Qualified source and evidence

The focused integration source is [`50790fbf8685718790246b72317197844f746af7`](https://github.com/techrote/ENTROPY-STATION/commit/50790fbf8685718790246b72317197844f746af7), tree `1c0acb033793d48528512259ccf5c59eec3d35ac`. It uses the frozen survey-tug controller blob `2f6f4a5067e28869ba4e16037b432a856a19b0d8` and selected exterior pack subtree `eca045bd695c965b425ec247cbc74977ce17eafa`. This note records that immutable run; later cumulative integration must retain its own source identity.

[Run 48702248688, job 149704483870](https://github.com/techrote/ENTROPY-STATION/actions/runs/48702248688) passed all seven execution gates, with no engine errors. The readbacks used official Godot 4.7.2 (`ed1daf0bf001b61586d9930840f2f1394092c079`), Forward+ and Vulkan on llvmpipe (LLVM 20.1.2). The independent [Windows/Linux foundation run 48702248618](https://github.com/techrote/ENTROPY-STATION/actions/runs/48702248618) also passed.

| Witness | Result |
| --- | --- |
| Actual exhibition lifecycle | 84 checks, zero failures |
| Existing neutral-inspection lifecycle regression | 120 checks, zero failures |
| Full-HD rendered integration | 44 checks, zero failures; eight 1920×1080 readbacks |
| Effects-off hull against hidden-craft control | 1,376 of 11,700 sampled pixels changed; mean absolute RGB difference 0.00587967 in the stated 520×360 region |
| Normal inspection against fully retired-craft reference | Zero changed samples; both complete decoded RGBA8 images share SHA256 `309c35440b6f0d8f6847ee409dfc2f948d162d0a6a5de485b1827becbe274cbd` |
| Source identity before and after execution | All 604 tracked paths match the selected commit; no content or index differences |

The immutable [evidence commit `b3025de0e57c3c91d890c64c7898c4c2346ba9d6`](https://github.com/techrote/ENTROPY-STATION/tree/b3025de0e57c3c91d890c64c7898c4c2346ba9d6/presentation/exhibition/evidence/tug-integration-48702248688) contains `qualification.json`, complete command logs, import-preset receipts, and the three JSON test reports under `tug-integration/`. Its eight PNGs preserve ordinary presentation, Effects-off, absent-craft control, normal inspection, fully retired normal reference, restored Lit, a constructed completed hull record, and subsequent interior retirement. The ordinary presentation and Effects-off frames were independently viewed after execution; the hull remains legible and the exhaust/lamp suppression is visible. These measurements establish correctness of this exact source, not target-hardware throughput or a running external physics solver.
