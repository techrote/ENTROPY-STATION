# Cumulative authority and provenance

## Composition

| Authority | Implementation | Integration boundary |
|---|---|---|
| Application/input/UI | `scenes/expedition/anchorage.gd` | Input sampled before physical tick; habitat consumes completed state afterward; ordinary controls remain accessible |
| Physical ownership | `physics/expedition/expedition_physics.gd` | Selected `DomainCoordinator`, astronaut, spacecraft and mechanical links; generation-fenced receipts |
| Persistent topology | Existing `core/world/orbital_generator.gd` | Original eight-room main route and two branches, stable IDs and metre extents |
| Habitat/progression | `gameplay/expedition/expedition_bridge.gd` | One existing inventory, fixed 0.1-second infrastructure steps, slower 0.5-second controls, pending time retained |
| Completed presentation | `presentation/expedition/expedition_view.gd` | Read-only physical/habitat snapshots; original selected art/compositor and actual state-driven effects |
| Save publication | Existing `core/persistence` plus cumulative preflight | Coherent body, world, inventory, clocks, replay fences and physical attachments |

The astronaut uses the habitat's established `player:explorer` identity. The physical donor's default `astronaut:salvager` remains unchanged in its lab; its constant became a pre-ready configurable property to allow this additive integration. That is the only initial donor-lab code change.

Canonical physics uses metres. The planar backend alone applies the established 64 px/m mapping. Physical compartment geometry comes from the existing world topology, not image pixels. Visual registration maps those coordinates into the selected authored plate frames; the source art remains byte-identical. Pressure networks continue advancing across invisible sectors.

The shared project now opens the cumulative title scene. Foundation validation checks that concrete scene while still requiring and independently testing the retained bootstrap. This is an intentional application-entry update, not removal of the original foundation population.

## Publication

The three selected donor trees were independently authenticated against GitHub and the local Git object database, with the supplied foundation verified as their ancestor. See `intake.json`. The intake commit retains all three selected donors as parents. New implementation checkpoints identify their own source/tree and new cumulative qualification.

Native binaries are acquired only from the existing pinned manifests. No mission 005 backend experiment or mission 006 replacement environment is admitted. No donor branch or main is modified.

## Evidence classification

Cross-authority isolated probes test refusal, rollback and finite bookkeeping. Native route tests drive actual rigid bodies with commands and inspect completed receipts. Application tests instantiate the ordinary title and game, verify one authority, pause behavior and real saves. Rendered software captures are presentation evidence; owner-hardware frame pacing and human control feel remain separate.

The exact extracted package must pass its shipped `000PLAY` launcher from an unrelated working directory and a path containing spaces. Its delivery manifest covers runtime, project, native libraries, source assets and notices. The package explicitly identifies itself as a portable official-runtime evaluator; it is not mislabeled as a custom native engine build.
