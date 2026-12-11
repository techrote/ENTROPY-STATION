# Fresh ES-006 machinery qualification

Current accepted passage evidence is in `geometric-gates/` and the final section below. Earlier policy receipts are retained for custody and explicitly superseded. All receipts were freshly executed with Godot 4.7.2 stable. Historical predecessor reports remain elsewhere. Exact source SHA-256 values are in `qualification-source.json`; they bind the machinery checkpoint to independently recovered spatial/session fixes and the selected crane art correction.

| Gate | Result | Evidence |
|---|---|---|
| Completed state, command and registered-carrier contract | 145/145 PASS | `contracts.json` |
| Five production mechanism asset packages | 45/45 PASS | `assets.json` |
| Seven mechanism persistence packages | 199/199 PASS | `persistence-recovered.json` |
| Actual occupied curtain passage save/load and physical walk | 29/29 PASS | `passage-overlay.json` |
| Two fresh OS processes, interrupted curtain/divider and dormant open passage | 35/35 PASS (14 writer + 21 reader) | `fresh-process/write.json`, `fresh-process/read.json` |
| Powered mirror and pressure membrane actual rendering | 44/44 PASS, 8 captures | `studies-render/studies-render.json` |
| Crane linkage, three poses and actual rendered shadows | 24/24 PASS, 6 captures | `pose-render/pose-render.json` |

The render suites used Forward+ with Vulkan llvmpipe (LLVM 19.1.7). They prove actual rendered behavior on a software device; they are not target Windows GPU performance evidence. Full-resolution captures are retained beside the receipts. Receipt paths name the original `out/es006-machinery-delegated-002` execution location; files are copied here unchanged and their original hashes still apply.

## Causal correction

Saved-open actor restoration previously queried the retiring closed world. The staged session fix derives passability from restored machinery, builds the candidate collision authority and validates the actor against that candidate while excluding retiring bodies. An invalid candidate leaves the current scene intact. Fixture generation high-water fencing rejects delayed commands from replaced authorities.

The fresh-process test writes real session files in one Godot process, loads them in another, resumes interrupted curtain travel, admits and walks the actual capsule through the restored doorway, and preserves a powered-off clinic divider at an intermediate position until power is restored.

## Earlier checkpoint scope (superseded below)

At this checkpoint only the Low-Bell curtain is wired to spatial collision/admission. Clinic divider and membrane passability exist in authority state but require the additional spatial bindings approved during acceptance review. The two study donors remain isolated diagnostic artwork and are not admitted as production locations. Follow-up evidence will qualify new registered collision gates separately. No physical solver integration or owner-hardware acceptance is implied.

## Completed-endpoint acceptance and subsequent geometric blocker

The intermediate endpoint-only physical-clearance source was `a3637a58866333330b1403cd16e7093d68adb226`, integrated with the three registered spatial gates published in `259df6a212008dc0366fe3ab3ee750a565da50e3`. `final-gates/source-identity.json` records exact tested runtime hashes and the executed runner. The final policy follows visible aperture clearance: unsafe pressure refuses membrane actuation but never creates solid collision in an already open aperture.

| Completed-endpoint test | Result | Receipt |
|---|---|---|
| Seven-package persistence with physical open-membrane policy | 199/199 PASS | `final-gates/persistence-physical-clearance.json` |
| Three real gates, independent writer process | 45/45 PASS | `final-gates/write.json` |
| Fresh reader process, native stops/walks and actual rendered captures | 64/64 PASS | `final-gates/read.json` |
| Observatory insert after actual approach and reachable control | 22/22 PASS | `observatory-control/rendered.json` |

The same three-gate behavior passed 102/102 headless checks (45 writer +57 reader); the rendered reader additionally checks its real display and six PNG captures. These are the same behavioral cases, not independent duplicated coverage. All images are actual 1920×1080 Forward+ captures on the declared software device.

The matrix saves actual machine state one fixed step below/above admission: curtain71/72 ticks around0.85, clinic divider112/113 around0.85, membrane89/90 around0.999. It restores an actor saved inside each newly open gate in another OS process, compares completed carrier poses, checks graph admission and native collider overlap, and then drives the collision actor through or into the gate. Power loss holds the divider below its threshold until supply resumes. An already open unsafe membrane remains physically clear while an unsafe actuator command is refused; equalization preserves the existing opening.

The observatory's earlier zero-pixel comparison was a camera precondition error: the changing square insert at source x1546..1583,y605..633 was outside the entrance-side viewport. The corrected test walks the actual actor from the entrance to the reachable control under normal camera follow, freezes the scene there, and cycles clear→smoked→opaque→clear through ordinary anchor interaction. It observes456,349 and442 changed sampled pixels at the unchanged0.025 threshold. No image opacity, artistic ownership, runtime implementation or threshold was weakened.

### Reproduce focused acceptance

```sh
godot --headless --path . --script tests/machinery006_gate_matrix.gd -- --phase=write --output=res://out/three-gate-acceptance
godot --headless --path . --script tests/machinery006_gate_matrix.gd -- --phase=read --output=res://out/three-gate-acceptance
godot --headless --path . --script tests/machinery006_persistence.gd -- --output=res://out/machinery-persistence.json
```

For actual rendered evidence, run the reader with an actual display and `--rendering-method forward_plus --audio-driver Dummy`, adding `--capture` after `--`. The targeted observatory command is `godot --path . --rendering-method forward_plus --audio-driver Dummy --script tests/environmental006_render.gd -- --only-location=cartographers_wake --output=res://out/observatory-control`. The complete five-location rendered suite remains available by omitting `--only-location`.

