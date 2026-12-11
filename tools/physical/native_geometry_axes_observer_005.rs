fn emit_geometry_axis_counts() {
    let n=CCDSolver::entropy_geometry_axis_counts();
    println!("ES_NATIVE_GEOMETRY_AXES005 {}",serde_json::json!({
        "generation_calls":n[0],"generated_axes":n[1],"prefix_axis_tests":n[2],
        "prefix_support_calls":n[3],"interval_axis_tests":n[4],"rational_projection_bounds":n[5],
        "maximum_generated_axes_per_call":16,"existing_proof_and_roundoff_unchanged":true,
        "scope":"All executed axis/projection work; original prefix and admission GJK query counts are separately retained"
    }));
}
