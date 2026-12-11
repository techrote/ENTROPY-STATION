# ENTROPY STATION — Environmental Atlas 006

**Experimental / Draft / HOLD.** Five explorable additions to the original five-location exhibition, plus two separately labelled machinery studies. This evaluator exercises the production art, collision authoring and machinery presentation interfaces. Its replaceable laboratory fixtures do not constitute the integrated expedition, Rapier acceptance, or the habitat simulation's persistent world.

## Start the evaluator

Extract the complete archive into a normal writable folder. On Windows, run **000PLAY.bat**. On Linux, run **000PLAY.sh**. The authenticated official Godot 4.7.2 runtime and native imported resources are included. No export templates, Python, Blender, editor installation or source checkout is required for ordinary use.

The supplied renderer is **Forward+ / Vulkan at 1920×1080**. The evaluation target is the owner's Windows 11, Ryzen 5 5600X, TITAN RTX system. Hardware performance remains to be measured on that machine. Cloud software rendering is useful for visual correctness and is recorded separately.

The archive contains its exact source commit and tree in `BUILD_IDENTITY.json`, per-file SHA-256 values in `MANIFEST.json`, qualification in `QUALIFICATION.json`, and evidence from the actual shipped launcher in `PORTABLE_SMOKE.json`.

## Controls

| Control | Action |
|---|---|
| A / D | Walk along the authored collision route |
| W / S | Use an authored climbing region |
| Space | Jump |
| Ctrl | Crouch; required in the upper Low-Bell bunk passage |
| F / Interact button | Use the nearest reachable interaction anchor |
| T | Attach or release a laboratory tether where an authored anchor permits |
| Q / E or location selector | Previous or next location |
| L | Toggle the moving actor lamp |
| F1 / Visual laboratory button | Open controls and diagnostics |
| F5 / F9 | Save / restore the laboratory session |
| C | Hide or show presentation chrome |
| Escape | Close the laboratory panel; cancels a benchmark when benchmarking |

The actor is a live collision fixture. Its scale deliberately differs between intimate rooms and the exterior yard. The ordinary quality selector and laboratory remain available throughout exploration.

## Five-location tour

| Location | What to try | What the scene establishes |
|---|---|---|
| **Low-Bell Bunks** | Walk the lower passage, operate the curtain, climb the authored stair route, crouch through the upper bunk passage. | Human-scale framing, recovered local backing, fixed foreground occlusion, reachable interaction and independent collision geometry. |
| **Inversion Clinic** | Approach the divider, move it, compare clear and smoked inserts, inspect wheels and floor clearance. | A small technical interior with a source-registered moving frame, restrained travel and insert coverage. |
| **White Keel Yard** | Operate the crane; inspect intermediate poses, mounting shoes, hydraulic connection, hook and shadow cues. | A continuous articulated 2D component rig with fixed authored pivots and recovered backing. The shadow is an artistic planar cue, not a recovered 3D light transport solution. |
| **Brine Conservatory** | Change dry/frost material state; watch fine edges while moving or toggling the backdrop. | Colour interpolation in linear light with one common coverage mask, preserving apparent coverage. |
| **Cartographer's Wake** | Cycle closed, clear and smoked instrument inserts; observe the live scene through the opening. | Distinct digital transparency/translucency states and explicit material presentation. No measured glass optics or refraction is claimed. |

Use **F1 → Geometry, anchors and interaction reach** to compare the visible route, collision proxies and interaction locations. Camera framing preserves the complete live actor mesh at spawn and at the authored boundaries. Source-camera scales are deliberate level-design choices; they are not physical measurements recovered from paintings.

All new art retains its original resolution. Local backing repairs preserve pixels outside their recorded repair masks. Original source plates, provenance, production masks and scripts are included in the project.

## Machinery studies and original exhibition

**MACHINERY_STUDIES** opens two diagnostic studies. These are deliberately separate from the five production locations.

- **Pale Switchyard:** operate the mirror around its authored fixed pivot and observe the receiver's visible state. This demonstrates a contract and a controlled pivot; the isolated donor does not establish independently qualified registration of a whole location.
- **Breath Cistern:** a pressure difference initially rejects membrane retraction. Use **Equalize**, then operate it. Test loss of power and damage through the clearly labelled lab commands. The pressure boundary is an explicit fixture state, not a physical fluid simulation derived from transparency.

**ORIGINAL_EXHIBITION_002** opens the retained ES-002 exhibition with its original five environments and controls. The original catalogue and artwork remain intact. The laboratory also has buttons to move between the atlas, studies and original exhibition.

## Laboratory controls and state

The panel provides quality, inspection views, layers, geometry, lights/effects, exposure and machinery commands. Inspection views use neutral presentation settings so alpha, normal, roughness and other data can be assessed without decorative post-processing.

Machinery commands are requests. Accepted fixture commands produce bounded, versioned snapshots and receipts. Rendering follows those snapshots, including power, damage, position, material state, removal and restoration. Rejected commands remain observable. Production systems can replace the fixture authority through the documented state interfaces.

