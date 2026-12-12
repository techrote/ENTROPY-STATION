# ES-007 ordinary default-control approach

**10/10 checks PASS in the actual ordinary application, using Assisted body-axis
flight throughout.** `default-approach-007.json` records the complete receipt,
command/trajectory samples and exact stable runtime source hashes. The test
never enables Vector assistance, writes a body transform or velocity, bypasses
contact, or supplies an in-game objective movement controller.

The ordinary scene starts with the real spacecraft and its physically attached
drone. A bounded turn command rotates the craft; tilted main thrust then moves
it along its actual heading. Normal strong brake and upright recovery settle it.
The test pilot projects requested acceleration onto the existing body axes and
submits ordinary throttle/lateral commands to approach the berth. Reverse thrust
then descends until native skid contact supports the craft, followed by normal
berth-clamp interaction.

| Measured behavior | Result |
|---|---|
| Initial 0.4 s turn command | 0.435 rad rotation; 1.483 rad/s angular speed |
| Subsequent 0.6 s tilted main thrust | 1.214 m right, 1.881 m up; 7.458 m/s |
| Brake and upright recovery | 0.000117 m/s, −0.000729 rad residual angle |
| Body-axis approach waypoint | 0.127 m residual range; 0.225 m/s before braking |
| Physical descent | Four skid contacts at y=1689.409 px; 0.504 m/s on first support |
| Final real clamp capture | Accepted at 0.01835 m/s; no explicit capture impulse |
| Entire approach sequence | 1,245 admitted commands; 20.75 simulated seconds |
| Peak attitude and speed | 0.623 rad; 7.458 m/s |
| Spacecraft battery use | 66.79 kJ of its 24 MJ nominal store |

An early airborne capture attempt is rejected by the normal berth bounds;
landing and settling are required before the successful capture. The separate
native physical campaign additionally tests contact rejection inside capture
range. The spacecraft and stowed drone stay in one real physical assembly
throughout this approach.

This focused run complements the full district route, whose flight segments
explicitly use the selectable Vector aid. It establishes that the default
body-axis model can perform an ordinary approach and landing with the same
physical authority. It is an automated feedback-pilot test, not a manual owner
play session or a claim that control feel is finally accepted.

## Reproduction

```bash
godot --headless --fixed-fps 60 --path . \
  --script res://tests/reclamation/default_approach_007.gd \
  -- /absolute/path/default-approach.json
```

The reference execution uses Godot 4.7.2 and native Rapier2D 0.36.1, one worker,
60 Hz physics. Accelerated native headless execution supplies no rendered FPS
or Windows hardware claim.
