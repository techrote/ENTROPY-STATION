# Zero-clamp translation-state boundary review

This is a targeted static review of rejected collision source
`79eff58b3f8337adaf69ca6e03e2aa29845264a7`, not a new native execution or
application qualification. Director decision D050 remains unchanged.

Artifact 16561154606 authenticates all 1,039 archived native source files.
Its rigid-body state, staged solver worker and pipeline substep files are
byte-identical to the actual compiled D021 sources. Independent application
of the qualified d52 CCD donor reproduces the compiled CCD solver exactly,
SHA256 `a350842c39aedc75513616b6ae329ea7b21cd91d1f2e97bdfdfa9cb14ed7e4c1`.
The retained original120 records have 114/114 positive checks, with four
gyro-disabled passes and the two intended negative failures.

## State transition

The solver writeback stores the integrated next pose as the translation cache's
`expected_pose`, alongside its retained COM and momentum. The internal CCD
clamp replaces `next_position`. Final-position publication then assigns that
clamped pose and recomputes the body's world COM before the next solver fill.

`native_translation_state` requires exact equality between `expected_pose`
and the current native pose, as well as matching velocity, mass and local COM.
When the clamp changes the published pose, the next fill reconstructs the
translation state from the held world COM and published linear velocity.
It does not reuse the fully integrated COM coordinate. If a native pose is
unchanged by the clamp, this predicate alone does not distinguish an internal
sub-ULP coordinate; no additional numerical claim is made for that case.

The d52 donor separately retains world spin through an internal changed-
orientation clamp. It does not retarget the translation cache, advance a held
body or redistribute orbital momentum.

## Progress and conservation remain distinct

The unchanged scheduler consumes a positive substep interval even when a body
receives an explicit zero-fraction motion clamp. The body can therefore keep
its incoming velocity while its pose is held. If the next contact update
continues to reuse an empty manifold, there is no resolving contact impulse,
and the same sequence can repeat across subsequent substeps and frames.
This mechanism is consistent with a contact-entry/progress loop; it does not
require an incoherent retained COM cache.

Repeated cache invalidation also discards sub-ULP retained linear-momentum
compensation, so original momentum checks remain necessary. That possible
numerical cost does not by itself explain prolonged stationary poses. A
translation-cache retarget or orbital residual adjustment would conceal the
held motion and is not warranted by this review. Collision's focused empty-
cache and contact-entry observations remain the next causal evidence.

The full older artifact reviewer stops because this later artifact omits the
separate `feature-audit/native-wrapper-feature-audit.json` member. No fresh
resolved-wrapper-feature audit is claimed here. The targeted source hashes,
donor reproduction and explicit scope are retained in
`evidence/momentum-completion-002/zero-clamp-state-boundary-review.json`.
This rejected geometry is separate from the frozen D047 wrapper qualification.
