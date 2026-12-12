#!/usr/bin/env python3
"""Acquire the exact previously authenticated Blender archive through bounded public mirrors.

Transport is separate from toolchain identity. Every complete response must match
the pin authenticated in run 48677489923 before bootstrap can extract it.
Official mirror service description: https://mirror.blender.org/
"""
from __future__ import annotations
import hashlib
import json
from pathlib import Path
import sys
import urllib.error
import urllib.request

NAME="blender-4.3.2-linux-x64.tar.xz"
EXPECTED="4da1c956673c0485e63054e563ee69198cc8f80d8157dd7592dffc8a6a5592e6"
ROOT=Path(__file__).resolve().parents[1]
CACHE=ROOT/"out"/"visual-toolchain"
DEST=CACHE/NAME
RECEIPT=ROOT/"out"/"blender-prefetch.json"
SOURCES=[
    "https://download.blender.org/release/Blender4.3/"+NAME,
    "https://mirror.blender.org/release/Blender4.3/"+NAME,
]

def digest(path):
    h=hashlib.sha256()
    with path.open("rb") as stream:
        for data in iter(lambda:stream.read(1024*1024),b""):
            h.update(data)
    return h.hexdigest()

def save(value):
    RECEIPT.parent.mkdir(parents=True,exist_ok=True)
    RECEIPT.write_text(json.dumps(value,indent=2)+"\n",encoding="utf-8")
    print(json.dumps(value),flush=True)

def main():
    CACHE.mkdir(parents=True,exist_ok=True)
    report={"schema_version":1,"archive":NAME,"expected_sha256":EXPECTED,
            "pin_authentication":"https://github.com/techrote/ENTROPY-STATION/actions/runs/48677489923",
            "official_mirror_documentation":"https://mirror.blender.org/","attempts":[],"ok":False}
    if DEST.is_file() and digest(DEST)==EXPECTED:
        report.update(ok=True,source="verified_cache",bytes=DEST.stat().st_size)
        save(report)
        return
    for url in SOURCES:
        partial=DEST.with_name(DEST.name+".foundry-partial")
        attempt={"requested_url":url}
        try:
            req=urllib.request.Request(url,headers={
                "User-Agent":"ENTROPY-STATION-foundry/002 (public release archive; SHA256 verified)",
                "Accept":"application/octet-stream,*/*;q=0.5"})
            with urllib.request.urlopen(req,timeout=120) as response, partial.open("wb") as output:
                attempt["final_url"]=response.geturl()
                attempt["http_status"]=response.status
                total=0
                while True:
                    data=response.read(1024*1024)
                    if not data:
                        break
                    total+=len(data)
                    if total>768*1024*1024:
                        raise ValueError("Archive exceeds bounded expected release size")
                    output.write(data)
            actual=digest(partial)
            attempt.update(bytes=partial.stat().st_size,sha256=actual)
            if actual!=EXPECTED:
                raise ValueError("Archive digest does not match authenticated source")
            partial.replace(DEST)
            report["attempts"].append(attempt)
            report.update(ok=True,source=url,bytes=DEST.stat().st_size,sha256=actual)
            save(report)
            return
        except (OSError,ValueError,urllib.error.URLError) as error:
            attempt.update(error=type(error).__name__+": "+str(error),ok=False)
            report["attempts"].append(attempt)
            if partial.exists():
                partial.unlink()
            save(report)
    raise SystemExit("No public transport returned the authenticated Blender archive; source quality remains unchanged.")

if __name__=="__main__":
    main()
