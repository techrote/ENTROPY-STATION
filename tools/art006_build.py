#!/usr/bin/env python3
"""Build ES-006 registered layers from pinned original art and bounded backing edits.

Colour is never interpreted as metric depth. Hand-authored mattes describe visible
silhouettes; source pixels define registration. Outputs use straight RGBA and keep
the native source frame. Pillow/NumPy are the only dependencies.
"""
from __future__ import annotations
import argparse, hashlib, json, math, shutil, subprocess
from collections import deque
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from art006_controls import build_controls

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "content/environments_006"
ATLAS_COMMIT = "b869b974a8019cb95cbaee1d43e79c7a55f35321"
ATLAS_TREE = "9c7b4b6463b29422937ca12d57f313078ed1f7b1"
SOURCES = {
 "low_bell_bunks": ("batches/ongoing-concepts/2026-12-11T1310Z-low-bell-bunks/the-low-bell-bunks.png", "fb77a361dc2f1bff569caa848b27f284df9863d4", [8.87,4.435], "The Low-Bell Bunks"),
 "inversion_clinic": ("batches/ongoing-concepts/2026-12-11T1410Z-inversion-clinic/the-inversion-clinic.png", "1b77763c839a7edd6a709c40c604e9565d3abcde", [12.8,8.5333333333], "The Inversion Clinic"),
 "white_keel_yard": ("batches/ongoing-concepts/2026-12-11T1300Z-white-keel-yard/es-018-the-white-keel-yard.png", "4e15aa33b17e7414382ae316daa03446d3fdb475", [41.8,23.525], "The White Keel Yard"),
 "brine_conservatory": ("batches/ongoing-concepts/2026-12-11T1100Z-brine-conservatory/es-016-the-brine-conservatory.png", "8a386f227353ff4cfb8044ccb775edaa4f2bc5f4", [15.36,10.24], "The Brine Conservatory"),
 "cartographers_wake": ("batches/ongoing-concepts/2026-12-11T1200Z-cartographers-wake/es-017-the-cartographers-wake.png", "f6cf710983fbca4777ac88a328c0fc6f90511440", [17.52,8.97], "The Cartographer's Wake"),
}
DESCRIPTIONS = {
 "low_bell_bunks": ("A warm room inside an obsolete pressure shell", "Terracotta linings, clipped blankets and a repaired galley make a small home inside much older charcoal hullwork. The stair leads to low sleeping tiers; the privacy cloth opens onto the lower bunk."),
 "inversion_clinic": ("A place of care beneath an upside-down hatch", "Jade tiles and warm rehabilitation bays occupy a compartment whose obsolete fittings still describe an earlier orientation. A wired partition moves along its floor track, changing access and visibility."),
 "white_keel_yard": ("Small repairs on a colossal ceramic hull", "A winding service path crosses platework that dwarfs its later pressure huts. A modest folding crane and patched cable cart show the scale of the people still maintaining the yard."),
 "brine_conservatory": ("An old water garden under patient maintenance", "Mineral beds, worn drains and a blue enclosed passage surround a quiet circulation floor. A separated salt frond reveals a fixed-coverage material transition without pretending to simulate plant growth."),
 "cartographers_wake": ("Instruments smaller than what they tried to measure", "An immense amber survey disc outlasts the workshops built around it. A small foreground instrument alternates open, covered and translucent insert states against the surviving slate floor."),
}

def sha(path): return hashlib.sha256(Path(path).read_bytes()).hexdigest()
def blob(path):
    b=Path(path).read_bytes(); return hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()
def save_json(path, value): Path(path).write_text(json.dumps(value,indent=2)+"\n")
def polygon(size, points, holes=(), scale=3):
    im=Image.new("L",(size[0]*scale,size[1]*scale));d=ImageDraw.Draw(im)
    d.polygon([(round(x*scale),round(y*scale)) for x,y in points],fill=255)
    for hole in holes:d.polygon([(round(x*scale),round(y*scale)) for x,y in hole],fill=0)
    return im.resize(size,Image.Resampling.LANCZOS)
def line_mask(size, segments, width=2, scale=3):
    im=Image.new("L",(size[0]*scale,size[1]*scale));d=ImageDraw.Draw(im)
    for pts in segments:d.line([(int(x*scale),int(y*scale)) for x,y in pts],fill=255,width=width*scale,joint="curve")
    return im.resize(size,Image.Resampling.LANCZOS)
