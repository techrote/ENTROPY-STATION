"""Error-aware Godot gates. A zero exit code alone does not establish success."""
from __future__ import annotations
import argparse, hashlib, json, os
from pathlib import Path
import platform, re, subprocess, sys, time
from source_identity import snapshot_source
ROOT = Path(__file__).resolve().parents[2]
ERROR = re.compile(r"^(?:SCRIPT ERROR:|SHADER ERROR:|ERROR:)", re.MULTILINE)
def run(command, name, out, timeout=240, env=None):
    started=time.monotonic()
    try:
        p=subprocess.run(command,cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=timeout,env=env)
        log,code=p.stdout,p.returncode
    except subprocess.TimeoutExpired as error:
        log=error.stdout or ""
        if isinstance(log,bytes): log=log.decode("utf-8",errors="replace")
        code=-1
    (out/(name+".log")).write_text(log,encoding="utf-8")
    issues=ERROR.findall(log)
    passed=code==0 and not issues
    print(f"{name}: {'PASS' if passed else 'FAIL'}; exit={code}; engine_errors={len(issues)}",flush=True)
    if not passed: print(log[-12000:],flush=True)
    return {"name":name,"passed":passed,"returncode":code,"engine_error_count":len(issues),
            "elapsed_s":round(time.monotonic()-started,4),"command":command,
            "log":name+".log","log_sha256":hashlib.sha256(log.encode()).hexdigest()}
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--godot",default="godot")
    parser.add_argument("--output",type=Path,default=ROOT/"out"/"visual-evidence")
    parser.add_argument("--render",action="store_true")
    args=parser.parse_args()
    out=args.output.resolve();out.mkdir(parents=True,exist_ok=True)
    receipt={"schema_version":1,"host":platform.platform(),"tests":[],"target_hardware_acceptance":"NOT_QUALIFIED"}
    receipt["source_verification_start"]=snapshot_source(ROOT)
    receipt["source_commit"]=receipt["source_verification_start"]["source_commit"]
    receipt["source_tree"]=receipt["source_verification_start"]["source_tree"]
    receipt["source_dirty"]=not receipt["source_verification_start"]["canonical_source_clean"]
    receipt["godot_version"]=subprocess.check_output([args.godot,"--version"],text=True).strip()
    headless=[args.godot,"--headless","--audio-driver","Dummy","--path",str(ROOT)]
    manifests=sorted(ROOT.glob("content/architecture/*/environment.json"))
    donor_root=ROOT/"content"/"architecture"/"donor_fossil_exchange"
    donor_manifests=[donor_root/"intact.json",donor_root/"breached.json"] if donor_root.is_dir() else []
    preset=[sys.executable,"addons/entropy_authoring/apply_import_presets.py","--project",str(ROOT)]
    preset_paths=[str(p) for p in manifests+donor_manifests]
    receipt["tests"].append(run(preset+["--output",str(out/"import-presets-before.json")]+preset_paths,
                               "import-presets-apply",out))
    receipt["tests"].append(run(headless+["--editor","--import"],"import",out,360))
    receipt["tests"].append(run(preset+["--check","--output",str(out/"import-presets-after.json")]+preset_paths,
                               "import-presets-check",out))
    scripts=["tests/foundation/smoke.gd","tests/visual/compositor-smoke.gd",
             "tests/visual/compositor-streaming.gd","tests/visual/compositor-snapshots.gd",
             "tests/visual/compositor-inspection-smoke.gd",
             "tests/visual/foundry_import_smoke.gd",
             "tests/visual/fx_smoke.gd","tests/visual/fx_tug_smoke.gd","tests/visual/exhibition_smoke.gd",
             "tests/visual/exhibition_tug_smoke.gd"]
    for script in scripts:
        script_env=None
        if Path(script).stem == "exhibition_tug_smoke":
            script_env=os.environ.copy()
            script_env["ES_VISUAL_EVIDENCE_DIR"]=str(out/"tug-integration")
        receipt["tests"].append(run(headless+["--script",script],Path(script).stem,out,240,script_env))
    receipt["tests"].append(run([sys.executable,"tests/visual/source_identity_test.py"],"source-content-gate",out))
    receipt["tests"].append(run([sys.executable,"tests/visual/fx_trace_analysis_test.py"],"trace-analysis-integrity",out))
    receipt["tests"].append(run([sys.executable,"tests/visual/foundry_validation_test.py"],"python-importer",out))
    receipt["tests"].append(run([sys.executable,"tests/visual/foundry_data_pipeline_test.py","--godot",args.godot,
        "--receipt",str(out/"native-texture-precision.json")],"data-pipeline",out))
    receipt["tests"].append(run([sys.executable,"tests/visual/fx_benchmark_check.py","--godot",args.godot,
        "--output",str(out/"benchmark-orchestration")],"benchmark-orchestration",out))
    receipt["tests"].append(run([sys.executable,"addons/entropy_authoring/validate_environment.py",
        "--project",str(ROOT),"--verify-index","--output",str(out/"asset-validation.json")],"actual-assets",out))
    if donor_manifests:
        receipt["tests"].append(run([sys.executable,"addons/entropy_authoring/validate_environment.py",
            "--project",str(ROOT),"--verify-index","--output",str(out/"donor-validation.json")]+
            [str(p) for p in donor_manifests],"donor-assets",out))
    if args.render:
        render_env=os.environ.copy()
        render_env["ES_VISUAL_EVIDENCE_DIR"]=str(out/"compositor")
        (out/"compositor").mkdir(exist_ok=True)
        (out/"fx").mkdir(exist_ok=True)
        (out/"exhibition").mkdir(exist_ok=True)
        base=[args.godot,"--audio-driver","Dummy","--path",str(ROOT),"--rendering-method","forward_plus","--rendering-driver","vulkan","--resolution","1920x1080"]
        rendered=[("compositor-render",base+["--script","tests/visual/compositor-render.gd"]),
                  ("fx-render",base+["--script","tests/visual/fx_render_probe.gd","--","--output="+str(out/"fx")]),
                  ("tug-render",base+["--script","tests/visual/fx_tug_render_probe.gd","--","--output="+str(out/"tug")]),
                  ("exhibition-render",base+["--script","tests/visual/exhibition_render_suite.gd","--","--output="+str(out/"exhibition")]),
                  ("exhibition-benchmark",base+["--disable-vsync","--script","presentation/telemetry/exhibition_benchmark.gd",
                   "--","--seconds=30","--warmup=3","--quality=balanced","--output="+str(out/"benchmark")])]
        for name,command in rendered:
            receipt["tests"].append(run(command,name,out,600,render_env))
        if donor_manifests:
            donor_env=render_env.copy()
            donor_env["ES_VISUAL_EVIDENCE_DIR"]=str(out/"donor")
            receipt["tests"].append(run(base+["--script","tests/visual/compositor-donor-render.gd"],
                                       "compositor-donor-render",out,240,donor_env))
        motion_env=render_env.copy()
        motion_env["ES_VISUAL_EVIDENCE_DIR"]=str(out/"motion")
        receipt["tests"].append(run(base+["--script","tests/visual/compositor-motion-render.gd"],
                                   "compositor-motion-render",out,240,motion_env))
        inspection_env=render_env.copy()
        inspection_env["ES_VISUAL_EVIDENCE_DIR"]=str(out/"inspection")
        receipt["tests"].append(run(base+["--script","tests/visual/compositor-inspection-render.gd"],
                                   "compositor-inspection-render",out,240,inspection_env))
        tug_integration_env=render_env.copy()
        tug_integration_env["ES_VISUAL_EVIDENCE_DIR"]=str(out/"tug-integration")
        receipt["tests"].append(run(base+["--script","tests/visual/exhibition_tug_render.gd"],
                                   "exhibition-tug-render",out,240,tug_integration_env))
        authoring_env=render_env.copy()
        authoring_env["ES_FOUNDRY_EVIDENCE_DIR"]=str(out/"authoring")
        authoring_base=base.copy()
        authoring_base[authoring_base.index("--resolution")+1]="720x1080"
        receipt["tests"].append(run(authoring_base+["--script","tests/visual/foundry_dock_render.gd"],
                                   "foundry-dock-render",out,240,authoring_env))
    receipt["source_verification_end"]=snapshot_source(ROOT)
    verified=receipt["source_verification_end"]
    receipt["source_commit_end"]=verified["source_commit"]
    receipt["source_tree_end"]=verified["source_tree"]
    receipt["source_status_end"]=verified["raw_git_status"]
    receipt["source_unchanged"]=(not receipt["source_dirty"] and verified["canonical_source_clean"]
        and receipt["source_commit_end"]==receipt["source_commit"]
        and receipt["source_tree_end"]==receipt["source_tree"]
        and verified["canonical_inventory_sha256"]==receipt["source_verification_start"]["canonical_inventory_sha256"])
    receipt["tests"].append({"name":"source-identity","passed":receipt["source_unchanged"],
        "scope":"Committed source remains clean and identical through native import and qualification."})
    receipt["status"]="PASS" if all(t["passed"] for t in receipt["tests"]) else "FAIL"
    (out/"qualification.json").write_text(json.dumps(receipt,indent=2)+"\n")
    print(json.dumps({"status":receipt["status"],"tests":len(receipt["tests"]),"receipt":str(out/"qualification.json")}))
    return 0 if receipt["status"]=="PASS" else 1
if __name__=="__main__": raise SystemExit(main())

