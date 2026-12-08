extends Node3D
# Geometry-based painted whitewater on BOTH banks, generated from the same physical depth provider.
const Water=preload("res://scripts/river_water_profile.gd")
var banks:Array[MeshInstance3D]=[]
var droplets:MultiMeshInstance3D
var emitters:Array[Dictionary]=[]
var clock:float=0
var coverage:int=0
var samples:int=0
var invalid:int=0
var peak_height:float=0
var flow_travel:float=0
var initial_depth_error:float=0
const DROPS:int=88
func shore_x(z:float,side:float,depth:float)->float:
	var lo:float=0;var hi:float=8
	for i in range(20):
		var mid:float=(lo+hi)*.5
		if Water.depth(Water.center(z)+side*mid,z)>depth:lo=mid
		else:hi=mid
	return Water.center(z)+side*(lo+hi)*.5
func vtx(st:SurfaceTool,z:float,side:float,u:float)->void:
	var desired:=lerpf(.018,.55,u)
	var x:=shore_x(z,side,desired)
	initial_depth_error=maxf(initial_depth_error,absf(Water.depth(x,z)-desired))
	st.set_uv(Vector2(u,z));st.set_normal(Vector3.UP)
	st.add_vertex(Vector3(x,.026+.035*sin(u*PI),z))
func setup()->void:
	var shader:=Shader.new()
	shader.code="""shader_type spatial;
	render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
	varying vec2 shore_uv;
	void vertex(){shore_uv=UV;}
	float h(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
	float noise2(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);}
	void fragment(){
		float u=shore_uv.x;float z=shore_uv.y;
		float t=TIME;
		float flow=z*.82+t*.85;
		float wobble=noise2(vec2(flow,0.7));
		float crest=.13+.09*sin(z*2.0+t*2.4)+.09*wobble;
		float edge=1.0-smoothstep(.055,.22,abs(u-crest));
		float curl=.49+.12*sin(z*1.8+t*1.7);
		float arcs=(1.0-smoothstep(.025,.12,abs(u-curl)))*smoothstep(.34,.72,noise2(vec2(flow*1.8,3.2)));
		float fleck=smoothstep(.64,.90,noise2(vec2(u*9.0,flow*5.0)))*(1.0-smoothstep(.36,.98,u));
		float alpha=clamp(edge*.94+arcs*.57+fleck*.36,0.,.94)*(1.-smoothstep(.82,1.,u));
		ALBEDO=mix(vec3(.55,.83,.79),vec3(.93,.99,.92),max(edge,arcs));
		ALPHA=alpha;
	}"""
	for side:float in [-1.0,1.0]:
		var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(94):
			var z:float=-23.5+float(i)*.5;var next:=z+.5
			vtx(st,z,side,0);vtx(st,z,side,1);vtx(st,next,side,0)
			vtx(st,z,side,1);vtx(st,next,side,1);vtx(st,next,side,0)
			coverage+=1
		var node:=MeshInstance3D.new();node.name="PaintedShoreFoam";node.mesh=st.commit()
		var mat:=ShaderMaterial.new();mat.shader=shader;mat.render_priority=4
		node.material_override=mat;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node);banks.append(node)
	var mesh:=SphereMesh.new();mesh.radius=1;mesh.height=2;mesh.radial_segments=6;mesh.rings=3
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=DROPS
	droplets=MultiMeshInstance3D.new();droplets.name="BankSpray";droplets.multimesh=mm
	var m:=StandardMaterial3D.new();m.albedo_color=Color("#e8f8e7");m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	droplets.material_override=m;droplets.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(droplets)
	for i in range(DROPS):
		var side:float=-1 if i%2==0 else 1
		var z:float=-22.0+float(i/2)*1.0
		var path:PackedVector3Array=PackedVector3Array()
		for k in range(13):
			var t:float=float(k)/12.0;var zz:float=z-t*.54
			path.append(Vector3(shore_x(zz,side,.14+.32*t),.037+.39*sin(t*PI),zz))
		emitters.append({"side":side,"z":z,"phase":fposmod(float(i)*.618,1.0),"last_z":z,"path":path})
	update(0.0)
	print("SHORE_WHITEWATER_READY segments=",coverage," emitters=",DROPS," depth_error=",initial_depth_error)
func update(delta:float)->void:
	clock+=delta
	for i in range(DROPS):
		var e:Dictionary=emitters[i]
		var t:float=fposmod(clock*1.13+float(e["phase"]),1.0)
		var path:PackedVector3Array=e["path"]
		var k:int=mini(11,int(t*12.0))
		var p:=path[k].lerp(path[k+1],t*12.0-float(k))
		var z:float=p.z;var y:float=p.y
		var r:float=.025+.034*sin(t*PI)
		var scale:=Vector3(r,r*(1.05+.6*sin(t*PI)),r)
		droplets.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(scale),p))
		samples+=1
		if Water.depth(p.x,p.z)<.09:invalid+=1
		peak_height=maxf(peak_height,y)
		var prev:float=e["last_z"]
		if absf(prev-z)<.10:flow_travel+=absf(prev-z)
		e["last_z"]=z
func focus_point(z:float,side:float)->Vector3:
	return Vector3(shore_x(z,side,.28),.05,z)
func report()->Dictionary:
	return {"banks":banks.size(),"segments":coverage,"spray_emitters":DROPS,"sample_frames":samples,"dry_samples":invalid,"maximum_spray_height_m":peak_height,"flow_travel_m":flow_travel,"depth_alignment_error_m":initial_depth_error,"pass":banks.size()==2 and coverage==188 and samples>5000 and invalid==0 and peak_height>.35 and flow_travel>10 and initial_depth_error<.001}
