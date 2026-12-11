// Ephemeral relative-motion broadphase. This exact core is also compiled into
// the independent exhaustive-oracle/throughput diagnostic.
pub(super) struct EntropySweptBoundsIndex {
    bvh: Bvh,
    handles: Vec<ColliderHandle>,
}

impl EntropySweptBoundsIndex {
    pub(super) fn from_entries(entries: Vec<(ColliderHandle, Aabb)>) -> Self {
        let (handles, bounds): (Vec<_>, Vec<_>) = entries.into_iter().unzip();
        Self {
            bvh: Bvh::from_leaves(parry::partitioning::BvhBuildStrategy::Binned, &bounds),
            handles,
        }
    }

    pub(super) fn query(&self, aabb: Aabb) -> Vec<ColliderHandle> {
        let mut indices: Vec<_> = self.bvh.leaves(|node| node.aabb().intersects(&aabb)).collect();
        // Match the exhaustive collider iteration order. The preceding native
        // experiment reduces a finite-precision TOI limit sequentially, so a
        // different candidate order could change even a geometrically equal set.
        indices.sort_unstable();
        indices.into_iter().map(|index| self.handles[index as usize]).collect()
    }
}
