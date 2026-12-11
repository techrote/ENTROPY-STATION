// A phase owns immutable bodies and one exact discovery configuration. Build
// its swept index only if a source passes the existing relative-convex gate.
// In particular, a wholly rotating workload needs no translation-only index.
// Parry 0.31.1's Binned from_leaves builder is sequential: initialization never
// waits for queued Rayon work while another worker waits for this cell.
#[cfg(feature = "parallel")]
type EntropySweptCell = std::sync::OnceLock<EntropySweptBoundsIndex>;
#[cfg(not(feature = "parallel"))]
type EntropySweptCell = core::cell::OnceCell<EntropySweptBoundsIndex>;

pub(super) struct EntropyLazySweptTargets {
    index: EntropySweptCell,
    dt: Real,
    linear_slop: Real,
    mode: PseudoHitMode,
}

impl EntropyLazySweptTargets {
    pub(super) fn new(dt: Real, linear_slop: Real, mode: PseudoHitMode) -> Self {
        Self { index: EntropySweptCell::new(), dt, linear_slop, mode }
    }

    fn get(&self, bodies: &RigidBodySet, colliders: &ColliderSet) -> &EntropySweptBoundsIndex {
        self.index.get_or_init(|| entropy_collect_relative_targets(
            bodies, colliders, self.dt, self.linear_slop, self.mode,
        ))
    }
}
