# ES-006 layer foundry — current corrective qualification

Disposition: **Experimental / Draft / HOLD**. Native PNG bytes and software-rendered
visual correctness are separate from owner-hardware or physical-solver acceptance.

## Selected art and publication

The first published art checkpoint is
`1d3c815319b21333fa25a3f5e73198039be60c3c`, tree
`7f8ed42dad1fca3554879410919642973d56c43f`, on
`checkpoint/es006-layer-foundry-002`. Its exact tree matches the local recovery
checkpoint `4b9f1ad`. It restores the fixed crane support and retains the selected
five native-resolution locations, all original ES-002 artwork and retained image
generation donors. The director approved that portfolio and crane correction.

The `delegated-recovery-assets.json` **161 / 161** receipt belongs to this earlier
checkpoint. The current independent gate is **171 / 171**, recorded in
`art_source/006_qa/delegated-registration-assets.json`.

## Independent pixel checks and a rejected historical control

Review found that the inherited texture-witness check consumed the producer's
recorded zero-difference values instead of re-reading the shipped pixels. The
validator now measures the actual native layers against the authenticated source
at each witness rectangle. In addition, it compares every opaque pixel in all
eight source-extracted carriers: the curtain, clinic frame, five crane components
and clear instrument carrier. All **264,335 opaque pixels** match their original
source RGB at their native coordinates. Brine's redrawn donor is deliberately not
presented as exact source registration.

Three independent visible-column rectangles cover **336 pixels** of the crane's
fixed silver stanchion. They must be fully opaque in the base and entirely absent
from the moving inner boom. This extends the earlier three point checks, which
missed the broad face incorrectly assigned to the moving boom.

The pre-correction assets from
`8918dbe0c4df1310ac271af71fb867b6c5b2d3c9` were replayed as an adverse control.
Their old point check still passes, while the two new fixed-face and moving-owner
checks reject them. The exact control result is
`art_source/006_qa/delegated-stanchion-negative-control.json`. No failure was
silently converted into current acceptance.

## Reproduction and strict import

A disposable reproduction root rebuilt all **59 PNG files** in the five-location
portfolio from the pinned atlas and retained generation donor bytes. Every result
is byte-identical to the selected shipped file. The two isolated-study donor PNGs
were checked as unchanged source copies, and are not counted as regenerated.
All five machinery sidecars were preserved by the native art builder.

The exact result is `art_source/006_qa/delegated-native-rebuild.json`. This proves
deterministic construction from retained source bytes, not repeatable stochastic
image generation. The atlas was read at commit
`b869b974a8019cb95cbaee1d43e79c7a55f35321`; no atlas workflow was modified.

Strict cumulative validation caught the isolated studies' prose-valued
`provenance.alpha`. Both study manifests and their generator now declare the
required literal `straight`, with the original semantic caveat in `alpha_notes`.
The importer remains strict. All **7 / 7 manifests** passed source validation in
`art_source/006_qa/delegated-strict-manifests.json`; that earlier command did **not**
request inventory verification. Cumulative `--verify-index` subsequently found
that both isolated studies lacked an `asset_index.json`. Their generator now
emits exact inventories for each retained donor PNG and authored SVG stage,
including SHA-256, byte count, native dimensions and alpha classification. All
**7 / 7 manifests now also pass `--verify-index`**, recorded separately in
`art_source/006_qa/delegated-indexed-manifests.json`. No importer rule was relaxed.
The updated study generator was
executed in the disposable root and reproduced the selected manifest, component
and SVG-stage data without semantic differences.

## Visible passage registration

The Clinic's source divider spans approximately x=1094..1378. Its existing travel
is leftward by 168 source pixels at full actuation. At the divider's 0.85 passage
threshold its rightmost support is at approximately x=1235.2, safely clear of the
actor corridor around the integration-selected gate x=1300. The gate follows the
authored rug route and is explicitly a planar evaluation proxy.

The Breath membrane donor previously hung entirely above the actor's floor lane.
Adding a collider below it would have produced an invisible obstruction. The
unchanged donor is therefore staged 2.7 art-plane metres lower; its original
fixed SVG hanger moves down by the corresponding 270 source pixels. A 2.2 metre
upward travel clears the actor lane. At x=850 the closed visible silhouette is
y=670..849, matching the selected gate y=670..854 and actor lane z=-0.45.

The machinery authority admits the membrane passage only at fraction **0.999 or
greater** and pressure difference **3,000 Pa or less**. The membrane does not use
the curtain/divider's 0.85 threshold. At 0.999, the entire main donor silhouette
has at least **43.78 source pixels** of clearance above the authored actor's head.
`art_source/006_qa/delegated-membrane-registration.json` records the exact native
byte hash, main-silhouette bounds, offset, travel and clearance calculation.

This remains an explicit neutral laboratory registration of an unqualified art
donor. Tiny inherited low-alpha contamination is not used to derive a collider;
alpha does not define a pressure boundary. The component `offset_m` is a 2-element
art-plane vector, as required by the presenter; `translation_m` is a 3-vector.
Integration owns the actual gate sidecars, restored passage tests and route tests.

## Actual rendered crane review

The machinery specialist rendered the selected crane at 0%, 50% and 100% travel
at 1920 × 1080 under Forward+ on llvmpipe. The rendered pose suite passed 24 / 24
checks. Independent artistic inspection of those actual frames found a complete
fixed pedestal at every selected pose, coherent rod and hinge continuity, no
obvious old-position boom ghost and clean revealed backing. The reduced
`art_source/006_qa/delegated-crane-travel-review.jpg` is an inspection sheet; the
machinery workstream retains the full-resolution captures and numeric receipt.

