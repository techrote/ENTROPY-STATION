# Independent CCD source review and executor recovery

Disposition: experimental / Draft / HOLD. This record preserves source analysis completed before an executor outage. It is not a new runtime qualification.

## Independently authenticated dependency source

The upstream Godot Rapier commit is 7bd25b62de20078419f059e6a157df5ded350902. Its Cargo.lock pins rapier2d and rapier3d 0.36.1.

The spacecraft specialist independently downloaded the 2D crate in memory from https://static.crates.io/crates/rapier2d/rapier2d-0.36.1.crate and checked its SHA-256 against Cargo.lock:

b73d84c8e78f4fbd46fb5c800bbdb15cad6ef2bd517de6a4d31fe60edd838f8d

The engine specialist separately authenticated the 3D crate:

033e2edc815d61ab97bd74ed5d1cbea5ebe575218774a7cfedbd3551f0033317

The following selected files are byte-identical across those two authenticated archives:

| File under src/ | SHA-256 |
| --- | --- |
| dynamics/ccd/sweeps.rs | c0b9d1b1defea1a0aa1ef839421f4d5de9932c8e849bc56e247115fe8e84d4f9 |
| dynamics/ccd/ccd_solver.rs | 0543f497406c6d404b6b214d42333532bfe97fc07180da2c946d196d60b7fee8 |
| dynamics/rigid_body_components.rs | 9068320a02f27c7d36ede71f6bc2de2031bff3b34bad74ba5e5f3a7f843fccb4 |

## Causal chain

The wrapper passes its enabled flag directly to Rapier's enable_ccd. In Rapier 0.36.1, a dynamic body with this flag is a bullet. The tier_allows function excludes another bullet from its sweep targets. This is used in both the pre-split first-impact search and the post-solve continuous pass. Increasing the maximum CCD substeps cannot recover a pair excluded before time-of-impact calculation.

The ccd_active field is set by the fast-body criterion independently of ccd_enabled. It therefore witnesses sufficient body motion, not admission of any particular opposing pair. This explains an active CCD flag alongside two enabled dynamic bodies crossing.

One-sided CCD is a useful diagnostic, not a general repair: target_collider_pose uses the target's next_position; the pair cast represents the target by a constant sweep. The 3D path discards a zero-fraction initial-overlap hit. These paths do not implement a full simultaneous relative-motion sweep for arbitrary opposing bodies.

The reviewed round head-on fixture had compatible masks/layers, a positive initial gap, explicit finite inertia, zero gravity/friction/restitution/damping, correctly scaled 2D units and no repeated transform or velocity override. No fixture setup defect was found that explains the retained round-body crossings. Extended rotated shapes require their own conservative geometric interpretation.

## Exact wrapper references

- [CCD bridge](https://github.com/appsinacup/godot-rapier-physics/blob/7bd25b62de20078419f059e6a157df5ded350902/src/rapier_wrapper/body.rs), Git blob b518545cbf0800aa885dee34baf93b79416df49e, body_set_ccd_enabled.
- [Body state mapping](https://github.com/appsinacup/godot-rapier-physics/blob/7bd25b62de20078419f059e6a157df5ded350902/src/bodies/rapier_body.rs), Git blob dac06f70b8165952e2b62cd79abb3d7f299a22de.
- [Extra parameters](https://github.com/appsinacup/godot-rapier-physics/blob/7bd25b62de20078419f059e6a157df5ded350902/src/servers/rapier_physics_server_extra.rs), Git blob b0ff6f6914b14107a373120b6bb861936505a597, confirms SoftCcd index 2 and the native active-state query.

## Recovery identities and limits

Original local spacecraft checkpoint c53a9f0707c78ce26f7221cb3bd15bf12c1bfc1d had 86 spacecraft, 51 crew, 38 state and 17 assembly checks passing on Linux Godot 4.7.2 with the actual Rapier pair. Original local verifier checkpoint 876961cabb8bb5629175efcf31e5ded1ac26852a had 17 Python integrity fixtures passing. Those commits had not been published when the executor became unavailable.

The recovered files are reconstructed from recorded tool source and the remotely available f740669cbaf5379455482f5b552d3c1570e86ab4 checkpoint. They have new identities and MUST be re-executed before any previous results are attributed to them. Previously observed PASS counts are historical evidence only. No new runtime or hardware acceptance is claimed.
