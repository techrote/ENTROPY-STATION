# The Broken Meridian collection

These five original locations are an experimental visual exhibition for ENTROPY STATION.
Their shared history is deliberately incomplete. Each room contains several kinds of
construction that were already ancient when the next occupants arrived. The player
should recognize the work of repeated repair without receiving an explanation of the
original machine's purpose.

The primary architecture is pre-rendered. Each pack contains an independently authored
distant radiance image and four transparent Blender collections, with calibrated surface
maps and separate interaction metadata. The live exhibition adds actors, lights and
spatial effects. A camera moving through an entirely modeled contemporary corridor is
not the visual target.

## Collection map

| Stable ID | Title | Visual role | Authored camera |
|---|---|---|---|
| ossuary_conduit | The Ossuary Conduit | Close passage opened onto an unexpectedly vast service cavity | Side orthographic |
| salvage_hangar | The Weight of Lost Suns | Heavy suspension machinery around a monumental open engine throat | Side orthographic |
| pressure_habitat | A House Without Breath | A domestic pressure shell overtaken by mineral growth and failed reservoirs | Side orthographic |
| biomechanical_vault | The Unwritten Organ | Pale radial ceramic machinery whose construction resembles anatomy | Oblique orthographic |
| orbital_approach | The Broken Meridian | A fractured exterior ring and docking structure against an ancient orbital vista | Perspective |

Manifest environment IDs use the `es:` namespace. Catalogue IDs omit that prefix. The
catalogue selects content; no renderer code changes are required to add a sixth pack.
The exhibition's connections form a convenient loop for evaluation. That loop is not a
claim about the eventual world's geography.

## The Ossuary Conduit

The oldest visible structure is a pressure arch made from pale, jointless material. It
was cut open long before the present walkway was installed. Heavy dark ribs were driven
through the exposed edge; smaller service systems later used those ribs as a scaffold.
Three incompatible repairs now share the same load path. None follows the original
curvature precisely.

A large impeller has been fitted beside a severed conduit, but its outlet terminates in
open air. The remaining indicator lights belong to the small pump controls rather than
to the immense machinery behind them. This distinction is central to the scene: the
things that still illuminate are the newest and least powerful objects in view.

The foreground pressure skin is torn back at the corners, leaving an irregular opening.
The viewer sees through the local repair into a space much larger than the passage that
contains the player. Sparse cables cross above the traversal route. They should move
against the distant arch under subpixel parallax; they should not become a blanket of
foreground bars obscuring the environment.

Amber task lamps, graphite alloy and weathered chalk surfaces establish the collection's
shared vocabulary. Local steam and electrical faults belong to the small retrofits.
Their emitter positions are presentation anchors; the mock leak does not establish
compartment pressure or an authoritative fluid simulation.

## The Weight of Lost Suns

The hangar was built around a circular engine throat whose working scale no surviving
gantry can explain. Later inhabitants bolted suspension rails to the original shell and
used its vacant interior to dismantle objects brought in from outside. Their crane is
large compared with the protagonist and small compared with the machinery it served.

The spatial composition places an open aperture behind the middle architecture, with
crane members and damaged decking crossing it at independent depths. The hook, rail and
near gantry are legible silhouettes. Their arrangement suggests a working route through
the scene, while dark gaps imply inaccessible volumes above and below it.

This location carries a warm iron and ash palette. A distant cold opening provides the
scale reference. Light belongs to work stations and isolated structural joints, rather
than repeated neon trim. Idle debris and dust can occupy the space between the far
engine throat and the repair gantry; foreground structure should hide them as they pass.

The unlit painting supplies distant architectural radiance. No collision body or metric
depth has been inferred from its seemingly detailed machinery. The authored transparent
crane and structural layers provide the calibrated part of the scene.

## A House Without Breath

Rows of small pressure cells were inserted into a larger vessel after its industrial
function had already been forgotten. Water reservoirs, circulation ducts and partition
seals were attached to surfaces never intended for habitation. The scale has contracted:
objects here can be read as places where people might once have slept or repaired a
filter, without presenting a pristine modern living compartment.

The reservoirs are now opaque. Mineral deposits trace old leaks, and root-like structures
follow the lines of abandoned plumbing. Their identity remains uncertain. They may be
biological growth, precipitated material or remnants of a deliberately cultivated
filtration system. The artwork should sustain that uncertainty instead of labeling
every unfamiliar shape as alien technology.

