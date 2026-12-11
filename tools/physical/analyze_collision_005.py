"""Summarize synchronized native capsule trajectories without changing a gate."""
from __future__ import annotations
import argparse
import hashlib
import json
import math
from pathlib import Path


def add(a,b):return [x+y for x,y in zip(a,b)]
def sub(a,b):return [x-y for x,y in zip(a,b)]
def scale(a,s):return [x*s for x in a]
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def clamp(value):return max(0.0,min(1.0,value))


def segment_distance(p1,q1,p2,q2):
    """Finite-segment closest distance in f64, including parallel/point limits."""
    d1,d2,r=sub(q1,p1),sub(q2,p2),sub(p1,p2)
    a,e,f=dot(d1,d1),dot(d2,d2),dot(d2,r)
    if a<=1e-20 and e<=1e-20:return math.sqrt(dot(r,r))
    if a<=1e-20:s,t=0.0,clamp(f/e)
    else:
        c=dot(d1,r)
        if e<=1e-20:s,t=clamp(-c/a),0.0
        else:
            b=dot(d1,d2);denominator=a*e-b*b
            s=clamp((b*f-c*e)/denominator) if denominator>1e-20 else 0.0
            t=(b*s+f)/e
            if t<0.0:s,t=clamp(-c/a),0.0
            elif t>1.0:s,t=clamp((b-c)/a),1.0
    delta=sub(add(p1,scale(d1,s)),add(p2,scale(d2,t)))
    return math.sqrt(dot(delta,delta))


def parse(path):
    rows=[json.loads(line.split(" ",1)[1]) for line in path.read_text().splitlines()
          if line.startswith("ES_NATIVE_MOMENTUM ")]
    if len(rows)!=20 or len({row["case"] for row in rows})!=20:
        raise ValueError("Expected all 20 unique original native scenarios")
    return {row["case"]:row for row in rows}


def capsule_summary(scenario):
    radius=scenario["size_m"][0]*0.5
    half_segment=scenario["size_m"][1]*0.5-radius
    overlaps=[]
    for sample in scenario["trajectory"]:
        endpoints=[]
        for side in ("a","b"):
            body=sample[side];position=body["position_m"];axis=body["orientation_basis_columns"][1]
            endpoints.extend([sub(position,scale(axis,half_segment)),add(position,scale(axis,half_segment))])
        overlaps.append(max(0.0,2*radius-segment_distance(*endpoints)))
    first_contact=next((sample for sample in scenario["trajectory"] if sample["contacts"]["active"]),None)
    initial=scenario["trajectory"][0]
    return {"case":scenario["case"],"physics_hz":scenario["physics_hz"],"samples":len(overlaps),
        "peak_sampled_overlap_m":max(overlaps),"final_sampled_overlap_m":overlaps[-1],
        "original_overlap_limit_m":0.005,"passes_original_sampled_overlap_bound":max(overlaps)<=0.005,
        "first_contact_angular_velocity_a_rad_s":first_contact["a"]["angular_velocity_rad_s"] if first_contact else None,
        "requested_each_speed_m_s":scenario["speed_m_s_each"],
        "measured_initial_velocity_a_m_s":initial["a"]["linear_velocity_m_s"],
        "measured_initial_velocity_b_m_s":initial["b"]["linear_velocity_m_s"],
        "final_angular_error_kg_m2_s":scenario["final_physical_angular_error_kg_m2_s"],
        "original_angular_limit_kg_m2_s":scenario["angular_momentum_limit_kg_m2_s"],
        "original_native_checks":scenario["checks"],"settings":scenario["settings"],
        "scope":"actual capsule segment surface distance at completed native steps; continuous between-sample capsule nonpenetration is not certified"}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference",type=Path,required=True)
    parser.add_argument("--candidate",type=Path,required=True)
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args();before,after=parse(args.reference),parse(args.candidate)
    selected=[key for key,row in before.items() if row["profile"]=="capsule" and row["collisions"]]
    if len(selected)!=3:raise ValueError("Expected the three original colliding capsule rates")
    result={"schema_version":1,"disposition":"EXPERIMENTAL_HOLD","native_scenarios_each":20,
        "reference_log_sha256":hashlib.sha256(args.reference.read_bytes()).hexdigest(),
        "candidate_log_sha256":hashlib.sha256(args.candidate.read_bytes()).hexdigest(),
        "reference_failed_native_checks":sum(sum(not v for v in row["checks"].values()) for row in before.values()),
        "candidate_failed_native_checks":sum(sum(not v for v in row["checks"].values()) for row in after.values()),
        "unaffected_scenarios":{key:before[key]["trajectory"]==after[key]["trajectory"] for key in before if key not in selected},
        "capsules":[{"reference":capsule_summary(before[key]),"candidate":capsule_summary(after[key])} for key in selected]}
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(result,indent=2,allow_nan=False)+"\n")
    print(json.dumps({"capsules":[{"case":row["reference"]["case"],"before_m":row["reference"]["peak_sampled_overlap_m"],
        "after_m":row["candidate"]["peak_sampled_overlap_m"]} for row in result["capsules"]],
        "unaffected_trajectories_identical":all(result["unaffected_scenarios"].values())}))


if __name__=="__main__":main()