def connected_matte(mask):
    """Reject disconnected colour-selection specks; restore enclosed metal rivets.

    Restricted to the small source object crop. The two intentionally open optical
    apertures exceed the hole-area limit and are explicitly cleared afterwards.
    """
    a=np.array(mask);ys,xs=np.where(a>8)
    if not len(xs):return mask
    x0,x1=max(0,int(xs.min())-1),min(a.shape[1],int(xs.max())+2)
    y0,y1=max(0,int(ys.min())-1),min(a.shape[0],int(ys.max())+2)
    crop=a[y0:y1,x0:x1];h,w=crop.shape
    def components(binary):
        seen=np.zeros(binary.shape,bool);out=[]
        for yy,xx in zip(*np.where(binary)):
            if seen[yy,xx]:continue
            seen[yy,xx]=True;q=deque([(int(yy),int(xx))]);part=[]
            while q:
                y,x=q.popleft();part.append((y,x))
                for dy,dx in [(0,1),(0,-1),(1,0),(-1,0),(1,1),(1,-1),(-1,1),(-1,-1)]:
                    ny,nx=y+dy,x+dx
                    if 0<=ny<h and 0<=nx<w and binary[ny,nx] and not seen[ny,nx]:
                        seen[ny,nx]=True;q.append((ny,nx))
            out.append(part)
        return out
    parts=components(crop>16);keep=np.zeros(crop.shape,np.uint8)
    for y,x in max(parts,key=len):keep[y,x]=255
    halo=np.array(Image.fromarray(keep).filter(ImageFilter.MaxFilter(3)))>0
    crop[~halo]=0
    for part in components(crop<=16):
        if len(part)>40 or any(y in (0,h-1) or x in (0,w-1) for y,x in part):continue
        for y,x in part:crop[y,x]=255
    a[y0:y1,x0:x1]=crop
    return Image.fromarray(a)
def union(*masks): return Image.fromarray(np.maximum.reduce([np.array(m) for m in masks]))
def subtract(a,b): return Image.fromarray(np.minimum(np.array(a),255-np.array(b)))
def extract(source, mask):
    a=np.dstack([np.array(source.convert("RGB")),np.array(mask)])
    a[a[...,3]==0,:3]=0
    return Image.fromarray(a,"RGBA")
def write(im,path): im.save(path,optimize=True)
def feather_support(mask, radius=9):
    # Dilation ensures that the old object edge is removed completely, followed by
    # a bounded blend collar. Pixels beyond the collar remain byte-identical.
    expanded=mask.filter(ImageFilter.MaxFilter(radius*2+1))
    soft=expanded.filter(ImageFilter.GaussianBlur(radius/3))
    a=np.array(soft);a[a<2]=0;a[a>253]=255
    return Image.fromarray(a)
def repair(source,donor,mask,box=None):
    donor=donor.convert("RGB")
    full=source.copy()
    if box:
        donor=donor.resize((box[2]-box[0],box[3]-box[1]),Image.Resampling.LANCZOS)
        full.paste(donor,(box[0],box[1]))
    else:full=donor.resize(source.size,Image.Resampling.LANCZOS)
    # Work in linear light at the registration boundary; no straight-RGB dark fringe.
    a=np.array(mask,dtype=np.float64)[...,None]/255
    s=np.array(source,dtype=np.float64)/255;d=np.array(full,dtype=np.float64)/255
    s_lin=srgb_to_linear(s);d_lin=srgb_to_linear(d)
    v=np.clip(np.rint(linear_to_srgb(s_lin*(1-a)+d_lin*a)*255),0,255).astype(np.uint8)
    v[a[...,0]==0]=np.array(source)[a[...,0]==0]
    return Image.fromarray(v)
def srgb_to_linear(x):return np.where(x<=.04045,x/12.92,((x+.055)/1.055)**2.4)
def linear_to_srgb(x):return np.where(x<=.0031308,x*12.92,1.055*np.maximum(x,0)**(1/2.4)-.055)
def shadow(size, pts, opacity=75, blur=3):
    m=polygon(size,pts).filter(ImageFilter.GaussianBlur(blur));a=np.array(m,dtype=np.float64)*opacity/255
    rgba=np.zeros((size[1],size[0],4),np.uint8);rgba[...,:3]=[35,43,51];rgba[...,3]=np.rint(a).astype(np.uint8)
    rgba[rgba[...,3]==0,:3]=0;return Image.fromarray(rgba)
def witness(source,layer,boxes):
    s=np.array(source);l=np.array(layer);samples=[]
    for box in boxes:
        x0,y0,x1,y1=box;m=l[y0:y1,x0:x1,3]==255
        delta=np.abs(s[y0:y1,x0:x1,:3].astype(int)-l[y0:y1,x0:x1,:3].astype(int))[m]
        samples.append({"box_px":box,"opaque_samples":int(m.sum()),"max_rgb_delta":int(delta.max()) if delta.size else None})
    return {"method":"independent interior texture witnesses; not contour fitting landmarks","fit":"none: exact source coordinates and pixels","witnesses":samples}

