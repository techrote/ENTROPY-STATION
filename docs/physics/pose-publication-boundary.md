# Publishing the final handoff pose

`body_adapter.apply_record` imports optional controller payload first and then writes the canonical body pose, velocities, mass and explicit inertia. Godot Node transform setters can defer their notification to the physics server. An import helper alone cannot publish a pose that the generic adapter writes afterward.

The adapter now calls the inherited `force_update_transform()` once after all accepted final setters on a live body. Detached configuration remains detached. This change does not reset custom COM, recalculate an actor's collider, introduce an extra solve, or modify momentum.

The real-body domain fixture transfers from 2D into a frame rotated 90 degrees around X and from 3D into a planar frame rotated 90 degrees around Z, with translated origins. In the same callback after the ownership receipt it observes the public PhysicsServer pose and applies a physical off-centre impulse. The 3D witness has anisotropic inertia: its angular response distinguishes the new orientation from the stale construction orientation. Velocity reads are actual server response getters, not merely Node velocity properties. The public pose getter is labelled as a public boundary check because the Rapier wrapper caches that transform; the impulse response supplies an independent physical observation.

Thirteen new checks cover frame/source admission, both real handoffs, immediate pose publication, linear/angular impulse response, and retirement. Fresh hosted results are required; this source patch does not inherit a passing result. The standing/settled shape admission checks from the preceding checkpoint remain unchanged.
