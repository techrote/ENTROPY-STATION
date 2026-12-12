# ENTROPY STATION

**Archaeological space survival, physical exploration and cybergrunge science fiction.**

Explore orbitals that belong to prehistory from the protagonist's perspective: colossal structures accumulated across vanished technological epochs, now inhabited, scavenged or misunderstood by much younger civilisations.

An independent Godot desktop game inspired by the deep-time archaeological themes of Alastair Reynolds' *Revenger* trilogy and the cybergrunge atmosphere of *Revelation Space*. Original setting, characters, terminology and art; not an adaptation.

## Current authoritative direction — ES-DESIGN-002

**One side-on 2D physical game.** CyberSand-style spacecraft, indoor drones, Gyrocrate-like rolling actors, wheeled vehicles and other selectable physical actors share the planar gameplay architecture. Interiors may be explored predominantly or entirely through drones/vehicles. High-fidelity pre-rendered transparent layers, hybrid live 3D models and spatial FX provide depth without a third gameplay axis. No pixel engine or independent free-axis 3D flight game.

- [Corrected owner design (12 decisions)](docs/design/ES-DESIGN-002.md) — **supersedes incompatible earlier specifications**.
- [Unified 2D gameplay contract](docs/architecture/2D-GAMEPLAY.md)
- [Perspective and environment admission, eight owner references](docs/architecture/ENVIRONMENT-ADMISSION.md)
- [Corrective playable milestone / 007](docs/development/ES-007-RECLAMATION.md)
- [Independent orbital atlas](https://github.com/techrote/entsta-maps)

## ES007 playable evaluator — Experimental / Draft / HOLD

The integration branch launches **The Mooring Loom**, one connected physical district. Kestrel spacecraft, Mote drone, Tumbler roller and Rook buggy share actual Rapier2D bodies, machinery, inventory, atmosphere and persistent state. The expedition includes a physical berth, drone service route, generator restoration, ground vehicle exploration, a loaded lift, salvage recovery and return to the spacecraft.

Portable products contain the engine and native backend. Extract the complete ZIP and run **000PLAY.bat** on Windows or **000PLAY.sh** on Linux. Read the [ordinary gameplay guide](docs/development/es007/OWNER-GUIDE.md) for the first expedition. [Draft PR7](https://github.com/techrote/ENTROPY-STATION/pull/7) records the selected product and qualification; no production or mainline admission is implied.

For a source checkout, use Godot4.7.2 and install the pinned Rapier2D dependency before launch:

```sh
python3 tools/reclamation/install_runtime.py --no-engine
godot --headless --path . --script res://art_source/reclamation/bake_material_channels.gd
python3 tools/reclamation/configure_material_channels.py --project .
godot --headless --path . --editor --import --quit
godot --path .
```

The ordinary renderer is GL Compatibility with native transparent art, smooth layered parallax and live graphical augmentation. Gameplay remains planar. `tools/reclamation/evaluate.py` stages the exact committed tree, qualifies the native route and extracts and launches the portable package independently. Software rendering and CI are reported separately from owner hardware and control-feel acceptance.

The [ES007 admission record](docs/development/es007/ADMISSION-007.md) identifies the frozen 43b3 product, exact portable hashes, native/rendered evidence, ordinary walkthrough and remaining owner evaluation. Later documentation commits do not relabel those ZIPs.

## ES-FOUNDATION-000 (historical bootstrap)

Shared architecture and dependency-free boot shell for three parallel foundation missions. Not a playable expedition, not an engine qualification, and not a production release.

- [Original questionnaire / historical design](docs/design/ES-DESIGN-001.md)
- [Historical foundation architecture](docs/architecture/ES-FOUNDATION-000.md)
- [Data and coordinate contracts](docs/architecture/contracts.md)
- [Visual authoring](docs/architecture/layered-environments.md)
- [Physics donor intake](docs/research/cybersand-donors.md)
- [Historical foundation mission coordination](docs/development/parallel-foundation.md)
- [Dependency manifest](dependencies.lock.json)
- [Evidence and qualification status](docs/evidence/ES-FOUNDATION-000.md)
- [Agent instructions](AGENTS.md)

## Historical bootstrap instructions

The following applies to the preserved foundation shell, not the ordinary ES007 product. Install official Godot 4.7.2 stable (standard, not .NET) from https://godotengine.org/download/archive/4.7.2-stable/. Open the bootstrap scene and press F6. Historical checks were:

    godot --path .
    python3 tools/validate_foundation.py
    godot --headless --path . --editor --import
    godot --headless --path . --script tests/foundation/smoke.gd
    godot --headless --path . --quit-after 2

Replace godot with your executable path, and python3 with py -3 on Windows where appropriate. The foundation proposed Forward+; the qualified ES007 evaluator uses Compatibility. Headless execution remains functional evidence only.

The shell intentionally has no physics backend, imported CyberSand code, third-party art or native binaries. Its status panel is a foundation indicator, not a gameplay demo. The corrected production requirement is a qualified Rapier2D gameplay authority; Rapier3D is not a gameplay admission requirement.

## Visual exhibition candidate

The `renaissance/layered-visual-002` branch adds **The Sepulchral Anchorage**, a five-location layered-art exhibition with a live model, spatial FX, continuous parallax and accessible visual/quality controls. It remains experimental / Draft / HOLD.

- [Run the exhibition and portable evaluators](presentation/exhibition/README.md)
- [Environment collection and original art](content/architecture/README.md)
- [Authoring/import workflow](addons/entropy_authoring/README.md)
- [Renderer and hybrid actor contract](presentation/layered/README.md)
- [Sustained benchmark and frame evidence](presentation/telemetry/README.md)

From this branch, run `godot --path . res://scenes/laboratories/visual/exhibition.tscn`.
The bootstrap remains the shared project entry point for sibling convergence.

## Development

Read ES-DESIGN-002 and AGENTS.md first. Prior missions 001–006 remain isolated donor/research work; the next product mission is 2D gameplay reclamation, not a blind mergedown. Preserve selected source evidence and qualify one coherent playable district before expansion. No game implementation merge without explicit owner approval.

Public repository; no public project licence selected yet. See LICENSE_STATUS.md.
