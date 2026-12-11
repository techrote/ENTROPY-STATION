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

## Run the bootstrap

Install official Godot 4.7.2 stable (standard, not .NET) from https://godotengine.org/download/archive/4.7.2-stable/. Open the repository's project.godot and press F6 on the bootstrap scene or F5 for the main scene. Alternatively:

    godot --path .
    python3 tools/validate_foundation.py
    godot --headless --path . --editor --import
    godot --headless --path . --script tests/foundation/smoke.gd
    godot --headless --path . --quit-after 2

Replace godot with your executable path, and python3 with py -3 on Windows where appropriate. Forward+ is the intended desktop renderer. Headless execution is functional evidence only. A Compatibility override may be used for diagnosis, never as proof of the visual target.

The shell intentionally has no physics backend, imported CyberSand code, third-party art or native binaries. Its status panel is a foundation indicator, not a gameplay demo. The corrected production requirement is a qualified Rapier2D gameplay authority; Rapier3D is not a gameplay admission requirement.

## Development

Read ES-DESIGN-002 and AGENTS.md first. Prior missions 001–006 remain isolated donor/research work; the next product mission is 2D gameplay reclamation, not a blind mergedown. Preserve selected source evidence and qualify one coherent playable district before expansion. No game implementation merge without explicit owner approval.

Public repository; no public project licence selected yet. See LICENSE_STATUS.md.
