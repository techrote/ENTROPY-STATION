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
