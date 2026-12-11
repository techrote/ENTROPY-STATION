"""Interleave authenticated original990 executables on one worker; no acceptance from timing."""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import statistics
import subprocess
import time
from install_dependencies import sha256
from native_collision_campaign_005 import write_json


def load_executable(directory: Path):
    replay_path=directory / "bound-replay.json"
    replay=json.loads(replay_path.read_text()) if replay_path.exists() else None
    observations=json.loads((directory / "operational/operational-observations.json").read_text())
    build=json.loads((directory / "operational/operational-build.json").read_text())
    if replay is None:
        replay={"source":build["source"],"experimental_derivation":build["experimental_derivation"],"native_binding":build["native_source_binding"]}
    if sha256(directory / "operational/operational-build.json")!=observations["build_receipt_sha256"]:
        raise RuntimeError("Cost input build receipt identity differs")
    binary=directory / "operational" / build["binary"]["path"]
    if sha256(binary)!=build["binary"]["sha256"]:
        raise RuntimeError("Cost input native executable identity differs")
    if (observations["scenario_count"],observations["checks"])!=(198,990):
        raise RuntimeError("Cost input is not the original198/990 population")
    # Artifact extraction can drop execute permission; bytes are authenticated
    # above and reauthenticated below. This does not change the executable.
    binary.chmod(binary.stat().st_mode | 0o100)
    return replay,observations,build,binary


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline",type=Path,required=True)
    parser.add_argument("--candidate",type=Path,required=True)
    parser.add_argument("--output",type=Path,required=True)
    parser.add_argument("--baseline-kind",choices=("d021-control","d047-application"),default="d021-control")
    args=parser.parse_args()
    base=load_executable(args.baseline.resolve());candidate=load_executable(args.candidate.resolve())
    expected_source={"d021-control":"7a283673f2c8570d5b9ddad6577d542ad00a1ea2","d047-application":"66acdfbf22240e1f3ab88556cea5fd73db5d6397"}[args.baseline_kind]
    if args.baseline_kind=="d047-application" and base[2]["binary"]["sha256"]!="ab2be65f06c6f280821206928ab950cba3ca56488f31210a68a3aef2947696e4":
        raise RuntimeError("D047 original990 timing binary differs from frozen authenticated Linux application artifact")
    if base[0]["source"]["commit"]!=expected_source or base[0].get("experimental_derivation")!="none":
        raise RuntimeError("Matched baseline differs from authenticated frozen original990 binary")
    binding=candidate[0].get("baseline_native_binding",candidate[0].get("native_binding"))
    for key in ("manifest_sha256","build_receipt_sha256","source_inventory_sha256"):
        if base[0]["native_binding"][key]!=binding[key]:
            raise RuntimeError("Matched cost executables have different native baseline lineage")
    env=os.environ.copy();env.update(ES_OPERATIONAL_COHORT="operational",ES_OPERATIONAL_RECYCLING="selected-default",ES_COLLISION_EXTRA_ENTRY="")
    rows=[]
    # One warmup per executable followed by four balanced interleaved pairs.
    for cycle in range(5):
        order=[("baseline",base),("candidate",candidate)]
        if cycle%2:order.reverse()
        for label,item in order:
            start=time.perf_counter()
            run=subprocess.run([str(item[3])],env=env,cwd=item[3].parent,stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,timeout=240)
            elapsed=time.perf_counter()-start
            expected=int(item[1]["failures"]>0)
            if run.returncode!=expected:raise RuntimeError("Matched cost scientific exit changed: "+label)
            rows.append({"cycle":cycle,"warmup":cycle==0,"label":label,"elapsed_s":elapsed,"actual_exit":run.returncode,"stderr":run.stderr.decode(errors="replace")})
    values={label:[r["elapsed_s"] for r in rows if r["label"]==label and not r["warmup"]] for label in ("baseline","candidate")}
    for item in (base,candidate):
        if sha256(item[3])!=item[2]["binary"]["sha256"]:raise RuntimeError("Cost input executable changed")
    report={"schema_version":1,"status":"COMPLETE_MATCHED_NATIVE_FIXTURE_TIMING",
        "scope":"Same-worker balanced sequential original198/990 executable timing, one thread, JSON serialized then discarded; debug query counters included where compiled; not an app/frame-time, release-throughput or physical qualification claim",
        "baseline_binary_sha256":base[2]["binary"]["sha256"],"candidate_binary_sha256":candidate[2]["binary"]["sha256"],
        "baseline_source":base[0]["source"],"candidate_source":candidate[0]["source"],"candidate_derivation":candidate[0].get("experimental_derivation"),
        "measurements":rows,"medians_s":{k:statistics.median(v) for k,v in values.items()},
        "candidate_to_baseline_median_ratio":statistics.median(values["candidate"])/statistics.median(values["baseline"])}
    write_json(args.output,report)
    print(json.dumps({k:report[k] for k in ("status","candidate_derivation","medians_s","candidate_to_baseline_median_ratio")}),flush=True)


if __name__=="__main__":main()
