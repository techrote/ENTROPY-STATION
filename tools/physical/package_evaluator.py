"""Build and re-extract a native evaluator; require its actual main scene to pass."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import platform
import re
import shutil
import tempfile
import traceback
import zipfile
from install_dependencies import install_templates
import audit_licenses
from run_lab import stage_project,run_logged,record_import_metadata,sha256,ROOT
from stage_integrity import verify_stage
from native_candidate import verify_native_override, collect_rust_runtime_notices

def namespace_export_libraries(stage: Path, dependencies: dict) -> list[dict]:
    ledger=stage/"export-library-layout.json"
    if ledger.is_file():
        rows=json.loads(ledger.read_text(encoding="utf-8"))
        for row in rows:
            if sha256(stage/row["export_path"])!=row["sha256"]:
                raise RuntimeError("Previously namespaced dependency changed: "+row["export_path"])
        return rows
    expected={x["path"]:x["sha256"] for x in dependencies["installed_files"]}
    if (stage/"physical-stage.json").is_file():
        expected.update(verify_native_override(stage,json.loads((stage/"physical-stage.json").read_text(encoding="utf-8"))))
    rows=[]
    for dimension in ("2d","3d"):
        directory=stage/"addons"/("godot-rapier"+dimension)
        descriptor=directory/("godot-rapier"+dimension+".gdextension")
        before=sha256(descriptor)
        source=descriptor.read_text(encoding="utf-8")
        for path in sorted(directory.rglob("libgodot_rapier.*")):
            if not path.is_file() or path.suffix not in (".so",".dll"): continue
            relative=path.relative_to(stage).as_posix()
            digest=sha256(path)
            if expected.get(relative)!=digest:
                raise RuntimeError("Native bytes differ from authenticated installation: "+relative)
            renamed=path.with_name(path.name.replace("libgodot_rapier.","libgodot_rapier"+dimension+".",1))
            path.rename(renamed)
            rows.append({"dimension":dimension,"upstream_path":relative,
                         "export_path":renamed.relative_to(stage).as_posix(),"sha256":digest,"native_bytes_changed":False})
        descriptor.write_text(source.replace("libgodot_rapier.","libgodot_rapier"+dimension+"."),encoding="utf-8")
        rows.append({"dimension":dimension,"upstream_path":descriptor.relative_to(stage).as_posix(),
                     "export_path":descriptor.relative_to(stage).as_posix(),"upstream_sha256":before,"sha256":sha256(descriptor),
                     "transformation":"dimension-specific native library paths"})
    ledger.write_text(json.dumps(rows,indent=2)+"\n",encoding="utf-8")
    return rows

def write_zip(source: Path, target: Path) -> None:
    with zipfile.ZipFile(target,"w",compression=zipfile.ZIP_DEFLATED,compresslevel=6) as archive:
        for path in sorted(source.rglob("*")):
            if path.is_file(): archive.write(path,"EntropyStation/"+path.relative_to(source).as_posix())


def valid_exported_result(result: dict, engine_version: str, native_version: str|None = None,
                          reciprocal_support: bool|None = None) -> bool:
    # Engine.get_version_info().string uses the API form "4.7.2-stable
    # (official)"; the startup banner uses "4.7.2.stable.official". Comparing
    # those different representations rejected a real, clean exported run.
    expected_version=engine_version+" (official)"
    return bool(
        result.get("suite")=="export"
        and type(result.get("checks")) is int and result["checks"]>=6
        and type(result.get("failures")) is int and result["failures"]==0
        and result.get("is_exported") is True
        and result.get("scene_initialized") is True
        and result.get("physical_dock") is True
        and type(result.get("actor_authorities")) is int and result["actor_authorities"]==1
        and result.get("source_scene")=="res://scenes/laboratories/physical/expedition.tscn"
        and result.get("backend_2d")=="RapierPhysicsServer2D"
        and result.get("backend_3d")=="RapierPhysicsServer3D"
        and result.get("engine")==expected_version
        and (native_version is None or (result.get("rapier_version_2d")==native_version and result.get("rapier_version_3d")==native_version))
        and (reciprocal_support is None or (result.get("reciprocal_support_requested") is reciprocal_support
             and result.get("reciprocal_support_active") is reciprocal_support))
    )

def main() -> int:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine",default="4.7.2-stable",choices=["4.7.2-stable","4.8-stable"])
    parser.add_argument("--stage",type=Path)
    parser.add_argument("--cache",type=Path)
    parser.add_argument("--native-candidate",type=Path,help="Explicit separately built research native manifest")
    parser.add_argument("--include-reciprocal-support",action="store_true",
                        help="Add a separate optional support launcher and verify both modes in the extracted program")
    parser.add_argument("--output",type=Path,default=ROOT/"artifacts/portable")
    args=parser.parse_args()
    target={"Linux":"linux","Windows":"windows"}.get(platform.system())
    if target is None: raise RuntimeError("Native qualification requires Linux or Windows")
    if args.output.exists() and any(args.output.iterdir()):
        raise ValueError("Portable evidence requires a fresh output directory")
    args.output.mkdir(parents=True,exist_ok=True)
    cache=args.cache or Path(tempfile.gettempdir())/"entropy-physical-toolchain"
    stage=args.stage or Path(tempfile.mkdtemp(prefix="entropy-export-stage-"))
    if (stage/"physical-stage.json").is_file():
        staged=json.loads((stage/"physical-stage.json").read_text(encoding="utf-8"))
        if staged["engine_version"]!=args.engine: raise ValueError("Stage engine mismatch")
        if args.native_candidate is not None and staged.get("native_candidate",{}).get("manifest_sha256")!=sha256(args.native_candidate):
            raise ValueError("Existing stage differs from requested native candidate")
        engine=staged["dependencies"]["engine_path"]
    else:
        prepared=stage_project(stage,args.engine,cache,args.native_candidate)
        staged=prepared["receipt"]
        engine=prepared["engine"]
    report={"schema_version":1,"status":"RUNNING","platform":target,"engine":args.engine,"source":staged["source"],
            "disposition":"EXPERIMENTAL_DRAFT_HOLD","hardware_acceptance":False,"checks":[],"failures":[],
            "reciprocal_support_launcher_included":args.include_reciprocal_support}
    candidate=json.loads((stage/"native-candidate.json").read_text(encoding="utf-8")) if staged.get("native_candidate") else None
    candidate_suffix=""
    candidate_intro="Build identity: Godot "+args.engine+" with the selected stock Rapier archive.\n\n"
    if candidate:
        name=re.sub(r"[^A-Za-z0-9_.-]+","_",candidate["candidate_id"]).strip(".")[:80] or "candidate"
        candidate_suffix="-"+name+"-"+staged["native_candidate"]["manifest_sha256"][:12]
        candidate_intro=("Build identity: Godot "+args.engine+"; native candidate "+candidate["candidate_id"]+
                         "; Rapier runtime "+candidate["runtime_version"]+".\n\n"
                         "This separate comparison package retains its native source/build records in NATIVE-CANDIDATE.json, NATIVE-BUILD.json and notices/native-candidate-source. Its export startup check does not admit the candidate for production.\n\n")
    product=Path(tempfile.mkdtemp(prefix="entropy-portable-build-"))/"EntropyStation"
    product.mkdir()
    try:
        report["stage_integrity_before_export"]=verify_stage(stage)
        report["derived_notice_audit"]=audit_licenses.build(stage,cache/"native-notice-cache")
        staged["derived_notice_audit"]=report["derived_notice_audit"]
        (stage/"physical-stage.json").write_text(json.dumps(staged,indent=2)+"\n",encoding="utf-8")
        report["native_library_layout"]=namespace_export_libraries(stage,staged["dependencies"])
        templates=cache/("templates-"+args.engine)
        report["templates"]=install_templates(args.engine,cache,templates,(target,))
        command=[str(engine),"--headless","--path",str(stage)]
        for label,flags in [("import",["--editor","--import"]),
                            ("stage_settings",["--script","res://tools/physical/prepare_export.gd"]),
                            ("engine_notices",["--script","res://tools/physical/write_engine_notices.gd"])]:
            removed_override_sha256=None
            if label=="stage_settings":
                override=stage/"override.cfg"
                previous_layout=stage/"export-project-layout.json"
                if override.is_file():
                    removed_override_sha256=sha256(override)
                elif previous_layout.is_file():
                    removed_override_sha256=json.loads(previous_layout.read_text(encoding="utf-8")).get("removed_override_sha256")
            row=run_logged(command+flags,args.output/(label+".log"),timeout=300)
            report["checks"].append(row)
            if row["returncode"] or row["script_errors"]:
                raise RuntimeError(label+" failed: "+(args.output/(label+".log")).read_text(encoding="utf-8",errors="replace")[-12000:])
            if label=="import": report["import_metadata"]=record_import_metadata(stage)
            if label=="stage_settings":
                manifest=json.loads((stage/"physical-source-files.json").read_text(encoding="utf-8"))
                layout={"source_sha256":manifest["project.godot"],"generated_sha256":sha256(stage/"project.godot"),
                        "generator":"tools/physical/prepare_export.gd","generator_sha256":sha256(stage/"tools/physical/prepare_export.gd"),
                        "removed_override_sha256":removed_override_sha256,
                        "generator_source_path":"tools/physical/prepare_export.gd",
                        "generator_source_sha256":manifest["tools/physical/prepare_export.gd"]}
                (stage/"export-project-layout.json").write_text(json.dumps(layout,indent=2)+"\n",encoding="utf-8")
        report["stage_integrity_after_configuration"]=verify_stage(stage)
        name="Physical Windows" if target=="windows" else "Physical Linux"
        engine_platform="Windows Desktop" if target=="windows" else "Linux"
        executable=product/("EntropyStation.exe" if target=="windows" else "EntropyStation.x86_64")
        release=templates/("windows_release_x86_64.exe" if target=="windows" else "linux_release.x86_64")
        debug=templates/("windows_debug_x86_64.exe" if target=="windows" else "linux_debug.x86_64")
        preset=('[preset.0]\nname='+json.dumps(name)+'\nplatform='+json.dumps(engine_platform)+
                '\nrunnable=true\nadvanced_options=true\nexport_filter="all_resources"\ninclude_filter="*.json,*.md,*.txt"\n'+
                'exclude_filter="artifacts/*,tools/*,docs/physics/evidence/*,docs/physics/backend-005/evidence/*,native-candidate-sources/*,native-candidate-build.json,native-candidate.json,physical-source-files.json,physical-stage.json,export-library-layout.json,export-project-layout.json"\nexport_path=""\nscript_export_mode=2\n\n[preset.0.options]\n'+
                'custom_template/debug='+json.dumps(debug.as_posix())+'\ncustom_template/release='+json.dumps(release.as_posix())+
                '\nbinary_format/architecture="x86_64"\nbinary_format/embed_pck=false\ntexture_format/s3tc_bptc=true\n'+
                'texture_format/etc2_astc=false\ndebug/export_console_wrapper=2\ncodesign/enable=false\napplication/modify_resources=false\n')
        (stage/"export_presets.cfg").write_text(preset,encoding="utf-8")
        exported=run_logged(command+["--editor","--export-release",name,str(executable)],args.output/"export.log",timeout=420)
        report["checks"].append(exported)
        if exported["returncode"] or exported["script_errors"] or not executable.is_file():
            raise RuntimeError("Native release export failed")
        if target=="linux": executable.chmod(0o755)
        for row in report["native_library_layout"]:
            if "/bin/editor/" in row["export_path"] or "native_bytes_changed" not in row: continue
            native=Path(row["export_path"]).name
            if (target=="linux" and native.endswith(".so")) or (target=="windows" and native.endswith(".dll")):
                if sha256(product/native)!=row["sha256"]: raise RuntimeError("Exported native bytes changed: "+native)
        notices=product/"notices"
        notices.mkdir()
        for filename in ["LICENSE_STATUS.md","THIRD_PARTY_NOTICES.md"]:
            shutil.copy2(stage/filename,notices/filename)
        for path in (stage/"addons/rapier").glob("LICENSE*"):
            # Windows glob also matches the lowercase derived "licenses" directory.
            if path.is_file(): shutil.copy2(path,notices/path.name)
        native_notices=stage/"addons/rapier/licenses"
        report["staged_notice_verification"]=audit_licenses.verify(native_notices)
        if report["staged_notice_verification"]["manifest_sha256"]!=report["derived_notice_audit"]["manifest_sha256"]:
            raise RuntimeError("Staged dependency notice manifest changed")
        shutil.copytree(native_notices,notices/"Rapier-native-dependencies")
        report["packaged_notice_verification"]=audit_licenses.verify(notices/"Rapier-native-dependencies")
        if report["packaged_notice_verification"]["manifest_sha256"]!=report["derived_notice_audit"]["manifest_sha256"]:
            raise RuntimeError("Packaged dependency notice manifest changed")
        shutil.copy2(stage/"artifacts/physical/Godot-embedded-notices.txt",notices/"Godot-embedded-notices.txt")
        provenance={"schema_version":1,"source":staged["source"],"engine":args.engine,"dependency_receipt":staged["dependencies"],
                    "native_candidate":staged.get("native_candidate"),
                    "templates":report["templates"],"native_library_layout":report["native_library_layout"],
                    "generated_configuration":staged.get("generated_configuration",{}),
                    "configuration_layout":json.loads((stage/"export-project-layout.json").read_text(encoding="utf-8")),
                    "derived_notice_audit":report["derived_notice_audit"],
                    "generated_project_sha256":sha256(stage/"project.godot"),"generated_export_presets_sha256":sha256(stage/"export_presets.cfg"),
                    "disposition":"EXPERIMENTAL_DRAFT_HOLD","owner_acceptance":"NOT_RUN"}
        (product/"PROVENANCE.json").write_text(json.dumps(provenance,indent=2)+"\n",encoding="utf-8")
        if staged.get("native_candidate"):
            shutil.copy2(stage/"native-candidate.json",product/"NATIVE-CANDIDATE.json")
            shutil.copy2(stage/"native-candidate-build.json",product/"NATIVE-BUILD.json")
            shutil.copytree(stage/"native-candidate-sources",notices/"native-candidate-source")
            native_build=json.loads((stage/"native-candidate-build.json").read_text(encoding="utf-8"))
            source_notices=stage/"native-candidate-sources/toolchain-notices"
            if source_notices.is_dir():
                shutil.copytree(source_notices,notices/"Rust-standard-library")
                report["rust_standard_library_notices"]=json.loads((source_notices/"notice-manifest.json").read_text(encoding="utf-8"))
            else:
                report["rust_standard_library_notices"]=collect_rust_runtime_notices(notices/"Rust-standard-library",native_build["rustc"])
        shutil.copy2(stage/"physical-source-files.json",product/"SOURCE-FILES.json")
        if target=="windows":
            (product/"000PLAY.bat").write_bytes(b'@echo off\r\ncd /d "%~dp0"\r\nstart "" /wait "%~dp0EntropyStation.exe" %*\r\n')
            (product/"PLAY-COMPATIBILITY.bat").write_bytes(b'@echo off\r\ncd /d "%~dp0"\r\nstart "" /wait "%~dp0EntropyStation.exe" --rendering-method gl_compatibility %*\r\n')
            if args.include_reciprocal_support:
                (product/"PLAY-RECIPROCAL-SUPPORT.bat").write_bytes(b'@echo off\r\ncd /d "%~dp0"\r\nstart "" /wait "%~dp0EntropyStation.exe" %* -- --es-reciprocal-support\r\n')
        else:
            launcher=product/"play.sh"
            launcher.write_text('#!/bin/sh\ncd -- "$(dirname -- "$0")" || exit 1\nexec ./EntropyStation.x86_64 "$@"\n',encoding="utf-8")
            launcher.chmod(0o755)
            if args.include_reciprocal_support:
                optional=product/"play-reciprocal-support.sh"
                optional.write_text('#!/bin/sh\ncd -- "$(dirname -- "$0")" || exit 1\nexec ./EntropyStation.x86_64 "$@" -- --es-reciprocal-support\n',encoding="utf-8")
                optional.chmod(0o755)
        support_intro=("Optional support comparison: PLAY-RECIPROCAL-SUPPORT.bat on Windows or ./play-reciprocal-support.sh on Linux enables the reciprocal dynamic-support experiment. The normal launcher retains the reference controller. Both startup modes were checked in this exported program; conservation and control-feel acceptance remain separate.\n\n" if args.include_reciprocal_support else "")
        (product/"START-HERE.md").write_text(
            "# ENTROPY STATION — physical evaluator\n\nExperimental / Draft / HOLD.\n\n"
            +candidate_intro+support_intro+
            "Extract the whole folder. Windows: run 000PLAY.bat. Linux: if extraction loses executable permissions, run chmod +x play.sh EntropyStation.x86_64, then ./play.sh. Keep all files together; no engine installation is required.\n\n"
            "Walk right, jump over training cargo and steps, then E at the amber airlock. C releases the berth. WASD translates, Space/Ctrl moves vertically, arrows or held RMB look, Q/Z rolls. Shift brakes, F changes assistance. N guides approach to the salvage berth; C captures a suitable aligned berth. E disembarks at low speed. B arms boots, T attaches a tether, R retracts, G grips the survey core. Carry it toward the vessel and release equipment before boarding. F1 lists all controls; F5 restarts. F6 records 60 seconds of normal gameplay; Open captures reveals its timing report.\n\n"
            "The left panel retains vessel selection, assistance, gravity, pitch inversion and sensitivity. Controller: left/right sticks, A/LB vertical, X interact, B dock, Y boots, RB brake, D-pad equipment.\n\n"
            "Default renderer: Forward+. The Windows compatibility launcher is an explicit diagnostic alternative. Hosted headless and software-rendered evidence does not establish TITAN RTX throughput or owner control feel.\n\n"
            "Physical acceptance remains HOLD. Consult the qualification index for this exact native candidate: collision, angular momentum and dynamic-support results differ between alternatives, and export startup alone does not qualify those mechanisms. This evaluator uses the original diagnostic laboratory geometry. See OWNER-GUIDE.md, PROVENANCE.json, EXPORT-QUALIFICATION.json, MANIFEST.json and notices.\n",encoding="utf-8")
        shutil.copy2(stage/"docs/physics/owner-evaluation.md",product/"OWNER-GUIDE.md")
        payload={p.relative_to(product).as_posix():{"sha256":sha256(p),"bytes":p.stat().st_size} for p in sorted(product.rglob("*")) if p.is_file()}
        (product/"MANIFEST.json").write_text(json.dumps({"source":staged["source"],"files":payload},indent=2)+"\n",encoding="utf-8")
        intermediate=args.output/("unqualified-"+target+".zip")
        write_zip(product,intermediate)
        extracted_root=Path(tempfile.mkdtemp(prefix="entropy extracted portable "))
        with zipfile.ZipFile(intermediate) as archive:
            if archive.testzip() is not None: raise RuntimeError("Portable ZIP CRC failure")
            archive.extractall(extracted_root)
        extracted=extracted_root/"EntropyStation"
        for relative,expected in payload.items():
            if sha256(extracted/relative)!=expected["sha256"]: raise RuntimeError("Extraction hash mismatch: "+relative)
        extracted_executable=extracted/executable.name
        if target=="linux": extracted_executable.chmod(0o755)
        smoke=run_logged([str(extracted_executable),"--headless","--fixed-fps","60","--","--physical-export-smoke"],
                         args.output/"extracted-export.log",timeout=120,cwd=extracted,abort_on_script_error=True)
        smoke["timing_mode"]="accelerated_fixed_fps_60_export_startup_only"
        smoke["hardware_performance_accepted"]=False
        report["checks"].append(smoke)
        log=(args.output/"extracted-export.log").read_text(encoding="utf-8",errors="replace")
        markers=[line.split("ES_EXPORTED_RESULT ",1)[1] for line in log.splitlines() if "ES_EXPORTED_RESULT " in line]
        if len(markers)!=1: raise RuntimeError("Expected exactly one exported-main marker: "+log[-4000:])
        result=json.loads(markers[0])
        report["exported_result"]=result
        native_version=None
        if staged.get("native_candidate"):
            native_version=json.loads((stage/"native-candidate.json").read_text(encoding="utf-8"))["runtime_version"]
        valid=valid_exported_result(result,args.engine,native_version,False)
        if smoke["returncode"] or smoke["script_errors"] or not valid: raise RuntimeError("Actual extracted main-scene qualification failed: "+log[-4000:])
        if args.include_reciprocal_support:
            paired=run_logged([str(extracted_executable),"--headless","--fixed-fps","60","--",
                "--physical-export-smoke","--es-reciprocal-support"],args.output/"extracted-reciprocal-export.log",
                timeout=120,cwd=extracted,abort_on_script_error=True)
            paired["timing_mode"]="accelerated_fixed_fps_60_export_startup_only"
            paired["hardware_performance_accepted"]=False
            report["checks"].append(paired)
            paired_log=(args.output/"extracted-reciprocal-export.log").read_text(encoding="utf-8",errors="replace")
            markers=[line.split("ES_EXPORTED_RESULT ",1)[1] for line in paired_log.splitlines() if "ES_EXPORTED_RESULT " in line]
            if len(markers)!=1:raise RuntimeError("Expected one reciprocal-support exported-main marker")
            paired_result=json.loads(markers[0]);report["reciprocal_exported_result"]=paired_result
            if paired["returncode"] or paired["script_errors"] or not valid_exported_result(paired_result,args.engine,native_version,True):
                raise RuntimeError("Reciprocal support was not active in the actual extracted program: "+paired_log[-4000:])
        report.update(payload_files_verified=len(payload),extracted_from_zip=True,extracted_path_contains_spaces=True,status="PASS")
        (product/"EXPORT-QUALIFICATION.json").write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
        payload["EXPORT-QUALIFICATION.json"]={"sha256":sha256(product/"EXPORT-QUALIFICATION.json"),"bytes":(product/"EXPORT-QUALIFICATION.json").stat().st_size}
        (product/"MANIFEST.json").write_text(json.dumps({"source":staged["source"],"files":payload},indent=2)+"\n",encoding="utf-8")
        final_zip=args.output/("ENTROPY-STATION-Physical-"+target+"-"+args.engine+candidate_suffix+".zip")
        partial=args.output/("candidate-"+target+".partial")
        write_zip(product,partial)
        with zipfile.ZipFile(partial) as archive:
            if archive.testzip() is not None: raise RuntimeError("Final ZIP CRC failure")
            for relative,expected in payload.items():
                if hashlib.sha256(archive.read("EntropyStation/"+relative)).hexdigest()!=expected["sha256"]:
                    raise RuntimeError("Final ZIP differs from tested payload: "+relative)
        partial.rename(final_zip)
        report["archive"]={"file":final_zip.name,"sha256":sha256(final_zip),"bytes":final_zip.stat().st_size}
        intermediate.unlink()
    except Exception as exc:
        report["status"]="FAIL"
        report["failures"].append(type(exc).__name__+": "+str(exc))
        report["exception_traceback"]=traceback.format_exc()
        (args.output/"failure-traceback.txt").write_text(report["exception_traceback"],encoding="utf-8")
        failed_audit=stage/"addons/rapier/licenses/license-audit.json"
        if failed_audit.is_file():
            audit=json.loads(failed_audit.read_text(encoding="utf-8"))
            report["native_notice_audit"]={key:audit.get(key) for key in
                ("status","registry_crates","expected_registry_crates","unresolved")}
            shutil.copy2(failed_audit,args.output/"native-license-audit.json")
            inventory=failed_audit.parent/"crate-inventory.json"
            if inventory.is_file(): shutil.copy2(inventory,args.output/"native-crate-inventory.json")
    (args.output/"export-qualification.json").write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
    # Surface successful audit/extracted-program evidence as well as failure diagnostics.
    notice=report.get("derived_notice_audit") or report.get("native_notice_audit") or {}
    print(json.dumps({"status":report["status"],"source":report["source"],"failures":report["failures"],
        "archive":report.get("archive"),"native_notice_audit":{key:notice.get(key) for key in
            ("status","registry_crates","expected_registry_crates","unresolved","manifest_sha256")},
        "exported_result":report.get("exported_result"),"payload_files_verified":report.get("payload_files_verified"),
        "extracted_from_zip":report.get("extracted_from_zip"),"extracted_path_contains_spaces":report.get("extracted_path_contains_spaces"),
        "exception_traceback":report.get("exception_traceback"),"report":str(args.output/"export-qualification.json")},indent=2),flush=True)
    return 0 if report["status"]=="PASS" else 1

if __name__=="__main__":
    raise SystemExit(main())