def low_bell(source,folder,atlas):
    sz=source.size
    # The tear interiors are genuine holes, not a painted background.
    cloth=polygon(sz,[(1461,290),(1774,291),(1774,762),(1733,758),(1711,762),(1708,671),(1698,607),(1687,597),(1676,593),(1666,610),(1648,629),(1640,649),(1631,678),(1636,765),(1452,778),(1442,768),(1451,680),(1456,555),(1458,430)],holes=[[(1539,420),(1545,415),(1553,414),(1547,430),(1534,438)],[(1728,386),(1741,377),(1734,397),(1720,405)],[(1590,515),(1609,504),(1604,521),(1592,527),(1584,524)],[(1499,727),(1518,707),(1530,704),(1521,721),(1503,735)]])
    # Curtain rod stays fixed in the backing. The tied hem is a separate, fixed fixture.
    write(extract(source,cloth),folder/"curtain.png")
    # Only the cloth footprint and a finite 10px collar are reconstructed. Fixed rod,
    # stairs, hatch, galley and upper room are protected by the patch support mask.
    mask=feather_support(cloth,10)
    a=np.array(mask);a[:289]=0;a[:, :1430]=0
    mask=Image.fromarray(a)
    donor=Image.open(ROOT/"art_source/006_donors/low_bell_backing_crop.png")
    backing=repair(source,donor,mask,(1340,240,1774,887))
    write(mask,folder/"repair_coverage.png");write(backing,folder/"backing.png")
    return {"registration":witness(source,Image.open(folder/"curtain.png"),[[1480,350,1490,360],[1600,600,1610,610],[1750,450,1760,460]]),"components":["curtain.png"],"backing":"bounded local generated crop; original source pixels preserved outside published coverage; no recovered geometry","limits":["Right-clipped textile is not overscan; keep the reference view inside the documented safe camera window.","Curtain displacement is a graphical fixture; its fixed tie is not a simulated textile constraint."]}

def clinic(source,folder,atlas):
    sz=source.size
    outer=polygon(sz,[(1111,308),(1129,302),(1352,312),(1368,320),(1373,339),(1375,743),(1367,770),(1375,779),(1371,788),(1361,789),(1357,781),(1147,855),(1139,866),(1127,866),(1120,856),(1110,855),(1101,841),(1097,813),(1097,359),(1101,325)])
    glass=polygon(sz,[(1126,329),(1348,333),(1357,344),(1360,566),(1124,614),(1123,350)])
    frame=subtract(outer,glass)
    write(extract(source,frame),folder/"divider_frame.png")
    mask=feather_support(outer,12)
    donor=Image.open(ROOT/"art_source/006_donors/clinic_backing_crop.png")
    # Additional shadow support is authored separately and is deliberately small.
    mask=union(mask,polygon(sz,[(1108,830),(1373,757),(1433,786),(1153,882),(1046,870)]).filter(ImageFilter.GaussianBlur(6)))
    a=np.array(mask);a[:, :1032]=0;a[:,1440:]=0;a[:280]=0;a[920:]=0;mask=Image.fromarray(a)
    backing=repair(source,donor,mask,(1020,280,1440,930))
    # The cast panel shadow extends left of the divider crop. It has its own
    # targeted donor and mask, rather than leaving a detached baked shadow behind.
    shadow_mask=polygon(sz,[(772,806),(1016,739),(1082,748),(1087,845),(1056,870),(796,830)]).filter(ImageFilter.GaussianBlur(7))
    donor_shadow=Image.open(ROOT/"art_source/006_donors/clinic_shadow_crop.png")
    backing=repair(backing,donor_shadow,shadow_mask,(760,680,1160,940))
    mask=union(mask,shadow_mask)
    write(backing,folder/"backing.png");write(mask,folder/"repair_coverage.png")
    # This is an explicitly authored coverage control, not recovered optical glass.
    # The wire pattern is procedural, defined inside the exact source-frame aperture.
    rgba=np.zeros((sz[1],sz[0],4),np.uint8);rgba[...,:3]=[143,151,127];rgba[...,3]=np.rint(np.array(glass)*.23).astype(np.uint8)
    wire=Image.new("L",sz);d=ImageDraw.Draw(wire)
    for x in range(900,1550,15):
        d.line([(x,310),(x+170,635)],fill=180,width=1)
        d.line([(x,310),(x-170,635)],fill=180,width=1)
    w=np.minimum(np.array(wire),np.array(glass));rgba[...,3]=np.maximum(rgba[...,3],w)
    rgba[w>0,:3]=[78,84,72];rgba[rgba[...,3]==0,:3]=0
    write(Image.fromarray(rgba),folder/"divider_glass.png")
    clear=rgba.copy();clear[...,3]=np.minimum(np.array(glass),w);clear[clear[...,3]==0,:3]=0
    write(Image.fromarray(clear),folder/"divider_clear.png")
    write(shadow(sz,[(1108,843),(1356,770),(1410,796),(1160,875)],55,6),folder/"divider_contact_shadow.png")
    return {"registration":witness(source,Image.open(folder/"divider_frame.png"),[[1103,600,1110,610],[1150,700,1165,715],[1320,730,1335,745]]),"components":["divider_frame.png","divider_glass.png","divider_clear.png","divider_contact_shadow.png"],"backing":"local generated crop constrained by explicit silhouette/shadow support; off-window pixels preserved","limits":["Wire glass has artist-authored digital coverage, not optical transmission, refraction or source-derived normals.","Contact shadow is a separate artistic approximation and should follow the accepted graphical position."]}

