"""G1 enhanced assets. Powered by Poly Haven. No external code is executed."""
import csv, datetime, hashlib, json, pathlib, re, shutil, struct, subprocess, tempfile, urllib.parse
root=pathlib.Path(__file__).resolve().parents[1]
out=root/'assets/vendor'; reports=root/'reports/quality'; reports.mkdir(parents=True,exist_ok=True)
license_dir=reports/'licenses';license_dir.mkdir(exist_ok=True)
catalog=json.loads((out/'catalog.json').read_text())
rows=[]; deps={}
locked=json.loads((root/'tools/quality_assets.lock.json').read_text())
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def download(url,p,expected=None):
    assert url.startswith('https://'),url
    p.parent.mkdir(parents=True,exist_ok=True)
    subprocess.run(['curl','-fsSL','--retry','1','--max-time','180','-A','MountainValleyLab/0.3 (GitHub yixuanqi/GameOps-Agent)',url,'-o',str(p)],check=True)
    if expected:
        assert hashlib.md5(p.read_bytes()).hexdigest()==expected, str(p)+' md5 mismatch'
    deps[p.relative_to(root).as_posix()]=digest(p)
def gltf(p):
    if p.suffix=='.glb':
        raw=p.read_bytes(); assert raw[:4]==b'glTF'
        return json.loads(raw[20:20+struct.unpack_from('<I',raw,12)[0]])
    return json.loads(p.read_text(encoding='utf-8'))
