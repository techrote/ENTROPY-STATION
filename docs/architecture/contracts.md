# Shared contracts v1

> **ES-DESIGN-002 precedence:** [2D-GAMEPLAY](2D-GAMEPLAY.md) is normative for production. Active controllable/gameplay physics uses only planar Rapier2D. Existing XYZ/quaternion representation and domain enum are retained for compatibility and historical fixtures, not as permission for 3D gameplay. 3D is presentation/isolated research. New production transfers are sector-local 2D-to-2D or activation/retirement; refuse or explicitly migrate incompatible legacy saves.

Normative interface intent; foundation helpers and JSON fixtures are executable examples, not completed persistence or solver systems.

## Coordinates, time, units
- Sector-local canonical XYZ is right-handed, metres, +X right, +Y up, +Z out of canonical XY plane. World sector origin is a separate reference. Godot 3D presentation maps canonical planar positions into its rendering frame; depth and camera orientation are presentation-only.
- Godot Canvas: (x_px,y_px)=(64*x_m,-64*y_m), provisional 64 px/m. Planar canonical angle is counter-clockwise about +Z; Canvas angle is its negative. Angular velocity follows the same convention. 2D forces/impulses, shapes and velocities must convert coherently at the backend boundary. Never mix metres and pixels in authoritative data.
- SI units: kg, m, s, rad, Pa, K, mol, J, W, V, A, Gy/Sv as explicitly appropriate. No ambiguous unitless temperature/pressure; quantities finite and physically bounded where applicable.
- Fixed simulation tick initially 60 Hz; input command sequence, generation and tick accompany mutation. Multirate graph update intervals declared and measured. Presentation interpolation never modifies authoritative state.

## Identity and persistence
Use nonempty stable string IDs, unique in save world. Entity record schema_version, entity_id, sector_id, kind, physics_domain, generation, pose_m, linear_velocity_m_s, angular_velocity_rad_s, mass_kg, state. Pose uses position_xyz and quaternion_xyzw (normalised); planar orientations restricted to rotation about Z. Persistent inventory/equipment/damage IDs remain stable. Engine RIDs, Nodes, renderer objects and temporary paths must not be saved. Save format is versioned, atomic, migration-tested, rejects corrupt/nonfinite values. No claim of implemented persistence yet.

## Physical transfer transaction (planar production)
Production transitions preserve the XY plane; no player or ship 2D/3D handoff. Source and destination domains for new gameplay are 2d/none, and sector/anchor changes are 2D-to-2D. The legacy general request shape below remains useful for identity fencing and research, but its 3d value is not production-authorised.

Request: entity_id, expected_generation, source_domain, destination_domain, source and target sector/anchor, requested_tick. Validate ownership, destination availability, capture rules and constraints; stage new representation without active authority. At fixed tick freeze source, convert units/frame and velocities, apply explicitly modelled docking/capture impulses, activate destination and retire source, increment generation. Roll back on failure. Emit a receipt (accepted/rejected, generation, tick, reason, source/destination state, applied impulse/torque). Reject stale or duplicate commands; exactly one active body. Domain none is non-physical/dormant, not a fallback solver.

## Habitat links
Compartments: stable ID, volume_m3, temperature_k, gas amount by species in mol, pressure derived from equation of state. Connections: endpoint IDs (or explicit vacuum sink), area_m2, open fraction, seal/leak state, conductance/model ID. Machine and structural entities link by stable IDs. Explicit energy/mass/charge ledgers with external sources/sinks; validate graph endpoints and nonnegative state. No per-pixel gas solver.

## Layer manifests
See layered-environments.md and schemas/environment.schema.json. Layer IDs unique; deterministic sort (depth_m, order, id); separate art and physics metadata; asset paths project-relative res://; authored extents and camera anchors; optional maps only when explicitly absent. Real asset dimensions/colour space and depth semantics must be validated by importer.

## Events
Shared envelope: schema_version, tick, sequence, entity_id or graph_id, generation where applicable, event_type, payload. Immutable events with deterministic ordering within a session. No promise of cross-platform bitwise physics determinism; define tolerance and reproducibility criteria per test.