def white_keel(source,folder,atlas):
    sz=source.size
    base=polygon(sz,[(179,757),(199,753),(216,750),(224,773),(222,802),(243,811),(270,806),(289,811),(294,834),(310,839),(365,860),(379,870),(381,883),(398,891),(393,901),(354,903),(332,891),(305,885),(309,898),(316,904),(314,914),(269,917),(247,905),(244,889),(213,879),(180,875),(164,882),(163,890),(125,890),(122,877),(128,861),(163,844),(179,836)])
    inner=polygon(sz,[(202,793),(208,744),(216,716),(221,700),(235,692),(246,695),(258,698),(270,695),(299,678),(326,665),(344,656),(364,651),(378,652),(384,662),(380,679),(366,694),(355,706),(275,750),(268,776),(268,799),(257,814),(232,819),(212,809)])
    outer=polygon(sz,[(362,664),(370,655),(384,645),(500,638),(508,633),(517,636),(521,643),(539,640),(545,636),(560,639),(570,642),(578,639),(586,643),(588,665),(585,689),(576,702),(565,705),(554,696),(550,680),(418,688),(389,700),(372,703),(362,692),(358,676)])
    # Remove shared component ownership in the source pose. At articulation the
    # round elbow overlap is supplied by the upper component's opaque joint plate.
    inner=subtract(inner,outer)
    base=subtract(base,union(inner,outer))
    # The silver pedestal behind the angled inner boom is stationary. The first
    # recovered matte assigned its broad left face to the moving boom and kept
    # only the narrow right-hand cylinder mount. That passed point attachment
    # checks while exposing a missing column in the raised pose. Recover only
    # the visible authentic source pixels; no hidden rear surface is invented.
    stanchion=polygon(sz,[(261,754),(269,750),(274,748),(281,748),
        (283,752),(282,764),(282,776),(285,782),(294,791),(294,801),(289,808),
        (277,815),(260,815),(249,811),(250,801),(253,785),(257,767)])
    inner=subtract(inner,stanchion)
    base=union(base,stanchion)
    cylinder=polygon(sz,[(271,786),(277,777),(322,741),(329,736),(335,742),(368,703),(374,701),(378,704),(375,711),(343,751),(287,798),(278,800)])
    hook=line_mask(sz,[[(569,700),(570,711),(565,723)],[(565,723),(536,773)],[(568,722),(598,769)]],7)
    luminance=np.mean(np.array(source,dtype=np.float32),axis=2)
    # Locate dark cable pixels inside independently authored narrow corridors.
    # This retains the original 1px wires without drawing a white background strip.
    hook=Image.fromarray(np.rint(np.array(hook)*np.clip((185-luminance)/60,0,1)).astype(np.uint8))
    # The rigid metal shackle is not a tension wire: keep its native opaque
    # contour independently of the fine-line luminance matte.
    hook=union(hook,polygon(sz,[(564,697),(577,697),(575,714),(576,720),(572,727),(567,727),(562,721),(560,717),(564,713)],holes=[[(567,702),(573,702),(572,712),(567,712)]]))
    hook=union(hook,polygon(sz,[(532,769),(541,765),(602,769),(605,780),(598,787),(592,779),(540,783),(536,791),(529,789),(528,778)]))
    masks={"crane_base":base,"crane_inner_boom":inner,"crane_outer_boom":outer,"crane_cylinder":cylinder,"crane_hook":hook}
    for name,m in masks.items():write(extract(source,m),folder/(name+".png"))
    deployed=Image.new("RGBA",sz)
    for name in ["crane_base","crane_inner_boom","crane_cylinder","crane_outer_boom","crane_hook"]:deployed=Image.alpha_composite(deployed,Image.open(folder/(name+".png")))
    write(deployed,folder/"crane_deployed.png")
    crop=Image.open(atlas/"experiments/backing-recovery/2026-12-11T1330Z-white-keel-yard-crane-off/crane-off-crop.png").convert("RGB")
    backing=source.copy();backing.paste(crop,(0,565));write(backing,folder/"backing.png")
    cov=np.zeros((sz[1],sz[0]),np.uint8);cov[np.any(np.array(backing)!=np.array(source),axis=2)]=255;write(Image.fromarray(cov),folder/"repair_coverage.png")
    # Independent planar shadow proxy; the source shadow is NOT silently retained.
    write(shadow(sz,[(102,852),(180,835),(262,813),(354,820),(467,819),(541,835),(593,844),(585,852),(506,855),(465,841),(344,838),(276,842),(242,869),(177,877),(127,873),(50,864),(48,854)],70,2),folder/"crane_contact_shadow.png")
    return {"registration":witness(source,deployed,[[191,766,197,778],[243,735,250,743],[409,661,420,672],[557,653,565,662]]),"components":[x+".png" for x in masks]+["crane_deployed.png","crane_contact_shadow.png"],"pivots_px":{"base":[237,803],"inner":[237,803],"outer":[371,671],"hook":[569,707],"cylinder_base":[280,790],"cylinder_rod":[371,704]},"backing":"retained exact atlas crane-off crop; unaffected source outside published patch remains unchanged","limits":["Selected mechanism uses exact-source component pixels, not the earlier 2.77px training-fit donor.","Planar rig is authored presentation kinematics; neither 3D reconstruction nor a physical crane solver.","Separate contact/cast shape is an artistic approximation; no measured sun geometry or physically qualified moving cast shadow.","The atlas folded endpoint remains a study and is not used as evidence of continuous motion."]}

