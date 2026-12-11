# ES-DESIGN-001 — Owner decisions and creative charter

> **Historical original questionnaire.** [ES-DESIGN-002](ES-DESIGN-002.md), the owner correction of 11 December 2026, supersedes every conflicting choice or interpretation below. In particular, #6/#12 do not authorise 3D gameplay, #13 does not mandate a humanoid explorer, and the former foundation plan does not define current acceptance. The original 30 selections are retained verbatim as historical evidence; compatible requirements remain in effect.

Owner questionnaire, 10 December 2026. All 30 choices are normative intent; implementation remains incremental.

## Premise
Orbitals being investigated are essentially pre-history from the player/protagonist's point of view. Vast archaeological megastructures and surrounding vessels embody successive lost technological epochs. Survivors, robots and mysterious hostile entities inhabit or explore them. Open exploration, environmental storytelling and discoveries rather than mandatory linear missions. The contemporary salvager uses imperfect knowledge to recover, repair and survive ancient systems.

Literary influences: Alastair Reynolds, Revenger (2016), Shadow Captain (2019), Bone Silence (2020), and Revelation Space's cybergrunge atmosphere. Use deep-time archaeology, layered technological decay and alien-seeming infrastructure; original universe, not a recreation of protected lore. No assumption of exact epoch duration, origin, names or plot without owner approval.

## Questionnaire decisions
| # | Choice | Requirement |
|---|---|---|
|1|E|ENTROPY STATION|
|2|E|Decaying retrofuturist industrial, biomechanical horror and mysterious alien megastructure atmosphere|
|3|D|Colossal megastructure with surrounding vessels|
|4|C|Open exploration, environmental storytelling and discoveries|
|5|D|Survivors, robots and mysterious hostile entities|
|6|D|Different camera projections by location|
|7|D|Hybrid AI-generated and Blender-rendered environments|
|8|D|Hybrid actor/spacecraft rendering by type|
|9|C|Depth, normal and emissive maps for dynamic relighting|
|10|D|Adaptive environment layer count|
|11|C|Particles, smoke, steam, volumetrics, dynamic light, debris, holograms, arcs and atmospheric distortion|
|12|C|Separate 2D and 3D physical systems|
|13|C|Physical walking/climbing/jumping, EVA thrusters, magnetic boots, tethers and free rotation|
|14|D|Different flight models for different spacecraft|
|15|D|Atmosphere, pressure, oxygen, temperature, power, thermal transfer, fire, structural damage, fluid networks, mechanics and radiation|
|16|C|Modular failure, breaches and physical debris|
|17|D|Modular procedural construction and authored landmarks|
|18|C|Seamless districts, spacecraft travel between structures|
|19|D|Configurable survival complexity and difficulty|
|20|D|Physical projectile/melee combat, spacecraft combat and automated defences|
|21|D|Discovery, equipment, salvage, crafting, repair, safe habitats and spacecraft acquisition/upgrades|
|22|D|Repair, modular base building, machinery installation and spacecraft design/assembly|
|23|D|Stable production baseline; isolated upstream experiments|
|24|C|Selective mature CyberSand extraction, redesign coupled systems|
|25|D|Godot editor with custom layer import, later dedicated station/network tools|
|26|D|Scalable high-fidelity presets targeting 60–120 FPS|
|27|B|Windows and Linux desktop|
|28|A|Public GitHub repository|
|29|D|Parallel foundation missions converging on polished vertical slice|
|30|C|Three coordinated Astra+3 foundation missions|

Explicit exclusion: no pixel engine. Preserve continuous subpixel motion; avoid visual stepping. Hardware rendering is the priority.

## Gameplay loop
Survey -> approach -> board -> explore -> diagnose and restore -> recover resources/knowledge -> return, upgrade or establish a foothold. Knowledge and physical access, not arbitrary XP gates, unlock new expeditions. Ships are physical, enterable, repairable and towable; mass and thruster layout influence handling.

## Provisional vertical slice: The Sepulchral Anchorage
A small salvage shuttle approaches a ruined ancient anchorage, surveys/docks or EVAs, boards a damaged maintenance entrance, traverses variable-pressure and zero-gravity sections, restores electrical and atmosphere systems, discovers an ancient installation, encounters consequences, recovers a useful item and returns or establishes a persistent foothold. Provisional name and narrative beats, not final lore.

Authoring priority: exceptional layered environments, not a generic procedural greybox. First milestones must demonstrate authentic gameplay and art together.
