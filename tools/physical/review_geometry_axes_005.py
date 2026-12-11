"""Read-only D061/D062 review of bounded geometry-axis candidates; no physics edits."""
from pathlib import Path
import argparse,hashlib,io,json,statistics,zipfile
from review_collision_artifacts_005 import COHORTS,read_observation,compare,write

class Prefix:
    def __init__(self,z,prefix):self.z,self.prefix=z,prefix
    def read(self,name):return self.z.read(self.prefix+name)

def digest(data):return hashlib.sha256(data).hexdigest()

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--artifacts',type=Path,required=True);p.add_argument('--d047',type=Path,required=True);p.add_argument('--output',type=Path,required=True);p.add_argument('--cost-metadata',type=Path);a=p.parse_args()
    final_costs=json.loads(a.cost_metadata.read_text()) if a.cost_metadata else {}
    assert digest(a.d047.read_bytes())=='8c6340be127502c8bae883518b70fe3f06966c04cdeec1ce51c95b32e87b2bf2'
    baseline=Prefix(zipfile.ZipFile(a.d047),'advanced/')
    old_path=a.artifacts/'16567994382.zip';assert digest(old_path.read_bytes())=='3d5e700d3252e545d8fb37d98f773c8c603d57d610deccfcd91064310c203361'
    with zipfile.ZipFile(old_path) as old:
        old_progress=json.loads(old.read('progress/observations.json'));old_by={s['case']:s for s in old_progress['scenarios']}
    rows=[]
    for identity,expected,label in [(16570921834,'f3a43da5e1e8aab5e906d1dc69b559ad8e529be026d8bd035a03c08e1c3d1b79','B+C'),(16570721574,'1cd277f7f6e4f80a9d88e7aa6d4686b97e3f54df8e221868125fc9cbc0f2d5b2','A+B+C')]:
        path=a.artifacts/(str(identity)+'.zip');assert digest(path.read_bytes())==expected
        with zipfile.ZipFile(path) as z:
            bound=json.loads(z.read('bound-replay.json'));build=json.loads(z.read('operational/operational-build.json'))
            assert build['source']['commit']=='f5c98f33856c180514333be5ce82432f26acb001' and not build['source']['dirty']
            inv=json.loads(z.read('operational/native-source-inventory.json'));assert digest(z.read('operational/native-source-inventory.json'))==build['native_source_inventory']['sha256']
            archive=bound['actual_derived_source_archive'];data=z.read(archive['path']);assert digest(data)==archive['sha256'] and len(data)==archive['bytes']
            with zipfile.ZipFile(io.BytesIO(data)) as source:
                for crate,files in inv.items():
                    for f in files:
                        data=source.read('sources/'+crate+'/'+f['path']);assert len(data)==f['bytes'] and digest(data)==f['sha256']
            assert digest(z.read('operational/'+build['binary']['path']))==build['binary']['sha256']
            row={'label':label,'artifact_id':identity,'artifact_bytes':path.stat().st_size,'artifact_sha256':expected,'source':build['source'],'native_inventory_sha256':build['native_source_inventory']['sha256'],'native_files_authenticated':sum(map(len,inv.values())),'source_archive':archive,'binary':build['binary'],'instruments':build['instruments'],'cohorts':[]}
            for cohort in COHORTS:
                obs=read_observation(z,cohort);comparison=compare(read_observation(baseline,cohort),obs,label,cohort);comparison['reference']='D047 actual Linux native source';name=label+'-'+cohort+'.json';write(a.output/name,comparison)
                row['cohorts'].append({'name':COHORTS[cohort][0],'checks':obs['checks'],'cases':obs['scenario_count'],'failures':obs['failures'],'raw_sha256':obs['raw_sha256'],'new_checks':len(comparison['regressed_checks']),'closed_checks':len(comparison['closed_checks']),'depth_increases':comparison['physical_depth_increases'],'comparison':name})
            predecessor_id=16567994382 if label=='B+C' else 16568890723
            predecessor_path=a.artifacts/(str(predecessor_id)+'.zip')
            assert digest(predecessor_path.read_bytes())=={16567994382:'3d5e700d3252e545d8fb37d98f773c8c603d57d610deccfcd91064310c203361',16568890723:'351a13bbc5d1752df681ce1ff6f36d3f4651fd6973404f5b625852266f719394'}[predecessor_id]
            predecessor=zipfile.ZipFile(predecessor_path)
            assert digest(predecessor.read('progress/raw.log'))==old_progress['raw_sha256']
            row['actual_predecessor_artifact']=predecessor_id
            row['predecessor_comparisons']=[]
            for cohort in COHORTS:
                change=compare(read_observation(predecessor,cohort),read_observation(z,cohort),label,cohort);change['reference']='B' if label=='B+C' else 'A+B'
                name=label+'-vs-predecessor-'+cohort+'.json';write(a.output/name,change);row['predecessor_comparisons'].append({'cohort':cohort,'new_failed_checks':len(change['regressed_checks']),'closed_checks':len(change['closed_checks']),'path':name})
            progress=json.loads(z.read('progress/observations.json'));assert digest(z.read('progress/raw.log'))==progress['raw_sha256']
            assert progress['scenario_count']==72 and progress['checks']==504 and len(progress['scenarios'])==72
            new_progress=[]
            for s in progress['scenarios']:
                prior=old_by[s['case']];assert s['checks'].keys()==prior['checks'].keys()
                for k,v in s['checks'].items():
                    if not v and prior['checks'][k]:new_progress.append({'case':s['case'],'check':k,'max_stall_ticks':s['longest_exact_pair_pose_stall_ticks'],'final_quarter_motion_m':s['final_quarter_actual_com_motion_m'],'expected_final_quarter_motion_m':s['final_quarter_expected_com_motion_m'],'peak_depth_m':s['peak_depth_m'],'peak_H':s['peak_angular_momentum_error']})
            write(a.output/(label+'-progress-vs-predecessor.json'),{'reference':'B/AB byte-identical additional72/504, not a D047 progress baseline','failures_before':old_progress['failures'],'failures_after':progress['failures'],'raw_sha256':progress['raw_sha256'],'newly_failed_checks':new_progress,'maximum_stall_ticks':max(s['longest_exact_pair_pose_stall_ticks'] for s in progress['scenarios'])})
            row['progress']={'checks':504,'cases':72,'failures':progress['failures'],'new_vs_actual_predecessor':len(new_progress),'maximum_stall_ticks':max(s['longest_exact_pair_pose_stall_ticks'] for s in progress['scenarios']),'raw_sha256':progress['raw_sha256'],'H_max':max(s['peak_angular_momentum_error'] for s in progress['scenarios'])}
            momentum=json.loads(z.read('original120/derived-momentum-observations.json'));assert digest(z.read('original120/raw.log'))==momentum['raw_sha256'];mb=json.loads(z.read('original120/derived-momentum-build.json'));assert digest(z.read('original120/derived-momentum-build.json'))==momentum['build_receipt_sha256'] and digest(z.read('original120/'+mb['binary']['path']))==mb['binary']['sha256']
            assert mb['explicit_cargo_target']=='entropy-original-momentum120005-native' and mb['original_native_feature_union_verified']
            assert digest(z.read('original120/native_momentum_probe.rs'))=='d38d6e3bb99f72b7c16bc87fc0a805101eb8b2f1cc49ad1a64a2f662eccfb4f8'
            row['original120']=bound['original_synchronized_momentum120'];row['geometry']=bound['independent_geometry_and_discovery'];row['query_contracts216']=bound['additional_prefix_query_contracts'];row['admission_query_work_original990']=bound['interval_admission_observations'];row['prefix_work_original990']=bound['safe_continuation_observations'];row['geometry_axis_work_original990']=bound['geometry_axis_observations'];row['matched_cost']=json.loads(z.read('matched-native-cost.json')) if 'matched-native-cost.json' in z.namelist() else {'status':'PENDING_SAME_RUN_FINAL_ARTIFACT'}
            if str(identity) in final_costs:
                metadata=final_costs[str(identity)];final_path=a.artifacts/(str(metadata['artifact_id'])+'.zip')
                assert final_path.stat().st_size==metadata['bytes'] and digest(final_path.read_bytes())==metadata['sha256']
                with zipfile.ZipFile(final_path) as final:
                    names=[name for name in z.namelist() if not name.endswith('/')]
                    assert all(final.read(name)==z.read(name) for name in names)
                    cost=json.loads(final.read('matched-native-cost.json'))
                assert cost['candidate_binary_sha256']==build['binary']['sha256']
                for measured in ['baseline','candidate']:
                    samples=[m['elapsed_s'] for m in cost['measurements'] if m['label']==measured and not m['warmup']]
                    assert len(samples)==4 and statistics.median(samples)==cost['medians_s'][measured]
                assert cost['candidate_to_baseline_median_ratio']==cost['medians_s']['candidate']/cost['medians_s']['baseline']
                name=label+'-matched-native-cost.json';write(a.output/name,cost)
                row['matched_cost']={'status':cost['status'],'final_artifact':metadata,'science_members_identical':len(names),'medians_s':cost['medians_s'],'candidate_to_baseline_median_ratio':cost['candidate_to_baseline_median_ratio'],'scope':cost['scope'],'receipt':name}
            selected={}
            for cohort,path in [('operational','operational/operational-observations.json'),('frame','additional/frame/observations.json'),('progress','progress/observations.json')]:
                for case in json.loads(z.read(path))['scenarios']:
                    if case['case'] in ['wren_yaw15_60hz','wren_yaw45_240hz','wren_yaw_tight_nearmiss_60hz','wren_yaw_tight_nearmiss_120hz','frame2_wren_yaw15_240hz','progress1_capsule_near_parallel_z001_1mps_240hz']:
                        selected[case['case']]={k:case.get(k) for k in ['checks','peak_depth_m','peak_angular_momentum_error','reaction_steps','longest_exact_pair_pose_stall_ticks','final_quarter_actual_com_motion_m','whole_second_actual_com_motion_m']}
            row['selected_case_records']=selected;rows.append(row)
    write(a.output/'director-receipt.json',{'schema_version':1,'source':'f5c98f33856c180514333be5ce82432f26acb001','run':48876415279,'disposition':'D061_D062_REJECT_BC_AND_ABC_NO_WRAPPER','artifacts':rows,'independent_peer_review':{'commit':'416fba03ceef87c1f708539928b0ed3701bfe2de','path':'docs/physics/evidence/momentum-completion-002/geometry-axis-native-review/director-review.json','scope':'Exact source, unique original120/progress/query executable identities, selected physical records;14/20 original120 records unchanged from B/AB and six changed, with114 positive checks and expected gyro controls preserved'},'decision':'The axis union closes the targeted60/120Hz near-miss reactions but preserves239-tick selected capsule stalls and50/504 progress adversity. Both independent variants are rejected; D055 portable application pair remains selected.','limits':['All original populations and thresholds unchanged; original120/990 and additional504/216 remain distinct','D047 has no matched progress504 execution; comparison of progress checks is explicitly against B/AB','Native query and complete geometry-axis/projection counters cover original198/990 only. Counts represent actual calls, not GJK inner iterations; matched runtime includes all executed work. These are not candidate-discovery counts or app/frame time','Each timing ratio compares its candidate and D047 on one worker; B+C and A+B+C used different workers, so their absolute times and ratios are not a matched inter-variant speed ranking','No complete CCD held-time claim from uninstrumented records; D059 observer-only actual held-time measurement belongs to frozenB, not C','Both initial E0689 compiler failures remain at ci-causal-010-first-build with complete source inventories','Positive current capsule gap does not prove the endpoint GJK Impact classification false under angular motion; the demonstrated certificate direction insufficiency and remaining C stalls are retained separately']})
    print('D061/D062 science evidence authenticated and written',len(rows))
if __name__=='__main__':main()
