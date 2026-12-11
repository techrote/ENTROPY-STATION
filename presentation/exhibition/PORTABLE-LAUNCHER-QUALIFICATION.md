# Native shipped-launcher qualification

The evaluator's ordinary `000PLAY.bat` / `000PLAY.sh` path retains Forward+,
Vulkan, 1920×1080 and the exhibition scene. User arguments still follow the
engine's `--` separator. No environment variable can substitute a different
engine or engine argument list.

Passing `--portable-smoke` as the **first** argument selects one fixed diagnostic
command: the bundled native engine, headless, Dummy audio, the packaged project,
and `res://tests/visual/portable_smoke.gd`. All original arguments, including the
mode itself, remain in the script's user-argument list. On Windows the diagnostic
uses the bundled official console executable so exit status and stdout are
observable. Ordinary launch still uses the graphical executable.

This mode loads the real exhibition, verifies the complete catalogue, streams
the second environment, checks the installed compositor and drains pending
resource requests. Its receipt records engine/user arguments, the actual project
root and whether the display server is headless. It does not exercise graphical
main-scene startup or establish hardware frame-rate acceptance.

## What the verifier actually launches

`portable_launcher_probe.py` invokes the **shipped launcher file**, not the engine
directly. On Windows it uses the system command interpreter with the required
outer quoting around the batch path; on Linux it executes the shell launcher.
The caller's working directory is an unrelated temporary directory. The fresh
archive verifier deliberately extracts into a child named
`extracted evaluator with spaces` and requires the package path to contain spaces.

Fixed diagnostic witnesses include an argument with spaces, a literal semicolon
and ampersand, and an empty option value. The probe requires exact preservation
of the entire user-argument array, verifies that the loaded project belongs to
the extracted package and checks all scene assertions and engine errors. It
records launcher path, SHA-256, mode, command, caller cwd, package path, native
platform and the actual scene payload. Timeout handling stops the owned process
group/tree rather than leaving a launched engine running.

Godot consumes startup-only flags such as `--headless` and `--path` before its
script-visible engine-argument list is exposed. The probe therefore verifies
the actual headless display identity and resolved project root, alongside the
remaining exact script selector; it does not require a consumed flag to reappear.

The probe retains the evidence boundaries
`hardware_rendered_acceptance=false` and
`ordinary_graphical_startup_measured=false`.

## Reproduce

Build from a clean, authenticated source checkout after native import and the
ordinary source-bound qualification gates:

`python presentation/exhibition/package_evaluator.py --qualification out/native-evidence/qualification.json --output "out/launcher delivery"`

Then verify the resulting archive through the actual shipped launcher:

`python presentation/exhibition/verify_evaluator.py PATH_TO_ARCHIVE.zip --extract-to "out/fresh launcher parent" --report out/fresh-evidence/fresh-extraction.json`

The dedicated owned workflow `visual-launchers-002.yml` performs this sequence on
Ubuntu 24.04 and Windows Server 2022. It performs native headless qualification;
it does not rerun artistic rendering or substitute software timings for the
reference TITAN RTX performance target.
