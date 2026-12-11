// Finite observation only. The native source counters have no release-build
// footprint and no influence on discovery, contact geometry, impulses or dt.
fn emit_safe_continuation_counts() {
    let counts = CCDSolver::entropy_zero_gap_continuation_counts();
    println!("ES_NATIVE_SAFE_CONTINUATION005 {}", serde_json::json!({
        "zero_time_candidates": counts[0], "certified_continuations": counts[1],
        "closest_point_queries": counts[2], "initial_overlap_rejections": counts[3],
        "maximum_queries_per_candidate": 96, "native_substep_limit_changed": false,
        "observer_debug_assertions": cfg!(debug_assertions),
        "scope": "Independent finite fallback counts; no shell shrink or extra substeps"
    }));
}
