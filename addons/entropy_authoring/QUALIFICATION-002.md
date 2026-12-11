# Authoring dock — actual control and editor qualification

**Qualified for the Draft/HOLD handoff.** Non-Lit views use an addon-local neutral display,
the actual EditorPlugin can instantiate the layered renderer, and the complete control
list is reachable through a vertical scroll wrapper. Shared `project.godot` is unchanged.

The [component index](../../art_source/evidence/authoring_dock_qualification.json) records
the exact executed source, product blobs, raw receipts, screenshots and remaining boundaries.
The product source is frozen at `8332bc0b57726e331166fc26b8f134bfd408f45d`,
tree `77ff601077ab23f23497167f20165e3367e4dc42`. Later handoff changes add documentation,
preserved evidence and accurate mode-specific observer captions only.

## What changed

The dock previously sent map choices directly to the renderer while retaining Filmic tone
mapping. Its new local `preview_display.gd` saves the ordinary display settings, uses a
linear tone mapper at exposure one without glow, fog or colour adjustment for non-Lit
views, and restores the saved settings on Lit. Map selection, pan and response controls
survive valid reloads. Rejected input leaves the visible environment and selected view intact.
Clear retires layer/texture references while retaining the chosen map mode.

Labels distinguish composited map data from raw texels. Coverage and texture filtering
remain active. Depth codes use each layer's declared range, so a composite is not one
metric grayscale. Emission displays the current multiplier and clips above display white.

The optional renderer receives only an `@tool` annotation. This allows the real editor to
construct and call its instance; static Guard/Materials helpers remain unchanged.
Godot's [editor execution documentation](https://docs.godotengine.org/en/stable/tutorials/plugins/running_code_in_the_editor.html)
explains the instance-versus-static restriction. The addon does not preload any presentation
module unconditionally, and validation remains usable when the compositor is absent.

The final EditorPlugin retains `_dock` as the real Dock child of a `ScrollContainer`.
Vertical overflow scrolls; horizontal scrolling is disabled. Its minimum width includes
the vertical scrollbar. Removing the plugin retires the wrapper and its child together.

## Actual component results

All rendered components used official Godot 4.7.2, Forward+ Vulkan through Mesa llvmpipe
on Linux. Editor screenshots are actual 1920×1080 viewport readbacks. These are display,
control and editor correctness results, not owner-GPU performance measurements.

