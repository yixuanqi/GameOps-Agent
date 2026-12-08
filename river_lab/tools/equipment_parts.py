"""Separate actual source mesh equipment by glTF skin weights or explicit source node name.
Preserves original rig, skin, transforms and clip tracks; no synthetic replacement gear."""
import copy,struct,re,json
def isolate(doc,binary,report):
    def read(i):
        a=doc['accessors'][i];assert 'sparse' not in a
        v=doc['bufferViews'][a['bufferView']];assert v.get('buffer',0)==0
        fmt={5120:'b',5121:'B',5122:'h',5123:'H',5125:'I',5126:'f'}[a['componentType']]
        n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
        sz=struct.calcsize('<'+fmt*n);stride=v.get('byteStride',sz);start=v.get('byteOffset',0)+a.get('byteOffset',0)
        values=[struct.unpack_from('<'+fmt*n,binary,start+j*stride) for j in range(a['count'])]
        if a.get('normalized') and fmt!='f':
            m={'B':255,'H':65535,'b':127,'h':32767,'I':4294967295}[fmt];values=[tuple(x/m for x in row) for row in values]
        return values
    def indices(values):
        binary.extend(b'\0'*(-len(binary)%4));off=len(binary);binary.extend(struct.pack('<%sI'%len(values),*values))
        doc['bufferViews'].append({'buffer':0,'byteOffset':off,'byteLength':len(values)*4,'target':34963})
        doc['accessors'].append({'bufferView':len(doc['bufferViews'])-1,'componentType':5125,'count':len(values),'type':'SCALAR','min':[min(values)],'max':[max(values)]})
        return len(doc['accessors'])-1
    nodes=doc['nodes'];parent={c:i for i,n in enumerate(nodes) for c in n.get('children',[])}
    counts={'body':0,'Sword':0,'Shield':0};inventory=[]
    for ni,node in list(enumerate(nodes)):
        if 'mesh' not in node:continue
        mi=node['mesh'];mesh=doc['meshes'][mi];name=node.get('name','')+' '+mesh.get('name','')
        label='Sword' if re.search(r'sword|blade',name,re.I) else ('Shield' if re.search(r'shield',name,re.I) else '')
        groups={k:[] for k in counts};part_count={k:0 for k in counts}
        skin=doc['skins'][node['skin']] if 'skin' in node else None
        joints=[nodes[i].get('name','').lower() for i in skin['joints']] if skin else []
        for prim in mesh['primitives']:
            assert prim.get('mode',4)==4
            attrs=prim['attributes'];ids=[r[0] for r in read(prim['indices'])] if 'indices' in prim else list(range(doc['accessors'][attrs['POSITION']]['count']))
            tags={}
            if not label and skin and 'JOINTS_0' in attrs and 'WEIGHTS_0' in attrs:
                js=read(attrs['JOINTS_0']);ws=read(attrs['WEIGHTS_0'])
                for i,(j,w) in enumerate(zip(js,ws)):
                    score={k:sum(v for b,v in zip(j,w) if joints[b]==bname) for k,bname in [('Sword','handslot.r'),('Shield','handslot.l')]}
                    k=max(score,key=score.get);tags[i]=k if score[k]>=.55 else 'body'
            parts={k:[] for k in counts}
            for i in range(0,len(ids),3):
                tri=ids[i:i+3];v=[tags.get(j,'body') for j in tri]
                k=label or ('Sword' if v.count('Sword')>=2 else ('Shield' if v.count('Shield')>=2 else 'body'))
                parts[k].extend(tri)
            for k,inds in parts.items():
                if not inds:continue
                p=copy.deepcopy(prim);p['indices']=indices(inds);groups[k].append(p);part_count[k]+=len(inds)//3;counts[k]+=len(inds)//3
        active=[k for k,v in groups.items() if v]
        assert active
        keep='body' if 'body' in active else active[0]
        # The locked source model uses unique mesh instances. Fail rather than mutate shared geometry.
        assert sum(n.get('mesh')==mi for n in nodes)==1,('shared mesh',name)
        mesh['primitives']=groups[keep]
        if keep!='body':node['name']='RiverEquipment'+keep
        for k in active:
            if k==keep:continue
            new=copy.deepcopy(node);new.pop('children',None);new['name']='RiverEquipment'+k
            new['mesh']=len(doc['meshes']);doc['meshes'].append({'name':new['name'],'primitives':groups[k]})
            idx=len(nodes);nodes.append(new)
            if ni in parent:nodes[parent[ni]].setdefault('children',[]).append(idx)
            else:
                for scene in doc['scenes']:
                    if ni in scene.get('nodes',[]):scene['nodes'].append(idx)
        inventory.append({'source':name,'triangles':part_count})
    result={'source_geometry':inventory,'triangle_totals':counts}
    report.write_text(json.dumps(result,indent=2))
    print('EQUIPMENT_SPLIT',json.dumps(result),flush=True)
    assert counts['Sword']>0 and counts['Shield']>0, result