This review supports selected software-rendered presentation. It does not claim
hardware frame pacing, real crane dynamics or arbitrary off-axis camera freedom.
No speculative repainting was added after the actual rendered review passed.

## Actual stationary-occlusion gate

Initial cumulative CI exposed an unexecuted test defect: the preload alias
`Compositor` collided with Godot 4.7.2's native class name. Renaming that local
alias to `LayeredRenderer` lets the original gate execute without changing any
acceptance predicate.

The corrected focused script was run against integration source
`259df6a212008dc0366fe3ab3ee750a565da50e3` under Godot 4.7.2, Forward+ / Vulkan and
llvmpipe. It passed **31 / 31** checks across all five production locations.
Independent opaque witnesses hide a live magenta quad behind the stationary
foreground, reveal the same quad in front, and reveal it through separately
selected true-alpha openings. This is actual graphical interleaving evidence,
not merely a transparent-PNG metadata check.

All 25 native 512 × 512 captures, the full receipt and source/command identities
are retained in `docs/evidence/es006-layer-foundry-002/occlusion/`. The test reads
source PNG alpha to select independent witnesses and is explicitly a source-tree
gate; exported-package acceptance is a separate integration responsibility.
Audio fell back to the dummy driver in this software-rendering environment.
Neither this gate nor its frame dimensions establish owner-GPU performance.

## Rejected near-open admission and pending geometric correction

Peer review of the actual restored passage captures rejected the former fixed
0.85 curtain/divider and 0.999 membrane admission rules. The full-open endpoints
were visually clear, but an interrupted near-open mechanism could leave ample
visible clearance while its fixed gate still blocked the actor. Logical tests
passing those thresholds did not establish graphical/physical agreement.
The original divider and membrane blocked captures and exact read receipt are
retained under `rejected-partial-clearance/`, explicitly as adverse evidence.

The parent selected pose-derived geometric passage clearance. Pressure continues
to interlock membrane actuation; it cannot create an invisible wall inside an
already open aperture. The earlier pressure-dependent admission sentence above
and its 0.999 numeric clearance example describe the superseded checkpoint.

Offline native source witnesses, checked against the actual settled standing
capsule from the machinery probe, produce the following proposed crossovers with
one source pixel of margin:

| Mechanism | Moving bound at rest → full travel | Standing capsule limit | Proposed fraction |
|---|---:|---:|---:|
| Curtain | left x 1441.5 → 1771.5 | right x 1549.0 | 0.325757576 |
| Clinic divider | right x 1373.5 → 1205.5 | left x 1276.2 | 0.579166667 |
| Membrane | bottom y 857.5 → 637.5 | top y 682.5856 | 0.795065455 |

These are standing-capsule authoring measurements, not a runtime pixel collision
engine. The membrane's actual settled foot is y=848.5856, so its standing head
is y=683.5856; the earlier y=844 assumption was corrected before admission.
Transform, native texture identity, actor dimensions and gate/floor geometry must
be bound to the authored clearance so later edits cannot silently keep stale
fractions. The full numeric proposal is
`art_source/006_qa/proposed-geometric-clearance.json`. Runtime application,
fresh-process restoration and visual crossover tests remain pending on the
machinery/integration workstreams at this checkpoint.

The diagnostic study SVG floor strokes also sat 15 native pixels below their
actual spatial floor lines. The authored SVG and generator now use height−175,
aligning the membrane floor at y=849 and mirror floor at y=766. Their asset
inventories carry the corrected SVG hashes. Raw donor PNGs and actor routes were
not changed.

## Retained passage authoring and stale-source rejection

`art_source/006_passage_clearance.json` retains the complete three-machine records
published by the machinery specialist at
`b1b2508e3ea8d4609a09b4847b00ed4f3f5ff5c2`. The production and study metadata
generators both read this file through `tools/passage006_authoring.py`; rebuilding
a package therefore preserves its authored clearance instead of silently
discarding it. This is authoring input, not a runtime image-processing system.
The original PNG bytes and native frame registration remain unchanged.

The exact native membrane standing capsule limit is **682.585640907288 px** and
its resulting standing fraction is **0.7950652686032361**. The corresponding
crouched fraction is **0.49961072314869065**. These exact retained values supersede
the rounded proposal table; native movement and the capsule's safety margin still
require the machinery/integration crossover qualification.

The independent offline validator passed **71 / 71** checks against the actual
three bound descriptors, spatial inputs and PNGs. It checks the native image
SHA-256, independent alpha-support witness, registered rest/open boundary,
component transform, source frame, actor dimensions, gate and support surface.
The native runtime contract separately validates descriptor consistency; it does
not need access to original PNG bytes inside an exported package.

A disposable copied-source adverse control altered the membrane PNG bytes while
keeping its decoded image and metadata unchanged. The validator rejected exactly
the stale source hash. The shipped source file was untouched. Rebuilding all
seven metadata packages in a temporary output tree passed **7 / 7** focused
checks: all three retained passage records reproduced exactly, both original
study donor PNGs remained byte-identical, and both lab floor lines retained their
corrected registration. The receipts are
`art_source/006_qa/passage-clearance-{source,negative-control,regeneration}.json`.

Reproduce after integrating the machinery definitions:

```sh
python tools/art006_clearance_validate.py
python tools/machinery006_packages.py
python tools/machinery006_studies.py --atlas /path/to/pinned/entsta-maps
```

The atlas checkout must remain at the pinned original revision documented in
`RECOVERY.md`. Do not update retained hashes or geometry merely to make a check
pass: changed art, transforms, capsule dimensions or route inputs require fresh
source inspection and native passage qualification. Final rendered crossover
acceptance is recorded separately when those native probes complete.