| Component | Executed source | Run | Checks | Result |
| --- | --- | --- | ---: | --- |
| Runtime dock controls and map pixels | `d99ba67b4cf4c555fefd8e09f1e91f667f06314d` | [48701283633](https://github.com/techrote/ENTROPY-STATION/actions/runs/48701283633) | 67 | PASS |
| Actual EditorPlugin with compositor physically absent | Same source | Same run | 21 | PASS |
| Actual EditorPlugin with renderer and map pixels | `40bc2499e07a647b90d93a2adeb7afada1a7981a` | [48702227018](https://github.com/techrote/ENTROPY-STATION/actions/runs/48702227018) | 74 | PASS |
| Actual scroll reachability and wrapper lifecycle | `8332bc0b57726e331166fc26b8f134bfd408f45d` | [48702878223](https://github.com/techrote/ENTROPY-STATION/actions/runs/48702878223) | 37 | PASS |

The first run's overall result remains **FAIL** because its full-editor component timed out.
Its successful runtime and standalone components retain their independent receipts.
The recovery reran only the failed full-editor component. The later scroll correction ran
only its focused component; it did not repeat the pixel suite.

The dock, local display policy and renderer product blobs are identical across these source
commits. The final plugin wrapper is separately qualified by the last row. The standalone
result predates that UI wrapper and establishes the unchanged addon's independent validation
path. The raw standalone/scroll receipts inherited a generic lifecycle caption; the component
index gives their precise scopes, and the final observer uses mode-specific captions.
Raw receipts are preserved unchanged.

## Pixel evidence and lifecycle

The probes drive the actual load button, map OptionButton and Clear button. Original
Ossuary source assets are loaded from authenticated isolated copies. A fresh neutral
Environment provides an independent reference, without invoking the new policy helper.

| Actual preview | Former Filmic mean absolute RGB error | Corrected control comparison |
| --- | ---: | --- |
| Runtime normal, 720×180 | 0.0500927109 | Full RGBA8 hash identical to neutral reference |
| Runtime depth, 720×180 | 0.0583212653 | Full RGBA8 hash identical to neutral reference |
| Editor normal, 330×180 | 0.0930815425 | Full RGBA8 hash identical to neutral reference |
| Editor depth, 330×180 | 0.1112140036 | Full RGBA8 hash identical to neutral reference |

The differences use normalized output RGB and a three-pixel sampling stride; corrected
equality also checks the complete pixel-buffer hash. This proves display-policy behavior,
not a new measurement of raw source-map precision.

Valid reload, rejected unsafe input and reload after Clear preserve the chosen map pixels.
The rejected load does not publish a new renderer generation. Returning to Lit restores
the initial viewport hash. Clear reduces layer and texture-reference counts to zero.
Actual EditorPlugin disable/reenable retires the old dock and creates a fresh instance.

The first full-editor attempt produced its five reference/adverse captures and then stalled
waiting for further `frame_post_draw` activity. The test-only recovery requests
`RenderingServer.force_draw(false)` after `process_frame` in editor mode, with phase
breadcrumbs. The existing 240-second bound was not increased. Product map code was unchanged.
The corrected real-editor component completed in 35.0131 seconds with zero engine errors.

## Reachable controls and before/after screenshots

The earlier screenshot showed lower controls extending below the editor window. The focused
wrapper qualification moved the actual scrollbar to the bottom, checked the last-layer and
report rectangles against the visible panel and scrollbar edge, toggled the real foreground
checkbox from five visible layers to four and back, and verified wrapper/child retirement.

| Actual editor geometry at the bottom | Rectangle / value |
| --- | --- |
| Visible wrapper | Position (10,599), size (352,471) px |
| Final layer row | Position (10,846), size (338,33) px |
| Complete report control | Position (10,920), size (338,150) px |
| Vertical scroll offset | 726 px |
| Horizontal clipping / scrollbar overlap | None in the checked final layer and report |

- [Before: lower controls extend below the window](../../art_source/evidence/foundry-dock-48702227018/editor/12-actual-dock-controls.png)
- [After: top preview and map selector](../../art_source/evidence/foundry-dock-48702878223/editor-scroll/scroll-01-map-controls.png)
- [After: all layer rows and complete report control](../../art_source/evidence/foundry-dock-48702878223/editor-scroll/scroll-03-last-layer-and-report.png)
- [Standalone actual editor, compositor absent](../../art_source/evidence/foundry-dock-48701283633/standalone/standalone-actual-editor-dock.png)

The focused scroll component completed in 30.6232 seconds with zero engine errors.
The foundry specialist inspected the actual before/after screenshots. No artwork,
renderer shading behavior or map policy changed for this accessibility correction.

## Reuse in cumulative qualification

For the parent cumulative rendered gate, set `ES_FOUNDRY_EVIDENCE_DIR` to an absolute
`out/visual-evidence/authoring` path and run:

~~~sh
godot --audio-driver Dummy --path . \
  --rendering-method forward_plus --rendering-driver vulkan \
  --resolution 720x1080 --script tests/visual/foundry_dock_render.gd
~~~

The expected runtime receipt is `authoring/dock-result.json`: 67 checks, zero failures,
actual viewport PNGs and no engine errors. Run it under the existing cumulative
`--render` path. There is no reason to recreate all isolated editor projects on both
native operating systems for that cumulative gate.

The dedicated runner supports `--modes runtime`, `editor`, `standalone` and
`editor-scroll`. It creates fresh isolated projects under ignored `out/`, records every
copied file, enables plugins only in those generated project settings, and checks complete
canonical source identity before and after. Each executed gate confirmed that the shared
project settings and tracked source remained unchanged. Parent cumulative qualification
binds the final integrated source and package.
