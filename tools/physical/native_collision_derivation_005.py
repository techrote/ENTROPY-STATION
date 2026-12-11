"""Explicit standalone experiments derived from an authenticated D021 native source.

The input four-role libraries remain unchanged. Derived crate sources receive
their own before/after inventory and are never described as those libraries.
"""
from pathlib import Path

DERIVATIONS = ("none", "normal", "rotation", "normal-rotation", "empty-capsule", "empty-capsule-scoped", "empty-capsule-normal",
               "empty-capsule-normal-rotation", "normal-rotation-continuation",
               "empty-capsule-normal-rotation-continuation", "normal-rotation-continuation-v2",
               "empty-capsule-normal-rotation-continuation-v2", "normal-rotation-continuation-v3",
               "empty-capsule-scoped-normal-rotation-continuation-v3", "d047-cache",
               "d047-normal-rotation-continuation-v3-cache", "d047-normal-rotation-continuation-v4",
               "d047-normal-rotation-continuation-v4-cache", "d047-normal-rotation-continuation-v5",
               "d047-normal-rotation-continuation-v5-cache")


def apply_derivation(sources: dict[str, Path], reports: Path, name: str) -> dict:
    if name not in DERIVATIONS or name == "none":
        raise ValueError("Expected an explicit nonempty collision derivation")
    rows = []
    base_name=name.removesuffix("-cache")
    if name.startswith("empty-capsule"):
        from native_contact_recycle_005 import apply_empty_contact_recycle
        from native_capsule_support_005 import apply_capsule_feature_refresh, apply_capsule_speculative_support
        for dimension in ("2d", "3d"):
            rows.append(apply_empty_contact_recycle(sources["rapier" + dimension], reports, dimension))
        rows += [apply_capsule_speculative_support(sources["parry3d"], reports),
                 apply_capsule_feature_refresh(sources["rapier3d"], reports)]
    if name.startswith("empty-capsule-scoped"):
        from native_capsule_empty_scope_005 import apply_capsule_empty_scope
        for dimension in ("2d", "3d"):
            rows.append(apply_capsule_empty_scope(sources["rapier" + dimension], reports, dimension))
    if "normal" in name:
        from native_contact_normal_refresh_005 import apply_contact_normal_refresh, expose_normal_refresh_counts
        rows += [apply_contact_normal_refresh(sources["rapier3d"], reports),
                 expose_normal_refresh_counts(sources["rapier3d"], reports)]
    if "rotation" in name:
        from native_rotation_005 import apply_rotating_relative_sweep
        rows.append(apply_rotating_relative_sweep(sources["rapier3d"], reports))
    if "continuation" in name:
        from native_safe_continuation_005 import apply_safe_continuation, expose_safe_continuation_counts
        rows += [apply_safe_continuation(sources["rapier3d"], reports),
                 expose_safe_continuation_counts(sources["rapier3d"], reports)]
    if base_name.endswith(("continuation-v2", "continuation-v3", "continuation-v4", "continuation-v5")):
        from native_plane_continuation_005 import apply_plane_continuation
        rows.append(apply_plane_continuation(sources["rapier3d"],reports))
    if base_name.endswith(("continuation-v3", "continuation-v4", "continuation-v5")):
        from native_conservative_continuation_005 import apply_conservative_continuation
        rows.append(apply_conservative_continuation(sources["rapier3d"],reports))
    if base_name.endswith(("continuation-v4", "continuation-v5")):
        from native_interval_admission_005 import apply_interval_admission
        rows.append(apply_interval_admission(sources["rapier3d"],reports))
    if base_name.endswith("continuation-v5"):
        from native_geometry_axes_005 import apply_geometry_axes
        rows.append(apply_geometry_axes(sources["rapier3d"],reports))
    if name.endswith("-cache"):
        from native_ccd_empty_cache_005 import apply_ccd_empty_cache_invalidation
        rows.append(apply_ccd_empty_cache_invalidation(sources["rapier3d"],reports))
    return {"name":name, "patches":rows, "status":"STANDALONE_DERIVED_SOURCE_NOT_A_NEW_WRAPPER_PACKAGE",
            "input_native_libraries_modified":False, "solver_parameters_changed":False,
            "historical_instruments_changed":False, "adaptive_gap_selected":False}