Muted green glass and brown-black framing distinguish the habitat from the corridor and
hangar. The pressure shell creates a layered view through successive damaged cells.
Openings remain large enough for silhouettes, moving light and localized haze to reveal
depth. A gas effect can be connected to a sibling breach event later; current descriptors
are explicitly tagged visual mocks.

## The Unwritten Organ

The vault's earliest construction has no visible fasteners. Pale ceramic lobes wrap a
radial central mechanism. Dark access structures were cut across those lobes by a later
occupation, and an even later group installed small sockets, frames and control housings
along the cut edges. The result should read as successive attempts to use a mechanism
whose original language was never recovered.

Anatomical resemblance comes from repetition, branching and interrupted symmetry. There
is no literal transplanted organ and no recognizable creature. The central aperture is
partly mechanical and partly an absence: the viewer cannot tell whether something is
missing or whether the empty space was the machine's intended product.

The oblique source camera exposes the thickness of the rings and gives the foreground
ribs a different relationship to the image plane. Its position, target and basis are
recorded in the manifest. Camera-space normals and forward-depth offsets come from that
same source camera; the `oblique` label is backed by rendered geometry.

Lavender-grey light, ivory ceramic and near-black support structures make the vault
distinct. Pulsed illumination and localized plasma are demonstrations of presentation
interfaces. They do not prove that machinery or biological processes have been simulated.

## The Broken Meridian

The exterior reveals that the apparently complete interiors occupy remnants attached
to a much larger broken ring. Structural paths continue beyond the frame and terminate
in damaged silhouettes. Smaller docking fittings have been added to old attachment
points, making the newest construction look provisional even where it remains intact.

The near docking jaws and infrastructure spine are rendered as separate transparent
collections. The distant painting supplies the planetary limb, fractured orbital vista
and uncalibrated structures. The camera is truly perspective in the Blender source.
The runtime retains reference registration by scaling each art plane to its authored
projection; camera motion then reveals the chosen layer depths.

This is an exterior composition rather than a collision reconstruction of the painted
orbital. Thruster illumination, craft motion and debris use explicit canonical coordinates
from their adapters. A distant painted aperture does not silently become a playable
docking target.

## Reusable package contract

The additive v2 schema lives in `addons/entropy_authoring/environment_v2.schema.json`.
The foundation v1 schema remains intact. A pack's `environment.json` identifies its
images, authored camera, depths, alpha policies, reference dimensions, maps, anchors,
lights, FX descriptors and connections. `proxies.json` contains separate authoring intent
for collider integration. It is not authoritative simulation output.

`asset_index.json` records exact bytes and SHA-256 digests of the curated files. Shared
AI radiance images are recorded separately in manifest provenance because they sit
outside each pack directory. A donor repository revision alone is not sufficient:
review the donor's manifest, rights, source dimensions, channel meanings, registration
and hashes before accepting its art.

The current collection has genuine separated geometry overlays. The independent
`entsta-maps` concept paintings were inspected by the parent mission and were not
silently treated as calibrated environment packs. An external package can be introduced
through the same schema and catalogue after validation, without replacing this foundry.

The practical import procedure, data-fidelity tests and preview controls are documented
in `addons/entropy_authoring/README.md`. The editable procedural recipes and corrected
render conventions are in `art_source/FOUNDRY-002.md`. The parent evidence index separates
offline source renders, headless checks, software captures and actual hardware evidence.

## Extension principles

Use a large form, a later structural intervention and a small active repair system to
establish age at several scales. Give each location a clear negative space and a
different silhouette. Keep the brightest lights associated with a plausible task or
event. Expose enough foreground separation for parallax and occlusion to be observable,
while preserving a readable route for the actor.

The surface finish should vary by material and history. Oxide follows world-metre
features, not stretched object coordinates. Pale deposits collect around damage and
leaks. Repeated fasteners belong to a particular retrofit, rather than covering every
surface with the same procedural decoration.

Retain the source artwork's detail. Quality scaling can reduce particle counts, light
budgets and optional map residency without replacing the entire environment with a
small blurry background. Evaluate the resulting composition at the intended display
size and during movement, including foreground edges and long dark gradients.

These locations, names and histories are original project fiction. Their internal
chronology remains provisional so the physical and habitat missions can establish
consistent interaction and simulation rules during convergence.
