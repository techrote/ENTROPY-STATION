#!/usr/bin/env python3
"""Validate ES006 source registration, route topology and explicit spatial truth.

Standard-library-only acceptance CLI. This does not infer collision geometry from
art, promote arbitrary depth to metres, or replace actual runtime route tests.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import sys

MAX_BYTES = 2 * 1024 * 1024
KINDS = {'entry','exit','interaction','tether','docking','light','fx','inspection','route_link'}
VOLUMES = {'atmosphere','pressure_boundary','climb','magnetic','occlusion','clearance','fx'}


def finite(value):
    return type(value) in (int,float) and math.isfinite(value)


def vector(value,n):
    return isinstance(value,list) and len(value)==n and all(finite(x) for x in value)


def reject_constant(value):
    raise ValueError('nonfinite JSON token '+value)


def load_json(path):
    if path.stat().st_size>MAX_BYTES:
        raise ValueError('JSON exceeds2MiB')
    return json.loads(path.read_text(encoding='utf-8'),parse_constant=reject_constant)


def project_path(project,value,extension=None):
    if not isinstance(value,str) or not value.startswith('res://') or any(x in value for x in ['..','\\','%','\r','\n','\x00']):
        raise ValueError('unsafe project-relative path')
    path=(project/value[6:]).resolve()
    if not path.is_relative_to(project.resolve()):
        raise ValueError('path escapes project through a symlink')
    if extension and path.suffix!=extension:
        raise ValueError('wrong file extension')
    return path


def inspect(path: Path,project: Path,verify_assets=True):
    errors=[];warnings=[]
    def require(ok,message):
        if not ok:errors.append(message)
    try:
        doc=load_json(path)
    except (OSError,ValueError) as exc:
        return {'path':str(path),'ok':False,'errors':[str(exc)],'warnings':[]}
    if not isinstance(doc,dict):
        return {'path':str(path),'ok':False,'errors':['layout root must be an object'],'warnings':[]}
    require(finite(doc.get('schema_version')) and doc['schema_version']==1,'schema_version must be integer1')
    require(isinstance(doc.get('environment_id'),str) and bool(doc.get('environment_id')),'environment_id must be nonempty')
    image=doc.get('image_size_px');extent=doc.get('extent_m')
    require(vector(image,2) and all(0<x<=8192 and x==math.floor(x) for x in image),'image_size_px must contain integral dimensions1..8192')
    require(vector(extent,2) and all(0<x<=10000 for x in extent),'extent_m must contain finite positive extents<=10000')
    calibration=doc.get('calibration',{})
    require(isinstance(calibration,dict) and calibration.get('truth') in ['authored_geometry','estimated_art_plane'],'explicit calibration.truth is required')
    if isinstance(calibration,dict) and calibration.get('truth')=='estimated_art_plane':
        warnings.append('Manually estimated image-plane spatial geometry; not a recovered metric scene.')
    actor=doc.get('actor',{})
    require(isinstance(actor,dict),'actor must be an object')
    if isinstance(actor,dict):
        for field in ['height_m','crouch_height_m','radius_m','speed_m_s']:
            require(finite(actor.get(field)) and actor[field]>0,'actor.'+field+' must be finite and positive')
        require(vector(actor.get('spawn_px'),2),'actor.spawn_px must be finite')
        if all(finite(actor.get(x)) for x in ['height_m','crouch_height_m','radius_m']):
            require(2*actor['radius_m']<actor['crouch_height_m']<=actor['height_m']<=4,'actor capsule dimensions inconsistent or >4m')
    keys=['surfaces','obstacles','ladders','anchors','volumes','navigation','connections','lanes','fx_regions']
    for key in keys:
        require(isinstance(doc.get(key,[]),list) and len(doc.get(key,[]))<=512,key+' must be an array of <=512records')
    if errors:return {'path':str(path),'ok':False,'errors':errors,'warnings':warnings}
    ids={};lanes={};segments=0
    for lane in doc.get('lanes',[]):
        if not isinstance(lane,dict) or not isinstance(lane.get('id'),str) or not finite(lane.get('z_m')):
            errors.append('lane requires stableid and finite z_m');continue
        require(lane['id'] not in lanes,'duplicate lane '+lane['id']);lanes[lane['id']]=lane['z_m']
    for section in ['surfaces','obstacles','ladders','anchors','volumes']:
        for item in doc.get(section,[]):
            if not isinstance(item,dict) or not isinstance(item.get('id'),str) or not item.get('id'):
                errors.append(section+' record requires stable nonemptyid');continue
            key=item['id'];require(key not in ids,'duplicate spatialid '+key);ids[key]=item
            if section in ['surfaces','obstacles']:
                points=item.get('points_px')
                good=isinstance(points,list) and 2<=len(points)<=512 and all(vector(x,2) for x in points)
                require(good,key+' points must contain2..512finite source-pixel coordinates')
                if good:
                    segments+=len(points)-1
                    require(all(math.dist(a,b)>.001 for a,b in zip(points,points[1:])),key+' contains zero-length segment')
                    require(all(-image[0]<=p[0]<=2*image[0] and -image[1]<=p[1]<=2*image[1] for p in points),key+' proxy coordinates exceed allowed authoring margin')
                require(finite(item.get('thickness_m',.08)) and 0<item.get('thickness_m',.08)<=5,key+' invalid proxy thickness')
                require(type(item.get('fixture_collision',True)) is bool,key+' fixture_collision must be boolean')
            elif section=='ladders':
                require(vector(item.get('bottom_px'),2) and vector(item.get('top_px'),2),key+' ladder endpoints invalid')
            elif section=='anchors':
                require(item.get('kind') in KINDS and vector(item.get('position_px'),2),key+' anchor type or position invalid')
                if vector(item.get('position_px'),2):require(0<=item['position_px'][0]<=image[0] and 0<=item['position_px'][1]<=image[1],key+' anchor outside original source frame')
                require(finite(item.get('reach_m',1.2)) and item.get('reach_m',1.2)>=0,key+' reach must be finite and nonnegative')
                if item.get('kind')=='interaction':
                    require(all(isinstance(item.get(x),str) and item[x] for x in ['machinery_id','command']),key+' requires machinery_id and command')
                if 'source_lane' in item:require(item['source_lane'] in lanes,key+' source_lane unknown')
                if item.get('kind')=='route_link':require(item.get('target_lane') in lanes and vector(item.get('target_foot_px'),2),key+' requires declared target lane and arrivalfoot')
            elif section=='volumes':
                require(item.get('kind') in VOLUMES and vector(item.get('rect_px'),4),key+' volume invalid')
                if vector(item.get('rect_px'),4):require(item['rect_px'][2]>0 and item['rect_px'][3]>0,key+' volume extent must be positive')
            for field in ['z_m','depth_m','clearance_m','radius_m','energy','range_m']:
                if field in item:require(finite(item[field]),key+'.'+field+' must be finite')
    require(len(doc.get('fx_regions',[]))<=32,'FX region budget exceeds32')
    for region in doc.get('fx_regions',[]):
        if not isinstance(region,dict):errors.append('FX region must be an object');continue
        require(region.get('id') not in ids and bool(region.get('id')),'duplicate or missing FX region id')
        require(region.get('kind') in ['sparks','arc','steam','smoke','thruster','plasma','debris','hologram','distortion','dust','light_pulse'],'unsupported FX kind')
        require(vector(region.get('position_px'),2) and finite(region.get('z_m')),'FX region pixel/depth registration invalid')
        require(vector(region.get('extent_m'),3) and min(region['extent_m'])>0,'FX extent must be positive')
        require(finite(region.get('intensity')) and 0<=region['intensity']<=1,'FX intensity outside0..1')
        require(isinstance(region.get('source_entity_id'),str) and bool(region['source_entity_id']),'FX source entity identity required')
    require(segments<=2048,'proxy segment budget exceeds2048')
    adjacency={key:set() for key in ids}
    for edge in doc.get('navigation',[]):
        valid=isinstance(edge,dict) and edge.get('from') in ids and edge.get('to') in ids
        require(valid,'navigation references nonexistent endpoint')
        if valid:
            require(edge.get('mode') in ['walk','climb','crouch','door','magnetic','tether'],'navigation mode unsupported')
            adjacency[edge['from']].add(edge['to'])
            if edge.get('bidirectional',True):adjacency[edge['to']].add(edge['from'])
    if 'entry' in ids and 'exit' in ids:
        visited=set();pending=['entry']
        while pending:
            current=pending.pop()
            if current in visited:continue
            visited.add(current);pending.extend(adjacency[current]-visited)
        require('exit' in visited,'navigation graph disconnects entry fromexit')
    for connection in doc.get('connections',[]):
        require(isinstance(connection,dict) and connection.get('anchor_id') in ids and all(isinstance(connection.get(x),str) and connection[x] for x in ['target_environment_id','target_anchor_id']),'invalid environment connection')
    camera=doc.get('camera',{})
    require(isinstance(camera,dict),'camera policy must be an object')
    if isinstance(camera,dict):
        require(vector(camera.get('pan_limit_px',[0,0]),2) and min(camera.get('pan_limit_px',[0,0]))>=0,'camera panlimit must be nonnegative')
        require(finite(camera.get('overscan_fraction',.04)) and 0<=camera.get('overscan_fraction',.04)<=.5,'camera overscan must be0..0.5')
        require(type(camera.get('follow_uses_full_inset',False)) is bool,'fullinset camera policy must be boolean')
    try:
        manifest_path=project_path(project,doc.get('environment_manifest'),'.json')
        if verify_assets:
            manifest=load_json(manifest_path)
            require(manifest.get('environment_id')==doc['environment_id'],'environment identity disagrees with renderer manifest')
            require(vector(manifest.get('extent_m'),2) and all(abs(a-b)<.00001 for a,b in zip(extent,manifest['extent_m'])),'camera extent disagrees with renderer manifest')
        if doc.get('preview_image'):
            image_path=project_path(project,doc['preview_image'])
            if verify_assets:
                with image_path.open('rb') as file:header=file.read(24)
                require(header[:8]==b'\x89PNG\r\n\x1a\n' and list(struct.unpack('>II',header[16:24]))==image,'preview dimensions disagree with original source image')
    except (OSError,ValueError,KeyError,struct.error) as exc:
        errors.append('asset registration: '+str(exc))
    return {'path':str(path),'environment_id':doc.get('environment_id'),'ok':not errors,'errors':errors,'warnings':warnings,'counts':{key:len(doc.get(key,[])) for key in keys},'proxy_segments':segments,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'geometry_truth':calibration.get('truth')}


def main(argv=None):
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('layouts',nargs='*',type=Path)
    parser.add_argument('--project',type=Path,default=Path('.'))
    parser.add_argument('--output',type=Path)
    parser.add_argument('--no-assets',action='store_true')
    args=parser.parse_args(argv)
    paths=args.layouts or sorted((args.project/'content/spatial_006').glob('*.json'))
    reports=[inspect(p,args.project,not args.no_assets) for p in paths]
    loaded={}
    for p,r in zip(paths,reports):
        if r['ok']:loaded[r['environment_id']]=load_json(p)
    for report in reports:
        if not report['ok']:continue
        for connection in loaded[report['environment_id']].get('connections',[]):
            target=loaded.get(connection['target_environment_id'])
            if target and connection['target_anchor_id'] not in {a['id'] for a in target.get('anchors',[])}:
                report['errors'].append('connection target anchor absent in loaded destination');report['ok']=False
    receipt={'schema_version':1,'suite':'ES006-spatial-source-validation','ok':bool(reports) and all(x['ok'] for x in reports),'reports':reports,'claim':'Structural source registration and topology checks; actual rendered traversal remains a separate gate.'}
    if args.output:
        args.output.parent.mkdir(parents=True,exist_ok=True);args.output.write_text(json.dumps(receipt,indent=2)+'\n')
    for report in reports:
        print(('PASS' if report['ok'] else 'FAIL'),report.get('environment_id',report['path']),'; '.join(report['errors']))
    print(f'{sum(x["ok"] for x in reports)}/{len(reports)} spatial layouts valid')
    return 0 if receipt['ok'] else 1

if __name__=='__main__':raise SystemExit(main())
