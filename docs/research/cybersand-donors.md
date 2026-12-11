# CyberSand selective donor intake

**Active ES-DESIGN-002 donor direction (11 December 2026).** The physical actors and flyers are the behavioural reference for both spacecraft and indoor exploration. Inspect current selected implementations and successors; do not infer the final roster from an old catalogue. At verified CyberSand main `05e8049054bc3b7ef8c87a809ffd1c57fcba972e`:

- [player_actor_catalog.gd](https://github.com/techrote/cybersand/blob/05e8049054bc3b7ef8c87a809ffd1c57fcba972e/godot/scripts/player_actor_catalog.gd): actual identifiers `arcadelander`, `stuntbuggy`, `trialsbike`, `acrobat`, `jetbarrel`. Arcadelander is the default handling reference; stunt buggy and trials bike are verified wheeled actor families.
- [actor_rig_catalog.gd](https://github.com/techrote/cybersand/blob/05e8049054bc3b7ef8c87a809ffd1c57fcba972e/godot/scripts/actor_rig_catalog.gd): actual `gyrocrate` (rolling flywheel, spin-powered hop, counterspin/self-righting), `crawler` (tracked microtank), other physical actor rigs.
- The following historical flight/rig donor families remain candidates. Audit actual actuator logic, body dimensions, assistance, torque/traction, input, joints, control response and dependency boundaries. Use them for differentiated planar spacecraft, compact drones, rolling/wheeled explorers and optional articulated actors. Preserve the feel through behavioural comparisons. Do not invent a new free-axis 3D control system, require a mandatory walking protagonist, or carry over the pixel engine.

Catalogue presence and descriptions were verified, not full behavioural equivalence, source rights or integration fitness. No donor implementation was copied by this documentation change. See [2D gameplay](../architecture/2D-GAMEPLAY.md). Historical source observations follow.

Observed 10 December 2026 via GitHub; not a licence clearance, source-level behavioural audit or production endorsement.

- Main: https://github.com/techrote/cybersand/commit/05e8049054bc3b7ef8c87a809ffd1c57fcba972e (tree 596592a843aaddbb3bca35fa20e0998bd19ccddc).
- PixelFlyers Atmospheric 003: https://github.com/techrote/cybersand/pull/952, observed head 9d65055d4f515b40e05c8f0c385404a5360da72d; PR body identifies frozen candidate b0acff0546d80acf076e965ea610720314e5f2bc. Experimental/draft; do not infer head is qualified.
- Cumulative foundation: https://github.com/techrote/cybersand/pull/966, observed head cb7f122db4ef9bbfd0b49fcf71f80cd48998c48f (tree 907bb921f42375afae6b2b909019b5682c7a3ecc); experimental/HOLD. Do not wholesale integrate.

Candidates in godot/scripts/ on main: player_acrobat_controller.gd, player_actor_catalog.gd, actor_rig_motor.gd, actor_rig_actuation.gd, physical_actor_rig.gd, physical_flight_controller.gd, physical_flight_profile.gd, player_vehicle_controller.gd, physical_usable_* and rapier_physics_bridge.gd. On #952 inspect pixelflyers/flight_model.gd, aircraft_rig.gd, aircraft_structure.gd and relevant tests. Compare mature handling and lessons with current successors; verify exact source identity, dependencies, test evidence, and ownership/licence before extraction.

Do not transplant cell_world, native pixel simulation, terrain generation, material-history publication, Workbench dependencies or atmospheric pixel sampling. Rewrite tightly coupled systems against physical domains and habitat graph. Record donor file/commit, licence, modifications and behavioural equivalence or intentional differences.

CyberSand LICENSE_STATUS.md at main explicitly records no selected public licence. Public repository visibility does not resolve original ownership/redistribution. ES-FOUNDATION-000 copies no donor source. Mission 001 may inspect and design behaviour; code extraction is conditional on owner rights and third-party audit.