def brine(source,folder,atlas):
    sz=source.size
    # Transfer the already qualified common-coverage dry/frost pair unchanged,
    # except remove documented alpha specks outside the authored component window.
    dry=Image.open(atlas/"experiments/layer-separation/2026-12-11T1120Z-brine-conservatory-frond/frond.rgba.png").convert("RGBA")
    frost=Image.open(atlas/"experiments/layer-variations/2026-12-11T1140Z-brine-conservatory-frost/frond-salt-frost.rgba.png").convert("RGBA")
    a=np.array(dry);b=np.array(frost);assert a.shape==b.shape and np.array_equal(a[...,3],b[...,3])
    outside=np.ones(a.shape[:2],bool);outside[565:950,0:370]=False
    removed=int((a[...,3][outside]>0).sum());a[outside]=0;b[outside]=0;a[a[...,3]==0,:3]=0;b[b[...,3]==0,:3]=0
    write(Image.fromarray(a),folder/"frond_dry.png");write(Image.fromarray(b),folder/"frond_frost.png")
    mask=polygon(sz,[(0,565),(340,565),(375,790),(461,900),(432,1024),(0,1024)])
    mask=feather_support(mask,12)
    donor=Image.open(atlas/"experiments/layer-separation/2026-12-11T1120Z-brine-conservatory-frond/backing-donor.png")
    write(repair(source,donor,mask),folder/"backing.png");write(mask,folder/"repair_coverage.png")
    write(shadow(sz,[(66,917),(141,913),(309,867),(424,911),(250,970),(84,960),(0,1024),(0,948)],45,8),folder/"frond_contact_shadow.png")
    return {"registration":{"method":"native-frame donor, manually authored placement","status":"approximate; original twig shape was redrawn","fit_rms_px":None,"independent_alignment_qualification":"not claimed"},"components":["frond_dry.png","frond_frost.png","frond_contact_shadow.png"],"alpha_specks_removed_outside_component_window":removed,"backing":"source-protected local patch derived from atlas backing donor; floor under removed pot is reconstructed, not known","limits":["Native donor geometry differs from the concept's branches; the state pair is independently qualified for common coverage, not exact source silhouette.","Left-edge frond clipping remains; no off-frame overscan or physical frost growth is claimed.","Shadow is an explicitly artistic approximation."]}

