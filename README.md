# ENTROPY STATION — Cumulative Expedition

**ES-004 · Experimental / Draft / HOLD.** The integration branch now opens the Sepulchral Anchorage application. [Start here: portable evaluator, controls, walkthrough and limitations](docs/expedition/README.md). The original three laboratories and their independent qualification suites are preserved.

Godot 4.7.2 / stock Rapier v0.36.1; Forward+ / Vulkan. Physical owner acceptance remains pending. Do not merge this branch into main.

---

# ENTROPY STATION

**Archaeological space survival, physical exploration and cybergrunge science fiction.**

Explore orbitals that belong to prehistory from the protagonist's perspective: colossal structures accumulated across vanished technological epochs, now inhabited, scavenged or misunderstood by much younger civilisations.

An independent Godot desktop game inspired by the deep-time archaeological themes of Alastair Reynolds' *Revenger* trilogy and the cybergrunge atmosphere of *Revelation Space*. Original setting, characters, terminology and art; not an adaptation.

## ES-FOUNDATION-000

Shared architecture and dependency-free boot shell for three parallel foundation missions. Not a playable expedition, not an engine qualification, and not a production release.

- [Owner-approved design](docs/design/ES-DESIGN-001.md)
- [Architecture and shared contracts](docs/architecture/ES-FOUNDATION-000.md)
- [Data and coordinate contracts](docs/architecture/contracts.md)
- [Visual authoring](docs/architecture/layered-environments.md)
- [Physics donor intake](docs/research/cybersand-donors.md)
- [Mission coordination and acceptance](docs/development/parallel-foundation.md)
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

The shell intentionally has no physics backend, imported CyberSand code, third-party art or native binaries. Its status panel is a foundation indicator, not a gameplay demo. Rapier2D and Rapier3D must both be independently qualified before activation.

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

Start from the verified shared main commit. Three isolated draft branches implement physical foundation, layered visuals and habitat simulation. No independent merges; converge in a dedicated integration branch. See AGENTS.md.

Public repository; no public project licence selected yet. See LICENSE_STATUS.md.
