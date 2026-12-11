# Independent wrapper pose-boundary review

Scope: static compatibility review only. No source edit, compilation or new numerical campaign. This review does not select a correction or waive the original application momentum bound.

## Pinned inputs

The D021 source archive is from physical source `bf0f6e15d832aac19f76c39a9f5760a8ac40b807`, build source `783194e1d51a4d90044822ea941452f90aaadaa8`. The wrapper baseline is [7bd25b62de20078419f059e6a157df5ded350902](https://github.com/appsinacup/godot-rapier-physics/tree/7bd25b62de20078419f059e6a157df5ded350902). Reviewed archived file hashes:

- `wrapper/src/types.rs`: SHA256 `48fd274832069325e3ea1e23eacb1d6c28e051cdcd239436118f97ae38d580af`.
- `wrapper/src/bodies/rapier_collision_object_base.rs`: SHA256 `af5cb91c924b66651fd9f9851f392c89a6519ed339a5054c5c23532c495e45a9`.
- `wrapper/src/bodies/rapier_body.rs`: SHA256 `1c03f77b1744a57136dceccef9ed40ec5ee200884daeeb224ff125cc79ddeacd`.

The pinned native lock resolves Rapier/Parry through glamx0.3.1 to glam0.33.12, while godot-core0.5.5 uses glam0.32.1. Godot's actual engine source is [basis.cpp at ed1daf0bf001b61586d9930840f2f1394092c079](https://github.com/godotengine/godot/blob/ed1daf0bf001b61586d9930840f2f1394092c079/core/math/basis.cpp), Git blob `48bba25dc22d7d8f28405754f107f44c4c231e19`, matching the observed engine commit.

## Findings

**Scale feedback is a general representation concern.** The external `set_transform` path sends only translation and rotation to the native rigid body; scale is baked into collider geometry. Later `update_transform` reads native pose and calls `transform_update` using the previously published transform. That helper extracts scale from the old basis's column lengths, then multiplies a newly rounded quaternion matrix by those lengths. Consequently a pure rigid update can treat column-length roundoff as new scale and feed it into subsequent updates. Authored scale is not independently owned at this boundary. This static dataflow establishes the feedback mechanism; it does not quantify its contribution to the two failing cutter checks.

**The reflection convention is paired, not intrinsically wrong.** For negative determinant, the wrapper assigns the sign to the first scale axis, and `basis_to_rapier` uses the matching first-axis sign when recovering rotation. Godot uses a different valid canonical decomposition, with determinant sign absorbed into all scale axes. The full basis, not the separately inferred signs, is the invariant. Replacing only one scale or rotation routine would break that pairing. Nonuniform magnitudes and reflections must survive any correction.

**Different float rounding is not sufficient evidence of a conversion bug.** glam's quaternion-to-matrix and quaternion-vector multiplication are mathematically equivalent for a unit quaternion but execute different floating-point expressions. Godot's `get_rotation_quaternion` additionally orthonormalizes and handles reflected bases before extracting a quaternion. Thus native and published quaternion bits need not be identical. A native-axis substitution that improves an angular score while worsening rigidity is not justified; momentum's retained counterfactual evidence establishes precisely that limitation.

## Principled boundary for a future correction

A general repair would keep one rigid pose representation and separately preserve authored signed scale (or an explicitly supported affine residual), updating that scale only through legitimate external transform/shape changes and state restoration. It must preserve a consistent rotation/scale factorization, authored nonuniform and mirrored transforms, zero/singular-case behavior, collider dimensions and import/export lifecycle. Blanket unit-scale replacement or normalization of the complete scaled basis would change valid content.

This is a contract direction, not a selected implementation. The actual application oracles still fail; private-kernel angular conservation does not close them. Remaining inertia/impulse precision work may be necessary independently of scale feedback. Any candidate must retain the original numerical populations and prove scale/rigidity preservation as well as actual1910/3737 and source-bound native controls. No corrective code was written in this review.
