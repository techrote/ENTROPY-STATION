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

## Exact component accounting

`account_momentum_boundary_005.py` now decomposes the four unchanged final
states into signed vector contributions. An actual Godot4.7.2 math-only process
again reproduces all four original application H vectors bit for bit. The
retained native spin, compensated COM and momentum are read from the previously
qualified observation-only replay. The two bodies use the same final phase and
world origin throughout.

| Calculation on unchanged cutter state | 60Hz H norm | 120Hz H norm |
| --- | ---: | ---: |
| Private retained spin plus compensated orbital H | 0.000179937937 | 0.000287577428 |
| Original native physical oracle: public state, native f32 axes, f64 sum | 0.000305379270 | 0.000440002868 |
| Supplemental rigid unit-quaternion frame, actual native mass/inertia | 0.000667864310 | 0.001319621912 |
| Unit frame from the actual published Godot quaternion | 0.000521665369 | 0.001296771829 |
| Actual Godot Basis columns with native parameters, f64 arithmetic | 0.000531710957 | 0.001233742514 |
| Same Basis with original requested parameters, f64 arithmetic | 0.000531842753 | 0.001233742346 |
| **Original actual Godot f32 gate** | **0.001246373169** | **0.001471187803** |

These scalar norms are not additive. The complete receipt retains each H vector,
each signed difference and a closed vector-accounting identity. At these final
samples, publishing linear momentum contributes zero vector difference; COM
publication contributes about1.38e-6 at60Hz and1.85e-10 at120Hz. Requested versus
actual native mass/inertia contributes about7.86e-7 and1.98e-10, respectively.
Those small contributions do not explain either failure.

At60Hz, the original f32 expression adds a vector difference of norm0.000717509
to the same requested-parameter/Basis calculation performed in f64, taking its
result across the bound. At120Hz, the independent rigid unit-frame calculation
is already above the bound before Godot publication or the final f32 sum. Thus
the120Hz failure cannot be dismissed as display rounding. Changing how the
oracle adds its terms would also not be an acceptable correction at60Hz.

The separate unit-frame and coherent-inverse native experiments were rejected
because each introduces an original gyro-enabled control failure. Their
supplemental physical improvements do not override those adverse results. The
accepted native CCD spin-transport donor fixes a different internal pose-clamp
discontinuity and leaves the entire D021 original20/2640 raw log unchanged.

Full accounting evidence and exact tool/engine/input identities are in
`evidence/momentum-completion-002/exact-boundary-accounting/`. No native source,
trajectory, original fixture or acceptance threshold changed during this review.
