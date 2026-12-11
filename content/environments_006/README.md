# Places That Remember

Five additions to ENTROPY STATION's layered environment collection, authored for the
ES-ENVIRONMENTAL-ART-AND-INTERACTION-RENAISSANCE-006 evaluation. The original five ES-002
environments remain available. This collection is **Experimental / Draft / HOLD**.

## The rooms

**The Low-Bell Bunks** is a deliberately small home. The oldest charcoal pressure shell
was lined with terracotta long before the most recent occupants installed their galley,
blankets and bedside fittings. Lower-floor circulation and the stair are distinct; the
upper sleeping tier is low enough to call for crouching. The near privacy cloth can be
presented independently without painting over the occupant behind it.

**The Inversion Clinic** shows care rather than abandonment alone. Pale jade tiles,
warm towels and reused rehabilitation equipment remain upright beneath an obsolete
upside-down hatch. The glazed rolling divider changes the visible room and the usable
opening. Its glass has real digital transparency; its pressure and collision behaviour
come from explicit external state or a labelled evaluation fixture.

**The White Keel Yard** expands the scale. Small pressure huts and service rails cling
to weathered ceramic plates large enough to read as landscape. A repair crane belongs
to the recent occupants, not to the original megastructure. It now has independently
registered components and a bounded planar articulation rig, with no claim that one
painting supplied a complete 3D mechanism.

**The Brine Conservatory** makes water-recovery infrastructure quiet and inhabitable.
The blue enclosed passage, mineral beds, worn drains and low workbench define several
eras of maintenance. A fine salt frond changes colour without changing coverage; the
material transition does not pretend to simulate frost growth or biological processes.

**The Cartographer's Wake** places a small useful instrument beneath an enormous relic
of an earlier survey system. The distinction is intentional: current people can change
an insert, align a small ring and maintain a workbench even when the ancient disc's
purpose is no longer secure. The live-background insert controls expose true open,
opaque and partial-coverage states.

## Package use

Load `catalogue.json` to resolve each environment manifest and its two independent
sidecars. `environment.json` uses the existing visual v2 contract. `machinery.json`
declares presentation components and accepted snapshot bindings. The `spatial` entry
points to separately authored traversal, collision-fixture, anchor and navigation data.
No environment-specific compositor edits are required.

Each directory retains the native source, recovered backing, stationary near occluder,
movable layers, repair coverage and pixel provenance. `production.json` distinguishes
exact source correspondence from approximate donor placement. `asset_index.json`
records exact image bytes. Do not use reduced QA images as runtime replacements.

Native normal, roughness, material and emissive maps are explicitly authored artistic
response controls. Their declarative recipe is `art_source/006_controls.json`; each
package's `auxiliary_controls.json` records its classification and hashes. They support
bounded moving-light response and raw-map inspection without claiming recovered
geometry. Neutral comparison uses relight multiplier zero and emission multiplier zero;
the original baked source texture remains unchanged. No metric depth map is supplied.

The stationary near occluder has **locked source registration**. It restores live actor
occlusion, but must share the backing's projection, parallax and offset. It has no
independent hidden backing and must not be moved as though it were an extracted prop.
Movable machinery is separate and does have local recovered backing.

See [the foundry instructions](../../art_source/006-FOUNDRY.md),
[donor selection](../../art_source/006-DONOR-RANKING.md), and the separate runtime
evaluation instructions under `presentation/atlas_006/`. Asset validation is:

```sh
python3 tools/art006_validate.py --output evidence/es006-assets.json
```

These images do not establish metric depth, physically calibrated optics, Rapier
collision, environmental authority or hardware performance. The playable evaluator
and its test receipts state those separate boundaries explicitly.
