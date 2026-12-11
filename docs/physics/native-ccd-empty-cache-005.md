# Internal CCD empty-cache donor A

Status: source-only experimental donor. No native compilation, numerical qualification,
application acceptance or selected-backend change is claimed by this checkpoint.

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
