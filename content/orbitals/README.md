# Orbital content for ES-HABITAT-SIMULATION-RENAISSANCE-003

`anchorage_definition.gd` contains original provisional maintenance-district observations, resources, knowledge and inhabitants. The generator creates stable physical records and compatible v1 layered-environment manifests from these authored modular definitions.

The six SVG files under `placeholders/` are original hand-authored geometric placeholders: rear wall and transparent foreground for three apparent construction traditions. They are neither AI image output nor external artwork. They provide replaceable layer packages while the sibling visual mission develops the intended high-fidelity environments. No historical truth or collision geometry is inferred from the drawings.

Each SVG uses a 1152×640 source viewbox. The manifest supplies independent metric room extents and local anchors. Rear depth is +4 m; foreground depth is −0.5 m in the environment camera convention. Albedo is ordinary SVG colour, straight alpha. Auxiliary normal/depth/emissive/roughness/material/AO maps are intentionally absent. These images do not qualify dynamic relighting, calibrated depth maps or physics.

To replace a placeholder, provide a compatible project-relative asset, update the environment package and content catalog, and retain stable sector/connection/machinery identities and authored anchors. Physical volume, traversal topology and pressure connectivity stay independent. The parent survey laboratory uses metre rectangles and explicit hatch traversal while physical actors and authored geometry remain mission 001's integration responsibility.

Use `core/world/orbital_generator.gd`:
- `generate(seed=31003)` gives the default district.
- `generate_namespaced(seed, namespace_id)` gives a separate stable instance with reused content and distinct world identities.
- `validate(world)` checks data, topology, references and available content.
- `sector(world,id)` and `route_between(world,a,b)` return copies for presentation and inspection.

No third-party source or asset was copied into these files. Repository licensing remains governed by `LICENSE_STATUS.md`; public visibility is not a grant of a project license.
