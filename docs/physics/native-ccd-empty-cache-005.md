# Internal CCD empty-cache donor A

Status: **rejected for delivery by D057 after actual native qualification**. The
donor compiles and preserves the original momentum population, but worsens one
retained frame case. No wrapper build, application acceptance or selected-backend
change is authorized. Source preparation below remains historical evidence.

The authenticated D051 observer separates two faults. Wren yaw45 at240Hz repeatedly
holds motion at a zero CCD fraction while reusing a one-manifold, zero-point cache.
The cache was stored just outside the20mm prediction shell, then reused after
19.738197mm drift. The focused run records237 stalled ticks and1909 zero clamps
per body, consuming0.99356s of1s without a response. The broader population's239
stalled-tick result is a different measurement. Wren yaw15 at60Hz instead has
populated active contacts and loses future-hit admission on query exhaustion;
donor A does not claim to correct that separate fault.

`tools/physical/native_ccd_empty_cache_005.py` exports
`apply_ccd_empty_cache_invalidation(crate_root, reports=None)`. Apply it after the
exact authenticated d52 spin-transport helper. It accepts only the pinned D047 or
rejected79 CCD source and common pinned pipeline/accessor source. All2D files are
unchanged. Reports retain original and modified source, patches and exact hashes.

The CCD solver records generation-bearing dynamic-body handles only when an
internal fraction below1 changes the unconstrained predicted next pose. This
includes a zero-fraction clamp that leaves the current pose unchanged. The list is
cleared every solve, omitted from serialization and consumed immediately by the
owning pipeline after the existing worker/BVH join and completed CCD queries.
Before pose advancement and the next ordinary detection, the narrow phase visits
only incident cached pairs. It clears only `recycle_state`, and only when there are
no active solver contacts and both current raw and solver manifolds contain zero
geometric points. Active and inactive-populated contacts keep their caches.

The public CCD API, body state, retained momentum, queries, fractions, solver
budget, contact points, workspaces, warm starts, thresholds and fixtures remain
unchanged. No pair residual or orbital adjustment is introduced. Contact creation
is left to the normal narrow-phase update. The existing full-step advancement
visits active bodies even when a zero-fraction clamp holds their current pose.

Source preparation is retained under
`docs/physics/evidence/momentum-completion-002/ccd-empty-cache-source/`.
The helper imports and prepares both pinned predecessors successfully. Native
compilation has not run; the attempted Rust formatter check was unavailable in
the pinned toolchain, and that diagnostic is retained. The actual2D source
inventory is byte-identical before/after the explicit no-op. Next gates are A-only D047 native populations, the rejected79
freeze control with A, original momentum controls, per-case depth/time/contact
progress and lifecycle preservation. B admission changes remain separately
selectable. Actual Windows/Linux wrapper qualification follows only after native
acceptance; the retained D047 cutter failures and global HOLD remain unchanged.

## Native qualification and rejection

Frozen campaign `d0421a51afb7d7bedddfdbc183b3591332073d36`, Actions run
`48871406396`, supplies two independently authenticated A artifacts. Both contain
all 1,039 actual native source identities, exactly the three reviewed donor file
changes, retained executable bytes, immutable original momentum source, the
explicit unique momentum target and matched resolved feature union. Both retain
114 positive momentum checks plus four passing and two expected failing
gyro-disabled checks. Their entire original120 raw logs equal their respective
predecessors. These are native results; no new Godot wrapper was built.

| Matched case | Predecessor | A result | Decision |
| --- | ---: | ---: | --- |
| D047 Wren yaw45/240 depth | 71.4103 mm | 2.38280 mm | Improved |
| D047 same case peak H error | 0.0114165 | 0.00752745 | Improved, still adverse at the original 0.001 scale |
| D047 frame2 Wren yaw15/240 depth | 70.2868 mm | 82.8373 mm | Regressed; reject |
| D047 same frame peak H error | 0.00827712 | 0.01317425 | Regressed; reject |
| Rejected79 Wren yaw45/240 held ticks | 237 | 0 | Causal freeze correction only |
| Rejected79 same case peak H error | 0 | 0.271137 | Restored contact is not conservation closure |
| Rejected79 frame2 peak H error | 0 | 10.20173 | Material adverse evidence retained |

H error units are kg m²/s. Both changed cases in each comparison finish the reported
one-second nominal schedule with strictly increasing elapsed samples and zero measured
linear momentum error. Each comparison changes only two of 750 complete records;
all 375 masked controls preserve entire records. Both natural D047
inactive-but-populated controls (Wren parallel60 at tick16 and parallel120 at
tick32) preserve their complete records and same-phase contact/body states. No
inactive populated manifold is reclassified as empty.

The D047 advanced aggregate improves from 44 to 43 failed checks, while the frame
aggregate remains at 57; these totals hide the named depth and angular regression.
The original thresholds and adverse results remain authoritative. Rejected79+A
is a diagnostic control, never the delivery baseline. No fixture-specific cache
exception or threshold adjustment is proposed.

The native cohorts explicitly enable CCD. Masked and free-flight preservation is
not an executed fully CCD-disabled control. Existing actual application
`engine_test.gd` exercises force, impulse, mass mutation and resting contact using
ordinary default-disabled bodies (26/26 checks in D047), but its receipts do not
log each body's CCD activation. No fully disabled A runtime claim is made.

Independent compact and detailed evidence is retained in
`docs/physics/evidence/momentum-completion-002/ccd-empty-cache-native-review/`,
including selected complete before/after records, actual source and executable
receipts, strict original120 classification and exact source replay. Artifact
IDs are `16567138716` (D047+A) and `16568186899` (rejected79+A).

## Bounded contact-jump accounting

The subsequent read-only review in `ccd-contact-jump-review/director-review.json`
locates the first H exceedance at tick2 in both rejected79+A cases. Their largest
completed-tick H jumps are0.272784 at tick64 and6.85659 at tick14, respectively,
coincident with equal/opposite measured velocity impulses. Pair P remains exactly
reciprocal. The retained last-substep contact caches contain zero impulse at
those endpoints despite those large reactions, so they cannot reconstruct the
applied common world point or torque ledger. The endpoint orbital/spin split is
accounting of the existing H result, not a new independent angular oracle. Private
retained-H/cache guards and actual clamp fractions are absent; no unique contact
versus transport attribution or source correction is justified. Nominal elapsed
time in these raw rows is computed from tick/hz; it is not an internal-substep
time observer.

The separately rejected A+B progress case has239 held ticks with a positive
99.755856µm independent capsule gap, populated active contacts and unchanged
common1m/s velocity. That is not an empty contact cache. Actual admission enums
and internal clamp timing must come from the separately authorized D059 observer.
