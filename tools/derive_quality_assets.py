"""Derive original-source material and vegetation candidates without mutating the V0.2 catalog."""
from PIL import Image
from pathlib import Path
from urllib.parse import unquote
from io import BytesIO
import colorsys, struct, json, hashlib, os, subprocess, shutil
root=Path(__file__).resolve().parents[1]
out=root/'assets/vendor'; report=root/'reports/quality'; report.mkdir(parents=True,exist_ok=True)
catalog=json.loads((out/'quality_catalog.json').read_text())
records=[]
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def shift(r,g,b):
    h,s,v=colorsys.rgb_to_hsv(r,g,b)
    if not (.40<=h<=.66 and s>=.18):return (r,g,b)
    # Preserve source luminance, map unnatural cyan foliage/moss toward a green family.
    target=colorsys.hsv_to_rgb(.275+(h-.40)*.20,min(.66,s*.93),v)
    old=.2126*r+.7152*g+.0722*b
    new=.2126*target[0]+.7152*target[1]+.0722*target[2]
    scale=max(.8,min(1.08,old/max(new,1e-5)))
    return tuple(max(0,min(1,c*scale)) for c in target)
def recolor_image(raw):
    im=Image.open(BytesIO(raw)).convert('RGBA'); pixels=[]; changed=0
    for r,g,b,a in im.getdata():
        rgb=tuple(round(c*255) for c in shift(r/255,g/255,b/255))
        if rgb!=(r,g,b):changed+=1
        pixels.append((*rgb,a))
    im.putdata(pixels);f=BytesIO();im.save(f,format='PNG')
    return f.getvalue(),changed,im.width*im.height
def recolor(role):
    src=root/catalog[role].removeprefix('res://')
    raw=src.read_bytes();magic,version,total=struct.unpack_from('<4sII',raw)
    assert magic==b'glTF' and version==2 and total==len(raw)
    pos=12;doc=None;binary=bytearray()
    while pos<len(raw):
        size,kind=struct.unpack_from('<I4s',raw,pos);payload=raw[pos+8:pos+8+size];pos+=8+size
        if kind==b'JSON':doc=json.loads(payload)
        elif kind==b'BIN\0':binary.extend(payload)
        else:raise RuntimeError('unexpected GLB chunk')
    changed=0;pixels=0;factor_changes=0;seen=set()
    for mat in doc.get('materials',[]):
        pbr=mat.get('pbrMetallicRoughness',{})
        if 'baseColorFactor' in pbr:
            old=pbr['baseColorFactor'];rgb=shift(*old[:3])
            if list(rgb)!=old[:3]:pbr['baseColorFactor']=[*rgb,old[3]];factor_changes+=1
        tex=pbr.get('baseColorTexture')
        if not tex:continue
        source=doc['textures'][tex['index']]['source']
        if source in seen:continue
        seen.add(source);image=doc['images'][source]
        if 'bufferView' in image:
            view=doc['bufferViews'][image['bufferView']]
            assert view.get('buffer',0)==0
            offset=view.get('byteOffset',0);data=bytes(binary[offset:offset+view['byteLength']])
            new,n,t=recolor_image(data);changed+=n;pixels+=t
            if n:
                binary.extend(b'\0'*(-len(binary)%4));start=len(binary);binary.extend(new)
                doc['bufferViews'].append({'buffer':0,'byteOffset':start,'byteLength':len(new)})
                image['bufferView']=len(doc['bufferViews'])-1;image['mimeType']='image/png'
        elif 'uri' in image and not image['uri'].startswith('data:'):
            original=(src.parent/unquote(image['uri'])).resolve();original.relative_to(out.resolve())
            new,n,t=recolor_image(original.read_bytes());changed+=n;pixels+=t
            if n:
                target=src.parent/(src.stem+'_palette_'+str(source)+'.png');target.write_bytes(new);image['uri']=target.name
        elif 'uri' in image:
            import base64
            data=base64.b64decode(image['uri'].split(',',1)[1]);new,n,t=recolor_image(data);changed+=n;pixels+=t
            if n:image['uri']='data:image/png;base64,'+base64.b64encode(new).decode()
    if changed or factor_changes:
        if binary:
            binary.extend(b'\0'*(-len(binary)%4));doc['buffers'][0]['byteLength']=len(binary)
        j=json.dumps(doc,separators=(',',':')).encode();j+=b' '*(-len(j)%4)
        body=struct.pack('<I4s',len(j),b'JSON')+j
        if binary:body+=struct.pack('<I4s',len(binary),b'BIN\0')+binary
        dst=src.with_name(src.stem+'_palette.glb');dst.write_bytes(struct.pack('<4sII',b'glTF',2,12+len(body))+body)
        catalog[role]='res://'+dst.relative_to(root).as_posix()
    else:dst=src
    records.append({'role':role,'source':str(src.relative_to(root)),'source_sha256':sha(src),'derived':str(dst.relative_to(root)),'derived_sha256':sha(dst),'changed_pixels':changed,'sampled_pixels':pixels,'factor_changes':factor_changes})
for role in ('tree_a','tree_b','tree_c','bush_a','bush_b','rock_a','rock_b','rock_c'):
    recolor(role)
(report/'palette-derivation.json').write_text(json.dumps(records,indent=2))
print('PALETTE_DERIVED',sum(r['changed_pixels'] for r in records),'changed texels',sum(r['factor_changes'] for r in records),'material factors',flush=True)
# Source asset has 398144 triangles. Do not replace hundreds of trees with it unbounded.
temp=Path(os.environ['RUNNER_TEMP'])/'quality-gltf-tools';temp.mkdir(exist_ok=True)
src=root/catalog['sapling'].removeprefix('res://')
lod_out=src.with_name('pine_sapling_derived_lod.glb')
lod_report=report/'vegetation-lod.json'
try:
    subprocess.run(['npm','install','--prefix',str(temp),'--no-audit','--no-fund','@gltf-transform/core@4.1.1','@gltf-transform/extensions@4.1.1','@gltf-transform/functions@4.1.1','meshoptimizer@0.23.0'],check=True,timeout=120)
    tool=temp/'derive-lod.mjs';shutil.copyfile(root/'tools/derive-lod.mjs',tool)
    subprocess.run(['node',str(tool),str(src),str(lod_out),str(lod_report)],check=True,timeout=120)
    catalog['tree_lod']='res://'+lod_out.relative_to(root).as_posix()
    data=json.loads(lod_report.read_text());data['derived_sha256']=sha(lod_out);data['source_sha256']=sha(src);lod_report.write_text(json.dumps(data,indent=2))
except (subprocess.SubprocessError,OSError) as exc:
    # Explicit diagnostic fallback. No unverified LOD is admitted into the scene.
    if not lod_report.exists():lod_report.write_text(json.dumps({'status':'FAIL_TOOL','error':str(exc)},indent=2))
    if lod_out.exists():lod_out.unlink()
    print('LOD_NOT_ADMITTED',str(exc),flush=True)
(out/'quality_catalog.json').write_text(json.dumps(catalog,indent=2));(report/'quality_catalog.json').write_text(json.dumps(catalog,indent=2))
print('DERIVED_ASSETS_READY tree_lod='+str('tree_lod' in catalog),flush=True)