def triangle_count(doc):
    return sum(doc['accessors'][p.get('indices',p['attributes']['POSITION'])]['count']//3 for m in doc.get('meshes',[]) for p in m['primitives'] if p.get('mode',4)==4)
def urls(d,path=()):
    if isinstance(d,dict):
        if isinstance(d.get('url'),str):yield path,d
        for k,v in d.items():yield from urls(v,path+(k,))
    elif isinstance(d,list):
        for i,v in enumerate(d):yield from urls(v,path+(str(i),))
def source_files(slug):
    # Actual public API metadata, saved verbatim alongside hashes.
    p=reports/(slug+'-files.json');download('https://api.polyhaven.com/files/'+slug,p)
    return json.loads(p.read_text())
def pick(d, suffix, hints):
    candidates=[]
    for keys,entry in urls(d):
        url=entry['url'];name=urllib.parse.unquote(urllib.parse.urlparse(url).path).lower()
        if name.endswith(suffix) and all(x in '/'.join(keys).lower() or x in name for x in hints):
            candidates.append((keys,entry))
    if not candidates:raise RuntimeError('Missing '+str((suffix,hints))+' keys='+str(list(d)))
    return min(candidates,key=lambda item:(len(item[0]),item[1].get('size',0)))[1]
def register(role,p,author,source,revision,doc=None):
    path=p.relative_to(root).as_posix()
    catalog[role]='res://'+path
    rows.append([role,author,source,'CC0-1.0',revision,digest(p),triangle_count(doc) if doc else '',len(doc.get('materials',[])) if doc else '',len(doc.get('skins',[])) if doc else '',len(doc.get('animations',[])) if doc else '',path])
def model(slug,role,author,budget):
    d=source_files(slug);entry=pick(d,'.gltf',['1k'])
    base=out/'polyhaven'/slug; p=base/pathlib.PurePosixPath(urllib.parse.unquote(urllib.parse.urlparse(entry['url']).path)).name
    download(entry['url'],p,entry.get('md5'))
    doc=gltf(p); count=triangle_count(doc);assert 0<count<=budget,(slug,count,budget)
    all_urls=list(urls(d))
    for item in doc.get('buffers',[])+doc.get('images',[]):
        uri=item.get('uri','')
        if not uri or uri.startswith('data:'):continue
        q=(base/urllib.parse.unquote(uri)).resolve();q.relative_to(base.resolve())
        name=q.name
        matches=[(keys,val) for keys,val in all_urls if urllib.parse.unquote(urllib.parse.urlparse(val['url']).path).endswith('/'+name)]
        if matches:
            _,dep=min(matches,key=lambda i:len(i[0]))
            download(dep['url'],q,dep.get('md5'))
        else:download(urllib.parse.urljoin(entry['url'],uri),q)
    register(role,p,author,'https://polyhaven.com/a/'+slug,digest(reports/(slug+'-files.json')),doc)
    print('MODEL',slug,count,len(doc.get('materials',[])),flush=True)
def texture(slug,role,kind,author):
    d=source_files(slug)
    entry=pick(d,'.jpg',['1k',kind])
    p=out/'polyhaven'/slug/(role+'.jpg')
    download(entry['url'],p,entry.get('md5'))
    register(role,p,author,'https://polyhaven.com/a/'+slug,digest(reports/(slug+'-files.json')))
# Keep asset evidence; user-facing credit is in README / docs.
(license_dir/'polyhaven.txt').write_text('Poly Haven assets CC0-1.0. License: https://polyhaven.com/license ; API: https://polyhaven.com/our-api ; Powered by Poly Haven. Asset sources and API data recorded in manifest.\n')
model('boulder_01','scan_rock','Rico Cilliers',160000)
model('fern_02','fern','Rico Cilliers; Rob Tuytel',20000)
# Only one near-view sapling initially; never scatter this high-detail asset hundreds of times.
model('pine_sapling_small','sapling','Rico Cilliers; Rob Tuytel',450000)
texture('forrest_ground_01','ground_color','diff','Rob Tuytel')
texture('forrest_ground_01','ground_normal','nor_gl','Rob Tuytel')
texture('forrest_ground_01','ground_rough','rough','Rob Tuytel')
texture('mossy_rock','rock_color','diff','Poly Haven contributor')
texture('mossy_rock','rock_normal','nor_gl','Poly Haven contributor')
with tempfile.TemporaryDirectory() as tmp:
    kay=pathlib.Path(tmp)/'adventures'
    url='https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0.git'
    subprocess.run(['git','init',str(kay)],check=True)
    subprocess.run(['git','-C',str(kay),'remote','add','origin',url],check=True)
    subprocess.run(['git','-C',str(kay),'fetch','--depth','1','origin',locked['kaykit_revision']],check=True,timeout=120)
    subprocess.run(['git','-C',str(kay),'checkout','--detach','FETCH_HEAD'],check=True)
    revision=subprocess.check_output(['git','-C',str(kay),'rev-parse','HEAD'],text=True).strip()
    assert revision==locked['kaykit_revision']
    lic=kay/'LICENSE.txt'; assert 'CC0' in lic.read_text(encoding='utf8')
    shutil.copyfile(lic,license_dir/'kaykit-character.txt')
    candidates=[]
    for p in sorted(kay.rglob('*')):
        if p.suffix.lower() not in ('.gltf','.glb'):continue
        try:d=gltf(p)
        except (ValueError,AssertionError):continue
        if not d.get('skins') or not d.get('animations'):continue
        names=[a.get('name','').lower() for a in d['animations']]
        if not all(any(k in name for name in names) for k in ('idle','walk','run')):continue
        candidates.append((p,d))
    if not candidates:raise RuntimeError('No actual skinned model with idle/walk/run clips')
    p,d=min(candidates,key=lambda a:('ranger' not in a[0].stem.lower(),'knight' not in a[0].stem.lower(),str(a[0])))
    base=out/'kaykit-character';dest=base/p.relative_to(kay);dest.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(p,dest);deps[dest.relative_to(root).as_posix()]=digest(dest)
    for item in d.get('buffers',[])+d.get('images',[]):
        uri=item.get('uri','')
        if not uri or uri.startswith('data:'):continue
        q=(p.parent/urllib.parse.unquote(uri)).resolve();q.relative_to(kay.resolve())
        target=base/q.relative_to(kay);target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(q,target);deps[target.relative_to(root).as_posix()]=digest(target)
    register('hero',dest,'Kay Lousberg',url,revision,d)
    (reports/'character-clips.json').write_text(json.dumps([a.get('name','') for a in d['animations']],indent=2))
    print('CHARACTER',p.name,'skins',len(d['skins']),'animations',len(d['animations']),flush=True)
for rel,expected in locked['files'].items():
    assert deps.get(rel)==expected, 'Source digest changed: '+rel
assert set(locked['files'])==set(k for k in deps if k.startswith('assets/vendor/')), 'Unreviewed dependency set'
with (reports/'enhanced-manifest.csv').open('w',newline='',encoding='utf8') as f:
    w=csv.writer(f);w.writerow('role author source license revision_or_metadata_sha256 sha256 triangles materials skins animations path'.split());w.writerows(rows)
(out/'quality_catalog.json').write_text(json.dumps(catalog,indent=2))
(reports/'quality_catalog.json').write_text(json.dumps(catalog,indent=2))
(reports/'dependencies-sha256.json').write_text(json.dumps(deps,indent=2))
print('QUALITY_ASSETS_READY',len(rows),flush=True)
