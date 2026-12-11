# ES-003 — Orbital architecture, persistence and residency

**Disposition: Experimental / Draft / HOLD.** This subsystem supplies a deterministic district, persistent identities and save/reconciliation contracts for the habitat expedition. It does not qualify mission 001's physical actor domains or mission 002's final artwork.

## Architecture and content

The generated hierarchy is star system → orbital region → megastructure → maintenance district → ten compartment sectors. `core/world/orbital_generator.gd` owns generation version 1; the authored content revision is 3. `generate(seed)` produces a JSON-only world; a small integer LCG varies authored modular widths and depths while preserving the playable routes and required recovery resources. The same generation version, content version and seed produce the same full-precision JSON. No global random-number state is used. Revision 2 added separate storage/beacon mounts while preserving all existing identities, and named the implemented service-beacon knowledge effect. Revision 3 reserves the original refuge berth for shelter construction and supplies readable labels for all six mounting positions.

In newly generated revision 3 content, `anchorage:refuge_slot` permits only a shelter. Storage and beacons retain the auxiliary and dedicated equipment mounts, so ordinary equipment construction cannot occupy the expedition's only shelter opportunity. The generator validates this separation. Mounting IDs and positions are unchanged. Existing revision 1/2 saves retain their embedded content definitions, permissions and placements; loading does not regenerate the world, relocate equipment or overwrite the older slot's permissions. This is a correction for new expeditions, not an implicit migration of an already occupied legacy berth. Unknown content revisions require an explicit migration instead of being silently adopted.

The default world has readable role identities such as `anchorage:workshop`. They remain stable within the world when a scene is loaded, retired, saved or reloaded. `generate_namespaced(seed, namespace_id)` is an additive expansion API for independently instantiating the authored district without entity or sector identity collisions. Content catalog IDs remain shared because they identify immutable reusable content. Namespace strings are validated; the default expedition's IDs do not change. The demo infrastructure builder remains responsible for applying its role mapping to a new instance; the optional generator API alone is not a claim of a playable multi-orbital campaign.

`world.sectors` contains canonical metre origins, local rectangular extents, extrusion depth, volume, independent anchors, environment IDs, construction traditions and landmarks. `world.graph` remains compatible with the foundation habitat v1 schema. `world.traversal` separately identifies walkable hatches and their local entry/exit anchors. A pressure boundary, visible room, traversal connection and a physics body are different authorities. No graph edge is inferred from an image.

| Location role | Physical and archaeological purpose |
|---|---|
| dock | A contemporary pressure shelter attached to much older mooring interfaces; safe arrival. |
| vestibule | A younger seal cut across a worn earlier opening. |
| workshop | Recovery resources, diagnostic observations and a construction position. |
| switchroom | Incompatible connector generations meet a damaged power module. |
| coolant_gallery | A leaking return route couples coolant loss, heat and electrical protection. |
| archive | A service palimpsest teaches an operational relationship and access sequence. |
| machine_vault | Valuable salvage and a security response conditioned on learned operation. |
| refuge | A depressurised habitation recess can become a persistent foothold after restoration. |
| service_bypass | A genuine alternative route from workshop to archive, with coolant repair supplies. |
| scar | An optional low-pressure branch with a separately declared external vacuum breach. |

These descriptions are original, provisional observations. “Accreted ribs”, “Ceramic continuities” and “Bolted inheritance” describe apparent construction traditions. They do not establish approved canonical civilizations or dates. The written observations distinguish old physical fabric from younger reuse.

Guaranteed repair resources and discoveries are authored in `content/orbitals/anchorage_definition.gd`. Resource counts must be nonnegative integers, construction anchors must lie inside their compartments, and a resource's knowledge requirement must be learnable from the authored discovery set. Procedural variation cannot accidentally omit the fuse or coolant patch needed for the representative recovery loop.

## Persistence and identity

The authoritative payload contains `schema_version`, `world`, `simulation`, `gameplay` and `elapsed_s`. It can additionally contain a foundation-v1 `player_entity`, an `entities` array, `streaming`, `events` and an `integration` scheduler record. Including the same player in both entity fields is rejected as duplicate ownership.

`core/entities/entity_registry.gd` validates foundation entity records, including normalized orientation, finite metre/velocity/mass quantities, a valid physics-domain label and generation. A planar entity cannot silently carry off-plane momentum. Register, restore and state-update operations stage validation before changing authority. Returned records are copies. This registry does not create physics bodies or change domain ownership; mission 001 remains the physical transfer authority.

`core/persistence/json_contract.gd` permits JSON primitives, string-keyed dictionaries and arrays only. It rejects nonfinite numbers, engine objects, RIDs and explicit temporary engine-handle fields. Integer values must fit JSON's exact range. Traversal is bounded by nesting and item limits, preventing an unbounded hostile save walk.

The save envelope is version 1 and contains an exact full-precision JSON payload string, a revision and a SHA-256 checksum over format, version, revision and those exact payload bytes. Hashing exact bytes avoids parse/serialize number-type differences. This detects accidental modification; it is not an authentication or anti-cheat signature.

The initial released habitat save format has no historical predecessor. The migration interface reports version 1 as an identity migration and rejects every unsupported version with `explicit_migration_required`. Inventing values for a future or unknown save is deliberately unsupported.

### Save and load API

