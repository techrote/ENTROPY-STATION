# Foundation programme and ownership

> **Historical 001–004 programme.** This record preserves prior scopes and qualification requirements. The owner correction [ES-DESIGN-002](../design/ES-DESIGN-002.md) and [ES-007 reclamation](ES-007-RECLAMATION.md) supersede conflicting active mandates, especially separate 3D gameplay, mandatory dual-domain loading/transfers and independent demonstrations. Do not relaunch the old programme as the production plan.

Each of 001–003: Astra Pro supervising parent + exactly three actual specialist subagents, approximately five hours of substantive engineering where execution permits. No simulated subagents, time claims or automatic merges. Work in parallel from exact ES-FOUNDATION-000 main commit. Coordinate through shared contracts and draft PRs.

| Mission | Branch | Primary write scope |
|---|---|---|
|001 Physical foundation|renaissance/physical-foundation-001|core/physics_domains, gameplay/actors, gameplay/spacecraft, gameplay/equipment, physics labs/tests, addons/rapier, dependency qualification|
|002 Layered visuals|renaissance/layered-visual-002|presentation, art_source, content/architecture, addons/entropy_authoring, visual labs/tests|
|003 Habitat simulation|renaissance/habitat-simulation-003|core/world, core/entities, core/persistence, core/streaming, simulation, gameplay/construction, gameplay/autonomy, gameplay/combat, content/orbitals, habitat labs/tests|
|004 Convergence|integration/expedition-convergence-004|integration after sibling candidates selected|
|Upstream|experimental/upstream-godot-4.8|isolated experimental engine/backend qualification|

Shared root/project settings, schemas/core/contracts, main scene and common CI are coordination-owned: propose additive changes with migration/test plan; do not overwrite sibling changes. Each team may create its own demo under scenes/laboratories/<mission>/ and tests/<mission>/. Keep a separate integration-facing adapter and documented run commands. Rebase only with explicit custody of original evidence; avoid force-pushing other work.

## 001 — Physical foundation
Specialists: (1) stable Godot and Rapier co-loading, backend identity, CCD, contacts, joints, lifecycle and domain transfers; (2) astronaut locomotion, EVA, boots, tethers, equipment; (3) differentiated spacecraft, thruster torque/mass, docking, towing and modular construction interface. Deliver runnable laboratory with both domains and player-to-ship interaction. Check conservation/transfer receipts, thin-wall cases, attachment, collision recovery, input and repeated transitions. Selectively extract donor code only after rights audit; no pixel engine.

## 002 — Layered visual foundation
Specialists: (1) alpha/depth compositor, continuous parallax, projection and relighting; (2) Blender/AI asset pipeline, authoring importer and original ancient industrial/biomechanical environments; (3) spatially integrated FX, occlusion, GPU/CPU profiling and scalability. Deliver runnable gallery/traversable stage and reusable authoring examples. Use actual pre-rendered transparent layers; do not replace with full real-time geometry. Validate maps, depth, transparency, colour, streaming and 1080p frame pacing.

## 003 — Habitat simulation
Specialists: (1) conservative compartment atmosphere and power/thermal/fluid/radiation/structural graph systems with explicit coupling; (2) seeded modular orbital architecture, authored landmarks, streaming and persistent world; (3) survival/equipment interfaces, salvage/repair, knowledge progression, construction and autonomous inhabitants. Deliver runnable district with a real causal infrastructure restoration/hazard loop and save/load. Validate conservation, graph connectivity, failure propagation, persistence and accessible difficulty controls. Integrate with 001 actor/equipment interface without duplicating authority.

## 004 acceptance
Select exact tested sibling commits; reconcile settings, identity, units, physics and presentation. Deliver provisional Sepulchral Anchorage expedition: survey, approach, dock/EVA, board, restore infrastructure, discover, recover, return or establish foothold; save/reload. Several differentiated vessels and environments. Windows and Linux portable evaluation. Test functional headless and actual hardware separately. Target sustained 60 FPS at 1080p on Ryzen 5 5600X/TITAN RTX Windows 11, scale toward 120 FPS; report p50/p95/p99 frame time, CPU/GPU work and streaming hitches, not one-off compilation as principal KPI. No production claim without physical owner acceptance. Full questionnaire is long-term direction; do not claim all features completed in first slice.

Every handoff: exact source/tree, dependency hashes, licence/provenance, changed scope, test receipts, failed/skipped gates, evidence paths, runnable launch command, known limitations, draft PR. Preserve failures and rejected candidates.
