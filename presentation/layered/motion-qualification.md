# Actual rendered subpixel camera phases

The core compositor tests already verify continuous transforms. This additional bounded witness asks a different question: **do fractional camera offsets change actual artwork pixels, or does the visible image hold until the next integer step?**

## Exact input and controlled comparison

The script loads the real full-HD Ossuary Conduit manifest through the ordinary renderer. It requires the independently rendered foreground to be1920x1080 and records SHA-256 for the manifest, every referenced source texture and the relevant renderer/test source files. The enclosing CI qualification receipt authenticates the game commit and tree.

The camera uses the authored side projection at native1920x1080 with an unscaled logical viewport. Source colour diagnostic mode isolates the original artwork. No actor, UI, lights, particles, fog, TAA, screen-space AA or temporal effect is present during the camera sequence. A same-pose repeat must produce the identical decoded RGBA8 hash before motion is tested.

Sixteen actual continuous camera captures use offsets0.0,0.1,...,1.5 authored-source pixels. With the32-unit-wide,1920-pixel source, each step is approximately0.001666667 camera units. Each layer still applies its own declared parallax; the label describes the camera calibration, not an assertion that every depth moves by the same screen displacement.

A separate actual rendered sequence receives the same requested offsets rounded to whole source pixels. This is a deliberately inferior comparison input, not an alternative renderer implementation. The witness expects three unique rounded images and at least12 held intervals, while all16 unrounded images must differ. Interior pixel samples exclude a64-pixel border, so newly exposed image bounds cannot create a false motion pass.

Full decoded-image hashes inspect all pixel bytes. A grid of interior samples additionally reports the number of changed samples, mean absolute RGB difference and maximum difference between adjacent captures.

## Foreground motion control

After the camera sequence, a cyan sphere moves from an eroded opaque region into an eroded aperture in the **actual source foreground alpha**, then returns. The mask chooses the endpoints; they are not arbitrary screenshot coordinates.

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

The source is prepared for actual rendered CI qualification. Its results must cite the eventual exact-source JSON receipt and renderer; this document does not predeclare a pass. Existing functional and static rendered suites remain separate gates.
