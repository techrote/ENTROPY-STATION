"""Error-aware Godot gates. A zero exit code alone does not establish success."""
from __future__ import annotations
import argparse, hashlib, json, os
from pathlib import Path
import platform, re, subprocess, sys, time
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
    receipt["source_commit"]=subprocess.check_output(["git","rev-parse","HEAD"],cwd=ROOT,text=True).strip()
    receipt["source_tree"]=subprocess.check_output(["git","rev-parse","HEAD^{tree}"],cwd=ROOT,text=True).strip()
    receipt["source_dirty"]=bool(subprocess.check_output(["git","status","--porcelain","--untracked-files=no"],cwd=ROOT,text=True).strip())
    receipt["godot_version"]=subprocess.check_output([args.godot,"--version"],text=True).strip()
    headless=[args.godot,"--headless","--audio-driver","Dummy","--path",str(ROOT)]
    receipt["tests"].append(run(headless+["--editor","--import"],"import",out,360))
    scripts=["tests/foundation/smoke.gd","tests/visual/compositor-smoke.gd",
             "tests/visual/compositor-streaming.gd","tests/visual/compositor-snapshots.gd",
             "tests/visual/foundry_import_smoke.gd",
             "tests/visual/fx_smoke.gd","tests/visual/exhibition_smoke.gd"]
    for script in scripts:
        receipt["tests"].append(run(headless+["--script",script],Path(script).stem,out,240))
    receipt["tests"].append(run([sys.executable,"tests/visual/foundry_validation_test.py"],"python-importer",out))
    receipt["tests"].append(run([sys.executable,"tests/visual/foundry_data_pipeline_test.py"],"data-pipeline",out))
    receipt["tests"].append(run([sys.executable,"tests/visual/fx_benchmark_check.py","--godot",args.godot,
        "--output",str(out/"benchmark-orchestration")],"benchmark-orchestration",out))
    receipt["tests"].append(run([sys.executable,"addons/entropy_authoring/validate_environment.py",
        "--project",str(ROOT),"--verify-index","--output",str(out/"asset-validation.json")],"actual-assets",out))
    if args.render:
        render_env=os.environ.copy()
        render_env["ES_VISUAL_EVIDENCE_DIR"]=str(out/"compositor")
        (out/"compositor").mkdir(exist_ok=True)
        (out/"fx").mkdir(exist_ok=True)
        (out/"exhibition").mkdir(exist_ok=True)
        base=[args.godot,"--audio-driver","Dummy","--path",str(ROOT),"--rendering-method","forward_plus","--rendering-driver","vulkan","--resolution","1920x1080"]
        rendered=[("compositor-render",base+["--script","tests/visual/compositor-render.gd"]),
                  ("fx-render",base+["--script","tests/visual/fx_render_probe.gd","--","--output="+str(out/"fx")]),
                  ("exhibition-render",base+["--script","tests/visual/exhibition_render_suite.gd","--","--output="+str(out/"exhibition")]),
                  ("exhibition-benchmark",base+["--disable-vsync","--script","presentation/telemetry/exhibition_benchmark.gd",
                   "--","--seconds=30","--warmup=3","--quality=balanced","--output="+str(out/"benchmark")])]
        for name,command in rendered:
            receipt["tests"].append(run(command,name,out,600,render_env))
    receipt["status"]="PASS" if all(t["passed"] for t in receipt["tests"]) else "FAIL"
    (out/"qualification.json").write_text(json.dumps(receipt,indent=2)+"\n")
    print(json.dumps({"status":receipt["status"],"tests":len(receipt["tests"]),"receipt":str(out/"qualification.json")}))
    return 0 if receipt["status"]=="PASS" else 1
if __name__=="__main__": raise SystemExit(main())

