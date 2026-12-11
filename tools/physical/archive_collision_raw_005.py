"""Deduplicate exact raw collision evidence into a durable, hash-addressed archive.

Native executables remain in their original Actions artifacts; their member
hashes are explicitly indexed here. Every other member, including source ZIPs,
complete trajectories, compiler logs and build manifests, is retained verbatim.
"""
from pathlib import Path
import argparse,hashlib,io,json,tarfile,zipfile

def digest(data):return hashlib.sha256(data).hexdigest()
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--root',type=Path,required=True);p.add_argument('--output',type=Path,required=True);p.add_argument('--artifacts',type=int,nargs='+',required=True);p.add_argument('--manifest',type=Path,required=True);a=p.parse_args()
    assert not a.output.exists();seen=set();paths=[];inputs=[];excluded=[]
    with tarfile.open(a.output,'w:xz',preset=6) as tar:
        for identity in a.artifacts:
            path=a.root/(str(identity)+'.zip');data=path.read_bytes();inputs.append({'artifact_id':identity,'bytes':len(data),'sha256':digest(data)})
            with zipfile.ZipFile(io.BytesIO(data)) as z:
                for info in z.infolist():
                    if info.is_dir():continue
                    b=z.read(info);h=digest(b);row={'artifact_id':identity,'path':info.filename,'bytes':len(b),'sha256':h}
                    if b.startswith(b'\x7fELF') or b.startswith(b'MZ') or b[:4] in [b'\xcf\xfa\xed\xfe',b'\xfe\xed\xfa\xcf']:
                        excluded.append(row);continue
                    row['cas']='sha256/'+h;paths.append(row)
                    if h in seen:continue
                    seen.add(h);entry=tarfile.TarInfo(row['cas']);entry.size=len(b);entry.mode=0o644;entry.mtime=0;tar.addfile(entry,io.BytesIO(b))
            print('archived artifact',identity,'retained paths',len(paths),'unique',len(seen),flush=True)
        index={'schema_version':1,'inputs':inputs,'retained_paths':paths,'omitted_native_executables':excluded,'restore':'Read paths.json and copy each sha256/<hash> member to the indexed artifact/path; verify size/SHA256. No textual or trajectory normalization.','limits':'Compiled native executables are hashed here and remain in named original Actions artifacts; all source archives, numerical records and build logs are verbatim.'}
        b=(json.dumps(index,indent=2)+'\n').encode();entry=tarfile.TarInfo('paths.json');entry.size=len(b);entry.mode=0o644;entry.mtime=0;tar.addfile(entry,io.BytesIO(b))
    manifest={'schema_version':1,'archive':a.output.name,'bytes':a.output.stat().st_size,'sha256':digest(a.output.read_bytes()),'input_artifacts':inputs,'retained_paths':len(paths),'unique_content_members':len(seen),'omitted_native_executable_members':len(excluded),'restore':index['restore'],'limits':index['limits']};a.manifest.parent.mkdir(parents=True,exist_ok=True);a.manifest.write_text(json.dumps(manifest,indent=2)+'\n');print(json.dumps(manifest),flush=True)
if __name__=='__main__':main()
