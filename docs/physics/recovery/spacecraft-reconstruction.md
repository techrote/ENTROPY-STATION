# Spacecraft recovery after executor outage

Status: experimental, draft, HOLD. The executor and its RAM-backed worktrees
became unavailable before local source and evidence checkpoints were published.
This recovery starts from authenticated remote commit
f740669cbaf5379455482f5b552d3c1570e86ab4 and reconstructs the later spacecraft
crew, persistence and assembly behavior from surviving source and review notes.

## Source identity and evidence boundary

This is newly reconstructed source. It is not byte-identical to the unavailable
local c53a9f0707c78ce26f7221cb3bd15bf12c1bfc1d or
876961cabb8bb5629175efcf31e5ded1ac26852a checkpoints. The historical Linux
spacecraft/crew/state/assembly counts were 86/51/38/17, all passing before the
outage, and the integrity fixture had 17 passing tests. Those historical outcomes
do not qualify this recovery. New CI must import and execute this exact tree on
both engines and platforms before any recovered feature is called qualified.

## Recovered contracts

- Both body adapters add an occupant's measured mass and body-local inertia to
  the spacecraft instead of removing the frozen astronaut's mass from dynamics.
- Boarding capture and departure preserve linear and angular momentum, recording
  supplied/lost kinetic energy and the active station-constraint context.
- A read-only departure preview exposes position, linear velocity, orientation
  and angular velocity before either occupancy owner commits. Same-fixed-frame
  rollback restores mass, controls, pose and both velocities if an exit fails.
- Persistent adapter payloads contain JSON values only. Import validates a fresh
  candidate model before mutation, including component IDs, module tensors,
  crew consistency, energy, command cursors and transaction identities.
- Canonical entity records use physical principal axes in 3D and canonical XY
  in 2D. Typed renderer telemetry remains available separately via snapshot().
- Occupied, constrained or off-axis assembled vessels refuse cross-domain
  transfer. Equipment and inventory references remain coordinator-owned.
- Construction accepts only approved generation-matching receipts. It rejects
  crew modules, repeated transaction/module IDs and changes in constraints
  between staging and commit. Incoming custom inertia participates in the
  angular-momentum merge. Persistence import cancels uncommitted construction.
- Existing docking joints are recreated when the ship's principal frame changes.
  The retained failed approach of clearing a joint's node path is not used.
- Body control timing and force-integral accounting happen at actual physics
  callbacks. Hosted observations do not establish owner-hardware performance.

## Assembly authority boundary

The adapter applies the physical consequences of an already-approved construction
receipt. Mission 003 retains inventory, progression, resources and transaction
authorization. An approved flag in an untrusted external message is not an
authorization service. The gameplay integration must call this API only after
its transaction authority has approved the operation.

## Remaining qualification

Re-run crew capture/separation, canonical persistence, custom-inertia assembly,
constraint races and the cumulative five-vessel route. Preserve adverse collision
results separately: both-enabled CCD has an authenticated native Rapier bullet
pair exclusion, and general high-speed opposing-body contacts remain HOLD.

Root owns an additional narrow authenticated texture-import metadata ledger in
the stage verifier. Do not overwrite that newer root verifier while integrating
this spacecraft-only checkpoint.