def cartographer(source,folder,atlas):
    sz=source.size
    m=Image.new("L",sz);d=ImageDraw.Draw(m)
    d.ellipse((1447,574,1519,647),fill=255);d.ellipse((1455,583,1510,634),fill=0)
    frame=polygon(sz,[(1434,595),(1446,591),(1455,640),(1468,644),(1471,640),(1474,635),(1497,639),(1498,647),(1537,652),(1542,644),(1543,597),(1591,598),(1593,641),(1561,644),(1562,666),(1540,667),(1540,663),(1493,663),(1496,675),(1505,679),(1504,691),(1493,696),(1490,757),(1488,768),(1479,780),(1473,817),(1480,819),(1481,825),(1460,827),(1454,821),(1466,816),(1467,779),(1462,774),(1464,703),(1468,687),(1456,680),(1455,673),(1467,665),(1437,663),(1432,657)],holes=[[(1546,605),(1583,607),(1583,633),(1546,632)]])
    legs=polygon(sz,[(1458,679),(1470,684),(1465,697),(1418,829),(1415,839),(1420,842),(1419,848),(1394,850),(1391,846),(1405,839),(1411,819),(1453,696)])
    legs=union(legs,polygon(sz,[(1494,679),(1505,682),(1510,696),(1578,832),(1581,840),(1591,842),(1593,847),(1572,851),(1567,845),(1574,840),(1565,822),(1498,702)]),line_mask(sz,[[(1444,775),(1478,765),(1542,775)]],3))
    m=union(m,frame,legs)
    # Widen the candidate search region around thin bronze members, then reject
    # cool slate background by colour and dark-metal evidence. This corrects the
    # first manual matte's visible triangular strips of baked floor beside legs.
    broad=m.filter(ImageFilter.MaxFilter(15))
    c=np.array(source,dtype=np.float32)
    bronze=np.maximum((c[...,0]-c[...,2]-4)/10,(38-np.max(c,axis=2))/25)
    quality=np.clip(bronze,0,1)
    m=connected_matte(Image.fromarray(np.rint(np.array(broad)*quality).astype(np.uint8)))
    # The large ring and inset are empty openings. They retain exact background
    # response; source floor inside them never becomes opaque sprite colour.
    aperture=Image.new("L",sz);dd=ImageDraw.Draw(aperture);dd.ellipse((1455,583,1510,634),fill=255);dd.polygon([(1546,605),(1583,607),(1583,633),(1546,632)],fill=255)
    m=subtract(m,aperture)
    clear=extract(source,m);write(clear,folder/"instrument_clear.png")
    smoke=np.array(clear);insert=polygon(sz,[(1546,605),(1583,607),(1583,633),(1546,632)])
    ins=np.array(insert)
    # The antialias kernel must not mutate carrier pixels beyond the declared
    # insert window. Quantization can make a 1/255 source edge alpha zero at 50%;
    # clear its RGB too so filtered sampling cannot leak an invisible matte.
    yy,xx=np.indices(ins.shape);ins[(xx<1546)|(xx>1583)|(yy<605)|(yy>633)]=0
    rgb=np.array(source);smoke[ins>0,:3]=np.clip(rgb[ins>0]*np.array([.56,.72,.93]),0,255).astype(np.uint8);smoke[...,3]=np.maximum(smoke[...,3],np.rint(ins*.5).astype(np.uint8));smoke[smoke[...,3]==0,:3]=0
    write(Image.fromarray(smoke),folder/"instrument_smoke.png")
    closed=np.array(clear);closed[ins>0,:3]=rgb[ins>0];closed[...,3]=np.maximum(closed[...,3],ins);write(Image.fromarray(closed),folder/"instrument_closed.png")
    mask=feather_support(m,8);mask=union(mask,polygon(sz,[(1390,834),(1461,813),(1594,835),(1606,861),(1530,875),(1390,862)]).filter(ImageFilter.GaussianBlur(5)))
    donor=Image.open(atlas/"experiments/layer-separation/2026-12-11T1220Z-cartographers-wake-tripod/backing-donor.png")
    write(repair(source,donor,mask),folder/"backing.png");write(mask,folder/"repair_coverage.png")
    write(shadow(sz,[(1403,842),(1468,818),(1579,844),(1594,855),(1450,858)],48,6),folder/"instrument_contact_shadow.png")
    return {"registration":witness(source,clear,[[1450,610,1454,620],[1474,650,1482,659],[1560,599,1575,603]]),"components":["instrument_clear.png","instrument_smoke.png","instrument_closed.png","instrument_contact_shadow.png"],"backing":"local source-protected patch from atlas donor; no whole-frame re-generation","limits":["Source-extracted hardware replaces the earlier enlarged/shifted atlas instrument, eliminating affine registration inference.","Smoke insert is a 50% digital coverage control, not measured glass transmission or refraction.","Contact shadow is an authored approximation."]}