The initial new matrix harness used the wrong non-bunk lane identity and a noncanonical study catalogue ID. Those setup errors were corrected to use the actual retained actor lane and canonical environment ID before qualification; they did not require weakening a product admission check. The discarded pressure-to-solid-collision policy is preserved in earlier receipts and explicitly superseded.

## Superseded acceptance hold: partial-pose geometry

Independent art review of `final-gates/divider-blocked.png` and `membrane-blocked.png` found that the earlier fixed0.85/0.999 policies can retain collision after the moving artwork has visibly cleared the actor. The numeric102-case pass proves the previous policy's consistency across save/load, not geometric correctness of that policy. The parent rejected this remaining mismatch. These captures and receipts are retained as adverse evidence, not final product acceptance. The follow-up replaces arbitrary threshold defaults for all three authored gates with clearance crossover derived from the registered moving boundary and actual standing capsule geometry. Pressure remains an actuation interlock only.

## Accepted registered geometry and stance restoration

The final correction replaces the rejected arbitrary thresholds with source-boundary/capsule clearance. `geometric-gates/source-identity.json` records the exact tested source SHA256 map, matching writer/read source bytes, independent invocation identities, engine/renderer and all twelve capture hashes. Geometry source is `b1b2508e3ea8d4609a09b4847b00ed4f3f5ff5c2`; staged spatial implementation is `d322c7cce901e61e26bbc495216e29acad16daa2`, plus the full-precision session writer. The final executed runner is retained alongside the receipts. Cumulative candidate commit/tree qualification is separately owned by integration CI.

| Final qualification | Result | Retained receipt |
|---|---|---|
| Bound source/transform/floor/capsule schema and atomic stale-input rejection | **87/87 PASS** | `geometric-gates/clearance-contract.json` |
| Seven-package machinery persistence using geometric authority | **199/199 PASS** | `geometric-gates/persistence-geometric-authority.json` |
| Independent process writing real occupied/near-clearance sessions | **69/69 PASS** | `geometric-gates/write.json` |
| Fresh native reader, exact poses, actual stop/walk and saved stance | **87/87 PASS** | `geometric-gates/native-read.json` |
| Actual Forward+ reader, same behavior and twelve native1920×1080 captures | **100/100 PASS** | `geometric-gates/read.json` |

The native gate matrix is156 assertions across four cases: curtain, divider, standing membrane and crouched membrane. The rendered100 checks repeat those reader behaviors and add display/capture checks; they do not count as independent additional mechanism coverage. The writer saves the actual steps immediately before/after each measured crossover: curtain27→28/84; divider76→77/132; standing membrane71→72/90; crouched membrane44→45/90. It compares the actual registered carrier witness against the live native CapsuleShape3D, then verifies graph admission and native contact. The fresh reader restores exact completed fractions/visual points and an actor occupying each clear aperture, then physically walks or holds movement into each gate.

The crouched membrane case retains the overhead collider, restores the saved crouched capsule inside the gate, rejects a standing replacement pose, refuses a real standing request beneath the visible hem, walks through while crouched, and stands after leaving it. Standing-authority passability remains distinct from active/saved stance admission. A pressure fault cannot turn a clear aperture into an invisible obstacle; unsafe actuation remains refused. Power loss still holds the clinic divider at the saved intermediate pose until supply resumes.

The last20 held-input samples demonstrate sustained obstruction independently of the engine's instantaneous slide-velocity parameter. Curtain, divider and standing membrane have zero measured horizontal range; crouched cap/floor recovery spans0.005578m with net displacement−0.000296m, stays on the near side and reports native contacts. A prior assertion that required the velocity parameter to be exactly zero is retained as `adverse-instantaneous-velocity.json`; it was corrected to measure actual motion, without changing runtime geometry or thresholds. `adverse-first-reader.json` retains the earlier rounded-JSON and full-wall-distance harness failures.

Default JSON rounding was corrected in the session writer; the final receipt compares exact completed fractions. The process identity includes both OS PID and a random per-initialization invocation ID because isolated executor launches can reuse a visible PID. Writer and reader are still separate Godot CLI processes, and their tested source hashes must match.

The initial corrected source SVG had a stale imported texture containing its old floor stroke. Both study SVGs were reimported by the native Godot importer in an isolated two-file project using the original relative paths and import settings, then the generated cache/MD5 pairs were installed before the final capture. `svg-reimport-receipt.json` preserves exact source MD5 and imported texture SHA256. Final art review confirms aligned actor feet/floor, curtain and divider edge clearance, and membrane contact/clearance for both stances. No art or geometry correction remains from this review. Full captures stay in this directory; the art workstream owns the single representative review sheet.

### Reproduce the final matrix

```sh
godot --headless --path . --script tests/machinery006_clearance_contract.gd -- --output=res://out/clearance-contract.json
godot --headless --path . --script tests/machinery006_gate_matrix.gd -- --phase=write --output=res://out/geometric-gates
godot --headless --path . --script tests/machinery006_gate_matrix.gd -- --phase=read --output=res://out/geometric-gates
godot --path . --rendering-method forward_plus --audio-driver Dummy --script tests/machinery006_gate_matrix.gd -- --phase=read --capture --output=res://out/geometric-gates
```

The last command requires a real display. This evidence used isolated Xvfb and Vulkan llvmpipe LLVM19.1.7; it does not establish owner-hardware or Windows GPU performance. Source/image admission, exact final packaging and external simulation integration remain separate gates. `docs/006/machinery-contract.md` records the geometric assumptions and007 handoff.
