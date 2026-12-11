// Observation-only runner. The historical case generator, completed-step
// dynamics, independent geometry/momentum oracles and five checks are reused
// without modifying their source bytes or populations.
pub fn normal_refresh_observed_main() {
    let mut scenarios = 0usize;
    let mut failures = 0usize;
    for case in operational_cases() {
        for hz in [60, 120, 240] {
            let result = operational_run(&case, hz);
            failures += result["checks"].as_object().unwrap().values()
                .filter(|p| !p.as_bool().unwrap()).count();
            println!("ES_NATIVE_OPERATIONAL005 {}", serde_json::to_string(&result).unwrap());
            scenarios += 1;
        }
    }
    let counts = NarrowPhase::entropy_normal_refresh_counts();
    println!("ES_NATIVE_NORMAL_REFRESH005 {}", serde_json::json!({
        "original_cache_eligible_checks": counts[0], "additional_geometric_refreshes": counts[1],
        "native_substep_limit_changed": false, "observer_debug_assertions": cfg!(debug_assertions),
        "scope": "One finite check per otherwise eligible native cache; refresh and discovery are separate mechanisms"
    }));
    eprintln!("normal-cache native geometry: {scenarios} scenarios, {} checks, {failures} adverse checks", scenarios * 5);
    if failures > 0 { std::process::exit(1); }
}
