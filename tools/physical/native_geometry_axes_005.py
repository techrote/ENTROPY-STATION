"""Use a bounded union of primitive-derived separating axes under unchanged proofs."""
from pathlib import Path
import hashlib
from native_collision_005 import _record_patch,_replace_once,FRAGMENTS
PREDECESSOR='8420fb525bac7460d8aec6b02bb861a2c2632b6abf226a33980c5fdd453afe3e'
def apply_geometry_axes(source:Path,reports:Path):
    path=source/'src/dynamics/ccd/sweeps.rs';original=path.read_bytes()
    if hashlib.sha256(original).hexdigest()!=PREDECESSOR:raise RuntimeError('Geometry-axis donor requires exact compiled rejectedB sweep')
    text=original.decode();fragment=FRAGMENTS/'geometry_axes.rs.inc';marker='// Admission has three geometric outcomes and a distinct initial-contact path.'
    text=_replace_once(text,marker,fragment.read_text()+'\n'+marker)
    before='''        let Some(axis)=(pos12*p2-p1).try_normalize() else { return accept(last_separated); };
        let a=support1.local_support_point(axis);
        let b=support2.local_support_point(pos12.rotation.inverse()*-axis);
        let clearance=(pos12*b-a).dot(axis)-roundoff;'''
    after='''        let point_certificate=|direction:Vector| {
            entropy_geometry_count(2,1);
            let Some(axis)=direction.try_normalize() else {return Real::NEG_INFINITY;};
            entropy_geometry_count(3,2);
            let a=support1.local_support_point(axis);
            let b=support2.local_support_point(pos12.rotation.inverse()*-axis);
            (pos12*b-a).dot(axis)-roundoff
        };
        // Preserve an existing GJK-axis proof byte-for-byte in arithmetic.
        let mut clearance=point_certificate(pos12*p2-p1);
        if !clearance.is_finite() || clearance<=0.0 {
            for world_axis in entropy_geometry_axes(shape1,&pose1,shape2,&pose2) {
                let candidate=point_certificate(pose1.rotation.inverse()*world_axis);
                if candidate.is_finite() && candidate>clearance {clearance=candidate;}
            }
        }'''
    text=_replace_once(text,before,after)
    before='''                if entropy_interval_plane_separated(shape1,sweep1,shape2,sweep2,lo,hi,axis) {'''
    after='''                let mut separated=entropy_interval_plane_separated(shape1,sweep1,shape2,sweep2,lo,hi,axis);
                if !separated {
                    let pose1=sweep1.transform_at(mid);let pose2=sweep2.transform_at(mid);
                    for candidate in entropy_geometry_axes(shape1,&pose1,shape2,&pose2) {
                        if entropy_interval_plane_separated(shape1,sweep1,shape2,sweep2,lo,hi,candidate) {
                            separated=true;break;
                        }
                    }
                }
                if separated {'''
    text=_replace_once(text,before,after)
    before='''    let raw=world_axis.to_array().map(f64::from);'''
    text=_replace_once(text,before,'    entropy_geometry_count(4,1);\n'+before)
    before='''    let mut q1 = sweep.q1.to_array().map(f64::from);'''
    text=_replace_once(text,before,'    entropy_geometry_count(5,1);\n'+before)
    row=_record_patch(path,original,text.encode(),reports,'rapier3d-geometry-axis-certificates')
    row.update(disposition='D060_NATIVE_QUALIFICATION_ONLY',fragment_sha256=hashlib.sha256(fragment.read_bytes()).hexdigest(),maximum_generated_axes_per_call=16,
        existing_GJK_axis_first=True,geometry_axes_require_unchanged_point_or_interval_support_proof=True,
        roundoff_and_speed_bounds_changed=False,physical_shapes_tolerances_native8substeps_changed=False,
        uncertainty_no_hit_conversion=False,maximum_admission_and_prefix_queries_each=96,
        additional_work_counters=['generation_calls','axes_generated','prefix_axis_tests','prefix_support_calls','interval_axis_tests','rational_projection_bounds'])
    return row
