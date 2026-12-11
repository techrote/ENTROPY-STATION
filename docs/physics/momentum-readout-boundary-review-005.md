# Momentum boundary review: exact readout replay

This is a causal diagnostic of the rejected D021 composition, not a new physical
qualification. The original full3737 gate and its `0.001 kg m²/s` angular bound
remain unchanged. D021 has two cutter failures on both Windows and Linux;
the capsule/state-joints-v1 control has one. No counterfactual below is selected.

The published read-only native observer at
`5fcbc1cf28ca7224746c38327f5a32ce497d1c16` preserves all original20 scenarios and
2640 snapshots. Its complete original records also equal the D021 CI records.
The new `probe_godot_momentum_readout_005.py` replays that same native state
through the pinned wrapper's scalar `Mat3::from_quat` operation order, repeated
scale extraction, and an actual Godot4.7.2 process. The Godot process performs
only transform/readout mathematics. It never simulates or changes physics.

For utility/cutter at60/120Hz, the reconstructed positions, velocities and spins
match every retained application sample as f32 bits. All retained quaternion
components also match: 56 each for utility60, utility120 and cutter60, and64
for cutter120. The final angular vector matches the actual original application
vector bit for bit in all four cases. The native/application tick offset is4,
with both bodies always compared at one simulation phase and world origin.

Detailed authenticated inputs, source hashes, engine identity, complete replay
samples and comparison results are under
`evidence/momentum-completion-002/godot-readout-replay/`.

## Counterfactual observations

All rows below reuse unchanged native trajectories. They are mathematical
counterfactuals, not rebuilt wrappers or application acceptance results.

| Publication calculation | cutter60 final H | cutter120 final H |
| --- | ---: | ---: |
| Current wrapper and repeated scale extraction | 0.00124637316912 | 0.00147118780296 |
| Native quaternion-times-axis columns, existing scale extraction | 0.000934156997 | 0.000733850989 |
| f64-normalized quaternion matrix, existing scale extraction | 0.000880261534 | 0.000773396343 |
| f64-normalized quaternion matrix, fixed authored unit scale | 0.001078527654 | 0.000761259114 |

The native-axis variant uses the same f32 column construction as retained native
inertia. It improves the original numerical score, but its independent maximum
rotation orthogonality error and accumulated scale drift are worse than the
current wrapper for the cutter cases. That does **not** establish a valid
physical correction. Selecting it solely for its score would confuse an oracle
sensitivity with improved rigid-body representation.

The normalized f64 reference is independently more orthogonal, and preserving
authored unit scale removes accumulated scale error. That more rigid reference
still fails cutter60. Therefore neither a quaternion normalization claim nor a
small private momentum residual closes the original application failure.

## Remaining engineering question

The wrapper recomputes scale from the previous published basis every update.
The native retained-inertia construction also forms basis columns in f32 before
widening to f64. These are concrete general representation boundaries worth
reviewing, independently of the failed score. Any source correction must preserve
authored nonuniform/mirrored scale, a physically rigid orientation, authored-state
and serialization lifecycles, and the deliberate gyro-disabled control. It must
then pass the original actual148 support, native120 and full3737 populations.

No original fixture, tolerance, trajectory or native physics source changed in
this checkpoint. A stable supplemental calculation can explain the failure;
it cannot relabel the original gate as passing.
