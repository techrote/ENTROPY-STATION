# ES-007 environment recovery

## Current source and ownership

Specialist 2 owns `presentation/reclamation`, `art_source/reclamation`, `world/districts/mooring_loom`, and the focused environment/camera/render probes. Local checkpoints through `c498fd5` were integrated by Specialist 3. The authenticated design base is `311f93d0b6f4f21e3edda274fb336af55080b301`; art-direction commit is `af214954af2af851931a38e8d6fc15e8d0d3d7ca`. The own branch `specialist/es007-environment` is published through Git-data because direct Git push has no credentials. The immutable atlas reference remains separate and unchanged. Source identities, exact native image dimensions/alpha and generation prompts are durable in `assets.json` and `generation.json`.

## Geometry and presentation contract

The one Mooring Loom district is 96 × 40 metres at 64 px/m, Canvas y down. `geometry.json` is authoritative for static collision, passage clearance, anchors, pressure topology and gravity regions. Integration owns the actual dynamic gate/shutter/lift bodies and application observations. Presentation follows bodies through `bind_machine`; it never sets body poses or infers clearances from painted pixels. The four vehicle skins follow actual bodies; wheel sprites follow independent wheel bodies. The contact accent reads `_support_point`, `support_normal` and valid `_support_body` only while grounded, as confirmed by the physical specialist; these values are already in world coordinates.

## Qualification scope

`tests/reclamation/validate_environment_007.py` verifies native source identities, true alpha and authored geometry: 38/38 after eleven assets. `tests/reclamation/camera_continuity_007.gd` independently exercises the production camera with synthetic nonphysical targets: 1500/1500 positive fractional camera and parallax increments at 0.06 px/s; calm stationary handoff capped at 900 px/s; explicit instant cut exact; a 960 px/s moving target converges with a stable 248.67 px smoothing lag. This probe is not a physical gameplay or hardware performance claim.

Own parsing/camera probes use Godot 4.7.2 and the valid `physics/rapier/solver/num_threads=1` override. Final visual evidence must use the cumulative ordinary product scene/settings, which also have that valid key. `visual_route_007.gd` inherits the actual integration route and uses admitted pilot inputs, no pose writes, then captures selected actors after the camera settles. The software Xvfb/Mesa renderer is explicitly separate from owner TITAN RTX hardware qualification.

## Retained adverse observations

The first editor import at foundation/default settings exited134 after importing; its original log remains in the task workspace. It is not labelled a one-worker run. Subsequent parse/import with the explicit valid override completed cleanly. Initial textured ordinary rendering had black exterior because a relative child z was applied twice and the sky covered the plate; `8462ce9` fixes ordering. The same checkpoint removes accidental double-albedo shader multiplication. These are retained historical results, not current product claims.

The first actual rendered route stopped the gyro near x3336 against a correctly parked buggy at x3430. Native inspection confirmed genuine chassis collision. This adverse route is retained by integration as `rendered-route-parked-blocker-adverse.json`; no collision was disabled. The corrected cumulative route clears the drone upward, drives the buggy through the powered gate to x5740, then rolls the gyro to x4750. Integration reports 42/42 route gates at 8862 native ticks before final visual rerender.

## Remaining acceptance

Capture final ordinary berth/interior/vehicle frames after integrating this finishing checkpoint; inspect registered moving leaf/recess backing, native mip detail, catwalk fade, contact contrast and independent wheel motion. Record software renderer metrics separately. This package remains Experimental / Draft / HOLD for owner evaluation; no main merge or production admission is authorized.
