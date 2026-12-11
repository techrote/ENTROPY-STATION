# ENTROPY STATION — Cumulative Expedition

**ES-004 · Experimental / Draft / HOLD.** The integration branch now opens the Sepulchral Anchorage application. [Start here: portable evaluator, controls, walkthrough and limitations](docs/expedition/README.md). The original three laboratories and their independent qualification suites are preserved.

Godot 4.7.2 / stock Rapier v0.36.1; Forward+ / Vulkan. The selected portable products use the explicitly qualified one-worker profile. [Final owner guide and evidence](docs/expedition/final-report.md) · [Selected product identities](docs/expedition/selected-product.json). Physical owner acceptance remains pending. Do not merge this branch into main.

---

# ENTROPY STATION

**Archaeological space survival, physical exploration and cybergrunge science fiction.**

Explore orbitals that belong to prehistory from the protagonist's perspective: colossal structures accumulated across vanished technological epochs, now inhabited, scavenged or misunderstood by much younger civilisations.

An independent Godot desktop game inspired by the deep-time archaeological themes of Alastair Reynolds' *Revenger* trilogy and the cybergrunge atmosphere of *Revelation Space*. Original setting, characters, terminology and art; not an adaptation.

## Retained ES-FOUNDATION-000 baseline

The original baseline supplied shared architecture and a dependency-free boot shell for the three foundation missions. The baseline alone was not a playable expedition. This integration branch now starts the cumulative application described above; the original architecture and bootstrap remain available independently.

- [Owner-approved design](docs/design/ES-DESIGN-001.md)
- [Architecture and shared contracts](docs/architecture/ES-FOUNDATION-000.md)
- [Data and coordinate contracts](docs/architecture/contracts.md)
- [Visual authoring](docs/architecture/layered-environments.md)
- [Physics donor intake](docs/research/cybersand-donors.md)
- [Mission coordination and acceptance](docs/development/parallel-foundation.md)
- [Dependency manifest](dependencies.lock.json)
- [Evidence and qualification status](docs/evidence/ES-FOUNDATION-000.md)
- [Agent instructions](AGENTS.md)

## Run the retained bootstrap

The portable product is the recommended first evaluation. For source development, use official Godot 4.7.2 stable (standard, not .NET) and the authenticated dependencies described in the expedition documentation. F5 starts the cumulative expedition. To inspect the retained bootstrap alone, open `scenes/foundation/bootstrap.tscn` and press F6, or run:

    godot --path . res://scenes/foundation/bootstrap.tscn
    python3 tools/validate_foundation.py
    godot --headless --path . --editor --import
    godot --headless --path . --script tests/foundation/smoke.gd
    godot --headless --path . --quit-after 2

Replace godot with your executable path, and python3 with py -3 on Windows where appropriate. Forward+ is the intended desktop renderer. Headless execution is functional evidence only. A Compatibility override may be used for diagnosis, never as proof of the visual target.

The historical bootstrap status panel remains a foundation indicator. Both actual Rapier domains and the selected layered artwork are active in the separately qualified cumulative application.

## Visual exhibition candidate

The `renaissance/layered-visual-002` branch adds **The Sepulchral Anchorage**, a five-location layered-art exhibition with a live model, spatial FX, continuous parallax and accessible visual/quality controls. It remains experimental / Draft / HOLD.

- [Run the exhibition and portable evaluators](presentation/exhibition/README.md)
- [Environment collection and original art](content/architecture/README.md)
- [Authoring/import workflow](addons/entropy_authoring/README.md)
- [Renderer and hybrid actor contract](presentation/layered/README.md)
- [Sustained benchmark and frame evidence](presentation/telemetry/README.md)

From this branch, run `godot --path . res://scenes/laboratories/visual/exhibition.tscn`.
The exhibition remains an independent laboratory; the cumulative expedition is this branch's project entry point.

## Development

The three authenticated donor branches remain preserved. Cumulative development lives on `integration/expedition-convergence-004`, with separate native-backend and future-art missions. No independent merge into main; see AGENTS.md and the selected product report.

Public repository; no public project licence selected yet. See LICENSE_STATUS.md.
