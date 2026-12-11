"""Authenticate rejected008 results, keeping replacement failures and harness gaps."""
from __future__ import annotations
import argparse
import collections
import hashlib
import json
from pathlib import Path
import zipfile
from review_collision_artifacts_005 import COHORTS, compare, write, read_observation
from native_momentum_probe import EXPECTED_CASES, PROBE_SOURCE_SHA256

ARTIFACTS = {
    16561079653: ("D021-spin-control", "6182fe0b2b52d754a589125737cf8f23a0a4700b", "6cdc445c0f609dc22955663c3a54a4023678fd09bd4b1b5ecc6cafa2a182ed14"),
    16561678528: ("normal-rotation-continuation-v3-spin", "79eff58b3f8337adaf69ca6e03e2aa29845264a7", "0ca146af39bd18f0cb1d0df705a494285a8cda2591c1c5fd89dbdc21becb4687"),
    16561154606: ("scoped-capsule-normal-rotation-continuation-v3-spin", "79eff58b3f8337adaf69ca6e03e2aa29845264a7", "9a55883f04871806893e3cc012dae06a5fc60c6101a8cde1abe5a0703cac38fa"),
}


def digest(data):return hashlib.sha256(data).hexdigest()


def tagged(data,prefix):
    return [json.loads(l[len(prefix):]) for l in data.decode().splitlines() if l.startswith(prefix)]


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--artifacts",type=Path,required=True);parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args()
    COHORTS["progress"]=("additional72 common-velocity contact progress / 504","progress/observations.json","progress/raw.log",72,504)
    opened={}
    for aid,(_,_,sha) in ARTIFACTS.items():
        path=args.artifacts/(str(aid)+".zip");assert digest(path.read_bytes())==sha;opened[aid]=zipfile.ZipFile(path)
    reference={name:read_observation(opened[16561079653],name) for name in COHORTS}
    receipt=dict(schema_version=1,disposition="D050_REJECTED_PHYSICAL_VARIANTS",population_and_tolerance_changes=False,
        comparison_reference_artifact=16561079653,artifacts=[],decision="No aggregate score overrides a new no-response/frozen-motion check or worsened adverse penetration.")
    for aid,(label,source,sha) in ARTIFACTS.items():
        z=opened[aid];build=json.loads(z.read("operational/operational-build.json"));bound=json.loads(z.read("bound-replay.json"))
        assert build["source"]["commit"]==source and not build["source"]["dirty"]
        inv=z.read("operational/native-source-inventory.json");assert digest(inv)==build["native_source_inventory"]["sha256"]
        assert build["native_source_inventory"]["verified_before_and_after_build"]
        assert digest(z.read("operational/"+build["binary"]["path"]))==build["binary"]["sha256"]
        row=dict(artifact_id=aid,source=source,artifact_sha256=sha,variant=label,workflow_completion=bound["status"],
            workflow_failure=bound.get("failure"),native_inventory_sha256=digest(inv),actual_native_files=sum(map(len,json.loads(inv).values())),
            cohorts=[],query_counts=bound.get("safe_continuation_observations"),normal_refresh_counts=bound.get("normal_cache_observations"))
        for name,meta in COHORTS.items():
            obs=read_observation(z,name);physical=tagged(z.read(meta[2]),"ES_NATIVE_OPERATIONAL005 ")
            assert len(physical)==meta[3] and len({s["case"] for s in physical})==meta[3]
            assert sum(len(s["checks"]) for s in physical)==meta[4]
            assert sum(not v for s in physical for v in s["checks"].values())==obs["failures"]
            comparison=compare(reference[name],obs,label,name)
            if aid!=16561079653:write(args.output/(label+"-"+name+"-vs-control.json"),comparison)
            result=dict(test_name=meta[0],scenarios=meta[3],checks=meta[4],failures=obs["failures"],
                incoming_control_failures=obs["incoming_control_failures"],raw_sha256=obs["raw_sha256"],
                newly_failed_checks=len(comparison["regressed_checks"]),closed_checks=len(comparison["closed_checks"]))
            if name=="progress":
                result.update(longest_frozen_ticks=max(s["longest_exact_pair_pose_stall_ticks"] for s in obs["scenarios"]),
                    motion_failures=[dict(case=s["case"],checks={k:v for k,v in s["checks"].items() if not v},
                        longest_frozen_ticks=s["longest_exact_pair_pose_stall_ticks"],
                        actual_final_quarter_com_motion_m=s["final_quarter_actual_com_motion_m"],
                        expected_final_quarter_com_motion_m=s["final_quarter_expected_com_motion_m"])
                        for s in obs["scenarios"] if any(not v for k,v in s["checks"].items() if k not in reference["operational"]["scenarios"][0]["checks"])])
            row["cohorts"].append(result)
        m=json.loads(z.read("original120/derived-momentum-observations.json"));raw=z.read("original120/raw.log")
        assert m["raw_sha256"]==digest(raw) and m["original_probe_sha256"]==PROBE_SOURCE_SHA256
        scenarios=tagged(raw,"ES_NATIVE_MOMENTUM ");assert {s["case"] for s in scenarios}==EXPECTED_CASES and len(scenarios)==20
        assert all(len(s["checks"])==6 for s in scenarios)
        row["original20_momentum120"]={k:m[k] for k in ("checks","failures","unexpected_failures","deliberate_gyro_disabled_negative_control_preserved","raw_sha256","original_probe_sha256")}
        if aid!=16561079653:
            q=json.loads(z.read("query-contract/build.json"));old=json.loads(z.read("original120/derived-momentum-build.json"))
            wrong=z.read("query-contract/raw.log")
            assert q["binary"]["sha256"]==old["binary"]["sha256"]
            assert digest(z.read("query-contract/"+q["binary"]["path"]))==q["binary"]["sha256"]
            assert len(tagged(wrong,"ES_NATIVE_CONTINUATION_CONTRACT005 "))==0
            assert len(tagged(wrong,"ES_NATIVE_MOMENTUM "))==20
            row["query_contract_harness_failure"]=dict(status="NO_QUERY_CONTRACT_QUALIFICATION",expected_scenarios=54,expected_checks=216,
                actual_output_tag="ES_NATIVE_MOMENTUM",actual_scenarios=20,stale_binary_sha256=q["binary"]["sha256"],
                same_bytes_as_previous_original120=True,raw_sha256=digest(wrong),
                cause="Copied Cargo package/default target identity reused original120 executable; tag/count guard correctly rejected it.",
                correction="Separate explicit query-contract bin in frozen observer009 retry; old failure retained.")
        receipt["artifacts"].append(row)
    receipt["counter_semantics"]="Legacy zero_time_candidates label counts all prefix attempts, including positive-root certification; it is not a count of zero proxy roots. Actual post-solve held time is independently observed in009."
    write(args.output/"rejected-receipt.json",receipt)
    print(json.dumps({"receipt":str(args.output/"rejected-receipt.json"),"artifacts":len(receipt["artifacts"]),"disposition":receipt["disposition"]}))


if __name__=="__main__":main()
