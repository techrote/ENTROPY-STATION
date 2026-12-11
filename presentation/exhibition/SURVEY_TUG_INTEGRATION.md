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

The render script requires a real display surface and exits2/SKIP for a headless display. It writes unchanged PNG readbacks and a JSON receipt. Software Vulkan results qualify visual correctness only; the target-hardware and sustained campaign remain separate gates. Exact integration evidence is pending this checkpoint.
