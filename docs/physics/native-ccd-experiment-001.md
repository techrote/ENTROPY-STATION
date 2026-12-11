# Relative convex CCD experiment 001 — HOLD

Selected application dependencies remain unchanged. This branch builds distinct
custom native packages from the authenticated wrapper commit
`7bd25b62de20078419f059e6a157df5ded350902` and Rapier 0.36.1 crate archives.
The patch, original crate bytes, generated patch files, original/resolved locks,
compiler identity and each resulting native-library hash accompany the artifacts.

## First actual cross-platform experiment

Source: `d732c2d4a030633cbc5ef0b579a5a843f9e950fe`.
[Run 48691513292](https://github.com/techrote/ENTROPY-STATION/actions/runs/48691513292)
used Godot 4.7.2 with API bindings generated from that exact engine executable.
Both dimensions built and imported successfully on Linux and Windows.

| Platform | Package | Job | Checks | Failures |
|---|---|---:|---:|---:|
| Linux | Stock-source rebuild | 149667821372 | 207 | 32 |
| Linux | Relative convex candidate | 149667820867 | 207 | 16 |
| Windows | Stock-source rebuild | 149667821331 | 207 | 32 |
| Windows | Relative convex candidate | 149667821161 | 207 | 16 |

Both actual runtime backend classes and distinct custom package version strings
matched. Every adverse probe exited 1. Workflow completion uses an explicit
continue-on-error evidence step; a green job is not physics acceptance.

The stock-source rebuild reproduces opposing-body crossings, missing actual
contact and unchanged incoming energy at 30, 60, 180 and 300 m/s per body in both
dimensions. The candidate prevents those crossings, observes actual contacts
and dissipates impact energy. Ordinary 3 m/s contact, collision-mask controls
and 20 mm near-miss clearance controls pass.

The remaining candidate failures are the sampled and swept-path penetration
checks in both dimensions at all four high speeds. The limit remains 5 mm.

| Per-body speed | Peak sampled overlap |
|---:|---:|
| 30 m/s | 17.781776 mm |
| 60 m/s | 31.055433 mm |
| 180 m/s | 83.766919 mm |
| 300 m/s | 136.407976 mm |

The tested round bodies have radius 0.1 m and mass 1 kg each. These values agree
between Windows and Linux to the recorded precision. Full source observations,
contact events, impulses, positions, velocities, momentum, energy and native
CCD-active witnesses are retained; the bodies receive no script impact,
velocity correction or positional repair after launch.

## Evidence archive identities

| Artifact | ID | ZIP SHA256 |
|---|---:|---|
| Linux candidate | 16477256839 | 99c7ca0f56b826ca99a04650d4f2ece528605a574ec6bf8630695518fa94bc5c |
| Linux stock rebuild | 16476774727 | 4549d645444c21057dedf864fd0a4fff6d50757b7a376d83397589385d6cae4d |
| Windows candidate | 16477158187 | 7cc1b817aaed757866c3b0a038f60511c53fdfad85517a70d4abbfab3a44d6c1 |
| Windows stock rebuild | 16477811798 | 5505cb4595385b78a14251973339006ba964e13408f3958b8da94fa90e3e4259 |

The read-only retained-evidence workflow verifies these exact ZIP hashes before
printing complete contact trajectories and native build receipts. It does not
rebuild a library or rerun simulation. This makes earlier raw evidence inspectable
while the local executor is unavailable.

## Interpretation and limits

The experiment establishes that admitting both translated convex sweeps restores
contacts for the tested missed pairs. It does not qualify the remaining depth
error. Upstream substep scheduling may deliberately advance the substep interval
past the first TOI, then apply the post-solve CCD position bound. The dynamic
contact solver also uses compliant constraints. Contact compliance or the
substep/contact timing is a plausible residual-depth mechanism; it remains an
inference pending trajectory inspection and isolated parameter experiments.

The custom path requires unchanged endpoint rotations and convex TOI proxies.
It uses ephemeral swept candidates without mutating the shared broadphase tree.
The search is quadratic in enabled bullet colliders and is unsuitable as a
claimed large-scene optimization. Compound shapes, arbitrary rotation,
unequal-mass contacts, transverse impacts, multi-body occlusion and exported
runtime operation remain unqualified. Independent body clamps can invalidate
another predicted pair TOI in multi-body scenes.

Cold Linux build/import phases took approximately 6.5–6.7 minutes; Windows took
approximately 12.8–14.1 minutes. These are hosted build costs, not gameplay
throughput. The very short headless probe elapsed times do not establish
per-frame performance or owner-hardware acceptance.

## Follow-up experiment design: positive separation and contact response

The next isolated build adds `relative-convex-gap` as a third distinct native
package. It keeps the first candidate and stock-source rebuild as controls.
Parry's exact source uses a rounded-proxy target of radius sum minus linear
slop. At the pinned 5 mm slop, a first valid cast therefore admits overlap.
Its contact pipeline integrates positions after a biased soft-contact solve,
then performs an unbiased velocity solve; a completed tick may consequently
have near-zero velocity and retained overlap. This is a source-supported
mechanism hypothesis, not an observed internal-substep trace.

For the new mode only, temporary convex TOI proxies use the same point clouds
with radius increased by one tenth of allowed linear error each. The cast's
linear slop is that same one-tenth value. With the pinned settings this targets
a physical surface gap of 0.5 mm with 0.125 mm root tolerance. The temporary
swept AABBs expand by the same margin. The actual colliders and their physical
mass/inertia remain unchanged; the ordinary contact solver supplies impulses.
No global prediction distance is enlarged, and the acceptance limit stays 5 mm.

This conservative standoff can itself delay a very close geometric near miss.
The follow-up therefore retains 20 mm near misses and adds 0.25, 0.75 and
1.5 mm clearances, both axis-aligned and at 45 degrees. Every mode receives
the same cases. New travel-distance checks detect motion clamping even when
final velocity and energy remain unchanged. Any new false-contact or lost
travel result is retained as a failure, not hidden by the head-on improvement.

The reused builds also run contact natural frequencies 30/60/120/240/1000 Hz at
60 fixed ticks/s, plus 120/240 fixed ticks/s with the original 30 Hz contact
frequency. Damping ratio remains 10. Each case uses a fresh process, clears old
result files, records the exact override hash and actual project-setting
readbacks, and restores the stage configuration afterward.

Nominal shape cases use the actual simple capsule and bare hull dimensions:
100 kg capsule radius 0.32 m/height 1.8 m at 4.5 m/s; 2400 kg utility hull
3.6 by 2.0 by 5.4 m at 12 m/s; 1900 kg cutter hull 2.4 by 1.6 by 8.4 m at
28 m/s. Hull velocity is along +X, hence broadside in 3D and canonical lateral
traversal in 2D. The survey cutter's 28 m/s value is a test operating point,
not a hard limit on inertial flight. Cargo and compound hulls remain excluded.

Each nominal case observes at least one physical second at 60/120/240 Hz.
Sampled overlap uses circle/sphere distance, capsule segment distance or an
oriented-box separating-axis calculation. Separated, coincident and rotated-box
controls qualify the measurement helper. The nonround swept-center chord
remains only an inscribed-sphere lower bound; it does not certify continuous
full-hull nonpenetration. Reports retain peak/tail/last overlap, settling time
or censored observation, rebound, momentum, energy and complete trajectories.

### Retained orchestration failure

[Run 48695333809](https://github.com/techrote/ENTROPY-STATION/actions/runs/48695333809)
at `72cdff1b739818d09f24124a9d8803120f0029af` stopped all six lanes before
native compilation with `Unexpected Parry package resolution`. The new
source-audit query used Cargo metadata with the wrapper's empty default
feature set, so optional dimensional Parry dependencies were omitted. This
was a build-orchestration failure, not a physics result or changed source hash.

The exact Linux failed artifact is 16478464494, ZIP SHA256
`6b15f824e4c3f7318c6c66696c04f35567f8be457396a014c6cc7651d6db36fa`.
The read-only audit in run 48695650549/job 149681971285 verified those bytes and
printed the retained traceback. The follow-up metadata query explicitly enables
both dimensional dependency graphs for inspection; each native compilation
still enables exactly one dimension. Archive/source pins are unchanged.
Build exceptions now appear directly in job logs, and the reference-engine
GDScript import runs before costly native compilation.

## Follow-up matrix at 9490dc2: matched near misses and nominal shapes

Source commit `9490dc238eb4187728c64abb90366cb8db5155e4`, tree `1fdba1fc44793427565075173059c1277c9ed317`, Actions run [48695791990](https://github.com/techrote/ENTROPY-STATION/actions/runs/48695791990). All six native source builds and editor imports completed. Each mode ran the same baseline plus 22 separate-process profiles. Windows and Linux have identical check/failure counts for every profile. A successful workflow preserves adverse nonzero numerical results; it does not promote a backend.

| Matched profile | Stock source | Relative pair | Positive gap |
| --- | ---: | ---: | ---: |
| Baseline, 223 checks | 32 failures | 16 failures | 0 failures |
| 0.25 mm near miss, axis aligned | 32 head-on failures | 16 head-on failures | 40 near-miss failures |
| 0.25 mm near miss, 45 degrees | 32 head-on failures | 16 head-on failures | 30 near-miss failures |
| 0.75 and 1.5 mm near misses, both angles | 32 head-on failures | 16 head-on failures | 0 failures |
| Capsule at 60/120/240 Hz, 67 checks | 4/4/4 failures | 4/4/4 failures | 4/4/4 failures |
| Utility broadside at 60/120/240 Hz, 69 checks | 3/3/1 failures | 3/3/1 failures | 3/3/1 failures |
| Cutter broadside at 60/120/240 Hz, 69 checks | 5/3/3 failures | 3/3/3 failures | 3/3/3 failures |

The stock-source and original relative-pair modes pass **every near-miss assertion** in these matched runs, including 0.25 mm clearance. Their displayed failures concern the separate true head-on collision scenarios. Thus the positive-gap mode introduces the tight-clearance false contacts. At 300 m/s and 0.25 mm clearance, its axis-aligned case changes a velocity to approximately (299.206, 15.415, 0) m/s and loses about 15.066 m of expected forward travel over the observation. This is a material collision regression, not merely submillimetre conservative stopping.

The isolated 1000 Hz contact-frequency profile gives 223/0 for the original relative-pair mode, while stock source still has 32 failures. That is an experimental stiffness result for this paired fixture. It neither qualifies the original backend nor authorizes changing global gameplay contact tuning. The positive-gap mode's passing round head-on profiles likewise do not qualify nominal actor or vessel geometry.

The nominal fixtures use original capsule and bare catalogue box hull dimensions. Spacecraft +X is explicitly a broadside approach, not the authored -Z bow. Sampled capsule/box overlap uses their actual geometry; the between-sample nonround chord check is an inscribed-sphere lower bound. At 60 Hz the gap mode measures about 50.000 mm capsule penetration in 2D, 209.920 mm in 3D, and 300.000 mm utility hull penetration in both dimensions. These remain adverse. Full trajectories, angular momentum, energy and settling reports are retained in each artifact.

| Artifact | ID | Uploaded ZIP SHA256 |
| --- | --- | --- |
| Linux stock | 16479847595 | e6daccf6527465ffa9ad1e5ccc72b5a6befc90c99809c2c1846d7d1ddd578b34 |
| Linux relative pair | 16479516042 | 65a5414348f506c16d2d2a9bb7c051e6cfa43ef0820f46a5f5f8bb80eef06a47 |
| Linux positive gap | 16479421423 | b09060bc5272b594c4c2c8124f89d60ae38344bcd869b80c533b5950fced2f0f |
| Windows stock | 16479322227 | 7548283b48a5278d84e7351da3ca5ca07cd10c7cfd28f04a77e8ed4257a6eb8c |
| Windows relative pair | 16480027698 | 6a7bf3d730d86a7501241f9edd6d7e6633d2b143f433104bb6a1e755214d66ae |
| Windows positive gap | 16478708081 | ecdce69144124f095b3456f83151531210a0859ca55563f2df2792d49b9ad7bd |

## Hit-confirmed mode design (results follow below)

`relative-convex-hit-gap` adds an independent translational cast of the **uninflated physical shapes**, with target distance zero, over the entire proposed normalized [0,1] interval. Only a converged, finite future physical hit may admit the separate positive-gap proxy clamp. The relative displacement is target minus mover, expressed in the first collider's start frame. The query uses the full horizon even if another candidate has already reduced the best stopping fraction. A no-hit, unsupported, unconverged, or initial-overlap query does not create an experimental collision. These unresolved paths remain limitations.

`relative-convex-hit-gap-all` additionally tests the nominal-shape admission hypothesis. Stock Rapier activates CCD only after the maximum point displacement exceeds half its CCD thickness. For the utility box the translation threshold is 0.5 m per step, greater than its 12 m/s displacement at 60, 120 or 240 Hz. The cutter threshold is 0.4 m: 28 m/s exceeds it at 60 Hz, but not at 120 or 240 Hz. This source-backed inference explains why a pass restricted to already-active bodies can miss nominal contacts and regress as the fixed rate increases. It does not imply the stock criterion promises a 5 mm gameplay penetration bound.

The `all` experiment changes only the authenticated `update_ccd_active_flags` decision to `moving_fast || ccd_enabled` for active dynamic bodies, and recomputes that decision after the staged solver instead of consuming its fast-only cached verdict. This adds an active-body scan and exposes the existing bounded O(bullets × colliders) pair enumeration to more bodies. It is not a scalable production choice without measurement. The added pair helper in both new modes retains its no-rotation convex-pair restriction, masks/hooks, actual colliders, mass/inertia and impulses. The all-enabled activation mode has a broader admission consequence: it also makes the unchanged stock static, kinematic, rotating and compound sweep paths run for explicitly enabled bullets below the usual threshold. Those paths have not gained rotational or compound qualification from this experiment. No pose repair, fake impulse, tolerance widening or primary backend change is introduced.

The workflow now builds these two new modes on Windows and Linux. Earlier stock/original/gap controls and their exact source remain in the preceding immutable run; the fixture and its thresholds are unchanged. The native receipt includes distinct plugin versions, the true-geometry predicate policy, activation policy, all original and modified source hashes, and unified patches. Build success, numerical results, rotational/compound/multi-body suitability and native export suitability must be assessed separately. All modes remain **EXPERIMENTAL / HOLD**.

Independent source review of `24ff4a9` confirmed the true-shape predicate's sign, frame and full horizon, and the placement of both activation edits. The authenticated `substep.rs` has Git blob `913cc7ac7458fb6091d8f3396143ad0746758369` and SHA256 `c8afc37889439dcb59ffaaae0f0cd040c652b76b32af1452ef5e156b805e7447` (30,677 UTF-8 bytes). Unsupported or failed true-shape casts currently share the conservative skip behavior with no-hit results; no general-shape success claim may be inferred from that branch without separate diagnostics.

## Completed hit-confirmed qualification at 24ff4a9

[Run 48698108549](https://github.com/techrote/ENTROPY-STATION/actions/runs/48698108549) built and imported both new custom backends on Linux and Windows from commit 24ff4a9c5f6c85b8b0e7007b69f96b5c2ddcb43f, tree c1d9812f51af9b89c85c06cad034fc345bd2d83e. Every profile's check/failure count matches across the two operating systems. Each mode evaluates 3,737 assertions across 23 configured processes; many assertions recur at different parameters.

| Mode | Assertions per OS | Failures per OS | Interpretation |
| --- | ---: | ---: | --- |
| Stock-source rebuild, earlier matched run | 3,737 | 474 | Opposing-body CCD and nominal contacts remain adverse |
| Original relative pair | 3,737 | 228 | Crossings addressed; rounded overlap remains |
| Positive gap without hit confirmation | 3,737 | 98 | Rounded impacts improve but tight near misses regress |
| True-hit-confirmed positive gap | 3,737 | 28 | Round impacts and tight near misses pass; nominal cases remain adverse |
| Hit-confirmed gap plus all-enabled activation | 3,737 | 12 | Nominal 2D contacts improve; 3D capsule depth and hull angular momentum still fail |

The true-shape predicate removes the introduced 0.25 mm false-impact regression on both OS without widening a gate. All fourteen round-body processes pass 223/223 in both new modes. Contact frequency 1000 Hz remains an isolated hypothesis test; no global tuning is selected.

With explicit activation below the fast-motion threshold, the 2D capsule and both 2D hulls pass the existing depth and conservation checks. The 3D capsule retains peak overlap 46.505 / 46.505 / 60.910 mm at 60 / 120 / 240 Hz. The utility hull's 3D peak becomes 0.115 / 0.013 / 0.017 mm, and the cutter's 1.134 / 0.178 / 2.035 mm. Those hull depths satisfy the unchanged 5 mm bound, but angular momentum still fails: utility residual norms approximately 25.94 / 9.96 / 9.09 N m s; cutter 141.23 / 60.19 / 23.72 N m s. Linear momentum and no-energy-creation checks pass. Continued rebound/spin censors some one-second settling observations.

The original angular-momentum oracle uses public PhysicsDirectBodyState callbacks, whose transform access can read cached wrapper state. The completed [native-state probe](native-momentum-probe-001.md), exact source `c139cd8dafd453d363ff29e7ba10b030de8a3fa1`, reads synchronized Rapier states and reproduces the six hull residuals within 0.000547 kg m²/s of these public final errors. It returns 1 with 16 failures in 120 checks across eight of twenty scenarios. Cached Godot poses therefore cannot explain away the matched hull failures. Actual gyroscopic handling is enabled in every nominal case. A separate collision-disabled anisotropic rotor still drifts 4.427239 kg m²/s with gyro enabled, so these data do not identify contact solving as the sole cause. Original gates, selected backend bytes and failures remain unchanged.

| Hit-gated artifact | ID | Uploaded ZIP SHA256 |
| --- | --- | --- |
| Linux hit-gap | 16479844061 | 469c90ca68b8bd554478f19f5a30368e9ce24e593da2ff840ce80dd5b3be9aec |
| Linux hit-gap-all | 16478664908 | 9ee023c6220212b271aa6e8c904664d8b118c43620143af776062946af505f8f |
| Windows hit-gap | 16480745947 | 941d39920ecb5be72b0a6d4df4efb79396883029e52dda6b29d08ee788d9607e |
| Windows hit-gap-all | 16480104495 | 01c18ec919a970c7f4e57c8dd1cdfb82f2eeb65719a3a4da0e35101ffb83a067 |

Both Linux ZIPs were independently downloaded and hash-checked by [inspection run 48699511857](https://github.com/techrote/ENTROPY-STATION/actions/runs/48699511857), job 149695250681. [Controls evidence](evidence/native-ccd-controls-9490.json) and [hit-gated evidence](evidence/native-ccd-hit-gate-24ff.json) retain all 230 profile summaries across ten OS/mode lanes, 480 selected scenarios and authenticated first-contact excerpts. Original artifacts retain complete trajectories/build derivations.

## Capsule first-contact mechanism and remaining scope

The all-enabled 3D capsule starts at centres ±0.37 m, speed ±4.5 m/s, identity rotations and zero spin. The next completed sample already has one contact each, impulse 210.33159 N s, rotation about 0.020036 rad, angular speed 4.12694 rad/s and 46.505 mm overlap. An initially translational case therefore acquires material rotation inside its first contact step; the translation-only helper cannot qualify its continuation.

Exact [Parry capsule manifold source](https://github.com/dimforge/parry/blob/3383f51cbbe9af70565427e7a66c605e1557c1fc/src/query/contact_manifolds/contact_manifolds_capsule_capsule.rs) creates one closest-segment contact in 3D, while 2D can clip parallel segments and add another. The [parallel-segment tie rule](https://github.com/dimforge/parry/blob/3383f51cbbe9af70565427e7a66c605e1557c1fc/src/query/closest_points/closest_points_segment_segment.rs) selects the lower endpoint in this aligned case. The 0.58 m lever arm and declared transverse inertia of 29.56 kg m² give a predicted spin of 4.126939 rad/s from the measured impulse, within 0.0000031 rad/s of observation. This supports an underconstrained single-point line-contact mechanism; it does not observe every internal CCD branch or qualify rotational contact.

Manifold source Git blob 90dea435328bd8b88e020064a8ea278e7babdfb5, independently reported SHA256 0b04715a1315ec2b0aeedde5e0a5d5c6447d13f68ad5c50d9dbcf0e837a56915. Closest-segment source Git blob d38234517492dc2b008e337a9ade430e85f8e814. These source witnesses are separate from the authenticated crate archive checksums.

Parameter audit: actual baseline readback is **20 mm prediction distance**, 5 mm allowed linear error, eight CCD substeps, 30 Hz contact frequency, damping ratio 10 and a 400 m/s solver speed cap. The historical helper comment saying “2 mm prediction” was incorrect and did not control a runtime value. The evidence preserves actual readback. The 0.5 mm positive-gap target did not enlarge global prediction.

Current disposition remains **EXPERIMENTAL / HOLD**. No research binary replaces the selected stock backend or qualifies arbitrary rotation, compounds, mixed mass, multi-body contact, native exports or owner hardware.
