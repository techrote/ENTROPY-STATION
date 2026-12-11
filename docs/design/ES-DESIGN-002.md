# ES-DESIGN-002 — Corrected owner design charter

**Status: authoritative owner design direction, 11 December 2026.** This document records the corrective questionnaire and clarifications. It supersedes incompatible design choices, architecture, prompts, and acceptance criteria in ES-DESIGN-001, ES-FOUNDATION-000, and missions 001–006. It is not implementation, qualification, release or merge approval.

## 1. Identity and non-negotiable product requirements

ENTROPY STATION is **one side-on 2D physical space-survival and archaeological exploration game**, using the behaviour of CyberSand's flyers and physical actors as the reference, with high-fidelity pre-rendered transparent environmental layers augmented by live 3D graphics and FX. It is not a pixel simulation game, a free-axis 3D flight game, a conventional 3D station explorer, or several separate games joined by a menu.

Investigated orbitals are effectively prehistory from the protagonist's point of view. Preserve the deep-time archaeology, original fictional universe, industrial cybergrunge, mysterious ancient infrastructure and broad literary inspirations recorded in [ES-DESIGN-001](ES-DESIGN-001.md). The player may operate spacecraft, drones and terrestrial vehicles within the same coherent world. Interior exploration must not presume a mandatory human-shaped walking avatar.

Authoritative gameplay movement, collisions, joints, forces, projectiles, attachment, interactions, vehicles, spacecraft and traversal occupy a two-dimensional local plane. Rendering may use depth, fully 3D models, visual simulations, lighting and occasional noninteractive cinematic perspective changes; none introduces a third navigable gameplay axis. Rapier2D is the intended physical authority; Rapier3D is not a production gameplay requirement. See [2D gameplay](../architecture/2D-GAMEPLAY.md).

## 2. Corrective questionnaire — all 12 owner selections

| # | Selection | Owner decision |
|---|---|---|
| 1 | C | Side-on gameplay with occasional cinematic perspective changes outside player control |
| 2 | D | Fully configurable camera profiles |
| 3 | D | Hybrid pre-rendered and live models selected individually for each asset |
| 4 | C | Arcadelander-style default, with differentiated vessel handling and selectable assistance |
| 5 | D | Multiple selectable physical actor types |
| 6 | C | Fly, land, disembark and explore in the same continuous physical environment where practical, with connected sector transitions for larger structures |
| 7 | C | Locally variable gravity including differently oriented floors and rotating habitats, plus physically modelled artificial gravity machinery and gravity failures |
| 8 | C | Seamlessly connected multiscale districts with expansive flight regions and intimate interiors |
| 9 | C | Hybrid: select suitable existing concepts, establish geometry, then refine or regenerate artwork around it |
| 10 | C | Authored doors, switches and machinery; modular structural damage, breaches and physical debris; physically consequential movable platforms, cranes, lifts, rotating structures and construction |
| 11 | D | Large connected 2D districts with seamless streaming where practical, and multiple independent orbitals connected through playable 2D spacecraft travel |
| 12 | C | One exceptionally polished environment containing flight, landing, interior exploration and machinery interaction first; expand into the four owner-approved concept families once core gameplay and perspective are proven |

Additional owner direction (verbatim): “I'm thinking the flying/actor mechanics could serve for both spacecraft, as well as make up a significant proportion or all of inside exploration through "drones" e.g. arcaderlander and "vehicles" e.g. gyrocrate and the wheeled ones.”

The donor identifier is spelled `arcadelander` in CyberSand's actual catalogue. Preserve the substance of this direction: the same physical-control architecture can serve orbital spacecraft, compact flying drones, rolling/flywheel actors and wheeled explorers. These are primary playable actor families, not merely decorative assets or tools attached to an astronaut.

## 3. Playable identity and control families

- **Spacecraft and drones:** Arcadelander-style planar flight is the default behavioural starting point. Distinct sizes, mass, inertia, thrust geometry, power, assistance and gravity response make an exterior craft and an indoor drone feel appropriately different without changing the basic physical model.
- **Ground/rolling vehicles:** Gyrocrate-like rolling, stored spin, hopping and self-righting; wheeled platforms such as stunt buggy and trials bike families, with genuine wheel contacts, suspension/traction and torque where applicable.
- **Other selectable physical actors:** articulated and EVA-capable character forms remain available design candidates; walking/climbing/magnetic boots/tethers are not compulsory for interior exploration. Choose forms that suit a route and the intended control feel.
- Use one stable player/session identity and shared control/interaction contracts across selected controllable entities. Switching actor or vehicle changes the controlled body, not the universe, physics dimension, inventory authority or progression system. Avoid duplicate bodies, arbitrary teleports and invisible mode-specific shortcuts.
- Interior navigation by drones/vehicles may account for a significant proportion **or all** of ordinary indoor exploration. The human/drone narrative relationship, remote possession versus local piloting, exact launch/recovery arrangements, final roster and proportion of walking remain open. Do not lock these without further owner direction; the first playable slice must make drone/vehicle exploration real, not a future promise.

