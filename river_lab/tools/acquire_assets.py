"""Acquire pinned CC0 lowpoly assets and author a genuine same-rig breaststroke cycle.
No Poly Haven assets, paid downloads, upstream code execution, or mock animation.
"""
import hashlib,json,math,pathlib,re,shutil,struct,subprocess,tempfile,zipfile
from urllib.parse import unquote
from equipment_parts import isolate
ROOT=pathlib.Path(__file__).resolve().parents[1]
OUT=ROOT/'assets'; REPORT=ROOT/'reports'; OUT.mkdir(exist_ok=True);REPORT.mkdir(exist_ok=True)
LIC=REPORT/'licenses';LIC.mkdir(exist_ok=True)
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def load_glb(path):
    raw=path.read_bytes();magic,ver,total=struct.unpack_from('<4sII',raw)
    assert magic==b'glTF' and ver==2 and total==len(raw)
    i=12;doc=None;binary=bytearray()
    while i<len(raw):
        n,k=struct.unpack_from('<I4s',raw,i);body=raw[i+8:i+8+n];i+=n+8
        if k==b'JSON':doc=json.loads(body)
        elif k==b'BIN\0':binary.extend(body)
        else:raise ValueError(k)
    assert doc is not None
    return doc,binary
def save_glb(path,d,b):
    b.extend(b'\0'*(-len(b)%4));d['buffers'][0]['byteLength']=len(b)
    j=json.dumps(d,separators=(',',':')).encode();j+=b' '*(-len(j)%4)
    body=struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(b),b'BIN\0')+b
    path.write_bytes(struct.pack('<4sII',b'glTF',2,len(body)+12)+body)
