"""Observer-only tracing of the exact rejected79 CCD/cache boundary.

No branch, query, tolerance, pose or time decision is changed. Callers must
qualify complete physical-record identity against the unobserved frozen source.
"""
from __future__ import annotations
import hashlib
import json
from pathlib import Path

EXPECTED = {
    "src/dynamics/ccd/sweeps.rs": "4eda1f01ad7efb0d628b34739756d3bd3c8128895f0fedfb0ec3420f5fc6f14a",
    "src/dynamics/ccd/ccd_solver.rs": "a350842c39aedc75513616b6ae329ea7b21cd91d1f2e97bdfdfa9cb14ed7e4c1",
    "src/geometry/narrow_phase/pair_update.rs": "9115a81ee9bc879c51f143bc3f2b2c96eab196950654f9a5e6f678812376a80d",
}

MACRO = r'''
// D051 read-only observer. Only logging depends on this environment flag.
macro_rules! entropy_diagnostic {
    ($format:literal $(, $arg:expr)* $(,)?) => {{
        #[cfg(all(debug_assertions, feature = "std"))]
        if ::std::env::var_os("ES_CCD_DIAGNOSTIC").is_some() {
            ::std::eprintln!(concat!("ES_CCD_DIAGNOSTIC ", $format) $(, $arg)*);
        }
    }};
}
'''


def emit(event, fields, indent="    "):
    # Values are finite numeric scalars/arrays except fields explicitly marked
    # as text. Their Debug rendering is JSON-compatible for this frozen probe.
    fmt = '{{"event":' + json.dumps(event)
    args = []
    for name, expression in fields.items():
        text = isinstance(expression, tuple)
        if text:
            expression = expression[0]
        expression = expression.replace("format!(", "::std::format!(")
        fmt += ',' + json.dumps(name) + (':"{}"' if text else ':{:?}')
        args.append(expression)
    fmt += '}}'
    return indent + 'entropy_diagnostic!(' + json.dumps(fmt) + ', ' + ', '.join(args) + ');\n'


def once(text, old, new):
    if text.count(old) != 1:
        raise RuntimeError("Observer insertion point mismatch: " + old[:100])
    return text.replace(old, new, 1)


