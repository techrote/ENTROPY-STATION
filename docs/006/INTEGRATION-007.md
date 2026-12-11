# ES-006 intake for 007

Disposition: Experimental / Draft / HOLD. This is an environmental presentation and traversal product, not an authorized merge into game main. Use the final selected commit/tree and exact receipts recorded in the ES-006 delivery index; do not infer qualification from a moving branch name.

## What to consume

`content/environments_006/catalogue.json` selects five production locations: Low-Bell Bunks, Inversion Clinic, White Keel Yard, Brine Conservatory, Cartographer’s Wake. Each entry binds a layered environment manifest, machinery package and spatial sidecar by stable environment identity. `content/environments_006/studies/catalogue.json` is a separate two-study catalogue and must remain labelled as such. The original `content/architecture` catalogue and ES-002 exhibition are retained.

The compositor and pre-rendered layers remain the defining presentation. Native-resolution artwork, transparent components, clean backing, shadows and declared auxiliary controls are preserved. Real-time actors, lights and spatial FX provide depth augmentation. No cell/pixel simulation is imported. Source atlas is pinned to `b869b974a8019cb95cbaee1d43e79c7a55f35321`; exact paths, source hashes, repair masks, recipes and limitations are recorded in `art_source/006-FOUNDRY.md`, each production sidecar and the graphical qualification receipts.

## Authority boundary

`presentation/machinery_006/machinery_presenter.gd` accepts versioned, generation-fenced completed snapshots. Its command signal is a request, never permission to mutate production infrastructure. Replace `lab_fixture_authority.gd` with the owning 007/physical/habitat adapter; retain stable machine/entity/sector IDs and state validation. The laboratory authority's process-local generation fence prevents delayed commands surviving a replaced scene; it is not a production save identity system.

`presentation/spatial_006/spatial_stage.gd` owns explicitly authored camera-plane collision fixtures and interaction reach only while fixture authority is enabled. `set_fixture_authority(false)` retires its local collision/actor authority before binding a physical actor owner. Do not run this Godot CharacterBody3D fixture in parallel with a Rapier-owned production actor. Rendered/headless fixture passes do not establish mission 004 or backend physical qualification.

The spatial adapter projects the current accepted machinery pose and validated clearance geometry into native collision and actor-specific route admission. Bind geometry with `configure_gate_clearance(package)`, then provide the complete accepted state to `apply_gate_state(machine_id, standing_passable, accepted_state)`. The boolean argument is the standard standing/default projection for unbound proxies; it must not replace registered geometry or active/saved-stance admission. The Low-Bell curtain and clinic divider use measured horizontal clearance; the membrane retains a moving native overhead shape throughout travel. Restoring a location stages accepted machinery and candidate collision before admitting the actor, and excludes only the old location bodies scheduled for retirement. Failed admission retains the previous live world. Preserve the fresh-process passage tests when substituting authorities.

The membrane study uses explicit art-plane offset `[0,-2.7]` metres and vertical carrier travel `2.2` metres; its original donor PNG is unchanged. Its fixed laboratory hanger and passage proxy are authored to match this placement. This is not recovered source-camera geometry, a production canopy separation or a gas-flow solver. Current accepted pose determines actual physical clearance; pressure can interlock movement and produce a warning, never an invisible solid across an empty aperture.

`fixture.passage_clearance` binds native source witnesses, complete carrier translation, source frame, exact supporting floor, capsule dimensions and contact margin. Runtime configuration rejects stale bindings; offline pixel qualification checks the referenced source hash and support. Horizontal cross-sections derive aperture admission from the capsule radius. The membrane's native overhead shape follows its measured hem throughout motion, including crouch-only openings, so standing beneath a partial opening remains physically blocked. `Spatial.project_gate_passability` derives dormant admission from the saved stance; the live adapter uses the active stance. The standard machinery `passable` snapshot represents standing clearance and must not override actor-specific route admission. Authoring saves retain full floating-point precision and reject changed motion with stale clearance metadata.

## Spatial and authoring contract

All lengths are metres in the documented art frame; source-pixel anchors retain fractional values. Manifests and sidecars agree on environment identity, image dimensions and extent. Camera motion remains continuous; foreground occlusion is independent of collision. The five locations form an authored route with optional direct laboratory location selection.

The native Godot editor plugin adds Spatial006 and Packages006 docks. Save/reopen and actual runtime interaction admission are exercised by `tests/spatial006/authoring.gd`; native editor control execution and captures are exercised by `tests/spatial006/editor_run.py`. Package source-pixel editing, atomic metadata save, conflict refusal and unchanged PNG bytes are exercised by `tests/spatial006/package_authoring.gd`. The runtime compositor needs no code edit when adding an independently valid catalogue entry.

## Qualification and delivery

Run `python presentation/atlas_006/run_checks.py --godot <pinned Godot4.7.2> --output <fresh-output>` for cumulative native qualification, including the retained ES-002 suite. Rendered qualification adds `--render`; software-rendered evidence is functional/artistic evidence only. The final source also includes the three-gate cross-process runner identified by the delivery record.

`presentation/atlas_006/package_evaluator.py` refuses dirty, changing, development-only or failed qualification. Both native OS packages bundle the authenticated official runtime, project/imports, notices, launchers, source identity and file manifest. Fresh extracted launcher verification is required on the matching OS. Use the exact Windows/Linux delivery receipts, not an earlier source-recovery archive, for owner evaluation.

The game's main branch and independent entsta-maps workflows remain untouched. 007 must reconcile selected 001/003/004/005 sources independently before claiming a cumulative production expedition. Owner hardware performance and final aesthetic acceptance remain separate from cloud correctness.
