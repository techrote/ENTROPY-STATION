# ES-006 registered machinery presentation

Experimental / Draft / HOLD. This module turns registered transparent source layers
into machinery that follows explicit completed state. It introduces no physical body,
habitat graph, gas solver, inventory or construction authority.

The five production candidates are declared in
[`content/environments_006/catalogue.json`](../../content/environments_006/catalogue.json).
The separate [two-donor study catalogue](../../content/environments_006/studies/catalogue.json)
remains an isolated contract laboratory; those donors are not admitted as production
source registrations.

## Runtime boundary

`machinery_presenter.gd` is a `Node3D`. It builds ordinary depth-tested carriers in
the environment's authored camera frame and reuses its extent/projection. There is
no full-resolution viewport per component. The original five ES-002 environments
and compositor sources are unchanged.

```gdscript
const Presenter = preload("res://presentation/machinery_006/machinery_presenter.gd")
const LabFixture = preload("res://presentation/machinery_006/lab_fixture_authority.gd")

var presenter = Presenter.new()
add_child(presenter)
var admitted = presenter.load_package(machinery_path, environment_manifest)
if not admitted.ok:
    # The previous valid package is retained, including its source fences.
    return

# Only for the explicitly labelled independent laboratory:
var fixture = LabFixture.new()
fixture.configure(presenter.get_package())
fixture.snapshot_ready.connect(presenter.apply_snapshot)
for machine_id in fixture.snapshots():
    presenter.apply_snapshot(machine_id, fixture.snapshots()[machine_id])
presenter.command_requested.connect(func(request):
    var result = fixture.command(request)
    if result.ok:
        presenter.apply_receipt(result.machine_id, result.receipt))
```

The laboratory calls `fixture.advance(delta)` from its own process. The fixture
emits completed samples at a bounded 60 Hz. The presenter interpolates only
completed numeric samples and holds the last accepted state when updates stop.
`request_command()` and `apply_receipt()` do not move an image. A receipt confirms
the request outcome; the owning source must publish the resulting completed state.

For cumulative integration, replace the fixture connection with the mission 004
source. Call `bind_source(machine_id, entity_id, sector_id, "external_authority",
minimum_generation)` explicitly. Source bindings do not prove that an arbitrary
caller owns a simulation; the integration owner must supply the correct source.
The [full contract](../../docs/006/machinery-contract.md) describes IDs, counters,
pressure, power, damage, restoration and accepted command envelopes.

## Author a mechanism

Add a `machinery.json` next to its environment manifest. The compositor does not
need editing. A component states its native `dimensions_px`, full-canvas `albedo`,
authored `extent_m`/`depth_m`, alpha policy, motion kind and relevant state field.
Textures and all alternative poses must have the declared dimensions. Paths are
restricted to project textures; scripts cannot be loaded as image resources.

| Motion | Authored fields | Behaviour |
|---|---|---|
| `static` | Registered albedo | Follows installation/removal visibility and declared state conditions. |
| `rotation` | `pivot_px`, `field`, optional `rotation_rad` endpoints | A rigid image component rotates around a fixed image-space pivot. Radians can arrive directly, or a bounded position fraction can map to an authored angle range. |
| `translation` | `translation_m`, fraction `field` | An independent plate follows the accepted display displacement. |
| `pose` | `states`, enum `field` | A named authored endpoint replaces the texture discretely. There is no kinematic interpolation or two-card crossfade. |
| `colour` | `alternate_albedo`, fraction `field` | RGB interpolates in linear light and one common source alpha is composited once. Mismatched endpoint alpha rejects the package. |
| `link` | `link_from`, `link_to`, `pivot_px`, `rest_to_px` | A source rod stretches along its authored axis between two presented component attachments. It is an explicit image-plane constraint, not a physical actuator. |

`parent_component` refers to an earlier rigid component in the same mechanism.
Children share the original framing, extent and plane. A child's source pivot is
converted to a relative transform without changing original image coordinates.
This lets a crane elbow move with its parent while its local joint rotates. Cyclic,
missing or mismatched framing is rejected. The hook can counter-rotate to maintain
a hanging direction.

