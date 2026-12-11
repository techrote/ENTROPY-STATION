#!/usr/bin/env python3
"""Isolated Windows import diagnosis; never a production acceptance waiver."""
from __future__ import annotations
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "out" / "windows-import-diagnosis"
REPRESENTATIVES = [
    "content/architecture/ossuary_conduit/architecture.png.import",
    "content/architecture/biomechanical_vault/architecture_depth.exr.import",
    "tests/visual/compositor-fixture.svg.import",
]

def command(args, check=True):
    p = subprocess.run(args, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if check and p.returncode:
        raise RuntimeError(repr(args) + ": " + p.stderr.decode("utf-8", errors="replace"))
    return p

def git(*args, check=True):
    return command(["git", *args], check=check)

def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8", newline="\n")

def newline_stats(data):
    crlf = data.count(b"\r\n")
    return {"bytes":len(data), "sha256":hashlib.sha256(data).hexdigest(),
            "crlf":crlf, "bare_lf":data.count(b"\n")-crlf,
            "bare_cr":data.count(b"\r")-crlf, "utf8_bom":data.startswith(b"\xef\xbb\xbf")}

def capture(phase):
    directory = OUT / phase
    directory.mkdir(parents=True, exist_ok=True)
    files = {
        "diff-binary.patch":["diff","--binary"],
        "diff-numstat.txt":["diff","--numstat"],
        "diff-ignore-space-at-eol.patch":["diff","--ignore-space-at-eol"],
        "status.txt":["status","--porcelain","--untracked-files=no"],
        "import-attributes.txt":["check-attr","text","eol","--",*REPRESENTATIVES],
        "import-index-eol.txt":["ls-files","--eol","--","*.import"],
        "core-autocrlf.txt":["config","--show-origin","--get-all","core.autocrlf"],
    }
    for name,args in files.items():
        (directory/name).write_bytes(git(*args,check=False).stdout)
    samples=[]
    for path in REPRESENTATIVES:
        source = git("show","HEAD:"+path).stdout
        native = (ROOT/path).read_bytes()
        stem = path.replace("/","__")
        (directory/(stem+".source.txt")).write_bytes(source)
        (directory/(stem+".native.txt")).write_bytes(native)
        source_lines=source.decode("utf-8",errors="replace").splitlines()
        native_lines=native.decode("utf-8",errors="replace").splitlines()
        before={line.split("=",1)[0]:line.split("=",1)[1] for line in source_lines if "=" in line}
        after={line.split("=",1)[0]:line.split("=",1)[1] for line in native_lines if "=" in line}
        samples.append({"path":path,"source":newline_stats(source),"native":newline_stats(native),
                        "identical_bytes":source==native,
                        "identical_after_crlf_normalization":source.replace(b"\r\n",b"\n")==native.replace(b"\r\n",b"\n"),
                        "changed_fields":{key:{"source":before.get(key),"native":after.get(key)}
                                          for key in before.keys()|after.keys() if before.get(key)!=after.get(key)}})
    changed=git("diff","--name-only","--","*.import").stdout.decode("utf-8").splitlines()
    result={"phase":phase,"source_commit":git("rev-parse","HEAD").stdout.decode().strip(),
            "source_tree":git("rev-parse","HEAD^{tree}").stdout.decode().strip(),
            "tracked_import_changes":len(changed),"changed_import_paths":changed,"samples":samples,
            "tracked_clean":not git("status","--porcelain","--untracked-files=no").stdout.strip()}
    write_json(directory/"comparison.json",result)
    print(json.dumps(result,indent=2),flush=True)
    return result

def qualify(phase):
    directory=OUT/phase/"qualification"
    p=command([sys.executable,"presentation/exhibition/run_checks.py","--godot",os.environ["ES_GODOT"],
               "--output",str(directory)],check=False)
    directory.mkdir(parents=True,exist_ok=True)
    (directory/"outer-stdout.log").write_bytes(p.stdout)
    (directory/"outer-stderr.log").write_bytes(p.stderr)
    print(p.stdout.decode("utf-8",errors="replace"),flush=True)
    receipt=directory/"qualification.json"
    if not receipt.is_file():
        raise RuntimeError("No source-bound qualification receipt for "+phase)
    parsed=json.loads(receipt.read_text(encoding="utf-8"))
    return {"exit_code":p.returncode,"status":parsed.get("status"),
            "failed_tests":[test for test in parsed.get("tests",[]) if not test.get("passed")]}

def main():
    OUT.mkdir(parents=True,exist_ok=True)
    original=git("rev-parse","HEAD").stdout.decode().strip()
    write_json(OUT/"scope.json",{"diagnostic":True,"acceptance":"NO_PRODUCTION_ACCEPTANCE",
        "base_art_source_commit":"aa09c42ee20bba11c3610dd5d83288673b03835f","diagnostic_source_commit":original,
        "purpose":"Compare every tracked import blob before a stat-only Git index refresh; preserve the original failure."})
    first_qualification=qualify("original-policy")
    first=capture("original-policy")
    objects=[]
    for entry in git("ls-tree","-rz","HEAD").stdout.split(b"\0"):
        if not entry:
            continue
        prefix,name=entry.split(b"\t",1)
        mode,kind,blob=prefix.decode().split()
        path=name.decode("utf-8")
        if not path.endswith(".import"):
            continue
        data=(ROOT/path).read_bytes()
        actual=hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()
        objects.append({"path":path,"expected_blob":blob,"actual_blob":actual,
                        "matches":blob==actual,"mode":mode,"bytes":len(data)})
    audit={"files":objects,"file_count":len(objects),
           "mismatches":[item for item in objects if not item["matches"]]}
    write_json(OUT/"all-import-canonical-bytes.json",audit)
    before_tree=git("write-tree").stdout.decode().strip()
    refreshed=git("update-index","--refresh",check=False)
    (OUT/"index-refresh.stdout.log").write_bytes(refreshed.stdout)
    (OUT/"index-refresh.stderr.log").write_bytes(refreshed.stderr)
    second=capture("after-index-refresh")
    stronger=None
    if not second["tracked_clean"]:
        attempt=git("update-index","--really-refresh",check=False)
        (OUT/"index-really-refresh.stdout.log").write_bytes(attempt.stdout)
        (OUT/"index-really-refresh.stderr.log").write_bytes(attempt.stderr)
        stronger={"exit_code":attempt.returncode,"comparison":capture("after-really-refresh")}
    after_tree=git("write-tree").stdout.decode().strip()
    result={"diagnostic":True,"acceptance":"NO_PRODUCTION_ACCEPTANCE",
            "original_qualification":first_qualification,"original_comparison":first,
            "canonical_import_files":len(objects),"canonical_import_mismatches":audit["mismatches"],
            "index_refresh_exit":refreshed.returncode,"after_index_refresh":second,
            "really_refresh":stronger,"index_tree_before":before_tree,"index_tree_after":after_tree,
            "index_content_unchanged":before_tree==after_tree,
            "source_commit_unchanged":git("rev-parse","HEAD").stdout.decode().strip()==original,
            "source_gate_waived":False}
    write_json(OUT/"diagnosis.json",result)
    print(json.dumps({"canonical_import_files":len(objects),"canonical_import_mismatches":len(audit["mismatches"]),
                      "refresh_clean":second["tracked_clean"],
                      "really_refresh_clean":stronger["comparison"]["tracked_clean"] if stronger else None,
                      "index_content_unchanged":before_tree==after_tree,
                      "production_acceptance":"NOT_EVALUATED"},indent=2),flush=True)

if __name__=="__main__":
    main()
