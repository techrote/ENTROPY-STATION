# Actual rendered subpixel camera phases

The core compositor tests already verify continuous transforms. This additional bounded witness asks a different question: **do fractional camera offsets change actual artwork pixels, or does the visible image hold until the next integer step?**

## Exact input and controlled comparison

The script loads the real full-HD Ossuary Conduit manifest through the ordinary renderer. It requires the independently rendered foreground to be1920x1080 and records SHA-256 for the manifest, every referenced source texture and the relevant renderer/test source files. The enclosing CI qualification receipt authenticates the game commit and tree.

The camera uses the authored side projection at native1920x1080 with an unscaled logical viewport. Source colour diagnostic mode isolates the original artwork. No actor, UI, lights, particles, fog, TAA, screen-space AA or temporal effect is present during the camera sequence. A same-pose repeat must produce the identical decoded RGBA8 hash before motion is tested.

Sixteen actual continuous camera captures use offsets0.0,0.1,...,1.5 authored-source pixels. With the32-unit-wide,1920-pixel source, each step is approximately0.001666667 camera units. Each layer still applies its own declared parallax; the label describes the camera calibration, not an assertion that every depth moves by the same screen displacement.

A separate actual rendered sequence receives the same requested offsets rounded to whole source pixels. This is a deliberately inferior comparison input, not an alternative renderer implementation. The witness expects three unique rounded images and at least12 held intervals, while all16 unrounded images must differ. Interior pixel samples exclude a64-pixel border, so newly exposed image bounds cannot create a false motion pass.

Full decoded-image hashes inspect all pixel bytes. A grid of interior samples additionally reports the number of changed samples, mean absolute RGB difference and maximum difference between adjacent captures.

## Foreground motion control

After the camera sequence, a cyan sphere moves from an eroded opaque region into an eroded aperture in the **actual source foreground alpha**, then returns. The mask chooses the endpoints; they are not arbitrary screenshot coordinates. It searches the complete safe image width in both horizontal directions, visiting rows from the vertical centre outward. Each endpoint must pass an 18-pixel-radius square clearance check at every source pixel: 1,369 alpha samples per accepted endpoint. The 0.23-unit marker radius projects to 13.8 source pixels at this calibration.

The marker is a live3D mesh positioned behind the foreground plane and in front of the other authored planes. A final depth control moves the same marker in front of the opaque region. It has no collision body or simulation authority. This short control complements the hybrid actor and effects occlusion tests without pretending to be an integrated physical simulation.

## Run and evidence

~~~sh
ES_VISUAL_EVIDENCE_DIR=/absolute/output/motion \
godot --path . --audio-driver Dummy --rendering-method forward_plus \
  --rendering-driver vulkan --script tests/visual/compositor-motion-render.gd
~~~

The suite requires an actual display; Xvfb with software Vulkan is suitable for pixel correctness. A headless display exits2 with SKIP. A180-second watchdog records the active phase if rendering stalls. It uses the same environment-variable output interface as the other compositor probes.

Outputs include:

- Sixteen full-HD continuous PNGs, with explicit phase numbering.
- Only unique rounded-reference and actor-loop PNGs, avoiding redundant duplicate storage. Every measured phase retains its exact hash and referenced filename in JSON.
- Continuous and rounded4x4 contact sheets using the same384x192 native crop.
- A separately labelled difference sheet: absolute RGB difference between corresponding phases, multiplied by16 for inspection.
- A self-contained local HTML viewer referencing the adjacent PNG files. Playback is off by default, moves forward and backward through recorded phases, and offers a frame slider and native-detail magnification.
- compositor-motion-render.json with source identities, exact camera positions, all assertions, capture timestamps, pixel differences, selected alpha-mask endpoints and artifact filenames.

The HTML viewer's display interval is illustrative. These spatial samples do **not** establish a gameplay frame rate, frame pacing, absence of all temporal discomfort, or target hardware performance. Captures are readbacks at controlled positions, not a real-time video recording.

Cutout silhouettes retain their threshold-based coverage. This test does not assert temporal antialiasing or perfect motion for every possible layer, zoom or projection. It does establish a specific full-resolution original environment and a directly comparable rounded control without relying only on transform values.

## Qualification status

The first actual run at game commit `6ec2fd6cc1343fe866edc85b5ae132d78b790e9e` completed 173 checks with one failure in the foreground route search. Its Vulkan renderer was llvmpipe software rendering. The source-matched receipt is preserved at [run 48693827043](https://github.com/techrote/ENTROPY-STATION/blob/work/visual-rendered-002-48693827043/presentation/exhibition/evidence/run-48693827043/motion/compositor-motion-render.json).

The actual camera proof passed: all 16 continuous images were distinct, the rounded comparison had three unique images and 13 identical held intervals, and each adjacent continuous phase changed between 2,969 and 4,000 interior sample points. The static repeat was byte-identical. These are measured spatial image differences, not a frame-rate result.

The failed actor search inspected only a central band and only rightward openings. It excluded the artwork's useful framing margins. The revised search retains the 18-pixel clearance radius, strengthens the footprint from three-pixel sampling to every pixel, adds bounds checks and searches both horizontal directions.

An independent PNG alpha decode of the unchanged foreground (Git blob `a5a32b1aa420ff2d70dec16c10f81afec0a1a394`, SHA-256 `4bb2c77278cf105df65c41286b7f8ba773b367ab81bd6ab1eb03ab61adb92ffd`) verified every PNG chunk CRC and the decompressed stream's Adler-32. The revised deterministic search found:

| Endpoint | Native source centre | Full 37-by-37 alpha range |
|---|---|---|
| Opaque framing structure | (24, 492) | 255 to 255 |
| Adjacent clear opening | (88, 492) | 0 to 0 |

This independent source-mask result demonstrates a qualifying route without altering the artwork or weakening clearance. The revised Godot actor readbacks subsequently passed in actual software Vulkan run `48697584737`, exact runtime source `ae94490ae80d67ff04e3099b3864268f68ce5dba`. Its [immutable motion receipt](https://github.com/techrote/ENTROPY-STATION/blob/8cb77a3c3bc85e59798228a1a86d51811e2fd1e2/presentation/layered/evidence/inspection-run-48697584737/motion/compositor-motion-render.json) records 201 checks with no failures. The live marker is fully hidden at the opaque endpoint, visible through the opening, and visible again when moved in front of the same opaque structure. The decoded opaque-endpoint frame is identical to the actor-free reference.

The final run also retains all 16 distinct fractional camera images and the rounded comparison's 13 held intervals. [The paused-by-default replay](https://github.com/techrote/ENTROPY-STATION/blob/8cb77a3c3bc85e59798228a1a86d51811e2fd1e2/presentation/layered/evidence/inspection-run-48697584737/motion/motion-viewer.html) references the adjacent original PNGs; download that evidence directory to use it locally. Replay timing remains illustrative.

The earlier successful camera images and failed route receipt remain adverse-test history; they are not overwritten.
