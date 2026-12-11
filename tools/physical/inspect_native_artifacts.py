"""Inspect retained native experiment evidence without rebuilding or changing physics."""
from __future__ import annotations
import hashlib, io, json, os, urllib.error, urllib.parse, urllib.request, zipfile
from pathlib import Path
REPOSITORY = "techrote/ENTROPY-STATION"
ARTIFACTS = {
    "failed-matrix-source-audit": (16478464494, "6b15f824e4c3f7318c6c66696c04f35567f8be457396a014c6cc7651d6db36fa"),
    "linux-relative-convex": (16477256839, "99c7ca0f56b826ca99a04650d4f2ece528605a574ec6bf8630695518fa94bc5c"),
    "linux-stock-rebuild": (16476774727, "4549d645444c21057dedf864fd0a4fff6d50757b7a376d83397589385d6cae4d"),
    "windows-relative-convex": (16477158187, "7cc1b817aaed757866c3b0a038f60511c53fdfad85517a70d4abbfab3a44d6c1"),
    "windows-stock-rebuild": (16477811798, "5505cb4595385b78a14251973339006ba964e13408f3958b8da94fa90e3e4259"),
}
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
def vector_norm(values):
    return sum(float(x) * float(x) for x in values) ** 0.5
def inspect(label, raw, artifact, digest):
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        def read(name):
            matches = [p for p in archive.namelist() if p == name or p.endswith("/" + name)]
            if len(matches) != 1:
                raise RuntimeError("Missing/ambiguous retained evidence: " + name)
            info = archive.getinfo(matches[0])
            if info.file_size > 16 * 1024 * 1024:
                raise RuntimeError("Oversized evidence")
            return json.loads(archive.read(info))
        build = read("native-build.json")
        if build["status"] != "BUILT_AND_IMPORTED_NOT_PHYSICS_QUALIFIED":
            errors = [p for p in archive.namelist() if p.endswith("build-exception.txt")]
            return {"label": label, "artifact_id": artifact, "artifact_sha256": digest,
                    "failed_native_build": build,
                    "exception": archive.read(errors[0]).decode("utf-8") if errors else "MISSING"}
        qualification = read("native-qualification.json")
        trajectories = read("engine-collision-adverse-trajectories.json")
    summary = {
        "label": label, "artifact_id": artifact, "artifact_sha256": digest,
        "source": build["source"], "runtime_plugin_version": build["runtime_plugin_version"],
        "build_status": build["status"], "build_elapsed_s": build["build_elapsed_s"],
        "native_files": build["native_files"], "qualification": qualification,
        "commands": [{k: row.get(k) for k in ("command", "elapsed_s", "returncode", "timed_out", "log")}
                     for row in build["commands"]],
        "scenarios": [],
    }
    for scenario in trajectories["scenarios"]:
        item = {k: v for k, v in scenario.items() if k not in ("trajectory_a", "trajectory_b")}
        a, b = scenario["trajectory_a"], scenario["trajectory_b"]
        count = min(len(a), len(b))
        radius = scenario["radius_m"]
        samples = []
        for left, right in zip(a[:count], b[:count]):
            relative = [x-y for x, y in zip(left["position_m"], right["position_m"])]
            samples.append({
                "tick": left["tick"], "position_a": left["position_m"], "position_b": right["position_m"],
                "velocity_a": left["velocity_m_s"], "velocity_b": right["velocity_m_s"],
                "overlap_m": max(0, 2*radius-vector_norm(relative)),
                "contacts_a": left["contacts"], "contacts_b": right["contacts"],
                "contact_impulse_a_ns": left["contact_impulse_ns"], "contact_impulse_b_ns": right["contact_impulse_ns"],
                "ccd_active_a": left["ccd_active"], "ccd_active_b": right["ccd_active"],
            })
        if "head_on" in scenario["case"]:
            # These short first-run traces retain all samples around impact and recovery.
            item["contact_trajectory"] = samples
        else:
            item["first_last_samples"] = [samples[0], samples[-1]] if samples else []
        item["last_overlap_m"] = samples[-1]["overlap_m"] if samples else None
        summary["scenarios"].append(item)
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
