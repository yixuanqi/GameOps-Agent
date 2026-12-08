"""Acquire actual authored CC0 enemy assets; no generated mesh fallback."""
import hashlib,json,pathlib,struct,subprocess
ROOT=pathlib.Path(__file__).resolve().parents[1]
ASSETS=ROOT/'assets';REPORT=ROOT/'reports';ASSETS.mkdir(exist_ok=True);REPORT.mkdir(exist_ok=True)
P=ASSETS/'quaternius';P.mkdir(exist_ok=True);(REPORT/'licenses').mkdir(exist_ok=True)
SOURCES=[
 {'species':'slime','author':'Quaternius','repo':'euuuuuuan/cairnfall-public','revision':'8ee4cfd789282c59632a9339e61564b7d6c1acfe','path':'assets/vendor/quaternius_monsters/Slime.glb','blob':'5ca00ac8241d887d7fc7114d57cf7cd5d39b7a04','license_page':'https://quaternius.itch.io/lowpoly-animated-monsters','provenance':'https://github.com/euuuuuuan/cairnfall-public/blob/main/CREDITS.md','clips':{'2H_Melee_Attack_Chop':'Enemy_Attack','Death_A':'Enemy_Death','Idle':'Enemy_Idle','Running_A':'Enemy_Move'},'target_height':1.13,'yaw_degrees':-90},
 {'species':'frog','author':'Quaternius','repo':'trebeljahr/quaternius-showcase','revision':'e47a86cdc6a7c57ea8c8e515602953da2e24c50e','path':'public/glb/easy_enemies_pack/Frog.glb','blob':'0893aa28f586b9f45a5068a0e00ffd17df1c40e1','license_page':'https://quaternius.com/packs/easyenemy.html','provenance':'https://github.com/trebeljahr/quaternius-showcase/blob/main/LICENSES.md','clips':{'FrogArmature|Frog_Attack':'Enemy_Attack','FrogArmature|Frog_Death':'Enemy_Death','FrogArmature|Frog_Idle':'Enemy_Idle','FrogArmature|Frog_Jump':'Enemy_Move'},'target_height':.97,'yaw_degrees':0}
]
def decode(raw):
    assert raw[:4]==b'glTF' and struct.unpack_from('<I',raw,4)[0]==2
    n,k=struct.unpack_from('<I4s',raw,12);assert k==b'JSON'
    return json.loads(raw[20:20+n]),raw[20+n:]
def encode(doc,tail):
    j=json.dumps(doc,separators=(',',':')).encode();j+=b' '*(-len(j)%4)
    return struct.pack('<4sII',b'glTF',2,20+len(j)+len(tail))+struct.pack('<I4s',len(j),b'JSON')+j+tail
manifest=[];catalog={}
for r in SOURCES:
    url='https://raw.githubusercontent.com/'+r['repo']+'/'+r['revision']+'/'+r['path']
    original=P/(r['species']+'.source.bin')
    subprocess.run(['curl','-fL','--retry','2','--max-time','120',url,'-o',str(original)],check=True)
    raw=original.read_bytes();assert hashlib.sha1(('blob '+str(len(raw))+'\0').encode()+raw).hexdigest()==r['blob'],r['species']
    d,tail=decode(raw);names=[a['name'] for a in d['animations']]
    assert set(r['clips'])==set(names),(r['species'],names)
    assert d.get('skins') and all(not x.get('uri') or x['uri'].startswith('data:') for x in d.get('images',[])+d.get('buffers',[]))
    triangles=sum(d['accessors'][p.get('indices',p['attributes']['POSITION'])]['count']//3 for m in d['meshes'] for p in m['primitives'] if p.get('mode',4)==4)
    assert 0<triangles<=8000
    for a in d['animations']:a['name']=r['clips'][a['name']]
    # Geometry, skin, materials, keyframe values and binary chunks are unchanged.
    out=P/(r['species']+'.glb');derived=encode(d,tail);out.write_bytes(derived);original.unlink()
    entry=dict(r,source_url=url,license='CC0-1.0',sha256=hashlib.sha256(raw).hexdigest(),derived_sha256=hashlib.sha256(derived).hexdigest(),triangles=triangles,bones=len(d['skins'][0]['joints']),source_animations=names,derivation='animation names only; original geometry and animation binary unchanged',model='res://assets/quaternius/'+out.name)
    manifest.append(entry);catalog[r['species']]={'model':entry['model'],'target_height':r['target_height'],'yaw_degrees':r['yaw_degrees'],'bones':entry['bones'],'source_sha256':entry['sha256']}
    print('MATURE_ASSET',r['species'],triangles,'triangles',entry['bones'],'bones',names,entry['sha256'],flush=True)
(ASSETS/'creature_catalog.json').write_text(json.dumps(catalog,indent=2))
(REPORT/'creature-assets.json').write_text(json.dumps(manifest,indent=2))
(REPORT/'licenses'/'Quaternius.txt').write_text('Models by Quaternius, CC0 1.0 Universal: https://creativecommons.org/publicdomain/zero/1.0/\nSlime: https://quaternius.itch.io/lowpoly-animated-monsters\nFrog: https://quaternius.com/packs/easyenemy.html\nPinned public GLB conversion sources and original hashes: creature-assets.json. Only clip names normalized.\n')
