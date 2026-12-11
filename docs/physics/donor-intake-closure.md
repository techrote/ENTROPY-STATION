# Selective donor closure

The implementation remains original ENTROPY STATION code. CyberSand was used as a
behavioural and architectural reference. No public licence or redistribution
permission is inferred from repository visibility; no donor source or artwork
was transplanted.

## Frozen candidate and live qualification

The live [PixelFlyers PR952](https://github.com/techrote/cybersand/pull/952)
still points to head `9d65055d4f515b40e05c8f0c385404a5360da72d` while identifying
frozen candidate `b0acff0546d80acf076e965ea610720314e5f2bc`, tree
`19dd59444afb317bb3f6b6701c69370837e0c02c`.

The PR narrative still says its campaign was in progress. An independent current
read of [run47537562689](https://github.com/techrote/cybersand/actions/runs/47537562689)
instead shows completed/success at exactly that frozen candidate: Linux
qualification, Windows build and Windows evaluator jobs passed; runtime
publication was skipped. This is source-bound workflow evidence, not a fresh
rerun, individual-case audit or physical owner acceptance. The later PR head is
not substituted for the qualified frozen source.

The live [cumulative PR966](https://github.com/techrote/cybersand/pull/966)
remains Draft/HOLD at `cb7f122db4ef9bbfd0b49fcf71f80cd48998c48f`; none of its
cellular/rendering stack is selected here. A current PixelFlyers PR search
returned nine relevant PRs, with952 the latest explicitly named candidate found.
The complete identities, query and job records are in
[evidence/donor-intake-live.json](evidence/donor-intake-live.json).

## Source-level review and redesign

The frozen flight model separates configuration, assistance and continuation
state, while its aerodynamic step depends on density, wind, material surface
fractions and aircraft geometry. The rig additionally owns native material
structure, atmosphere, payload and impact-contact integration. The structural
adapter explicitly owns cells, material fragments, regional state and rectangle
limits. Those dependencies do not suit the orbital game's physical domains.

The usable-equipment family separates equipment identity and epochs, pending
requests, settling, acknowledgement and retirement. The main bridge owns RIDs on
the main thread and rejects aged asynchronous cellular results. ES independently
implements appropriate identity, admission and lifecycle concepts through
generation-fenced domain and equipment APIs.

ES spacecraft use positioned vacuum thrusters and full mass/inertia assembly,
with clear assisted and inertial profiles. Equipment and inventory references
remain stable through ownership changes. The habitat mission controls resource
transactions; this mission controls their physical consequences.

Additional exact source witnesses, supplementing the authenticated actor intake:

| File | Git blob |
| --- | --- |
| godot/scripts/pixelflyers/flight_model.gd | `ec671eaac55e6e6c40729de10a196081a8bb1146` |
| godot/scripts/pixelflyers/aircraft_rig.gd | `c77409068a80e0cae35447ae898916796c5f529c` |
| godot/scripts/pixelflyers/aircraft_structure.gd | `2a11c24fb5ffacfe1fb1a7ee0533e0e89f90364c` |
| godot/scripts/physical_usable_course.gd | `c54ed4f757dc0bb5cf79a10f0af65e49b9d88238` |
| godot/scripts/physical_usable_equipment.gd | `1c33a1b0cad5499161a997e13dfcf7df9a4f5616` |
| godot/scripts/physical_usable_loadouts.gd | `f45007ec715580c55422313e8dd2248ea525be5d` |
| godot/scripts/physical_usable_runtime.gd | `b80564ac48a7f4bddb313d3de2085a31977044e6` |
| godot/scripts/physical_usable_script.gd | `f802aea7d80787db540a7e68ef2b3789b15dd0e1` |
| godot/scripts/rapier_physics_bridge.gd | `c92d89ae454879565e5ab42ece704cd336e6aa9c` |

The three PixelFlyers files were read at the frozen candidate. Usable and bridge
files were read at main reference
`05e8049054bc3b7ef8c87a809ffd1c57fcba972e`. The actor/motor/flight-controller
intake and SHA-256 witnesses remain in
[actors-donor-provenance.json](actors-donor-provenance.json).
