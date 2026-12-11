"""Read-only D058 review of frozen interval candidates; no executable or oracle edits."""
from pathlib import Path
import argparse,hashlib,io,json,zipfile
from review_collision_artifacts_005 import COHORTS,read_observation,compare,write

class Prefix:
    def __init__(self,z,prefix):self.z,self.prefix=z,prefix
    def read(self,name):return self.z.read(self.prefix+name)

def digest(data):return hashlib.sha256(data).hexdigest()

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--artifacts',type=Path,required=True);p.add_argument('--d047',type=Path,required=True);p.add_argument('--output',type=Path,required=True);a=p.parse_args()
    assert digest(a.d047.read_bytes())=='8c6340be127502c8bae883518b70fe3f06966c04cdeec1ce51c95b32e87b2bf2'
    baseline=Prefix(zipfile.ZipFile(a.d047),'advanced/')
    old_path=a.artifacts/'16561154606.zip';assert digest(old_path.read_bytes())=='9a55883f04871806893e3cc012dae06a5fc60c6101a8cde1abe5a0703cac38fa'
    with zipfile.ZipFile(old_path) as old:
        old_progress=json.loads(old.read('progress/observations.json'));old_by={s['case']:s for s in old_progress['scenarios']}
    rows=[]
    for identity,expected,label in [(16567994382,'3d5e700d3252e545d8fb37d98f773c8c603d57d610deccfcd91064310c203361','B-only'),(16568890723,'351a13bbc5d1752df681ce1ff6f36d3f4651fd6973404f5b625852266f719394','A-plus-B')]:
        path=a.artifacts/(str(identity)+'.zip');assert digest(path.read_bytes())==expected
        with zipfile.ZipFile(path) as z:
            bound=json.loads(z.read('bound-replay.json'));build=json.loads(z.read('operational/operational-build.json'))
            assert build['source']['commit']=='9ece5bffa933b27673b71e36f056230c7ea3df0e' and not build['source']['dirty']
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
            progress=json.loads(z.read('progress/observations.json'));assert digest(z.read('progress/raw.log'))==progress['raw_sha256']
            assert progress['scenario_count']==72 and progress['checks']==504 and len(progress['scenarios'])==72
            new_progress=[]
            for s in progress['scenarios']:
                prior=old_by[s['case']];assert s['checks'].keys()==prior['checks'].keys()
                for k,v in s['checks'].items():
                    if not v and prior['checks'][k]:new_progress.append({'case':s['case'],'check':k,'max_stall_ticks':s['longest_exact_pair_pose_stall_ticks'],'final_quarter_motion_m':s['final_quarter_actual_com_motion_m'],'expected_final_quarter_motion_m':s['final_quarter_expected_com_motion_m'],'peak_depth_m':s['peak_depth_m'],'peak_H':s['peak_angular_momentum_error']})
            write(a.output/(label+'-progress-vs-rejected79.json'),{'reference':'rejected79 same additional72/504, not a D047 progress baseline','failures_before':old_progress['failures'],'failures_after':progress['failures'],'raw_sha256':progress['raw_sha256'],'newly_failed_checks':new_progress,'maximum_stall_ticks':max(s['longest_exact_pair_pose_stall_ticks'] for s in progress['scenarios'])})
            row['progress']={'checks':504,'cases':72,'failures':progress['failures'],'new_vs_rejected79':len(new_progress),'maximum_stall_ticks':max(s['longest_exact_pair_pose_stall_ticks'] for s in progress['scenarios']),'raw_sha256':progress['raw_sha256'],'H_max':max(s['peak_angular_momentum_error'] for s in progress['scenarios'])}
            momentum=json.loads(z.read('original120/derived-momentum-observations.json'));assert digest(z.read('original120/raw.log'))==momentum['raw_sha256'];mb=json.loads(z.read('original120/derived-momentum-build.json'));assert digest(z.read('original120/derived-momentum-build.json'))==momentum['build_receipt_sha256'] and digest(z.read('original120/'+mb['binary']['path']))==mb['binary']['sha256']
            assert mb['explicit_cargo_target']=='entropy-original-momentum120005-native' and mb['original_native_feature_union_verified']
            assert digest(z.read('original120/native_momentum_probe.rs'))=='d38d6e3bb99f72b7c16bc87fc0a805101eb8b2f1cc49ad1a64a2f662eccfb4f8'
            row['original120']=bound['original_synchronized_momentum120'];row['geometry']=bound['independent_geometry_and_discovery'];row['query_contracts216']=bound['additional_prefix_query_contracts'];row['admission_query_work_original990']=bound['interval_admission_observations'];row['prefix_work_original990']=bound['safe_continuation_observations'];row['matched_cost']=json.loads(z.read('matched-native-cost.json'));rows.append(row)
    write(a.output/'director-receipt.json',{'schema_version':1,'source':'9ece5bffa933b27673b71e36f056230c7ea3df0e','run':48872064148,'disposition':'D058_REJECT_B_AND_AB_NO_WRAPPER','artifacts':rows,'decision':'Reduced penetration is accompanied by frozen motion, new near-miss reactions and large matched query cost. No global or scoped physical selection.','limits':['All original populations and thresholds unchanged; original120/990 and additional504/216 remain distinct','D047 has no matched progress504 execution; comparison of37 new checks is explicitly against rejected79','Native query counts cover original198/990 only; they are not indexed candidate counts or app/frame-time measurements','No complete CCD held-time claim from uninstrumented records; D059 observer-only replay is separate','Both initial E0689 compiler failures remain at ci-causal-010-first-build with complete source inventories']})
    print('D058 evidence authenticated and written',len(rows))
if __name__=='__main__':main()
