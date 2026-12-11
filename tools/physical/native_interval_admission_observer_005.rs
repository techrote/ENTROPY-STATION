fn emit_interval_admission_counts() {
    let counts=CCDSolver::entropy_interval_admission_counts();
    println!("ES_NATIVE_INTERVAL_ADMISSION005 {}",serde_json::json!({
        "native_queries":counts[0],"certified_separated_intervals":counts[1],
        "uncertain_returns":counts[2],"fully_certified_no_hit":counts[3],
        "maximum_admission_queries":96,"native_substep_limit_changed":false,
        "scope":"Admission interval work is separate from prefix queries, contact refresh and indexed discovery"
    }));
}
