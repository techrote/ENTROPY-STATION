"""Inspect retained native experiment evidence without rebuilding or changing physics."""
from __future__ import annotations
import hashlib, io, json, os, urllib.error, urllib.parse, urllib.request, zipfile
from pathlib import Path
REPOSITORY = "techrote/ENTROPY-STATION"
ARTIFACTS = {
    "linux-hit-gap": (16479844061, "469c90ca68b8bd554478f19f5a30368e9ce24e593da2ff840ce80dd5b3be9aec"),
    "linux-hit-gap-all": (16478664908, "9ee023c6220212b271aa6e8c904664d8b118c43620143af776062946af505f8f"),
}
SOURCE_COMMIT = "24ff4a9c5f6c85b8b0e7007b69f96b5c2ddcb43f"
PROFILES = ["baseline"] + [
    shape + "-" + str(hz) for shape in
    ("actor-capsule", "utility-broadside", "cutter-broadside")
    for hz in (60, 120, 240)
]

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None
def download_artifact(artifact, expected):
    # The authorization header is sent only to the fixed GitHub API URL.
    # The signed artifact redirect is fetched by a new unauthenticated request.
    url = f"https://api.github.com/repos/{REPOSITORY}/actions/artifacts/{artifact}/zip"
    request = urllib.request.Request(url, headers={
        "Authorization": "Bearer " + os.environ["GITHUB_TOKEN"],
        "Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28",
        "User-Agent": "EntropyStation-NativeEvidence/1",
    })
    try:
        response = urllib.request.build_opener(NoRedirect).open(request, timeout=45)
    except urllib.error.HTTPError as error:
        if error.code not in (301, 302, 303, 307, 308):
            raise
        redirect = error.headers["Location"]
        parsed = urllib.parse.urlsplit(redirect)
        if parsed.scheme != "https" or parsed.username or parsed.password:
            raise RuntimeError("Unexpected artifact redirect")
        response = urllib.request.urlopen(urllib.request.Request(redirect, headers={
            "User-Agent": "EntropyStation-NativeEvidence/1"}), timeout=60)
    with response:
        raw = response.read(16 * 1024 * 1024 + 1)
    if len(raw) > 16 * 1024 * 1024 or hashlib.sha256(raw).hexdigest() != expected:
        raise RuntimeError("Artifact byte identity mismatch")
    return raw
def inspect(label, raw, artifact, digest):
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        def read(name):
            if name in archive.namelist():
                matches = [name]
            else:
                matches = [p for p in archive.namelist() if p.endswith("/" + name)]
            if len(matches) != 1:
                raise RuntimeError("Missing/ambiguous retained evidence: " + name)
            info = archive.getinfo(matches[0])
            if info.file_size > 16 * 1024 * 1024:
                raise RuntimeError("Oversized evidence")
            content = archive.read(info)
            return json.loads(content), hashlib.sha256(content).hexdigest()
        build, build_digest = read("native-build.json")
        if build["status"] != "BUILT_AND_IMPORTED_NOT_PHYSICS_QUALIFIED" or build["source"]["commit"] != SOURCE_COMMIT:
            raise RuntimeError("Unexpected native build/source identity")
        summary = {
            "label": label, "artifact_id": artifact, "artifact_sha256": digest,
            "source": build["source"], "runtime_plugin_version": build["runtime_plugin_version"],
            "native_build_sha256": build_digest, "build_status": build["status"],
            "build_elapsed_s": build["build_elapsed_s"], "native_files": build["native_files"],
            "crates": build["crates"], "parry_sweep_sources": build["parry_sweep_sources"],
            "true_geometry_hit_confirmation": build.get("true_geometry_hit_confirmation"),
            "explicit_ccd_below_fast_threshold": build.get("explicit_ccd_below_fast_threshold"),
            "disposition": "EXPERIMENTAL_HOLD", "profiles": [],
        }
        for profile in PROFILES:
            directory = "" if profile == "baseline" else "matrix/" + profile + "/"
            qualification, qualification_digest = read(directory + "native-qualification.json")
            trajectory, trajectory_digest = read(directory + "engine-collision-adverse-trajectories.json")
            q = {key: qualification[key] for key in
                ("mode", "status", "checks", "failures", "profile", "settings", "configuration_matches",
                 "identity_matches_custom_build", "limits")}
            q.update(qualification_sha256=qualification_digest, trajectory_sha256=trajectory_digest, scenarios=[])
            for scenario in trajectory["scenarios"]:
                if "head_on" not in scenario["case"]:
                    continue
                a, b = scenario["trajectory_a"], scenario["trajectory_b"]
                count = min(len(a), len(b))
                overlaps = scenario.get("sampled_shape_overlap_m", [])
                if len(overlaps) != count:
                    raise RuntimeError("Actual geometry overlap samples missing")
                selected = set(range(min(12, count)))
                if count:
                    peak = max(range(count), key=lambda i: overlaps[i])
                    selected.update(range(max(0, peak-2), min(count, peak+3)))
                    selected.update(range(max(0, count-3), count))
                item = {k: v for k, v in scenario.items() if k not in
                        ("trajectory_a", "trajectory_b", "sampled_shape_overlap_m", "events_a", "events_b")}
                item["selected_samples"] = [{"tick": a[i]["tick"], "actual_shape_overlap_m": overlaps[i],
                                             "a": a[i], "b": b[i]} for i in sorted(selected)]
                item["total_recorded_samples"] = count
                q["scenarios"].append(item)
            summary["profiles"].append(q)
        return summary
def main():
    output = Path(os.environ["RUNNER_TEMP"]) / "native-evidence-review"
    output.mkdir(parents=True, exist_ok=True)
    for label, (artifact, digest) in ARTIFACTS.items():
        result = inspect(label, download_artifact(artifact, digest), artifact, digest)
        (output / (label + ".json")).write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
        print("ES_NATIVE_EVIDENCE " + json.dumps(result, separators=(",", ":")), flush=True)
if __name__ == "__main__":
    main()