BUILDERS={"low_bell_bunks":low_bell,"inversion_clinic":clinic,"white_keel_yard":white_keel,"brine_conservatory":brine,"cartographers_wake":cartographer}

def near_occluder(key,source,folder):
    """Immutable source-registered foreground. Never independently translate it.

    These pixels already exist in the painting. Drawing the same pixels at the
    same projection adds the missing foreground depth test for live actors. It is
    valid only with identical parallax, no camera orbit and no layer offset. No
    hidden surface is claimed for these stationary members.
    """
    size=source.size
    if key=="low_bell_bunks":
        mask=line_mask(size,[[(451,700),(451,535),(457,502),(470,482),(1120,105),(1270,104)],[(455,557),(1121,168),(1264,168)],[(570,432),(570,577)],[(767,324),(767,433)],[(951,216),(951,348)],[(1121,105),(1121,278)]],9)
    elif key=="inversion_clinic":
        mask=union(polygon(size,[(0,584),(24,590),(44,621),(66,683),(86,736),(90,938),(239,963),(482,990),(520,1024),(0,1024)]),polygon(size,[(1536,730),(1496,804),(1422,897),(1310,978),(1079,1004),(1100,1024),(1536,1024)]))
    elif key=="white_keel_yard":
        mask=line_mask(size,[[(1137,454),(1178,481),(1222,502),(1276,521),(1325,520),(1370,504),(1410,478),(1450,444)],[(1142,474),(1182,500),(1223,520),(1278,539),(1329,538),(1374,520),(1416,491),(1452,461)],[(1140,455),(1144,480)],[(1179,483),(1184,510)],[(1222,502),(1227,532)],[(1276,521),(1281,550)],[(1325,519),(1331,547)],[(1370,503),(1376,531)],[(1410,478),(1417,503)]],3)
    elif key=="brine_conservatory":
        mask=polygon(size,[(934,1024),(934,871),(961,868),(962,831),(989,824),(1005,808),(1020,790),(1033,790),(1040,775),(1086,781),(1096,758),(1120,732),(1175,725),(1229,717),(1261,702),(1271,665),(1296,643),(1322,635),(1340,620),(1355,628),(1395,650),(1439,644),(1489,649),(1536,643),(1536,1024)])
    else:
        mask=union(polygon(size,[(0,0),(43,0),(47,490),(40,531),(39,700),(49,744),(0,769)]),polygon(size,[(162,487),(183,483),(197,512),(197,691),(184,716),(173,721),(173,524)]))
    write(extract(source,mask),folder/"near_occluder.png")
    return {"kind":"stationary_source_registered_occluder","source_pixels":"exact original RGB; hand-authored coverage matte","camera_constraint":"same art projection, parallax=1, offset=0; no independent transform or camera orbit","backing":"none for stationary member; source painting retains it and the identical registered foreground restores correct live-actor occlusion","movement_allowed":False}

def environment_manifest(key,folder,source,extent,title,detail):
    prefix="res://content/environments_006/"+key+"/"
    return {"schema_version":2,"environment_id":"es:"+key,"title":title,"description":"Original orbital archaeology with source-native layered presentation and separately authored machinery/traversal fixtures.","projection":"side" if key=="low_bell_bunks" else "oblique","extent_m":extent,"camera":{"position_m":[0,0,32],"target_m":[0,0,0],"up_xyz":[0,1,0],"vertical_size_m":extent[1],"near_m":.05,"far_m":200},"layers":[{"id":"recovered_architecture","depth_m":2.0,"order":0,"alpha_mode":"opaque","albedo":prefix+"backing.png","parallax":1.0,"dimensions_px":list(source.size),"color_space":"srgb","surface_kind":"baked_lit_color","lit":False,"maps":{},"map_color_spaces":{}}],"colliders":[],"anchors":[],"lights":[],"fx_regions":[],"connections":[],"provenance":{"type":"original_ai_art_with_source_registered_components","rights":"Original owner project artwork from techrote/entsta-maps. No third-party art. Public project licence remains unselected.","alpha":"straight","atlas_commit":ATLAS_COMMIT,"atlas_tree":ATLAS_TREE,"source_blob":SOURCES[key][1],"native_dimensions_px":list(source.size),"source_frame":"pixel top-left; +x right, +y down; full original frame retained","source_camera":"apparent side/oblique composition, not recovered camera calibration","auxiliary_truth":"No metric depth or recovered geometric normal maps. Layer depths and metres are authored staging values. Digital alpha is coverage, not optical transmission.","camera_limits":{"minimum_zoom":1.04,"pan_fraction_of_extent":[.012,.012],"overscan":"source frame inset only; no invented off-frame pixels"},"machinery_sidecar":prefix+"machinery.json","spatial_sidecar":"res://content/spatial_006/"+key+".json","asset_detail":detail}}

