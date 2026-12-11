"""Bounded endpoint accounting for already retained rejected79+A contact H jumps.

No new native run, fitted conservation target, altered oracle or proposed source
correction. Reported total H is authoritative; aggregate spin below is only its
algebraic decomposition after subtracting endpoint orbital angular momentum.
"""
from __future__ import annotations
import argparse
import gzip
import hashlib
import json
from pathlib import Path
import zipfile


def add(a, b): return [x + y for x, y in zip(a, b)]
def sub(a, b): return [x - y for x, y in zip(a, b)]
def cross(a, b): return [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
def norm(v): return sum(x*x for x in v)**0.5
def sha(data): return hashlib.sha256(data).hexdigest()


def account(row):
    trajectory = row["trajectory"]
    masses = [p["mass"] for p in row["profiles"]]
    def momenta(sample):
        return [[m*v for v in body["velocity"]] for body, m in zip(sample["bodies"], masses)]
    def orbital(sample):
        return add(*[cross(b["position"], p) for b, p in zip(sample["bodies"], momenta(sample))])
    pair_p_residual = max(norm(sub(add(*momenta(s)), s["linear_momentum"])) for s in trajectory)
    if pair_p_residual != 0.0:
        raise ValueError("Authored masses do not reproduce recorded pair momentum exactly")
    jumps = []
    for before, after in zip(trajectory, trajectory[1:]):
        delta_h = sub(after["angular_momentum"], before["angular_momentum"])
        delta_orbital = sub(orbital(after), orbital(before))
        momentum_term, motion_term = [0.0]*3, [0.0]*3
        for a, b, p0, p1 in zip(before["bodies"], after["bodies"], momenta(before), momenta(after)):
            momentum_term = add(momentum_term, cross(a["position"], sub(p1, p0)))
            motion_term = add(motion_term, cross(sub(b["position"], a["position"]), p1))
        contact = after["contact"]
        jumps.append({
            "tick": after["tick"], "elapsed_s": after["elapsed_s"],
            "reported_H_error": after["angular_momentum_error"], "delta_H": delta_h,
            "delta_H_norm": norm(delta_h), "delta_orbital_H": delta_orbital,
            "delta_aggregate_spin_by_subtraction": sub(delta_h, delta_orbital),
            "orbital_endpoint_momentum_term_r0_cross_deltaP": momentum_term,
            "orbital_endpoint_motion_term_deltaR_cross_P1": motion_term,
            "orbital_identity_residual_norm": norm(sub(delta_orbital, add(momentum_term, motion_term))),
            "recorded_body_velocity_impulses": after["per_body_velocity_impulse_ns"],
            "recorded_pair_velocity_impulse_sum": add(*after["per_body_velocity_impulse_ns"]),
            "recorded_P_error": after["linear_momentum_error"],
            "active_contact": contact["active"],
            "geometric_points": sum(len(m["points"]) for m in contact["manifolds"]),
            "last_cached_impulse": contact.get("impulse_ns"),
            "last_cached_point_impulse_sum": sum(p["impulse"] for m in contact["manifolds"] for p in m["points"]),
            "signed_gap_m": after["signed_gap_m"],
        })
    first = next(x for x in jumps if x["reported_H_error"] > 0.001)
    largest = max(jumps, key=lambda x: x["delta_H_norm"])
    peak = max(jumps, key=lambda x: x["reported_H_error"])
    return {
        "case": row["case"], "physics_hz": row["physics_hz"],
        "pair_P_reconstruction_residual": pair_p_residual,
        "COM_assumption": "Immutable World::insert uses zero authored local COM and zero-density centered colliders; no authored mass/pose edits inside these runs",
        "origin_and_phase": "Every orbital term uses the same world origin and completed nominal-tick pose/velocity phase as the retained raw H",
        "first_original_scale_exceedance": first,
        "largest_completed_tick_H_change": largest, "peak_reported_H_error": peak,
        "max_orbital_identity_residual": max(x["orbital_identity_residual_norm"] for x in jumps),
        "all_tick_accounting": jumps,
    }


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--artifact", type=Path, required=True)
    p.add_argument("--sha256", required=True)
    p.add_argument("--output", type=Path, required=True)
    args = p.parse_args()
    if sha(args.artifact.read_bytes()) != args.sha256:
        raise ValueError("Artifact digest mismatch")
    args.output.mkdir(parents=True, exist_ok=True)
    rows = []
    with zipfile.ZipFile(args.artifact) as z:
        for path, name in [("operational/raw.log", "wren_yaw45_240hz"),
                           ("additional/frame/raw.log", "frame2_wren_yaw15_240hz")]:
            matches = [line for line in z.read(path).decode().splitlines()
                       if line.startswith("ES_NATIVE_OPERATIONAL005 ") and json.loads(line.split(" ", 1)[1])["case"] == name]
            if len(matches) != 1:
                raise ValueError("Missing or duplicated selected case")
            data = (matches[0] + "\n").encode()
            (args.output / (name + ".raw.log.gz")).write_bytes(gzip.compress(data, mtime=0))
            result = account(json.loads(matches[0].split(" ", 1)[1]))
            result["raw_record_sha256"] = sha(data)
            (args.output / (name + ".accounting.json.gz")).write_bytes(gzip.compress((json.dumps(result, indent=2)+"\n").encode(), mtime=0))
            rows.append({k: v for k, v in result.items() if k != "all_tick_accounting"})
    receipt = {
        "status": "BOUNDED_EXISTING_RECORD_DIAGNOSTIC_NO_NEW_QUALIFICATION",
        "artifact_id": int(args.artifact.stem), "artifact_sha256": args.sha256,
        "tool_sha256": sha(Path(__file__).read_bytes()), "cases": rows,
        "finding": "First adverse H appears at initial restored contact; largest H jumps coincide with later equal/opposite measured linear reactions. Endpoint orbital/spin cancellation is incomplete while pair P remains exactly reciprocal.",
        "limitations": [
            "Last cached impulses can be zero after a completed tick despite large measured velocity impulses: the source instrument explicitly retains only the last CCD substep cache.",
            "Per-substep applied impulses/common world points, private retained H/cache guards and actual clamp fractions are absent from these records.",
            "Endpoint spin is obtained by subtraction from reported H; it is not an independent private-state measurement.",
            "Endpoint momentum/motion decomposition identifies a phase relationship, not the actual contact application phase or a causal correction.",
            "These records cannot uniquely assign the residual to contact/lever-arm exchange, intervening state publication or retained-spin CCD transport. No source change is justified solely by this accounting.",
        ],
        "original_gates_unchanged": True, "A_and_rejected79_remain_rejected": True,
    }
    (args.output / "contact-jump-accounting.json").write_text(json.dumps(receipt, indent=2) + "\n")
    compact = {k: v for k, v in receipt.items() if k != "cases"}
    compact["cases"] = [{
        "case": row["case"], "pair_P_reconstruction_residual": row["pair_P_reconstruction_residual"],
        "first_exceeds_original0_001_scale_tick": row["first_original_scale_exceedance"]["tick"],
        "first_H_error": row["first_original_scale_exceedance"]["reported_H_error"],
        "largest_jump_tick": row["largest_completed_tick_H_change"]["tick"],
        "largest_delta_H_norm": row["largest_completed_tick_H_change"]["delta_H_norm"],
        "largest_jump_measured_body_impulses": row["largest_completed_tick_H_change"]["recorded_body_velocity_impulses"],
        "largest_jump_pair_impulse_sum": row["largest_completed_tick_H_change"]["recorded_pair_velocity_impulse_sum"],
        "largest_jump_cached_impulse": row["largest_completed_tick_H_change"]["last_cached_impulse"],
        "largest_jump_orbital_motion_term_norm": norm(row["largest_completed_tick_H_change"]["orbital_endpoint_motion_term_deltaR_cross_P1"]),
        "peak_H_error": row["peak_reported_H_error"]["reported_H_error"],
        "peak_H_tick": row["peak_reported_H_error"]["tick"],
    } for row in rows]
    (args.output / "director-review.json").write_text(json.dumps(compact, indent=2) + "\n")
    print(json.dumps({"cases": [{"case": x["case"], "first_tick": x["first_original_scale_exceedance"]["tick"],
        "largest_tick": x["largest_completed_tick_H_change"]["tick"], "largest_deltaH": x["largest_completed_tick_H_change"]["delta_H_norm"]} for x in rows]}))


if __name__ == "__main__":
    main()