F5 writes a versioned local **laboratory session**; F9 restores it. The session includes the selected location and per-location actor/machinery state. It is bound to the catalogue fingerprint and validated before admission. It is not a mission-003 world-save file. The separate machinery-study collection uses a separate session file.

## A short first evaluation

Start with the ordinary launcher in **Low-Bell Bunks**. Walk right with **D** until the interaction cue names the privacy curtain, then press **F**. The curtain moves independently and the registered passage becomes traversable only when its accepted pose clears the route. Save with **F5** while standing at the opened passage. Step back clear of the opening, close the curtain from the laboratory, then press **F9**: the saved opening, collision and actor position should return together. Walk through and use the exit interaction to reach the clinic.

In **Inversion Clinic**, follow the rug toward the divider and use **F** at its control. The frame and insert travel together along the visible rail; the passage through its original footprint clears and leads to **White Keel Yard**. There, operate the crane and inspect the fixed pedestal, articulated booms, cylinder and hook. The crane demonstrates independent motion; the onward route does not require an invented crane puzzle. Continue to **Brine Conservatory** to compare dry/frost presentation and **Cartographer’s Wake** to cycle the instrument’s clear, smoked and opaque insert.

For a quick two-to-three-minute mechanism review, **Q/E** or the location selector can move directly between these scenes. Open **F1 → Machinery studies** (or the supplied **MACHINERY_STUDIES** launcher) for the powered mirror and pressure membrane. In the mirror study, operate it to align the receiver, toggle power off and on, and observe the receiver response. In the membrane study, an initial pressure difference rejects actuation; use **Equalize** and then operate it. The visible membrane lifts clear of the actor route. Pressure interlocks movement and remains an indicated fault; a fully retracted aperture does not contain an invisible wall. A partially retracted membrane can provide crouch-only clearance: the HUD says **Crouch to pass** or **Crouched passage clear**. Hold **Ctrl** to use that opening; releasing crouch beneath the visible membrane does not force the actor through it. A saved partial-passage session restores the actuator fraction, actor position and crouched stance together. These two studies remain explicit controlled fixtures, separate from the five production locations.

**ORIGINAL_EXHIBITION_002** opens the five retained original environments. Their original movement and passage controls are shown in that exhibition. Use its supplied launcher when comparing against the new atlas.

## Record hardware observations

Close other demanding applications, then run **RUN_BENCHMARK.bat** on Windows or **RUN_BENCHMARK.sh** on Linux. The default run distributes **300 seconds of total dwell across the five locations**, with warm-up and transitions adding to elapsed time. It moves the collision fixture and actuates machinery while recording the real adapter and renderer.

Examples:

```text
RUN_BENCHMARK.bat --seconds=900 --sweep-quality
RUN_BENCHMARK.bat --environment=2 --seconds=180 --quality=balanced
```

Each observation gets its own folder under `captures`. It contains complete frame chunks, a CSV, an index with hashes and source identities, screenshots, and per-phase telemetry. Transition and capture intervals remain in the raw history. Unsupported GPU timing is recorded as unavailable, not zero. The campaign does not measure the process startup interval before the atlas exists.

Send the entire observation folder for review. If Python is available, the included analyser checks completeness and agreement between the CSV, frame chunks, screenshots and index:

```text
python project/presentation/atlas_006/analyze_benchmark.py captures
```

Escape cancels and preserves the completed observation history. A cancelled run is identified as such. A headless smoke run never qualifies rendering performance.

## Author a location

**OPEN_AUTHORING** opens the included project in the included Godot editor. Enable **SpatialWorkbench** under Project Settings → Plugins. The **Spatial006** dock loads a spatial sidecar, displays the original source plate and registered geometry, and supports point placement, validation, undo/redo and explicit saving. The **Packages006** dock validates the selected environment, machinery and spatial sidecars together; it offers native 1:1 source/component views, alpha coverage, clean backing and available auxiliary maps, fractional source-pixel pivot editing, machinery JSON, undo/redo and explicit metadata saving. Missing auxiliary channels stay visibly unavailable. The original PNG bytes are never rewritten by metadata editing. Both docks reject externally changed save destinations rather than overwriting newer work. Keep your working copy separate from an unmodified evaluation archive when authoring.

See `project/presentation/spatial_006/README.md` for route/geometry authoring, `project/presentation/machinery_006/README.md` and `project/docs/006/machinery-contract.md` for presentation-state integration, and `project/art_source/006-FOUNDRY.md` for source layers, backing and auxiliary-map provenance.

The importer accepts authored packages through manifests and sidecars. Adding a location does not require editing compositor implementation code. Source art and gameplay geometry remain separate authorities.

## Report an observation

Include the source commit from `BUILD_IDENTITY.json`, the selected location/quality, the action you took, and a screenshot or capture folder. Useful owner checks are actor readability, camera comfort, foreground occlusion, machinery attachment and shadows, route alignment, restored state and sustained frame times. The evidence distinguishes verified digital behaviour from remaining artistic approximations and from unperformed physical hardware acceptance.