See [behavioural donor intake](../research/cybersand-donors.md). Donor reuse requires exact-source review, ownership and third-party licence checks. Independent reimplementation remains valid when code extraction is unsuitable.

## 4. Visual and world requirements

The gameplay view is side-on, with configurable camera profiles (smooth continuous tracking/zoom, appropriate lookahead, optional rotation or gravity-aligned framing only where it preserves side-on readability). Perspective changes outside player control may be cinematic; return to a correctly registered gameplay view before resuming control. The camera must never become the physical authority or permit z-axis traversal.

Retain the pre-rendered alpha-layer architecture, adaptive layer counts, continuous subpixel parallax, calibrated auxiliary channels, foreground occlusion and spatial live 3D augmentation. Select live/pre-rendered actors, spacecraft, machinery and effects per asset. Preserve high graphical quality and real hardware frame pacing. No fully 3D replacement of the layered world.

Use the [environment admission contract](../architecture/ENVIRONMENT-ADMISSION.md) and the eight exact owner references. Art quality is distinct from suitability for side-on level geometry. A composite, a cinematic frame or a beautiful prototype is not automatically a level. Select the concept, define traversable 2D geometry and actor envelopes, then reauthor/register the layers and machinery around that geometry.

World structure: connected planar sectors and multiscale districts, with large flyable spaces, smaller interiors, variable gravity and playable planar spacecraft travel between distinct orbitals. Streaming must preserve physical continuity, state and identity. A sector connection may use an explicit registered local-plane transition; it is not a different game mode or a dimensional transfer.

## 5. Original decisions retained and overridden

ES-DESIGN-001's original 30 responses remain historical owner input. The creative setting, scale, open exploration, survivors/robots/hostile entities, original IP, artwork and auxiliary channels, environmental physics, structural failure, procedural-plus-authored world, difficulty controls, physical combat, progression, salvage, crafting, construction, stable-engine policy, selective donor strategy, authoring tools, quality scaling, Windows/Linux targets and public repository remain in effect where compatible.

Explicit precedence:
- Original #6 (camera projections): replaced by corrective #1–2. Occasional cinematic changes only; gameplay side-on.
- Original #12 (separate 2D/3D systems): superseded as a gameplay architecture by a single planar physical authority. Separate visual 3D simulation may exist but is non-authoritative for gameplay.
- Original #13 (character locomotion): retained as optional actor capability, not a mandatory astronaut-first loop; corrective #5 and additional drone/vehicle direction govern.
- Original #14 (flight): differentiated vessel handling retained; all flight planar, Arcadelander-style default with selectable assistance.
- Original #17–18 and #22: procedural/landmark, continuous world and construction remain; apply corrected geometry, actor and sector rules.
- Original #29–30: parallel foundation history preserved, but one coherent game and corrected milestone take precedence over independently impressive demonstrations.

## 6. First acceptance milestone and next work

[ES-007 reclamation brief](../development/ES-007-RECLAMATION.md) is the active engineering direction. First qualify **one** polished side-on district, with authentic flight, physical landing/docking or securing, selectable indoor drone/vehicle operation, physical traversal, machinery/habitat interaction, persistence and return/departure. The exact first location and roster are proposed by implementation review using the owner-approved references; no order is canon. Prove the core controls and perspective before expanding into the other three references.

Retain 001–006 as research/donor history and exact qualified scope; prior successful test counts do not prove design compliance. Do not blindly merge, force all environments into production, or spend another main product allocation on free-axis 3D gameplay or theoretical backend closure. No production gameplay release or merge is approved by this document.

Retain Godot 4.7.2 as the known reference pending appropriate requalification; newer Godot/Rapier combinations remain isolated until their actual cumulative planar application qualifies. Target sustained 60 FPS at 1080p with scaling toward 120, on the owner's intended Windows 11 / Ryzen 5 5600X / TITAN RTX machine; Linux desktop support retained. Distinguish actual hardware acceptance from CI and software rendering.
