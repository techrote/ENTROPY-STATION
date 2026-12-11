# Support-exchange angular residual investigation

## Fresh evidence

The hosted Windows Godot 4.7.2 job [149664304675](https://github.com/techrote/ENTROPY-STATION/actions/runs/48690481221/job/149664304675) ran source `e220a32bdd629068b21b567449641789727bb921`, tree `174caa55055103e2f71a5302edb93b8a06f7a380`, with both actual Rapier backends. Actors passed 155/155, the focused laboratory passed 15/15, and the long-duration suite passed 21/21. Full extended result rows and core summary counts are retained in `docs/physics/evidence/actors-e220-windows472.json`.

The selected support controller still fails the dedicated free-platform test: total linear-momentum residuals were 23.3166 and 23.3280 N·s; angular residuals were 384.105 and 374.841 kg·m²/s in 2D and 3D respectively.

The isolated common-phase exchange reduced the maximum measured linear residual to 0.000519 N·s across both creation orders. It did **not** qualify angular closure. Loaded angular residuals were approximately 9.87–9.91 kg·m²/s and remained approximately 9.79–9.89 after six no-force ticks. Four of 18 assertions failed. The 2 kg·m²/s limit is unchanged. The experiment remains unselected.

## Next diagnostic measurements

The isolated experiment now records, without changing force or torque formulas:

- Node versus read-only physics-server body origins at the paired-force publication phase.
- Declared versus actual inverse-inertia-derived mass properties.
- Both actual centre-of-mass offsets.
- Predicted angular impulse from any mismatch between the chosen lever arms and the actual pre-solve force application origins.
- Sparse paired momentum traces at the publication phase.
- Independently measured direct-server momentum at the loaded and flushed observations, alongside the unchanged Node-property assertions.

The 3D momentum calculation already uses the rotated body inertia tensor, not componentwise world inertia. The matching 2D residual means a 3D gyroscopic issue alone cannot explain the observations. Position/velocity publication phase, force application lever arms, actual mass properties and backend integration remain hypotheses until these new measurements execute. Reading another body's direct state is diagnostic only; it is never mutated.

## Qualification boundary

No fresh run is claimed for this telemetry checkpoint. It does not select a controller, change momentum tolerances, replace the retained baseline adverse test, or infer owner-hardware performance from the hosted headless loop.