def build(atlas,only):
    selected=list(SOURCES) if not only else only
    for key in selected:
        src_path,expected,extent,title=SOURCES[key];original=atlas/src_path
        assert blob(original)==expected,(key,"source blob mismatch",blob(original))
        folder=OUT/key;folder.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(original,folder/"source.png")
        source=Image.open(original).convert("RGB")
        detail=BUILDERS[key](source,folder,atlas)
        detail["stationary_occlusion"]=near_occluder(key,source,folder)
        controls=build_controls(key,folder)
        detail["auxiliary_controls"]=controls
        save_json(folder/"auxiliary_controls.json",controls)
        save_json(folder/"production.json",{"schema_version":1,"environment_id":"es:"+key,"source":{"repository":"techrote/entsta-maps","commit":ATLAS_COMMIT,"tree":ATLAS_TREE,"path":src_path,"blob":expected,"sha256":sha(original),"dimensions_px":list(source.size)},"builder":"res://tools/art006_build.py","builder_sha256":sha(__file__),"alpha":"straight","normal_maps":"explicit artist-authored planar response control; not recovered geometric normals","depth_maps":"absent; metric depth cannot be inferred from the source","detail":detail})
        # Existing authored sidecars may evolve independently; do not overwrite them.
        manifest=environment_manifest(key,folder,source,extent,title,detail)
        manifest["description"]=DESCRIPTIONS[key][1]
        manifest["layers"].append({"id":"registered_near_occluder","depth_m":-.05,"order":0,"alpha_mode":"cutout","alpha_cutoff":.36,"albedo":"res://content/environments_006/"+key+"/near_occluder.png","parallax":1.0,"dimensions_px":list(source.size),"color_space":"srgb","surface_kind":"baked_lit_color","lit":False,"maps":{},"map_color_spaces":{}})
        for layer in manifest["layers"]:
            layer.update({"lit":True,"normal_space":"camera_opengl","normal_strength":0.7,"baked_preserve":1.0,"relight_strength":controls["selected_relight_gain"],"emission_strength":0.12,"maps":{channel:"res://content/environments_006/"+key+"/"+channel+"_control.png" for channel in ["normal","roughness","material","emissive"]},"map_color_spaces":{"normal":"linear","roughness":"linear","material":"linear","emissive":"srgb"}})
        manifest["provenance"]["auxiliary_truth"]="Explicit artist-authored planar normal controls, roughness/material regions and lamp emission masks. No reconstructed geometry, measured material parameters or metric depth. Neutral beauty retained with relight/emission multipliers zero."
        path=folder/"environment.json"
        if path.exists():
            old=json.loads(path.read_text())
            for field in ["extent_m","camera","anchors","connections","lights","fx_regions","colliders"]:
                if field in old:manifest[field]=old[field]
        save_json(path,manifest)
        index=[{"path":p.name,"sha256":sha(p),"bytes":p.stat().st_size} for p in sorted(folder.glob("*.png"))]
        save_json(folder/"asset_index.json",{"schema_version":1,"files":index})
        print(key,source.size,len(index),"assets")
    entries=[]
    for key,(_,_,extent,title) in SOURCES.items():
        entries.append({"id":key,"environment_id":"es:"+key,"title":title,"subtitle":DESCRIPTIONS[key][0],"description":DESCRIPTIONS[key][1],"manifest":"res://content/environments_006/"+key+"/environment.json","machinery":"res://content/environments_006/"+key+"/machinery.json","spatial":"res://content/spatial_006/"+key+".json","native_dimensions_px":list(Image.open(OUT/key/"source.png").size) if (OUT/key/"source.png").exists() else [],"classification":"human_scale_interior" if key in ["low_bell_bunks","inversion_clinic"] else "exterior_industrial" if key=="white_keel_yard" else "infrastructure_interior","disposition":"Experimental / Draft / HOLD"})
    save_json(OUT/"catalogue.json",{"schema_version":1,"collection_id":"es:environmental_art_interaction_006","title":"Places That Remember","atlas_commit":ATLAS_COMMIT,"atlas_tree":ATLAS_TREE,"baseline_visual_commit":"5bfd274c4b246b636493f83805b0adccfd10a3c1","environments":entries})

if __name__=="__main__":
    ap=argparse.ArgumentParser();ap.add_argument("--atlas",type=Path,required=True);ap.add_argument("--only",nargs="*",choices=list(SOURCES));args=ap.parse_args();build(args.atlas,args.only)
