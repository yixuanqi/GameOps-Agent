"""Acquire only CC0 data, never execute upstream scripts. Capture provenance and exact hashes."""
import csv, datetime, hashlib, json, pathlib, re, shutil, subprocess, tempfile, zipfile
from urllib.parse import unquote
root=pathlib.Path(__file__).resolve().parents[1]
out=root/'assets/vendor'; evidence=root/'reports/valley'; evidence.mkdir(parents=True,exist_ok=True)
licenses=evidence/'licenses'; licenses.mkdir(exist_ok=True)
out.mkdir(exist_ok=True)
nature_url='https://github.com/WaviestSun/atelier-packs/releases/download/packs-2/kenney_nature-kit.zip'
nature_expected='fa7974a0d342bfe63c38664ba9f8ec1a4aab8ea25f099bdc56870e33588c4d9d'
nature_source='https://kenney.nl/assets/nature-kit'
kay_url='https://github.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0.git'
kay_revision='b0ca9bd96a8072ab36a3a5464f00ed1e06a16d07'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def normalize(s): return re.sub(r'[^a-z0-9]','',s.lower())
def gltf_json(p):
    if p.suffix.lower()=='.gltf': return json.loads(p.read_text(encoding='utf-8'))
    import struct
    data=p.read_bytes(); assert data[:4]==b'glTF'
    n=struct.unpack_from('<I',data,12)[0]
    return json.loads(data[20:20+n])
def license_text(base, name):
    candidates=sorted(p for p in base.rglob('*') if p.is_file() and p.name.lower().startswith('license') and p.suffix.lower() in ('.txt','.md',''))
    for p in candidates:
        t=p.read_text(encoding='utf-8',errors='replace')
        if 'CC0' in t or 'Creative Commons Zero' in t or 'CC0 1.0 Universal' in t:
            shutil.copyfile(p,licenses/(name+'.txt'))
            return
    raise RuntimeError('No CC0 license in '+name+' '+str(candidates))
def select(base, patterns, exclude=()):
    models=sorted((p for p in base.rglob('*') if p.is_file() and p.suffix.lower() in ('.glb','.gltf') and not any(bad in normalize(p.stem) for bad in exclude)), key=lambda p:(p.suffix.lower()!='.glb',len(str(p)),str(p)))
    for pattern in patterns:
        exact=[p for p in models if normalize(p.stem)==normalize(pattern)]
        if exact:return exact[0]
    for pattern in patterns:
        matches=[p for p in models if normalize(pattern) in normalize(p.stem)]
        if matches:return matches[0]
    raise RuntimeError('Missing models: '+str(patterns)+' inventory: '+str([p.name for p in models][:400]))
rows=[]; catalog={}
def stage(base, pack, source, revision, role, patterns):
    p=select(base,patterns,('spike','trap') if role=='floor' else ()); doc=gltf_json(p)
    # Preserve asset-relative paths and dependency paths (only referenced binary/texture data).
    dest=out/pack/p.relative_to(base); dest.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(p,dest)
    for item in doc.get('buffers',[])+doc.get('images',[]):
        uri=item.get('uri','')
        if not uri or uri.startswith('data:'):continue
        q=(p.parent/unquote(uri)).resolve(); q.relative_to(base.resolve())
        target=out/pack/q.relative_to(base.resolve());target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(q,target)
    path=dest.relative_to(root).as_posix()
    triangles=0
    for mesh in doc.get('meshes',[]):
        for prim in mesh.get('primitives',[]):
            if prim.get('mode',4)==4:
                acc=prim.get('indices',prim['attributes']['POSITION']); triangles+=doc['accessors'][acc]['count']//3
    rows.append([role, p.stem,'Kenney' if pack=='kenney' else 'Kay Lousberg',source,datetime.datetime.now(datetime.timezone.utc).date().isoformat(),'CC0-1.0',str((licenses/(pack+'.txt')).relative_to(root)),revision,sha(p),p.suffix,'original glTF/GLB and referenced files',triangles,len(doc.get('materials',[])), 'yes',path])
    catalog[role]='res://'+path
with tempfile.TemporaryDirectory() as tmp:
    tmp=pathlib.Path(tmp); z=tmp/'nature.zip'
    subprocess.run(['curl','-fL','--retry','2','--max-time','120',nature_url,'-o',str(z)],check=True)
    assert sha(z)==nature_expected, 'Kenney mirror archive digest mismatch'
    nature=tmp/'nature';nature.mkdir()
    with zipfile.ZipFile(z) as f:
        for info in f.infolist(): (nature/info.filename).resolve().relative_to(nature.resolve())
        f.extractall(nature)
    license_text(nature,'kenney'); nrev=sha(z)
    for role,pats in {
        'tree_a':['tree_pineTallA_detailed','tree_pineTallA','tree_pineA'],
        'tree_b':['tree_pineTallB_detailed','tree_pineTallB','tree_pineB'],
        'tree_c':['tree_oak','tree_default','tree_pineTallC'],
        'bush_a':['plant_bushDetailed','plant_bush'],
        'bush_b':['plant_bushLarge','plant_bushSmall'],
        'rock_a':['rock_largeA','rock_smallA'],
        'rock_b':['rock_largeB','rock_smallB'],
        'rock_c':['rock_tallB','rock_tallA','rock_largeC'],
    }.items():stage(nature,'kenney',nature_source+' | '+nature_url,nrev,role,pats)
    kay=tmp/'kay'
    subprocess.run(['git','init',str(kay)],check=True)
    subprocess.run(['git','-C',str(kay),'remote','add','origin',kay_url],check=True)
    subprocess.run(['git','-C',str(kay),'fetch','--depth','1','origin',kay_revision],check=True,timeout=120)
    subprocess.run(['git','-C',str(kay),'checkout','--detach','FETCH_HEAD'],check=True)
    krev=subprocess.check_output(['git','-C',str(kay),'rev-parse','HEAD'],text=True).strip()
    assert krev==kay_revision
    license_text(kay,'kaykit')
    for role,pats in {'pillar':['pillar','column'], 'arch':['wall_arch','arch'], 'wall':['wall_broken','wall'], 'floor':['floor_tile','floor']}.items():
        stage(kay,'kaykit',kay_url,krev,role,pats)
with (evidence/'manifest.csv').open('w',newline='',encoding='utf-8') as f:
    w=csv.writer(f);w.writerow('asset_id title author source_url obtained_utc license license_evidence pack_sha_or_revision source_sha format conversion triangles material_slots redistributable path'.split());w.writerows(rows)
(out/'catalog.json').write_text(json.dumps(catalog,indent=2))
(evidence/'catalog.json').write_text(json.dumps(catalog,indent=2))
print('ASSETS_READY',len(rows),'roles',len(set(r[-1] for r in rows)),'unique models',flush=True)
assert len(set(r[-1] for r in rows))>=10