def triangles(d):
    return sum(d['accessors'][p.get('indices',p['attributes']['POSITION'])]['count']//3 for m in d['meshes'] for p in m['primitives'] if p.get('mode',4)==4)
def copy_model(src,base,dest_root):
    dst=dest_root/src.relative_to(base);dst.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(src,dst)
    d,_=load_glb(src)
    for item in d.get('buffers',[])+d.get('images',[]):
        uri=item.get('uri','')
        if not uri or uri.startswith('data:'):continue
        dep=(src.parent/unquote(uri)).resolve();rel=dep.relative_to(base.resolve());target=dest_root/rel
        target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(dep,target)
    return dst,d
def qnorm(q):
    n=math.sqrt(sum(x*x for x in q));return tuple(x/n for x in q)
def add(a,b):return tuple(x+y for x,y in zip(a,b))
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def mul(a,b):return tuple(x*y for x,y in zip(a,b))
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def qmul(a,b):
    v=add(add(tuple(a[3]*x for x in b[:3]),tuple(b[3]*x for x in a[:3])),cross(a[:3],b[:3]))
    return (*v,a[3]*b[3]-dot(a[:3],b[:3]))
def qinv(q):return (-q[0],-q[1],-q[2],q[3])
def rotate(q,v):return qmul(qmul(q,(*v,0)),qinv(q))[:3]
def align(a,b):
    a=qnorm(a);b=qnorm(b);d=dot(a,b)
    if d<-.9999:
        axis=cross(a,(1,0,0) if abs(a[0])<.8 else (0,1,0))
        return (*qnorm(axis),0)
    return qnorm((*cross(a,b),1+d))
def author_swim(doc,binary,legacy=False,extra=''):
    nodes=doc['nodes'];joints=set(doc['skins'][0]['joints'])
    parents={c:i for i,n in enumerate(nodes) for c in n.get('children',[])}
    norm=lambda s:re.sub('[^a-z0-9]','',s.lower())
    names={i:norm(nodes[i].get('name','')) for i in joints}
    print('SOURCE_BONES',json.dumps({i:nodes[i].get('name','') for i in sorted(joints)}),flush=True)
    def find(aliases,side):
        expected=[x+side for x in aliases]+[side+x for x in aliases]
        for a in expected:
            for i,n in names.items():
                if n==a:return i
        for a in expected:
            for i,n in names.items():
                if n.endswith(a):return i
        raise AssertionError('Missing rig joint '+str((aliases,side,names)))
    aliases={
      'upperarm':['upperarm','armupper','arm'],
      'forearm':['lowerarm','forearm','armlower','elbow'],
      'hand':['hand','wrist'],
      'thigh':['upperleg','thigh','upleg','legupper'],
      'shin':['lowerleg','calf','shin','leglower','leg'],
      'foot':['foot','ankle']}
    pair={side:{k:find(v,side) for k,v in aliases.items()} for side in ('l','r')}
    assert all(len(set(v.values()))==6 for v in pair.values())
    ident=(0.,0.,0.,1.)
    local={i:qnorm(n.get('rotation',ident)) for i,n in enumerate(nodes)}
    cache={}
    def rest(i):
        if i in cache:return cache[i]
        n=nodes[i];assert 'matrix' not in n,('matrix joint/ancestor unsupported',n.get('name'))
        t=tuple(n.get('translation',(0,0,0)));s=tuple(n.get('scale',(1,1,1)));q=local[i]
        if i in parents:
            p,pq,ps=rest(parents[i]);t=add(p,rotate(pq,mul(t,ps)));q=qnorm(qmul(pq,q));s=mul(ps,s)
        cache[i]=(t,q,s);return cache[i]
    for i in joints:rest(i)
    times=[0.,.18,.40,.64,.86,1.08,1.28]
    # In upright rig space +Y points to the head. The runtime rotates the entire
    # character into a prone pose. Arm recovery and propulsion are actual joint poses.
    upper=[(.20,.97,.08),(.68,.70,.12),(.94,.10,.16),(.74,-.62,.18),(.56,-.12,.54),(.34,.84,.25),(.20,.97,.08)]
    lower=[(.16,.98,.06),(.78,.62,.12),(.52,-.70,.35),(.32,.30,.88),(.26,.87,.40),(.22,.97,.15),(.16,.98,.06)]
    thigh=[(.08,-.99,.02),(.10,-.98,.08),(.18,-.91,.25),(.34,-.89,.17),(.14,-.98,-.06),(.09,-.99,.03),(.08,-.99,.02)]
    shin=[(.07,-.99,.01),(.10,-.98,-.10),(.25,-.55,-.78),(.52,-.82,.14),(.13,-.98,.05),(.07,-.99,.02),(.07,-.99,.01)]
    if not legacy:
        # Open recovery lanes around this rig's oversized helmet, not across the face.
        # Target directions in upright source world space, left/right mirrored.
        upper=[(.94,-.17,.30),(.97,-.12,.20),(.91,-.37,.16),(.71,-.69,.14),(.86,-.35,.38),(.96,-.16,.20),(.94,-.17,.30)]
        lower=[(.29,.92,.24),(.88,.40,.21),(.76,-.60,.24),(.49,-.84,.20),(.55,.50,.67),(.48,.84,.24),(.29,.92,.24)]
    if extra=='tread':
        times=[0.,.24,.48,.72,.96,1.20]
        upper=[(.88,-.32,.22),(.82,-.48,.27),(.72,-.62,.28),(.82,-.48,.27),(.92,-.25,.20),(.88,-.32,.22)]
        lower=[(.68,-.54,.50),(.88,-.28,.36),(.82,-.25,.50),(.55,-.46,.69),(.62,-.50,.59),(.68,-.54,.50)]
        thigh=[(.16,-.97,.14),(.30,-.87,.28),(.20,-.97,.09),(.15,-.90,-.32),(.26,-.93,-.10),(.16,-.97,.14)]
        shin=[(.06,-.86,-.50),(.15,-.94,-.26),(.10,-.99,.02),(.10,-.88,.46),(.06,-.99,-.08),(.06,-.86,-.50)]
    if extra in ('bow_aim','bow_release'):
        times=[0.,.16,.36,.60] if extra=='bow_aim' else [0.,.10,.25,.40]
    values={i:[] for i in joints}
    for frame in range(len(times)):
        poses=dict(local)
        def world(i):
            return qnorm(qmul(world(parents[i]),poses[i])) if i in parents else poses[i]
        def aim(i,child,target):
            rq=rest(i)[1];axis=rotate(qinv(rq),sub(rest(child)[0],rest(i)[0]))
            parentq=world(parents[i]) if i in parents else ident
            base=qnorm(qmul(parentq,local[i]))
            desired=qnorm(qmul(align(rotate(base,axis),target),base))
            poses[i]=qnorm(qmul(qinv(parentq),desired))
        for side,p in pair.items():
            sign=1 if rest(p['forearm'])[0][0]>rest(p['upperarm'])[0][0] else -1
            def side_target(v):return (sign*v[0],v[1],v[2])
            if extra in ('bow_aim','bow_release'):
                # Bow held ahead by left hand. Drawing hand stays outside helmet
                # and below the face. Authored rig poses, not crossbow clips.
                draw=([0.,.45,1.,1.] if extra=='bow_aim' else [1.,.82,.35,0.])[frame]
                if side=='l':
                    u=(.29,-.12,.95);v=(-.12,.02,.99)
                else:
                    u=(.36+.43*draw,-.33,.82-.34*draw)
                    v=(-.25-.60*draw,.08,.96-.60*draw)
                aim(p['upperarm'],p['forearm'],side_target(u))
                aim(p['forearm'],p['hand'],side_target(v))
                aim(p['thigh'],p['shin'],side_target((.12,-.99,.02)))
                aim(p['shin'],p['foot'],side_target((.04,-.99,.02)))
            else:
                aim(p['upperarm'],p['forearm'],side_target(upper[frame]))
                aim(p['forearm'],p['hand'],side_target(lower[frame]))
                leg_frame=(frame+2)%(len(times)-1) if extra=='tread' and side=='r' and frame<len(times)-1 else (2 if extra=='tread' and side=='r' else frame)
                aim(p['thigh'],p['shin'],side_target(thigh[leg_frame]))
                aim(p['shin'],p['foot'],side_target(shin[leg_frame]))
        for i in sorted(joints):
            q=poses[i]
            if values[i] and dot(values[i][-1],q)<0:q=tuple(-x for x in q)
            values[i].append(q)
    def accessor(values,kind,n):
        binary.extend(b'\0'*(-len(binary)%4));start=len(binary)
        flat=[x for v in values for x in v] if n>1 else values
        binary.extend(struct.pack('<%sf'%len(flat),*flat))
        doc['bufferViews'].append({'buffer':0,'byteOffset':start,'byteLength':len(binary)-start})
        a={'bufferView':len(doc['bufferViews'])-1,'componentType':5126,'count':len(values),'type':kind}
        if n==1:a.update(min=[min(values)],max=[max(values)])
        doc['accessors'].append(a);return len(doc['accessors'])-1
    t=accessor(times,'SCALAR',1);a={'name':{'tread':'River_Tread_Authored','bow_aim':'River_Bow_Aim','bow_release':'River_Bow_Release'}.get(extra,'River_Swim_Legacy' if legacy else 'River_Swim_Authored'),'samplers':[],'channels':[]}
    animated=[]
    for i,frames in values.items():
        if max(1-abs(dot(frames[0],q)) for q in frames)>.001:animated.append(nodes[i].get('name'))
        out=accessor(frames,'VEC4',4);a['samplers'].append({'input':t,'output':out,'interpolation':'LINEAR'})
        a['channels'].append({'sampler':len(a['samplers'])-1,'target':{'node':i,'path':'rotation'}})
        if 'translation' in nodes[i]:
            tr=tuple(nodes[i]['translation']);o=accessor([tr]*len(times),'VEC3',3);a['samplers'].append({'input':t,'output':o,'interpolation':'LINEAR'})
            a['channels'].append({'sampler':len(a['samplers'])-1,'target':{'node':i,'path':'translation'}})
    assert len(animated)>=(1 if extra.startswith('bow') else 8),animated
    doc['animations'].append(a)
    result={'clip':a['name'],'source':('original authored '+extra+' poses on KayKit rig' if extra else ('V0.3 legacy authored poses for audit only' if legacy else 'original authored wide recovery stroke on same KayKit rig; not vendor motion capture')),'duration_s':times[-1],'key_times':times,'mapped_joints':{side:{k:nodes[i].get('name') for k,i in p.items()} for side,p in pair.items()},'animated_joint_names':animated}
    (REPORT/((extra+'-authoring.json') if extra else ('swim-legacy-authoring.json' if legacy else 'swim-authoring.json'))).write_text(json.dumps(result,indent=2));print('SWIM_AUTHORED',json.dumps(result),flush=True)
catalog={};manifest=[]
nature_url='https://github.com/WaviestSun/atelier-packs/releases/download/packs-2/kenney_nature-kit.zip'
nature_hash='fa7974a0d342bfe63c38664ba9f8ec1a4aab8ea25f099bdc56870e33588c4d9d'
models={
'tree_pine_a':('tree_pineTallA_detailed.glb','9ba6337460e718b8baf165b23c02f39455e3d5757b1911505410c46bc88a86b5'),
'tree_pine_b':('tree_pineTallB_detailed.glb','a26b4434e1592ec1a83f364a54688bb34c48d9521bfccbe63f0cc37b381c4696'),
'tree_oak':('tree_oak.glb','d7fd8773674928c50c11b66d12c636d49bdcc15a8b1c7fbb98e6f63a3439a3f3'),
'bush':('plant_bushDetailed.glb','2e0487020d68ccf664435db9d829c78ae00e6d2785ee3ec10b9f89cc70a10406'),
'rock_a':('rock_largeA.glb','6dd15390fd96501dcd1454765a17ba61dbbd8d47705dfe5149c8dd92b353ce25'),
'rock_b':('rock_largeB.glb','caa8b025833d4dabf6d98fe2e96cf2fbd886693ac990df0db75f9d827194374b')}
with tempfile.TemporaryDirectory() as tmp:
    temp=pathlib.Path(tmp);archive=temp/'nature.zip'
    subprocess.run(['curl','-fL','--retry','2','--max-time','120',nature_url,'-o',str(archive)],check=True);assert sha(archive)==nature_hash
    base=temp/'nature';base.mkdir()
    with zipfile.ZipFile(archive) as z:
        for info in z.infolist():(base/info.filename).resolve().relative_to(base.resolve())
        z.extractall(base)
    license=next(p for p in base.rglob('*') if p.is_file() and p.name.lower().startswith('license') and 'CC0' in p.read_text(errors='replace'))
    shutil.copyfile(license,LIC/'Kenney.txt')
    for role,(name,digest) in models.items():
        src=next(p for p in base.rglob(name) if sha(p)==digest)
        dst,d=copy_model(src,base,OUT/'kenney');assert 0<triangles(d)<=1200
        catalog[role]='res://'+dst.relative_to(ROOT).as_posix()
        manifest.append({'role':role,'source':'https://kenney.nl/assets/nature-kit','download':nature_url,'pack_sha256':nature_hash,'sha256':digest,'triangles':triangles(d),'license':'CC0-1.0','style':'lowpoly','path':catalog[role]})
    url='https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0.git';rev='672074b73ba276876a19e8816ecdc5241817ab47';kay=temp/'kay'
    subprocess.run(['git','init',str(kay)],check=True);subprocess.run(['git','-C',str(kay),'remote','add','origin',url],check=True);subprocess.run(['git','-C',str(kay),'fetch','--depth','1','origin',rev],check=True,timeout=120);subprocess.run(['git','-C',str(kay),'checkout','--detach','FETCH_HEAD'],check=True)
    assert subprocess.check_output(['git','-C',str(kay),'rev-parse','HEAD'],text=True).strip()==rev
    lic=kay/'LICENSE.txt';assert 'CC0' in lic.read_text(encoding='utf8');shutil.copyfile(lic,LIC/'KayKit.txt')
    knight=kay/'addons/kaykit_character_pack_adventures/Characters/gltf/Knight.glb'
    expected='60428e3abc09ba83e595d256e3af8c5c976b46cdae599f0802fc82b4a3445168';assert sha(knight)==expected
    d,b=load_glb(knight)
    required=['Idle','1H_Melee_Attack_Chop','1H_Melee_Attack_Slice_Horizontal','Running_A','Jump_Full_Long','Jump_Idle','Jump_Land','Walking_A']
    assert all(n in [a['name'] for a in d['animations']] for n in required)
    assert all(not x.get('uri') or x['uri'].startswith('data:') for x in d.get('buffers',[])+d.get('images',[])), 'unexpected external dependencies'
    isolate(d,b,REPORT/'equipment-split.json')
    author_swim(d,b,legacy=True)
    author_swim(d,b,legacy=False)
    for extra in ('tread','bow_aim','bow_release'):author_swim(d,b,extra=extra)
    dst=OUT/'Knight_River.glb';save_glb(dst,d,b);catalog['hero']='res://assets/Knight_River.glb'
    manifest.append({'role':'hero','source':url,'revision':rev,'source_sha256':expected,'sha256':sha(dst),'triangles':triangles(d),'animations':[a['name'] for a in d['animations']],'license':'CC0-1.0','style':'lowpoly','path':catalog['hero'],'derivative':'original same-rig swim clip'})
(OUT/'catalog.json').write_text(json.dumps(catalog,indent=2))
(REPORT/'asset-manifest.json').write_text(json.dumps(manifest,indent=2))
(REPORT/'dependency-hashes.json').write_text(json.dumps({p.relative_to(ROOT).as_posix():sha(p) for p in sorted(OUT.rglob('*')) if p.is_file()},indent=2))
print('LOWPOLY_ASSETS_READY',len(manifest),flush=True)

# New main playable scene requires original mature assets. Separate catalog preserves old whitelist.
subprocess.run(["python",str(ROOT/"tools"/"acquire_playable_assets.py")],check=True)