Optional `cast_shadow_proxy` is an authored planar alpha projection. The proxy
reuses each actual component texture and transform, flattens it around a declared
source-space contact origin, and draws it just above the backing plane. It follows
pose, installation and the effects switch. It is explicitly not calibrated sun
geometry or a physically qualified shadow. The clinical divider's separate contact
plate follows its accepted translation. Neither system is used as collision.

## Selected exemplars

| Candidate | Implemented presentation | Remaining boundary |
|---|---|---|
| Low-Bell Bunks | Source-exact curtain cutout, local recovered backing, manual sliding fixture and explicit passability. | The cloth/tie is not a textile solver; the source edge remains clipped. |
| Inversion Clinic | Rail-aligned frame motion, independently registered clear/smoked wire glass, moving local shadow and state-driven passability. | Art-plane travel and glass coverage are authored; no recovered metric depth or optical transmission. |
| White Keel Yard | Original-pixel base/inner/outer/hook components, fixed hierarchy pivots, outer-bracket hydraulic link, counter-rotated hanging hook and moving projected shadows. | Bounded 2.5D service rig, not recovered 3D kinematics, native collision or measured sun geometry. The prior approximate affine donor is not the selected mechanism. |
| Brine Conservatory | One-composite dry/frost RGB transition, checked common coverage, source-protected backing and independent material-state interface. | Botanical redraw remains approximate relative to the concept; no physical frost growth or thermal ledger. |
| Cartographer's Wake | Exact-source hardware with genuinely clear, smoked and opaque digital insert states, plus moving-backing qualification. | No refractive or radiometric material measurement. |

The Pale Switchyard study uses an unchanged partially transparent atlas leaf with
an explicit fixed laboratory pivot. A source-authoritative angle gate controls a
visible receiver marker. Its original full-scene registration remains unqualified.
The Breath Cistern study retains the unchanged detached flap donor, including its
known low-alpha contamination. A declared 20 kPa fixture boundary prevents
retraction until the operator uses **Equalize**. That logical boundary does not
make the perforated card a physical pressure seal. Neither study increments the
five-location production expansion count.

## Inspection, reproduction and qualification

`set_debug_view()` accepts the existing renderer's Lit, Albedo, Normal, Emissive,
Depth, Alpha, Roughness, AO and Material modes. Machinery lights and projected
shadows disappear during neutral map inspection. The outer exhibition owns the
neutral exposure/tone-map state. `get_diagnostics()` returns source pivots, current
art positions, parent IDs, texture state, coverage policy and authority status.
`get_registered_point()` reads a source point through the actual current carrier
transform for authoring and independent attachment checks.

Reproduce the metadata without modifying image bytes:

```sh
python3 tools/machinery006_packages.py
python3 tools/machinery006_studies.py --atlas /absolute/path/to/entsta-maps
godot --headless --path . --editor --import
godot --headless --path . --script tests/machinery006_contracts.gd
godot --headless --path . --script tests/machinery006_assets.gd -- --studies
```

Run the actual render probes on a Vulkan display:

```sh
godot --path . --rendering-method forward_plus --script tests/machinery006_render.gd
godot --path . --rendering-method forward_plus --script tests/machinery006_pose_render.gd
godot --path . --rendering-method forward_plus --script tests/machinery006_studies_render.gd
```

The analytical render probe changes a physical backing card behind the same
foreground, checks clear/smoked/absent digital coverage, compares all three
near-opaque colour-transition states and verifies the linear-light midpoint.
The crane probe queries independently composed carrier endpoints at three poses,
renders the actual full location with effects enabled, and compares both deployed
and compact mechanisms with projected shadows enabled/disabled. Its independent
ground comparison excludes pixels changed by the crane itself, so a static shadow
cannot pass as pose-dependent coverage. The studies render probe records a fixed
mirror pivot, visible receiver activation/loss, refusal under power/damage,
transactional restoration, pressure rejection with unchanged pixels and completed
membrane retraction after explicit laboratory equalization. These are graphical
correctness checks. Software Vulkan results never qualify owner GPU frame rate.
