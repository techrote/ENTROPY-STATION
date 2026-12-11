# ES-FOUNDATION-000 — Shared architecture

> **Historical foundation architecture — not the current gameplay mandate.** Read [ES-DESIGN-002](../design/ES-DESIGN-002.md), [2D-GAMEPLAY](2D-GAMEPLAY.md) and [ENVIRONMENT-ADMISSION](ENVIRONMENT-ADMISSION.md) first. The original dual-dimensional gameplay and mandatory co-loading/transfer acceptance below are superseded. Preserve compatible authority, units, persistence and presentation contracts; no free-axis 3D gameplay or mandatory 3D/2D transfers in the corrected product.

Status: architectural baseline; all production qualification pending.

## Authorities
- Persistent world/entity registry: stable identity, sector-local pose, inventory, damage and simulation links; no runtime engine handles in saved data.
- Physics domain coordinator: one owner per entity (none, 2d or 3d); fixed tick commands and generation-fenced transactional handoffs.
- Habitat graph: compartments, connections, machines, networks and persistent physical state. Physics applies forces from graph outputs, not a cellular engine.
- Presentation: read-only state snapshots, continuous interpolation, environment layer manifests, live hybrid 2D/3D effects; no authoritative gameplay via shader or rendered pixels.
- Authoring: versioned manifests and independent collision/interaction metadata. Runtime assets separable from Blender source/intermediates.

## Runtime model
Sector-local right-handed metre coordinates (+X right, +Y up, +Z out of canonical XY plane); Godot Canvas mapping is 64 px/m and Y inverted (provisional). See contracts.md. Sector origins are distinct from render transforms. Explicit entry/exit anchors map coordinate frames.

Use GDScript first; native extensions only with demonstrated need. Initial physics tick 60 Hz; configurable and qualified before changing. Use immutable completed snapshots/interpolation for presentation, fixed tick authority for commands, and multirate habitat systems. Avoid redundant scene traversal, excessive transparent overdraw, per-frame full texture publication or indiscriminate SubViewports.

## Dual-dimensional physics
Rapier2D for planar interiors, actors, props, joints and constrained flight. Rapier3D for exterior flight, EVA and selected volumetric environments. Separate packages may conflict; prove co-installation and both actual backend identities on both OSes. If impossible, document alternatives and keep the gate open. Never silently label Godot built-in physics as Rapier.

Domain ownership transfer must be explicit, transactional, generation-fenced and rollback-safe. Do not simultaneously solve the same body twice. Preserve identity, mass, damage, equipment, linear/angular state where representable. A 3D-to-2D transfer cannot silently discard off-plane momentum; use a defined capture/alignment policy with recorded impulse or refuse the transfer. Docking constraints belong to the source domain until handoff commits.

## World and simulation
Star system -> orbital region -> structure -> district -> compartment/exterior sector -> entities and network nodes. Seed/version generation; authored landmark overrides; connectivity and survivability validation. Stream active sectors, retain dormant state and reconcile elapsed simulation with documented bounds. Graph atmosphere, thermal, power, coolant, fire, radiation, structural failure and machinery systems exchange explicit units and conservative ledgers. No pixel world.

## Integration
Three foundation branches share the contracts and schema fixtures. One team owns each subsystem. Shared changes are additive and reviewed; no hidden side effects or unilateral scene hierarchy requirements. Converge in 004 from qualified exact donor heads. Publish portable Windows and Linux outputs only after runtime, provenance and integration checks. Draft/HOLD pending explicit owner acceptance.
