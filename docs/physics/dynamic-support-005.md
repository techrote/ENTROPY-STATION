# Reciprocal dynamic support candidate — ES-PHYSICAL-005

**Experimental / Draft / HOLD.** This application correction is optional. The
selected Godot 4.7.2 / stock Rapier 0.36.1 configuration remains the default.
`--es-reciprocal-support` enables the candidate on both astronaut adapters. The
exported `reciprocal_dynamic_support` property also permits explicit scene-level
selection. It does not change the mission 004 dependency pins.

## Correction and authority

The selected implementation applies the astronaut's force inside its native
integration callback and publishes the support's reaction through the support
Node. These are different publication paths. Its reaction force also lacks the
complete moment associated with the offset between the two centres of mass.
Equal and opposite central forces alone do not conserve angular momentum when
the two bodies have different centres of mass.

The candidate prepares a bounded support command in the existing controller,
then publishes both bodies' internal forces in one Node pre-solve phase. For
astronaut force `F`, suit torque `T`, and current centre displacement `r = c_a -
c_b`, the support receives `-F` and `-T - r × F`. The jump impulse uses the same
paired wrench identity. This is equivalent to action and reaction at a common
application point with the requested suit couple. External gravity and suit
propulsion remain separate forces. No state, position, or velocity repair is
performed after native integration.

The shared actuator reads native centre-of-mass state for both bodies in the
publication phase. It consumes each command at most once. Weak references,
generation values, active authority, collision filters, frozen state, boots
release, body retirement and a one-tick command lifetime fence publication.
An accepted state import or reconfiguration clears queued commands. Boarding
and authority suspension clear them through the existing participation path.
Static and kinematic support continue through the selected controller path.

## Numerical outcome on the unchanged stock native backend

The original six-check `actors_support_momentum.gd` fixture and its requirements
were not edited. It uses an astronaut and a finite 1,000 kg support at a declared
500 m reference origin, zero gravity, real contact, and two seconds of walking.

| Original measurement | Selected 2D | Candidate 2D | Selected 3D | Candidate 3D | Original requirement |
|---|---:|---:|---:|---:|---|
| Pair linear momentum, kg·m/s | 23.316565 | 0.000460 | 23.327988 | 0.000427 | Both below 0.05 |
| Pair angular momentum, kg·m²/s | 384.104644 | 9.871448 | 374.841492 | 9.889496 | Each below 2.0 |

The candidate closes the original linear-momentum gate and reduces the angular
error substantially. **Both angular gates still fail.** The original fixture
therefore changes from three failures to two among six checks. It is not a
qualified dynamic magnetic support solution. The independently retained
148-check prior support experiments still contain their 18 original failures.

The new `support_exchange_005.gd` fixture tests the narrower actuator boundary
using real Rapier bodies. Immediate jump-impulse and paired torque changes close
the pair momentum ledger about zero and 500 m origins. A force-only control
advances the native pipeline and verifies that both bodies respond. Maximum
angular residual for those controls is 0.0000124 kg·m²/s; all linear residuals
are zero at the sampled precision. Rejected lifecycle commands apply neither
half of a wrench. These **102 checks pass**. Their scope explicitly excludes
later contact-solver conservation.

## Application qualification

With the option enabled, all **1,633 existing core checks** pass on simultaneous
Rapier2D and Rapier3D under Godot 4.7.2 on Linux. This includes spacecraft,
docking, towing, cargo, repeated boarding, physical domain transfers, the
complete expedition and all expedition variants. The separate actor soak
passes **21 checks**. Existing requirements were retained.

Execution was headless with explicit `--fixed-fps 60`; it establishes functional
and numerical fixture results, not hardware frame pacing or owner acceptance.
Source file hashes, exact engine hash, suite counts, raw selected/candidate
support logs, retained prior failures and new actuator output are in
[`evidence/support-005/qualification.json`](evidence/support-005/qualification.json).
Final delivery commit and platform qualification belong to the parent mission
index. Windows and corrected-native integration require their own receipts.

## Reproduction and integration

Stage this source using the existing physical dependency installer. With the
staged Godot 4.7.2 executable, run:

```text
godot --headless --fixed-fps 60 --path <stage> --script res://tests/physical/actors_support_momentum.gd
godot --headless --fixed-fps 60 --path <stage> --script res://tests/physical/actors_support_momentum.gd -- --es-reciprocal-support
godot --headless --fixed-fps 60 --path <stage> --script res://tests/physical/support_exchange_005.gd
```

The first two commands intentionally return nonzero while their retained
physical gates fail. Do not reinterpret a research workflow that retains those
results as physical qualification. The same option can be passed to the
existing exported evaluator without changing scene structure or actor transfer
contracts. Keep it explicit until application support, native contact, and
coupled angular dynamics are qualified together.