```gdscript
const SAVE = preload("res://core/persistence/habitat_save_store.gd")
var receipt = SAVE.save("user://es-habitat-003/expedition.json", payload, previous_revision)
var loaded = SAVE.load_save("user://es-habitat-003/expedition.json")
if loaded.ok:
    # Stage all subsystem restores and swap the live expedition only if all pass.
    var staged_payload = loaded.payload
```

`expected_revision=-1` accepts the currently committed revision. Passing an explicit revision rejects a stale caller. There is one synchronous writer per save slot. Independent processes writing one slot concurrently are outside this contract.

Publication steps are:

1. Validate the payload, installed content paths, identities and all JSON numeric types.
2. Write `.pending`, flush, close and read it back through the same checksum/semantic decoder.
3. Stage and verify `.previous.pending` from the last good primary, then publish `.previous`. A corrupt primary never replaces a good recovery copy.
4. Recheck the committed revision and rename the verified `.pending` over the primary.
5. Read back the committed revision before reporting success.

Load recovers the previous committed copy when the primary is absent or corrupt. It ignores staged, unpublished files and reports `pending_ignored`. If it recovers the previous version, the receipt contains `recovered=true` and the primary failure. A checksum-verified newer envelope, unsupported payload version or unavailable required content produces an explicit incompatible-save error instead of rolling progress back. Save refuses to overwrite those bytes. If neither committed copy validates, load fails without supplying replacement state and preserves the corrupt evidence.

The API only writes beneath `user://`. It rejects project-resource paths and traversal components. Content references use safe project-relative `res://` paths, allowing mission 002 to replace the placeholders with authored packages while retaining the physical graph. Missing content is an explicit error. An optional installed-content ID list provides a stronger catalog gate.

Godot documents that `FileAccess.flush()` writes its buffered data and that `DirAccess.rename_absolute()` overwrites an existing destination. This implementation uses that process-interruption boundary and keeps a verified previous version. It does not claim directory-fsync durability under sudden power loss or arbitrary network filesystems. Cross-platform headless tests must pass before a candidate is selected.

Sources: [Godot FileAccess](https://docs.godotengine.org/en/stable/classes/class_fileaccess.html#class-fileaccess-method-flush), [Godot DirAccess](https://docs.godotengine.org/en/stable/classes/class_diraccess.html#class-diraccess-method-rename-absolute), [Godot JSON](https://docs.godotengine.org/en/stable/classes/class_json.html#class-json-method-stringify).

## Residency and elapsed simulation

`core/streaming/sector_streamer.gd` separates visual residency from physical simulation. `set_focus(sector_id, radius)` returns activated and retired visible sectors; it never deletes their cached physical state or marks a coupled graph as frozen.

The streamer holds one explicit global clock and a `simulated_until_s` for every sector. Their difference is elapsed simulation debt. Leaving and returning cannot refill atmosphere, restore resources or erase damage. The parent expedition continues to simulate its entire small connected graph, then stamps each sector's snapshot with the same completed physical time.

For future dormant, physically independent sectors, `plan_reconciliation(sector_id, budget_s, step_s)` returns bounded step durations, a through-time, a generation fence and the remaining elapsed debt. The caller must run the real model before `commit_reconciliation(sector_id, through_s, state)`. The streamer does not approximate physical events itself. A partial budget preserves all remainder; a stale, duplicate or incorrectly timed commit fails. A sector is ready only when its actual reconciliation reaches the current clock.

`coupled_groups(graph, other_couplings)` unions open atmosphere connections and explicitly supplied thermal, power or fluid couplings. A connected physical group must advance together even if only one sector is visible. Vacuum is an external boundary, never a resident sector. The caller supplies secondary couplings because gas topology alone does not describe every infrastructure dependency.

The save payload's `elapsed_s` is completed authoritative time, agreeing with model `time_s` fields when present. `integration.pending_s` is separate, nonnegative unprocessed time; it must not be added twice. Scheduler restoration validates pause type, available time scales and integral command/event sequences. Stream snapshots preserve per-sector debt; pending reconciliation plans are deliberately discarded on restore and must be replanned against the restored state.

## Qualification and remaining gates

Run with the exact baseline engine:

```sh
godot --headless --path . --editor --import
godot --headless --path . --script tests/habitat/test_world.gd
godot --headless --path . --script tests/habitat/test_persistence.gd
```

The world suite covers one hundred seeds, deterministic replay, physical/traversal connectivity, alternate paths, guaranteed repair resources, strict references, namespace independence, graph and inventory corruption, entity generations, off-plane state and engine-object exclusion. The persistence suite performs real disk publication and readback, interruption after staging and backup, checksum corruption, prior-version recovery, missing content, stale publication, hostile numeric types and transactional restoration. Streaming checks cover ten-thousand-second absence with a sixty-second catch-up budget, unprocessed remainder, generation fencing, duplicate commits, resident retirement, saved debt, and coupled update groups.

Tests emit JSON receipts and exit nonzero on failure. CI run URLs and exact tested source identities belong in the parent mission evidence. This document does not substitute static inspection for an executed result.

Remaining boundaries are explicit: no full star-system streaming stress qualification, no multi-process save writers, no power-loss durability claim, no unknown-format automatic migration, no physical actor-domain qualification, and no final visual-fidelity claim. The ten-room expedition is the functional representative instance.
