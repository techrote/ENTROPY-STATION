# Astronaut coordinate boundary

This additive integration policy follows the shared sector-local SI contract. Actor pose packets use local `position` and orientation; velocity components use the matching canonical simulation axes. The current actor adapters require an **identity effective simulation host**, including ancestor translation, rotation and scale. A displaced or rotated actor body remains valid. Its parent hierarchy must not introduce another physical coordinate transform.

Logical sector frames remain independent: the coordinator can describe moving and rotating world references, convert velocities with the frame transport terms, and perform generation-fenced transfers. Moving support bodies and spacecraft also remain supported. Moving a Node parent is not a substitute for either mechanism in this cohort.

## Public admission

`has_canonical_simulation_host() -> bool` checks the live parent host transform directly, with an absolute origin tolerance of 1 micrometre and an axis tolerance of 1e-6. It does not compare distant body positions with relative tolerance. `coordinate_frame_status() -> Dictionary` returns an explicit reason, pose frame and sector ID. Detached construction is provisional; an attached hierarchy outside the live tree is not admitted.

An unsupported live host produces an empty `snapshot()`, rejects snapshot/state imports, gameplay input, gravity/hazard mutations, boarding, departure clearance, tether/grip creation and domain transfer admission. Equipment release and logical state export remain available for cleanup and recovery. Existing rejected-command telemetry remains observable. No partial position-only conversion is attempted.

`set_physics_authority(active) -> bool` now reports admission. Unsupported activation disables participation and returns false. A host that becomes unsupported during active simulation is fenced in the next fixed callback; force planning is also guarded. Restoration requires returning to the supported host and explicitly reactivating authority. Seated actors retain their occupancy exclusion when reactivated.

The same boundary guard is applied to the isolated support-exchange copies so their only force-policy difference remains the experimental exchange. The experiment is not selected by this change.

## Qualification boundary

Current standalone actor laboratories create their planar and volumetric hosts at identity. The cumulative laboratory also uses identity hosts and records sector offsets in coordinator frames. Existing actor numerical cases remain applicable, but this new guard must receive a fresh runtime pass. The primary actor suite includes eight live ancestor cases: translation, rotation, scale, and a 1 cm translation with the body at a 10 km local coordinate in each physical domain, with a nested identity direct host. Each case checks record rejection; atomic state import rejection; command, force, gravity, boarding and equipment refusal; actual fixed-boundary participation fencing; and successful explicit restoration, seating and departure. The positive control uses a physically displaced and rotated actor under an identity host, demonstrating that physical body motion remains valid. No runtime pass is claimed by this source checkpoint.