def apply_observer(crate: Path):
    originals = {name: (crate / name).read_bytes() for name in EXPECTED}
    for name, data in originals.items():
        if hashlib.sha256(data).hexdigest() != EXPECTED[name]:
            raise RuntimeError("Observer requires exact frozen79 native bytes: " + name)
    text = originals["src/dynamics/ccd/sweeps.rs"].decode()
    text = once(text, "use crate::alloc_prelude::*;", MACRO + "\nuse crate::alloc_prelude::*;")
    marker = "    for ch2 in relative_targets.query(origin_bounds) {"
    text = once(text, marker, "    let diagnostic_candidates=relative_targets.query(origin_bounds);\n" +
        emit("indexed_candidates", {"body": "handle.into_raw_parts().0", "collider": "ch1.into_raw_parts().0",
            "dt": "dt", "post_solve": "mode == PseudoHitMode::Record", "count": "diagnostic_candidates.len()",
            "candidates": "diagnostic_candidates.iter().map(|h|h.into_raw_parts().0).collect::<Vec<_>>()",
            "mins": "origin_bounds.mins.to_array()", "maxs": "origin_bounds.maxs.to_array()"}) +
        "    for ch2 in diagnostic_candidates {\n" + emit("indexed_target", {"body": "handle.into_raw_parts().0",
            "collider": "ch1.into_raw_parts().0", "target": "ch2.into_raw_parts().0"}, "        ").rstrip())
    marker = "        if !origin_bounds.intersects(&target_bounds) {\n            continue;\n        }"
    text = once(text, marker, "        if !origin_bounds.intersects(&target_bounds) {\n" +
        emit("target_bounds_rejected", {"target": "ch2.into_raw_parts().0"}, "            ") + "            continue;\n        }")
    marker = "        let Ok(Some(physical_hit)) = physical_hit else {"
    text = once(text, marker, emit("translated_admission", {"result": ('format!("{:?}",physical_hit)',)}, "        ") + marker)
    marker = "        // Confirm an impact of the UNINFLATED physical shapes over the full"
    fields = {"dt": "dt", "post_solve": "mode == PseudoHitMode::Record", "body1": "handle.into_raw_parts().0",
        "body2": "parent2.handle.into_raw_parts().0", "limit": "limit", "start1": "start.translation.to_array()",
        "end1": "end.translation.to_array()", "q1": "start.rotation.to_array()", "q1_end": "end.rotation.to_array()",
        "start2": "start2.translation.to_array()", "end2": "end2.translation.to_array()",
        "q2": "start2.rotation.to_array()", "q2_end": "end2.rotation.to_array()"}
    text = once(text, marker, emit("pair_candidate", fields, "        ") + marker)
    marker = "            if physical_hit.is_none() { continue; }"
    text = once(text, marker, emit("physical_admission_return", {"future": ('format!("{:?}",physical_hit)',)}, "            ") + marker)
    marker = "        // Some(0) is a conservative hold after a certified future collision."
    text = once(text, marker, emit("caller_choice", {"post_solve": "mode == PseudoHitMode::Record",
        "body1": "handle.into_raw_parts().0", "body2": "parent2.handle.into_raw_parts().0", "dt": "dt",
        "rotating": "rotating", "proxy_fraction": "hit.fraction", "proxy_status": ('format!("{:?}",hit.status)',),
        "accepted": ('format!("{:?}",accepted)',), "previous_limit": "limit"}, "        ") + marker)
    # Trace admission at exactly the original arithmetic and return points.
    start = text.index("fn entropy_sweep_physical_hit(")
    end = text.index("\n// A positive proxy shell", start)
    function = text[start:end]
    marker = "    if !matches!(dispatcher.intersection_test(&initial,shape1,shape2),Ok(result) if !result.intersecting) {"
    function = once(function, marker, "    let initial_query=dispatcher.intersection_test(&initial,shape1,shape2);\n" +
        emit("admission_initial", {"result": ('format!("{:?}",initial_query)',),
            "relative_translation": "initial.translation.to_array()", "relative_rotation": "initial.rotation.to_array()"}) +
        "    if !matches!(initial_query,Ok(result) if !result.intersecting) {")
    marker = "    if !speed_bound.is_finite() || speed_bound <= 0.0 { return None; }"
    function = once(function, marker, emit("admission_speed", {"speed": "speed_bound"}) + marker)
    function = once(function, "    for _ in 0..96 {", "    for iteration in 0..96 {")
    marker = "        let query = dispatcher.closest_points(&pos12,shape1,shape2,margin).ok()?;"
    function = once(function, marker, "        let raw_query = dispatcher.closest_points(&pos12,shape1,shape2,margin);\n" +
        emit("admission_query", {"iteration": "iteration", "fraction": "fraction", "margin": "margin",
            "query": ('format!("{:?}",raw_query)',)}, "        ") +
        "        let query = raw_query.ok()?;")
    marker = "                let advance = (distance/speed_bound).max(4.0*Real::EPSILON);"
    function = once(function, marker, marker + "\n" + emit("admission_advance", {"fraction": "fraction",
        "distance": "distance", "speed": "speed_bound", "advance": "advance"}, "                ").rstrip())
    function = once(function, "    // Exhaustion is retained as unsupported admission, never a fake impact.",
        emit("admission_exhausted", {"fraction": "fraction"}) + "    // Exhaustion is retained as unsupported admission, never a fake impact.")
    text = text[:start] + function + text[end:]
    # The accept closure is the unchanged sole positive/zero return helper.
    start = text.index("fn entropy_zero_gap_safe_fraction(")
    end = text.index("\n// Additional debug-only query oracle", start)
    function = text[start:end]
    function = once(function, "    let accept = |fraction: Real| {", "    let accept = |fraction: Real| {\n" +
        emit("prefix_return", {"fraction": "fraction", "limit": "limit", "first_prefix": "first_prefix"}, "        ").rstrip())
    marker = "    let margin=scale+speed+roundoff;"
    function = once(function, marker, emit("prefix_parameters", {"speed": "speed", "roundoff": "roundoff",
        "scale": "scale", "coordinate": "coordinate", "limit": "limit", "first_prefix": "first_prefix"}) + marker)
    function = once(function, "    for _ in 0..96 {", "    for iteration in 0..96 {")
    marker = "        let (p1,p2)=match dispatcher.closest_points(&pos12,shape1,shape2,margin) {"
    function = once(function, marker, "        let prefix_query=dispatcher.closest_points(&pos12,shape1,shape2,margin);\n" +
        emit("prefix_query", {"iteration": "iteration", "fraction": "fraction", "last_separated": "last_separated",
            "query": ('format!("{:?}",prefix_query)',)}, "        ") + "        let (p1,p2)=match prefix_query {")
    marker = "        if !clearance.is_finite() || clearance<=0.0 { return accept(last_separated); }"
    function = once(function, marker, emit("prefix_clearance", {"fraction": "fraction", "clearance": "clearance",
        "roundoff": "roundoff", "axis": "axis.to_array()", "support1": "a.to_array()", "support2": "b.to_array()"}, "        ") + marker)
    marker = "        if !next.is_finite() || next<=fraction"
    function = once(function, marker, emit("prefix_next", {"fraction": "fraction", "next": "next",
        "same_native_poses": "sweep1.transform_at(next)==pose1 && sweep2.transform_at(next)==pose2"}, "        ") + marker)
    text = text[:start] + function + text[end:]
    outputs = {"src/dynamics/ccd/sweeps.rs": text}

    text = originals["src/dynamics/ccd/ccd_solver.rs"].decode()
    marker = "use crate::alloc_prelude::*;"
    text = once(text, marker, MACRO + "\n" + marker)
    for results in ("all_results", "bullet_results"):
        marker = "Self::apply_clamps(bodies, &" + results + ");"
        logging = "for observed_result in &" + results + " {\n            let observed_body=&bodies[observed_result.handle];\n" + emit("actual_ccd_clamp", {
            "dt": "dt", "body": "observed_result.handle.into_raw_parts().0", "fraction": "observed_result.fraction",
            "start": "observed_body.pos.position.translation.to_array()", "start_q": "observed_body.pos.position.rotation.to_array()",
            "predicted": "observed_body.pos.next_position.translation.to_array()", "predicted_q": "observed_body.pos.next_position.rotation.to_array()",
            "velocity": "observed_body.vels.linvel.to_array()", "omega": "observed_body.vels.angvel.to_array()"}, "            ") + "        }\n        "
        text = once(text, marker, logging + marker)
    outputs["src/dynamics/ccd/ccd_solver.rs"] = text

    text = originals["src/geometry/narrow_phase/pair_update.rs"].decode()
    # Put the macro before the first item, after any module-level comments.
    marker = "pub(super) fn process_pair("
    insert = text.index("#[allow(clippy::too_many_arguments)]", text.index("/// The per-pair contact update"))
    text = text[:insert] + MACRO + "\n" + text[insert:]
    marker = "                if original_cache_eligible && cached_normals_current {"
    text = once(text, marker, marker + "\n" + emit("empty_or_active_cache_reuse", {"edge": "edge_id", "dt": "dt",
        "drift": "drift", "max_drift": "state.max_drift", "rot_cos": "rot_cos",
        "active": "pair.rigid().is_some_and(|r|r.has_any_active_contact())",
        "manifolds": "pair.rigid().map_or(0,|r|r.manifolds.len())",
        "points": "pair.rigid().map_or(0,|r|r.manifolds.iter().map(|m|m.points.len()).sum::<usize>())",
        "stored_relative_translation": "state.pos12.translation.to_array()", "current_relative_translation": "pos12.translation.to_array()"}, "                    ").rstrip())
    marker = "            rigid.recycle_state = Some(crate::geometry::ContactRecycleState {"
    text = once(text, marker, emit("cache_store", {"edge": "edge_id", "dt": "dt", "max_drift": "max_drift",
        "active": "rigid.has_any_active_contact()", "manifolds": "rigid.manifolds.len()",
        "points": "rigid.manifolds.iter().map(|m|m.points.len()).sum::<usize>()",
        "relative_translation": "pos12.translation.to_array()", "prediction_distance": "prediction_distance"}, "            ") + marker)
    outputs["src/geometry/narrow_phase/pair_update.rs"] = text
    receipt = []
    for name, text in outputs.items():
        (crate / name).write_text(text)
        receipt.append(dict(path=name, before_sha256=EXPECTED[name], after_sha256=hashlib.sha256(text.encode()).hexdigest(),
            changes="Read-only diagnostic logging; complete physical-record identity is a separate required gate"))
    return receipt
