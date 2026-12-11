"""D059 read-only tracing of exact rejected interval admission; no physical change."""
from pathlib import Path
import hashlib
from native_collision_observer_005 import emit,once

EXPECTED={
    'src/dynamics/ccd/sweeps.rs':'8420fb525bac7460d8aec6b02bb861a2c2632b6abf226a33980c5fdd453afe3e',
    'src/dynamics/ccd/ccd_solver.rs':'a350842c39aedc75513616b6ae329ea7b21cd91d1f2e97bdfdfa9cb14ed7e4c1',
}
MACRO=r'''
#[cfg(all(debug_assertions,feature="std"))]
static ENTROPY_DIAGNOSTIC_ROWS: core::sync::atomic::AtomicU64=core::sync::atomic::AtomicU64::new(0);
macro_rules! entropy_diagnostic {
    ($format:literal $(,$arg:expr)* $(,)?) => {{
        #[cfg(all(debug_assertions,feature="std"))]
        if ::std::env::var_os("ES_CCD_DIAGNOSTIC").is_some()
            && ENTROPY_DIAGNOSTIC_ROWS.fetch_add(1,core::sync::atomic::Ordering::Relaxed)<20000 {
            ::std::eprintln!(concat!("ES_CCD_DIAGNOSTIC ",$format) $(,$arg)*);
        }
    }};
}
'''

def apply_observer(crate:Path):
    original={n:(crate/n).read_bytes() for n in EXPECTED}
    for n,b in original.items():
        if hashlib.sha256(b).hexdigest()!=EXPECTED[n]:raise RuntimeError('D059 requires exact frozen B bytes: '+n)
    text=original['src/dynamics/ccd/sweeps.rs'].decode()
    text=once(text,'use crate::alloc_prelude::*;',MACRO+'\nuse crate::alloc_prelude::*;')
    marker='        // Confirm an impact of the UNINFLATED physical shapes over the full'
    fields={'dt':'dt','post_solve':'mode == PseudoHitMode::Record','body1':'handle.into_raw_parts().0','body2':'parent2.handle.into_raw_parts().0','limit':'limit','start1':'start.translation.to_array()','end1':'end.translation.to_array()','q1':'start.rotation.to_array()','q1_end':'end.rotation.to_array()','start2':'start2.translation.to_array()','end2':'end2.translation.to_array()','q2':'start2.rotation.to_array()','q2_end':'end2.rotation.to_array()'}
    text=once(text,marker,emit('pair_candidate',fields,'        ')+marker)
    marker='            match physical_hit {'
    text=once(text,marker,emit('physical_admission_return',{'result':('format!("{:?}",physical_hit)',)},'            ')+marker)
    marker='    match dispatcher.intersection_test(&relative(0.0),shape1,shape2) {'
    text=once(text,marker,'    let observed_initial=dispatcher.intersection_test(&relative(0.0),shape1,shape2);\n'+emit('admission_initial',{'result':('format!("{:?}",observed_initial)',),'relative_translation':'relative(0.0).translation.to_array()','relative_rotation':'relative(0.0).rotation.to_array()'})+'    match observed_initial {')
    marker='    if matches!(dispatcher.intersection_test(&relative(1.0),shape1,shape2),Ok(result) if result.intersecting) {'
    text=once(text,marker,'    let observed_endpoint=dispatcher.intersection_test(&relative(1.0),shape1,shape2);\n'+emit('admission_endpoint',{'result':('format!("{:?}",observed_endpoint)',)})+'    if matches!(observed_endpoint,Ok(result) if result.intersecting) {')
    marker='        match dispatcher.closest_points(&pos12,shape1,shape2,margin) {'
    text=once(text,marker,'        let observed_interval_query=dispatcher.closest_points(&pos12,shape1,shape2,margin);\n'+emit('interval_query',{'lo':'lo','hi':'hi','mid':'mid','prefix':'prefix','result':('format!("{:?}",observed_interval_query)',)},'        ')+'        match observed_interval_query {')
    marker='    let clearance=minimum-first-second-roundoff;'
    text=once(text,marker,marker+'\n'+emit('interval_plane',{'lo':'lo','hi':'hi','minimum':'minimum','support1':'first','support2':'second','raw_clearance':'minimum-first-second','roundoff':'roundoff','clearance':'clearance','axis':'axis'}).rstrip())
    marker='        // Some(0) is a conservative hold after a certified future collision.'
    text=once(text,marker,emit('caller_choice',{'dt':'dt','post_solve':'mode == PseudoHitMode::Record','body1':'handle.into_raw_parts().0','body2':'parent2.handle.into_raw_parts().0','rotating':'rotating','proxy_fraction':'hit.fraction','accepted':('format!("{:?}",accepted)',)},'        ')+marker)
    text=once(text,'    let accept = |fraction: Real| {','    let accept = |fraction: Real| {\n'+emit('prefix_return',{'fraction':'fraction','limit':'limit','first_prefix':'first_prefix'},'        ').rstrip())
    marker='    let margin=scale+speed+roundoff;'
    text=once(text,marker,emit('prefix_parameters',{'speed':'speed','roundoff':'roundoff','scale':'scale','coordinate':'coordinate','limit':'limit','first_prefix':'first_prefix'})+marker)
    marker='        if !clearance.is_finite() || clearance<=0.0 { return accept(last_separated); }'
    text=once(text,marker,emit('prefix_clearance',{'fraction':'fraction','last_separated':'last_separated','clearance':'clearance','roundoff':'roundoff','axis':'axis.to_array()','support1':'a.to_array()','support2':'b.to_array()'},'        ')+marker)
    output={'src/dynamics/ccd/sweeps.rs':text}
    text=original['src/dynamics/ccd/ccd_solver.rs'].decode()
    text=once(text,'use crate::alloc_prelude::*;',MACRO+'\nuse crate::alloc_prelude::*;')
    for results in ('all_results','bullet_results'):
        marker='Self::apply_clamps(bodies, &'+results+');'
        logging='for observed_result in &'+results+' {\n            let observed_body=&bodies[observed_result.handle];\n'+emit('actual_ccd_clamp',{'dt':'dt','body':'observed_result.handle.into_raw_parts().0','fraction':'observed_result.fraction','start':'observed_body.pos.position.translation.to_array()','start_q':'observed_body.pos.position.rotation.to_array()','predicted':'observed_body.pos.next_position.translation.to_array()','predicted_q':'observed_body.pos.next_position.rotation.to_array()','velocity':'observed_body.vels.linvel.to_array()','omega':'observed_body.vels.angvel.to_array()'},'            ')+'        }\n        '
        text=once(text,marker,logging+marker)
    output['src/dynamics/ccd/ccd_solver.rs']=text
    rows=[]
    for name,text in output.items():
        (crate/name).write_text(text);rows.append({'path':name,'before_sha256':EXPECTED[name],'after_sha256':hashlib.sha256(text.encode()).hexdigest(),'change':'Read-only logging; at most20000 rows per native module per process; exact physical-record identity required'})
    return rows
