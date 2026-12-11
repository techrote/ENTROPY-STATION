# Controls and settings

The application samples controls once per 60 Hz physical tick. The camera does not own physical movement. Opening the field panel or manual neutralizes input while the physical world continues; Escape pause stops both physics and habitat clocks.

| Input | Action |
|---|---|
| W / S | Forward / reverse thrust in exterior flight; vertical movement or climbing inside |
| A / D | Strafe in exterior; move left/right inside |
| Space / Ctrl | Rise / descend outside; jump / crouch when grounded inside |
| Arrow keys | Pitch/yaw outside; planar rotation inside |
| Q / Z | Exterior roll |
| Shift | Brake using actual motors/thrusters |
| F | Flight stability assistance |
| N | Approach guidance through real thruster commands; direct pilot input overrides |
| C | Engage or release physical docking clamp when admission allows |
| E | Leave or board vessel, enter/leave airlock, or operate a nearby pressure hatch |
| B | Arm/disarm magnetic boots |
| T / R | Attach/release tether / reel it in |
| G | Grip/release physically reachable cargo |
| Tab / I | Field equipment, local operations and inventory |
| M | District chart with actual suit position, pressure readings and accepted hatch openings |
| L | Suit survey lamp |
| F1 | Field manual |
| F3 | Ordinary graphics settings and diagnostics |
| F6 | Start/stop a 60-second combined physical cadence and renderer capture |
| F9 / F10 | Manual save / load the newest committed manual or automatic checkpoint |
| F11 | Toggle fullscreen/windowed display |
| Escape | Close the current panel, then pause/resume |

Choose Relaxed, Standard or Demanding survival at the title. Graphics settings include Economy (the donor `performance` profile), Balanced and Cinematic (the donor `full` profile), exposure, survey lamp, spatial effects and registered-geometry diagnostics. All five original layered environments are retained at their source resolution in every profile. Quality changes adjust live rendering work; they do not replace physical authority or grant repair resources.

The title's **Checkpoints** button and pause menu expose the manual save, automatic checkpoint and each slot's previous committed state. Automatic saves occur at safe completed simulation boundaries after a phase change or ninety seconds. They use a separate slot and cannot replace the manual save. Loading discards queued field intentions from the previous live state. Timestamps in the checkpoint chooser are UTC.

The occluded explorer assist adds a restrained sensor silhouette only where foreground depth hides the actual actor. It does not remove structures or move the body, and can be disabled in ordinary graphics settings. The sound slider controls original procedural machinery, suit and warning sounds. Machinery follows local power and atmospheric pressure; hull vibration follows actual occupied-vessel thruster allocation. Set the slider to zero to mute.

F6 reports both physical cadence and the renderer's raw frame samples in one file. **Open captures** in Graphics & diagnostics opens the containing folder. Missing or unsupported GPU timestamps remain missing; the report distinguishes interactive gameplay, scripted tests and headless probes. Use the ordinary Windows/Vulkan launcher on the evaluation hardware to collect a meaningful performance comparison.

The original labs retain their own control mappings and authoring controls. Their F5 reset and visual-fixture hotkeys are confined to those labs. Returning from a lab currently requires restarting `000PLAY`.

## If an operation refuses

Read the reason in the status line or action tooltip. Move within reach of the actual service anchor. For a dimensional transfer, release tether/grip constraints, stand upright, and reduce unrepresentable off-plane velocity/rotation. Occupied or constrained vessels cannot be handed off as free bodies. Docking requires actual alignment, distance and speed admission.

The field panel does not freeze hazards; use Escape when you need to stop all simulation. F9 preserves the existing save until a validated new state is committed. Failed/corrupt loads must leave the live expedition intact.

If the explorer becomes incapacitated, the application pauses before another automatic checkpoint can replace a viable state. Resume and manual save remain unavailable until a healthy checkpoint is loaded. This does not restore health or resources; use the preserved checkpoint selector to choose where to resume.
