import math, struct, json, pathlib
root=pathlib.Path(__file__).resolve().parents[1]
positions=[]; normals=[]
def tri(a,b,c):
    u=[b[i]-a[i] for i in range(3)]; v=[c[i]-a[i] for i in range(3)]
    n=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
    l=math.sqrt(sum(x*x for x in n)); n=[x/l for x in n]
    for p in (a,b,c): positions.extend(p); normals.extend(n)
rings=[[(r*math.cos(i*math.tau/6),y,r*math.sin(i*math.tau/6)) for i in range(6)] for y,r in [(0,.32),(.12,.32),(.85,.22),(1.12,.01)]]
for lo,hi in zip(rings,rings[1:]):
    for i in range(6):
        j=(i+1)%6; tri(lo[i],hi[i],hi[j]); tri(lo[i],hi[j],lo[j])
for i in range(1,5):
    tri(rings[0][0],rings[0][i],rings[0][i+1]); tri(rings[-1][0],rings[-1][i+1],rings[-1][i])
p=struct.pack('<%sf'%len(positions),*positions); n=struct.pack('<%sf'%len(normals),*normals); binary=p+n
obj={'asset':{'version':'2.0','generator':'G0 original fixture'},'scene':0,'scenes':[{'nodes':[0]}],'nodes':[{'mesh':0,'name':'SurveyBeacon'}],'meshes':[{'primitives':[{'attributes':{'POSITION':0,'NORMAL':1},'material':0}]}],'materials':[{'name':'Copper','pbrMetallicRoughness':{'baseColorFactor':[.85,.42,.15,1],'metallicFactor':.1,'roughnessFactor':.8}}],'buffers':[{'byteLength':len(binary)}],'bufferViews':[{'buffer':0,'byteOffset':0,'byteLength':len(p),'target':34962},{'buffer':0,'byteOffset':len(p),'byteLength':len(n),'target':34962}],'accessors':[{'bufferView':0,'componentType':5126,'count':len(positions)//3,'type':'VEC3','min':[min(positions[i::3]) for i in range(3)],'max':[max(positions[i::3]) for i in range(3)]},{'bufferView':1,'componentType':5126,'count':len(normals)//3,'type':'VEC3'}]}
j=json.dumps(obj,separators=(',',':')).encode(); j+=b' '*(-len(j)%4)
blob=struct.pack('<4sII',b'glTF',2,12+8+len(j)+8+len(binary))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(binary),b'BIN\0')+binary
(root/'assets').mkdir(exist_ok=True)
(root/'assets/survey_beacon.glb').write_bytes(blob)
print('generated',len(blob),'bytes',len(positions)//9,'triangles')
