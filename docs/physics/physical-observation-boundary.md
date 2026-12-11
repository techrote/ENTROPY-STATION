# Derived physical observations during capture

The generic canonical body authority is `state.physical_inertia`, refreshed from the live rigid body's explicit or observed inertia. A preserved outer alias can otherwise remain planar after a 2D-to-3D transfer, which is unsafe for a consumer that passes a coordinator snapshot into crew capture.

A controller may now implement `export_physical_observations() -> Dictionary`. It owns exactly two derived keys: `physical_geometry` and `physical_inertia_kg_m2`. The response must be JSON-safe, contain exactly these keys, use a nonempty geometry dictionary, and supply a finite numeric inertia vector. The adapter validates the alias against its current canonical native-body diagonal with eight float32 epsilon relative tolerance. A planar alias reports zero X/Y and actual Izz; the canonical record may separately retain volumetric X/Y for a later handoff. A 3D alias must match all three positive body inertia components.

Capture writes these two keys into its independent result copy. The hook cannot replace identity, persistent adapter payload, inventory, damage, equipment references or the canonical inertia record. Unknown keys, runtime handles, nonfinite/overflowing values, malformed replies or mismatched inertia make the snapshot invalid. A source transaction rejects before destination construction or source freezing; destination capture failure follows the existing rollback path. Hook implementations are read-only observations.

Actor live control/contact fields such as grounded, magnetic, climbing, grip, tether and mode remain the actor snapshot interface's telemetry. Arbitrary keys preserved in a generic coordinator state bag are not automatically refreshed observations. Consumers should use the documented live API when they need those transient values.

The generic domain suite adds34 checks: actual 2D-to-3D-to-2D derived-state refresh, persistent-reference preservation, source-record nonmutation, eight invalid response cohorts, rejected transfers before factory invocation, and restoration to a valid planar record. Actor tests additionally compare actual actor snapshots with coordinator observations. These new checks need fresh hosted evidence; previous241/241 results cover the preceding source.

## Hosted qualification

The combined source `a93d8aa87a9941dba20f68c15c483c2a569a5f19` (tree `a5ef07f429e257d15d3a4267df9df58e0e1cd81c`) passed the 275-check domain suite on both Windows and Linux in run [48701863491](https://github.com/techrote/ENTROPY-STATION/actions/runs/48701863491). The same lanes passed 26 engine checks and 41 interpolation checks, with actual RapierPhysicsServer2D and RapierPhysicsServer3D identity. Each domain run recorded 84 receipts and 52 successful transfers, including the live-observation round trip and all eight malformed-hook cohorts. Complete extracted case rows and archive digests are retained in `docs/physics/evidence/domains-a93d8aa-both-platforms.json`.

This is headless functional evidence for the selected Godot 4.7.2 / stock Rapier 0.36.1 pair. It does not change the retained adverse collision disposition, qualify Godot 4.8 editor loading, or establish owner-hardware performance.
