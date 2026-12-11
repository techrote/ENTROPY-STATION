# Sibling compatibility review — ES-LAYERED-VISUAL-002

**Experimental / Draft / HOLD.** This is a presentation contract review. It imports
no physical or habitat implementation into the selected game branch.

## Actual qualified habitat boundary

The isolated [sibling runtime qualification](../fx/SIBLING_RUNTIME_QUALIFICATION.md)
executes two pinned habitat dependencies from
`12ad0396b05654d37366b87aebfe781201632dbc`. It exercises actual nested pressure
envelopes, machine power changes, tick/sequence/generation fences and retired visual
regions. The parent rechecked Habitat PR3 and found the same head at final intake.
This qualifies the inspected data boundary; it does not combine the habitat and
physical backends or advance a shared gameplay clock.

## Physical source recheck

Physical PR1 advanced from the adapter's observed source
`beb3691f7379983e181f2507b9ba377179baeffd` to
`a93d8aa87a9941dba20f68c15c483c2a569a5f19` during this mission. The parent fetched
the later source and compared the complete `snapshot()` function in
`gameplay/spacecraft/spacecraft_body_3d.gd`: its text is byte-identical to the
earlier observed function. The later file's Git blob is
`5e9cc3b20011ddcf10ba291c4159ebc47c2de827`.

That function still publishes sector-metre position, **hull-basis** quaternion,
entity/sector/generation/domain identifiers and `model.last_result` under
`thrusters`. The later
[`spacecraft_model.gd`](https://github.com/techrote/ENTROPY-STATION/blob/a93d8aa87a9941dba20f68c15c483c2a569a5f19/gameplay/spacecraft/spacecraft_model.gd)
still emits actuations with `id`, `force_n`, `position_m` and `fraction`.
The physical mission's later mass publication, command validation and allocation
cache changes do not change that inspected snapshot shape.

This is source-level compatibility evidence. The visual mission does not claim
that its rendered tug probe executed the physical solver at that later revision.
The adapter's observed-source constant remains pinned to its qualified intake.

## Explicit integration responsibilities

The exhibition's astronaut and SILT-9 routes are labelled visual fixtures.
A coordinator supplies completed tick and sequence values, binds the exterior's
real sector and expected vessel identity, and maps the tug's two visual exhaust
slots to two actual source actuator IDs. No `thruster:N` index is guessed.
A valid external sample can relinquish the fixture; invalid or stale input cannot.

External hull poses are already in sector space and receive no second art-space
transform. Persistent principal-axis save records require an explicit conversion
before they can be used as hull-basis presentation snapshots. The visual presenter
interpolates once to a completed sample and then holds it; it does not predict or
apply body motion.

The original SILT-9 mesh is a presentation exemplar. Its geometry is not asserted
to match every physical vessel definition. Authored compartment coordinates,
environment anchors, visual proxy geometry and artwork calibration likewise need
an explicit integration mapping before physical contact or compartment authority
can be claimed.

The shared baseline engine remains the authenticated Godot4.7.2. This mission
does not change the physical mission's engine/backend selection, either sibling
branch, or mainline.
