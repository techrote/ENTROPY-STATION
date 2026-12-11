# ES-DESIGN-002 — Unified 2D gameplay contract

**Normative for production gameplay.** See [owner charter](../design/ES-DESIGN-002.md). Existing dual-domain demos and legacy schemas are research and migration inputs, not alternative production game designs.

## 1. Simulation and presentation separation

Use one authoritative Rapier2D body/constraint world per active physical sector (or coordinated planar islands) for all gameplay. Every active gameplay entity is in its local XY plane: translation x/y, orientation about z, linear velocity x/y, angular velocity about z. Gravity is a planar vector. Maintain stable world identities, SI quantities, fixed-step commands and completed-state snapshots. Existing provisional Canvas conversion is 64 px/m with y inversion, not a pixel engine or a requirement for art resolution. Profile and qualify any change. No material-cell world, terrain mask publication or pixel-derived collision generator.

The 3D renderer maps the planar state into presentation space. Live meshes, cameras, particles, volumetrics, shaders and visual-only secondary motion may occupy depth. Their transformations or decorative collisions must not decide gameplay contacts, traversal, damage, pressure seals or authoritative entity location. Gameplay-relevant debris and machinery have actual 2D physical representations even when rendered as 3D.

Cinematics may frame the same scene from other perspectives while normal player control is suspended; do not derive a movement axis or gameplay hit test from cinematic depth. Restore the side-on camera and valid input mapping before resuming. Profiles are configurable; preserve continuous subpixel tracking and avoid stepwise parallax.

## 2. Shared controllable actor family

Common identity, control routing and persistent state; distinct actor implementations and actuator allocation where appropriate. A command includes controlled entity ID, authority generation, tick/sequence, requested controls and assistance mode. A completed observation exposes physical pose, velocity, angular velocity, mass/inertia, actuator state, selected controls, damage, available power/propellant, attachments and representation metadata as applicable. Presentation consumes completed observations, not controller-owned synthetic positions.

Initial behavioural references (not a final roster):
- Arcadelander / PixelFlyers: assisted planar translation, thrust and attitude control. Use for spacecraft and compact interior drones, with physical scale and differentiated handling.
- Gyrocrate: rolling flywheel, stored spin, hop and counterspin/self-righting. Meaningful angular dynamics, contacts, energy accounting and recovery.
- Wheeled/tracked candidates: stunt buggy, trials bike, crawler and appropriate CyberSand successors. Real wheel/track interaction, traction, suspension, lean/torque as suitable. No requirement to mimic pixel terrain.
- Other physical actor types, including articulated or EVA-capable forms, when suitable. Do not make humanoid locomotion a prerequisite for exploration.

Shared operations include control acquisition/release, boarding/cargo/deployment, interaction reach, tether/grip, charging/repair, accepted actuator commands and recoverable disablement. Distinguish occupancy (mass and attachment) from control routing. Remote control versus onboard piloting and exact narrative semantics remain open; never invent a canonical player embodiment. Preserve identity, inventories and mass across mode changes; do not simultaneously drive two authorities for one controlled body. Keep selection and assistance accessible. Initial milestone demonstrates real interior drone/vehicle gameplay and a meaningful physical handoff/return without changing dimension.

## 3. Physical traversal and machinery

Use actual forces/torques, impulses, joints, shapes and contacts; avoid moving a visual avatar through a fixture while a separate physical entity owns position. For gameplay, use authored 2D collision and interaction geometry independent of artwork. Landing, docking, boarding, crane/lift motion, rotating structures, pressure gates, salvage and attachment must have corresponding physical and environmental consequences. Honor current actual clearance for the selected actor's shape (including compact forms), not one astronaut-only gate boolean. No hidden collision plane changes. No script teleport masquerading as flight, landing or doorway traversal.

Variable gravity can include direction, magnitude, zero-g, local rotating frames and powered machinery. Model machine power, failure and restoration through the habitat authority and translate accepted field state to planar forces. Record approximations and coordinate-frame transforms (including rotating/translating frames where used), energy/work and reactions as appropriate. No requirement to implement full gravitation or literal real-world artificial gravity; no duplicate habitat solver.

## 4. Continuity, persistence and authority

One ordered application loop: physics owns bodies, motion, constraints and accepted contact outcomes; habitat owns gas/pressure/thermal/power/coolant/radiation/structural state; gameplay owns progression, resources and paid transactions; world registry owns durable identity/topology; presentation is read-only except for command requests. Bridge commands with generation fences, actual receipts and rollback; no visual state flag is an environmental authority. Inventory transactions and body mass changes must reconcile exactly once.

Sector transitions remain 2D-to-2D. Use registered portals/local frames, preserve position/velocity where representable, rotation, attachments, cargo, control selection and persistent identity; reject invalid destination/clearance or record a physically modelled docking/capture impulse. Preserve completed authority across streaming and atomic saves. Connected districts may stream nearby parts while coupled graph state remains consistent. Between orbitals, actual travel remains planar. Existing `physics_domain=3d` schema enum and transfer helpers are legacy/historical compatibility, not permission for live production 3D bodies. Define an explicit migration or reject incompatible old saves rather than silently flattening off-plane momentum. New production states use 2d or none (dormant/nonphysical).

## 5. Backend and implementation boundaries

Rapier2D intended backend; authenticate actual runtime identity, pinned binaries, licences, relevant contact/constraint behaviour and both desktop exports. Never silently substitute built-in Godot gameplay physics and call it Rapier. Rapier3D can remain in isolated historical/visual research or for explicitly non-authoritative effects; simultaneous Rapier2D/3D loading and player/ship dimensional transfers are no longer acceptance gates. Do not import an unqualified 3D native correction solely because a previous mission selected it.

Use qualified Godot 4.7.2 reference and separately evaluate scoped 2D-compatible scheduling/native fixes. D047/005 retains known adverse cases and was not globally admitted. Its Godot 4.8 combination is not qualified by the isolated compatibility experiment. Keep alternate configurations separate and match tests against actual source and binaries. Focus on CyberSand-like handling, ordinary gameplay contact, stable scheduling, frame pacing and coherent interaction; hardware performance and owner feel remain distinct from automated checks.

## 6. Product checks

Prove in the actual application: planar body authority and no z-axis input; correct control response; flight/landing/docking and recoverable actor selection; at least one indoor drone and a distinct ground/rolling vehicle path or equivalent substantial vehicle interaction; accessible controls/assistance; gravity/machinery influence; physical clearance and visual registration; inventory/interaction/save consistency; return to craft and departure. Preserve diagnostics for frame time, tick rate and backend, without making laboratories the ordinary launch flow. Document unimplemented optional actors and unresolved defects honestly. The exact first demonstration roster and layout are implementation proposals, not new owner canon.
