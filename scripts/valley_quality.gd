extends Node3D
# Original deterministic 256 m static terrain fallback experiment. Not Terrain3D validation.
const Rules=preload("res://scripts/placement_rules.gd")
const SIZE: float = 128.0
const CAVE_START:float=35.0
const CAVE_END:float=-5.0
var occupied:Array[Vector3]=[]
var rejected:Dictionary={}
var placement_records:Array[Dictionary]=[]
var actor:Node3D
var anim:AnimationPlayer
var skeleton:Skeleton3D
var clips:Dictionary={}
var active_clip:String=""
var cave_mesh:MeshInstance3D
var cave_inside:bool=false
var texture_cache:Dictionary={}
const STEP: float = 2.0
const BRIDGE_Z: float = 16.0
const SEED: int = 20261208
var rng := RandomNumberGenerator.new()
var ground_noise := FastNoiseLite.new()
var catalog: Dictionary = {}
var templates: Dictionary = {}
var counts: Dictionary = {}
var player: CharacterBody3D
var camera: Camera3D
var deck_y: float
var model_count: int = 0
var input_script = preload("res://scripts/player.gd")
var route: PackedVector2Array = PackedVector2Array([Vector2(-26,58),Vector2(-20,37),Vector2(-12,16),Vector2(15,16),Vector2(30,4),Vector2(47,-10),Vector2(65,-29),Vector2(78,-54)])
func river_x(z: float) -> float:
	return sin(z * 0.027) * 5.0
func base_h(x: float, z: float) -> float:
	var d := x - river_x(z)
	var hill := 44.0 * exp(-pow((x-78.0)/49.0,2.0)-pow((z+54.0)/62.0,2.0))
	var west := 19.0 * exp(-pow((x+85.0)/32.0,2.0)-pow((z+40.0)/70.0,2.0))
	var ripple := 0.55*sin(x*0.105+z*0.038)+0.35*cos(z*0.14-x*0.09)
	var roughness := ground_noise.get_noise_2d(x,z)*3.2*clampf(path_distance(x,z)/8.0,0.0,1.0)
	ripple += roughness
	return 3.0 + (hill + west + ripple)*(1.0-exp(-pow(d/13.0,2.0))) - 4.6*exp(-pow(d/6.0,2.0))
func cave_x(z:float)->float:
	return -38.0+1.65*sin((z-CAVE_END)*PI/(CAVE_START-CAVE_END))
func h(x:float,z:float)->float:
	var y:=base_h(x,z)
	var cz:=clampf(z,CAVE_END-3.0,CAVE_START+3.0)
	var w:=1.0-smoothstep(4.0,9.0,absf(x-cave_x(cz)))
	w*=1.0-smoothstep(0.0,6.0,absf(z-cz))
	y=lerpf(y,base_h(cave_x(cz),cz),w)
	var plateau:=1.0-smoothstep(7.0,16.0,Vector2(x,z).distance_to(Vector2(79,-55)))
	return lerpf(y,base_h(79,-55),plateau)
func surface_y(x:float,z:float)->float:
	var gx:=clampf(x,-SIZE,SIZE-0.001)
	var gz:=clampf(z,-SIZE,SIZE-0.001)
	var x0:=floorf((gx+SIZE)/STEP)*STEP-SIZE
	var z0:=floorf((gz+SIZE)/STEP)*STEP-SIZE
	return Rules.triangle_height(h(x0,z0),h(x0+STEP,z0),h(x0,z0+STEP),h(x0+STEP,z0+STEP),(gx-x0)/STEP,(gz-z0)/STEP)
func path_distance(x: float,z: float) -> float:
	var p := Vector2(x,z)
	var best: float = 1000.0
	for i in range(route.size()-1):
		best = minf(best,p.distance_to(Geometry2D.get_closest_point_to_segment(p,route[i],route[i+1])))
	return best
func mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color=c
	m.roughness=0.93
	return m
func vertex_color(x: float,z: float) -> Color:
	var d := absf(x-river_x(z))
	var elevation := h(x,z)
	var slope := Vector2(h(x+1.0,z)-h(x-1.0,z),h(x,z+1.0)-h(x,z-1.0)).length()
	var c := Color("#3b593c").lerp(Color("#718255"),clampf(0.52+0.65*ground_noise.get_noise_2d(x*1.8,z*1.8),0,1))
	if elevation>22.0: c=c.lerp(Color("#627067"),clampf((elevation-22.0)/25.0,0,0.7))
	if slope>2.0: c=c.lerp(Color("#797970"),clampf((slope-2.0)/2.5,0,0.85))
	if d<10.0: c=c.lerp(Color("#89785d"),clampf((10.0-d)/4.0,0,1))
	var dist:=path_distance(x,z)
	if dist<3.8 and d>7.0: c=c.lerp(Color("#a18b66"),clampf((3.8-dist)/1.5,0,1))
	return c
func emit_vertex(st: SurfaceTool,x: float,z: float) -> void:
	st.set_color(vertex_color(x,z).srgb_to_linear())
	st.set_normal(Vector3(h(x-0.5,z)-h(x+0.5,z),1.0,h(x,z-0.5)-h(x,z+0.5)).normalized())
	st.set_uv(Vector2(x,z)*0.5)
	st.add_vertex(Vector3(x,h(x,z),z))
func map_texture(role:String,normal:bool=false)->Texture2D:
	if texture_cache.has(role):return texture_cache[role] as Texture2D
	var tex:=load(catalog[role]) as Texture2D
	var image:=tex.get_image()
	if image!=null:
		if image.is_compressed():image.decompress()
		if not image.has_mipmaps():image.generate_mipmaps(normal)
		tex=ImageTexture.create_from_image(image)
	texture_cache[role]=tex
	return tex
func build_terrain() -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ix in range(128):
		for iz in range(128):
			var x: float=-SIZE+ix*STEP
			var z: float=-SIZE+iz*STEP
			emit_vertex(st,x,z);emit_vertex(st,x+STEP,z);emit_vertex(st,x,z+STEP)
			emit_vertex(st,x+STEP,z);emit_vertex(st,x+STEP,z+STEP);emit_vertex(st,x,z+STEP)
	st.generate_tangents()
	st.index()
	var mesh:=st.commit()
	var terrain:=MeshInstance3D.new()
	terrain.name="Terrain"
	terrain.mesh=mesh
	var sh:=Shader.new()
	sh.code="""shader_type spatial;
	uniform sampler2D ground_color:source_color,filter_linear_mipmap,repeat_enable;
	uniform sampler2D ground_normal:hint_normal,filter_linear_mipmap,repeat_enable;
	uniform sampler2D ground_rough:filter_linear_mipmap,repeat_enable;
	uniform sampler2D rock_color:source_color,filter_linear_mipmap,repeat_enable;
	uniform sampler2D rock_normal:hint_normal,filter_linear_mipmap,repeat_enable;
	varying vec2 world_xz;
	void vertex(){world_xz=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;}
	void fragment(){
		vec3 tex=mix(texture(ground_color,UV).rgb,texture(ground_color,UV*0.25).rgb,0.34);
		vec3 outside=mix(COLOR.rgb,tex*mix(vec3(0.58,0.72,0.49),vec3(0.93,0.85,0.71),smoothstep(0.15,0.38,COLOR.r)),0.46);
		float cz=clamp(world_xz.y,-5.0,35.0);
		float cx=-38.0+1.65*sin((cz+5.0)*3.14159265/40.0);
		float cave_mask=(1.0-smoothstep(2.9,5.2,abs(world_xz.x-cx)))*(1.0-smoothstep(0.0,3.0,abs(world_xz.y-cz)));
		vec3 cave_floor=texture(rock_color,UV*0.8).rgb*vec3(0.55,0.55,0.49);
		ALBEDO=mix(outside,cave_floor,cave_mask);
		NORMAL_MAP=mix(texture(ground_normal,UV).rgb,texture(rock_normal,UV*0.8).rgb,cave_mask);
		NORMAL_MAP_DEPTH=0.26;
		ROUGHNESS=mix(clamp(texture(ground_rough,UV).r,0.65,1.0),0.91,cave_mask);
		METALLIC=0.0;
	}"""
	var m:=ShaderMaterial.new()
	m.shader=sh
	for role:String in ["ground_color","ground_normal","ground_rough","rock_color","rock_normal"]:
		m.set_shader_parameter(role,map_texture(role,role.ends_with("_normal")))
	terrain.material_override=m
	add_child(terrain)
	terrain.create_trimesh_collision()
func build_water() -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(128):
		var z:float=-SIZE+i*STEP
		var a:=Vector3(river_x(z)-6.8,0.85,z)
		var b:=Vector3(river_x(z)+6.8,0.85,z)
		var c:=Vector3(river_x(z+STEP)-6.8,0.85,z+STEP)
		var d:=Vector3(river_x(z+STEP)+6.8,0.85,z+STEP)
		for p:Vector3 in [a,b,c,b,d,c]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p.x,p.z)*0.16)
			st.add_vertex(p)
	var water:=MeshInstance3D.new()
	water.name="River"
	water.mesh=st.commit()
	var shader:=Shader.new()
	shader.code="shader_type spatial; render_mode cull_disabled; void fragment(){float a=sin(UV.y*15.0-TIME*1.7+sin(UV.x*9.0+UV.y*2.0)); float b=sin(UV.y*28.0+UV.x*13.0-TIME*2.4); float v=0.5+0.24*a+0.15*b; ALBEDO=mix(vec3(0.055,0.17,0.19),vec3(0.12,0.31,0.31),v); ROUGHNESS=0.45; METALLIC=0.0;}"
	var sm:=ShaderMaterial.new();sm.shader=shader
	water.material_override=sm
	add_child(water)
func box_at(pos:Vector3, dimensions:Vector3, color:Color, solid:bool=false) -> Node3D:
	var n:Node3D=StaticBody3D.new() if solid else Node3D.new()
	add_child(n);n.position=pos
	var mi:=MeshInstance3D.new();var mesh:=BoxMesh.new();mesh.size=dimensions;mi.mesh=mesh;mi.material_override=mat(color);n.add_child(mi)
	if solid:
		var col:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=dimensions;col.shape=shape;n.add_child(col)
	return n
func span(a:Vector3,b:Vector3,width:float) -> void:
	var n:=box_at((a+b)*0.5,Vector3(a.distance_to(b),0.32,width),Color("#7e5c3e"),true)
	n.rotation.z=atan2(b.y-a.y,b.x-a.x)
func build_bridge() -> void:
	var cx:=river_x(BRIDGE_Z)
	var left:=cx-11.0;var right:=cx+11.0
	deck_y=maxf(surface_y(left,BRIDGE_Z),surface_y(right,BRIDGE_Z))+0.45
	span(Vector3(left,deck_y,BRIDGE_Z),Vector3(right,deck_y,BRIDGE_Z),3.6)
	span(Vector3(left-5.0,surface_y(left-5.0,BRIDGE_Z)+0.1,BRIDGE_Z),Vector3(left,deck_y,BRIDGE_Z),3.6)
	span(Vector3(right,deck_y,BRIDGE_Z),Vector3(right+5.0,surface_y(right+5.0,BRIDGE_Z)+0.1,BRIDGE_Z),3.6)
	for i in range(45):
		var x:=left+i*0.5
		box_at(Vector3(x,deck_y+0.19,BRIDGE_Z),Vector3(0.46,0.10,3.8),Color("#b38a58").lerp(Color("#7f5c40"),rng.randf_range(0,0.55)))
	for side:float in [-1.0,1.0]:
		box_at(Vector3(cx,deck_y+1.0,BRIDGE_Z+side*1.75),Vector3(22.0,0.14,0.14),Color("#664e3b"),true)
		for i in range(7):
			box_at(Vector3(left+i*22.0/6.0,deck_y+0.55,BRIDGE_Z+side*1.75),Vector3(0.16,1.15,0.16),Color("#664e3b"))
			if i%2==0:
				var x:=left+i*22.0/6.0
				var bottom:=h(x,BRIDGE_Z+side*1.5)
				box_at(Vector3(x,(bottom+deck_y)*0.5,BRIDGE_Z+side*1.5),Vector3(0.30,maxf(0.2,deck_y-bottom),0.30),Color("#674b38"))
func get_bounds(n:Node3D) -> AABB:
	var result:=AABB()
	var found:=false
	for mi:Node in n.find_children("*","MeshInstance3D",true,false):
		var item:=mi as MeshInstance3D
		if item.mesh==null: continue
		var a:=item.global_transform * item.get_aabb()
		if not found:result=a;found=true
		else:result=result.merge(a)
	return result
func reject(n:Node3D,why:String)->void:
	rejected[why]=int(rejected.get(why,0))+1
	n.free()
func place(role:String,x:float,z:float,height:float,angle:float) -> void:
	var packed:=templates[role] as PackedScene
	var n:=packed.instantiate() as Node3D
	add_child(n)
	var a:=get_bounds(n)
	if a.size.y<0.001:
		push_error("EMPTY MODEL "+role);n.queue_free();return
	var s:=height/a.size.y
	n.scale=Vector3.ONE*s
	n.rotation.y=angle
	var b:=get_bounds(n)
	var natural:=role.begins_with("tree") or role.begins_with("bush") or role.begins_with("rock") or role in ["fern","sapling","scan_rock"]
	var tree:=role.begins_with("tree") or role=="sapling"
	var solid_rock:=role.begins_with("rock") or role=="scan_rock"
	var radius:=clampf(height*0.07,0.2,0.55) if tree else maxf(b.size.x,b.size.z)*0.5
	var ground:=surface_y(x,z)
	var low:=ground
	var high:=ground
	if natural:
		if z>CAVE_END-7.0 and z<CAVE_START+8.0 and absf(x-cave_x(clampf(z,CAVE_END,CAVE_START)))<radius+7.0:
			reject(n,"cave");return
		if Vector2(x,z).distance_to(Vector2(79,-55))<radius+14.0:
			reject(n,"ruins");return
		for offset:Vector2 in [Vector2(radius,0),Vector2(-radius,0),Vector2(0,radius),Vector2(0,-radius)]:
			var sy:=surface_y(x+offset.x,z+offset.y)
			low=minf(low,sy);high=maxf(high,sy)
		var max_spread:=0.55 if tree else clampf(height*0.4,0.28,0.75)
		var why:=Rules.clearance(Vector2(x,z),radius,path_distance(x,z),absf(x-river_x(z)),occupied,high-low,max_spread)
		if why!="":reject(n,why);return
		occupied.append(Vector3(x,z,radius))
	var burial:=0.12 if solid_rock else 0.05
	n.position+=Vector3(x-(b.position.x+b.size.x*0.5),ground-b.position.y-burial,z-(b.position.z+b.size.z*0.5))
	var anchored:=get_bounds(n)
	if natural:
		placement_records.append({"role":role,"x":x,"z":z,"radius":radius,"contact_error":anchored.position.y-ground,"spread":high-low})
		if tree or solid_rock:
			var body:=StaticBody3D.new();body.collision_layer=2;body.collision_mask=0
			add_child(body);body.position=Vector3(x,ground+height*0.36,z)
			var c:=CollisionShape3D.new();var shape:=CylinderShape3D.new()
			shape.radius=radius*0.85;shape.height=height*0.72;c.shape=shape;body.add_child(c)
	counts[role]=int(counts.get(role,0))+1
	model_count+=1
func populate() -> void:
	# Artist-controlled landmark details first. Procedural scatter must respect them.
	for spec:Vector3 in [Vector3(-30,49,2.9),Vector3(-32.5,44,3.2),Vector3(-35,39,3.5)]:
		place("sapling",spec.x,spec.y,spec.z,0.4)
	for spec:Vector3 in [Vector3(-28,47,1.6),Vector3(-19,27,2.2),Vector3(-17,9,2.4),Vector3(20,9,2.1),Vector3(40,-6,2.0),Vector3(-48,39,2.6),Vector3(-28,37,2.4)]:
		place("scan_rock",spec.x,spec.y,spec.z,0.7)
	if templates.has("tree_lod"):
		for i in range(75):
			var x:=rng.randf_range(22.0,72.0)
			var z:=rng.randf_range(-32.0,25.0)
			if path_distance(x,z)<4.0 or path_distance(x,z)>24.0:continue
			place("tree_lod",x,z,rng.randf_range(4.5,7.5),rng.randf_range(0,TAU))
			if int(counts.get("tree_lod",0))>=32:break
		for i in range(55):
			var x:=rng.randf_range(-45.0,-11.0)
			var z:=rng.randf_range(19.0,70.0)
			place("tree_lod",x,z,rng.randf_range(4.0,6.5),rng.randf_range(0,TAU))
			if int(counts.get("tree_lod",0))>=55:break
	for i in range(1100):
		var x:=rng.randf_range(-116,116);var z:=rng.randf_range(-116,116)
		var cluster:=sin(x*0.055+z*0.06)*cos(z*0.047-x*0.014)
		if absf(x-river_x(z))<12 or path_distance(x,z)<4 or cluster<-0.12:continue
		if Vector2(x,z).distance_to(Vector2(78,-54))<14:continue
		# Near-field asset band uses the derived natural silhouette rather than mixed block trees.
		if templates.has("tree_lod") and ((x>18 and x<78 and z>-36 and z<30) or (x>-46 and x<-10 and z>18 and z<70)):continue
		place(["tree_a","tree_b","tree_c"][i%3],x,z,rng.randf_range(4.8,10.5),rng.randf_range(0,TAU))
	for i in range(350):
		var x:=rng.randf_range(-105,105);var z:=rng.randf_range(-105,105)
		if absf(x-river_x(z))<7 or path_distance(x,z)<2.0:continue
		place(["bush_a","bush_b"][i%2],x,z,rng.randf_range(0.45,1.35),rng.randf_range(0,TAU))
	for i in range(105):
		var z:=rng.randf_range(-115,115)
		var x:=river_x(z)+rng.randf_range(7.0,12.0)*(-1.0 if i%2==0 else 1.0)
		if absf(z-BRIDGE_Z)<7:continue
		place(["rock_a","rock_b","rock_c"][i%3],x,z,rng.randf_range(0.5,2.1),rng.randf_range(0,TAU))
	# Detailed hero objects are limited to the near sample, not mass-instanced.
	for i in range(70):
		var x:=rng.randf_range(-32.0,-12.0);var z:=rng.randf_range(29.0,63.0)
		place("fern",x,z,rng.randf_range(0.35,0.8),rng.randf_range(0,TAU))

	for i in range(12):
		var x:=rng.randf_range(-31.0,-12.0);var z:=rng.randf_range(21.0,62.0)
		place("scan_rock",x,z,rng.randf_range(0.9,1.8),rng.randf_range(0,TAU))
	for i in range(4):
		place("pillar",75.0+i*2.8,-55.0,4.2,0.0)
	place("arch",79,-59,5.0,0.0)
	place("wall",73,-59,3.2,PI/2.0)
	place("wall",85,-59,3.2,PI/2.0)
	place("floor",79,-55,0.25,0.0)
func rock_material()->ShaderMaterial:
	var sh:=Shader.new()
	sh.code="""shader_type spatial; render_mode cull_disabled;
	uniform sampler2D rock_color:source_color,filter_linear_mipmap,repeat_enable;
	uniform sampler2D rock_normal:hint_normal,filter_linear_mipmap,repeat_enable;
	void fragment(){
		ALBEDO=texture(rock_color,UV).rgb*vec3(0.78,0.82,0.77);
		NORMAL_MAP=texture(rock_normal,UV).rgb;
		NORMAL_MAP_DEPTH=0.42;
		ROUGHNESS=0.88;
		METALLIC=0.0;
	}"""
	var m:=ShaderMaterial.new();m.shader=sh
	m.set_shader_parameter("rock_color",map_texture("rock_color"))
	m.set_shader_parameter("rock_normal",map_texture("rock_normal",true))
	return m
func cave_vertex(i:int,j:int,outer:bool)->Vector3:
	var z:=CAVE_START-float(i)*2.0
	var a:=float(j)*PI/12.0
	var noise:=0.18*sin(float(i)*1.27+float(j)*2.3)+0.10*cos(float(i)*0.71-float(j)*1.5)
	var rx:=3.2+noise
	var ry:=4.2+noise
	if outer:
		rx+=2.8+0.75*sin(float(i)*0.61+float(j)*0.53)
		ry+=1.8+0.8*cos(float(i)*0.43+float(j)*1.13)
	return Vector3(cave_x(z)+cos(a)*rx,surface_y(cave_x(z),z)-0.4+sin(a)*ry,z)
func add_cave_tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,uv_a:Vector2,uv_b:Vector2,uv_c:Vector2)->void:
	for k:int in range(3):
		st.set_uv([uv_a,uv_b,uv_c][k]);st.add_vertex([a,b,c][k])
func build_cave()->void:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for outer:bool in [false,true]:
		for i in range(20):
			for j in range(12):
				var a:=cave_vertex(i,j,outer);var b:=cave_vertex(i+1,j,outer)
				var c:=cave_vertex(i,j+1,outer);var d:=cave_vertex(i+1,j+1,outer)
				var u:=Vector2(float(i),float(j)*0.5)
				add_cave_tri(st,a,b,c,u,u+Vector2(1,0),u+Vector2(0,0.5))
				add_cave_tri(st,c,b,d,u+Vector2(0,0.5),u+Vector2(1,0),u+Vector2(1,0.5))
	for end:int in [0,20]:
		for j in range(12):
			var a:=cave_vertex(end,j,false);var b:=cave_vertex(end,j,true)
			var c:=cave_vertex(end,j+1,false);var d:=cave_vertex(end,j+1,true)
			var u:=Vector2(float(j)*0.5,0)
			add_cave_tri(st,a,b,c,u,u+Vector2(0,0.5),u+Vector2(0.5,0))
			add_cave_tri(st,c,b,d,u+Vector2(0.5,0),u+Vector2(0,0.5),u+Vector2(0.5,0.5))
	st.generate_normals();st.generate_tangents()
	cave_mesh=MeshInstance3D.new();cave_mesh.name="OpenCaveShell";cave_mesh.mesh=st.commit()
	cave_mesh.material_override=rock_material();add_child(cave_mesh)
	var body:=StaticBody3D.new();body.name="CaveCollision";body.collision_layer=2;body.collision_mask=0
	var col:=CollisionShape3D.new();var shape:=cave_mesh.mesh.create_trimesh_shape()
	shape.backface_collision=true;col.shape=shape;body.add_child(col);cave_mesh.add_child(body)
	for z:float in [29.0,12.0,0.0]:
		var lamp:=OmniLight3D.new();lamp.light_color=Color("#92c8c1");lamp.light_energy=1.0
		lamp.omni_range=8.5;lamp.shadow_enabled=false;add_child(lamp);lamp.position=Vector3(cave_x(z)+2.0,surface_y(cave_x(z),z)+2.0,z)
func distant_y(x:float,z:float)->float:
	var edge:=maxf(absf(x),absf(z))
	var blend:=smoothstep(128.0,192.0,edge)
	var ridge:=25.0+56.0*absf(sin(x*0.012+z*0.009)*cos(z*0.018-x*0.007))+24.0*ground_noise.get_noise_2d(x*0.45,z*0.45)
	var near_y:=h(clampf(x,-128,128),clampf(z,-128,128))
	return lerpf(near_y,ridge,blend)
func build_distant()->void:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ix in range(104):
		for iz in range(104):
			var x:float=-416.0+ix*8.0;var z:float=-416.0+iz*8.0
			if x>=-128 and x<128 and z>=-128 and z<128:continue
			for p:Vector2 in [Vector2(x,z),Vector2(x+8,z),Vector2(x,z+8),Vector2(x+8,z),Vector2(x+8,z+8),Vector2(x,z+8)]:
				var y:=distant_y(p.x,p.y)
				st.set_color(Color("#536c70").lerp(Color("#899c99"),clampf(y/120.0,0,1)).srgb_to_linear())
				st.add_vertex(Vector3(p.x,y,p.y))
	st.generate_normals();st.index()
	var n:=MeshInstance3D.new();n.name="DistantMountainMesh";n.mesh=st.commit()
	var m:=mat(Color.WHITE);m.vertex_color_use_as_albedo=true
	n.material_override=m;add_child(n)
func lighting() -> void:
	var world:=WorldEnvironment.new();var e:=Environment.new()
	var sky:=Sky.new();var sky_mat:=ProceduralSkyMaterial.new()
	sky_mat.sky_top_color=Color("#689bbd");sky_mat.sky_horizon_color=Color("#c5d4d5")
	sky_mat.ground_bottom_color=Color("#53675a");sky_mat.ground_horizon_color=Color("#c5d4d5")
	sky.sky_material=sky_mat;e.sky=sky;e.background_mode=Environment.BG_SKY
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("#c8d1df");e.ambient_light_energy=0.48;e.ambient_light_sky_contribution=0.0
	e.fog_enabled=true;e.fog_light_color=Color("#b3c4c6");e.fog_density=0.0030;e.fog_sky_affect=0.15
	world.environment=e;add_child(world)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-47,-35,0);sun.light_energy=0.80;sun.light_color=Color("#fff1da");sun.shadow_enabled=true;sun.directional_shadow_max_distance=90;add_child(sun)
func find_clip(names:PackedStringArray,token:String)->String:
	var preferred:Dictionary={"idle":"Idle","walk":"Walking_A","run":"Running_A"}
	var exact:=str(preferred.get(token,""))
	for name:String in names:
		if name==exact or name.ends_with("/"+exact):return name
	for name:String in names:
		var lower:=name.to_lower()
		if lower.contains(token) and not lower.contains("back") and not lower.contains("left") and not lower.contains("right") and not lower.contains("combat") and not lower.contains("aim"):
			return name
	for name:String in names:
		if name.to_lower().contains(token):return name
	return ""
func make_player() -> void:
	player=CharacterBody3D.new();player.name="Player";player.set_script(input_script)
	var col:=CollisionShape3D.new();var shape:=CapsuleShape3D.new();shape.height=1.7;shape.radius=0.35;col.shape=shape;player.add_child(col)
	player.collision_mask=3
	add_child(player);player.position=Vector3(-26,surface_y(-26,58)+1.2,58)
	player.set("speed",6.0);player.floor_snap_length=0.5
	actor=(templates["hero"] as PackedScene).instantiate() as Node3D
	player.add_child(actor)
	var b:=get_bounds(actor)
	if b.size.y<0.001:push_error("EMPTY HERO");get_tree().quit(2);return
	var scale_factor:=1.7/b.size.y
	actor.scale=Vector3.ONE*scale_factor
	b=get_bounds(actor)
	actor.position+=Vector3(player.position.x-(b.position.x+b.size.x*0.5),player.position.y-0.85-b.position.y,player.position.z-(b.position.z+b.size.z*0.5))
	var bones:=actor.find_children("*","Skeleton3D",true,false)
	var anims:=actor.find_children("*","AnimationPlayer",true,false)
	if bones.is_empty() or anims.is_empty():push_error("HERO RIG MISSING");get_tree().quit(2);return
	skeleton=bones[0] as Skeleton3D
	anim=anims[0] as AnimationPlayer
	for role:String in ["idle","walk","run"]:
		var name:=find_clip(anim.get_animation_list(),role)
		if name=="":push_error("HERO CLIP MISSING "+role);get_tree().quit(2);return
		clips[role]=name
		anim.get_animation(name).loop_mode=Animation.LOOP_LINEAR
	print("HERO_RIG bones=",skeleton.get_bone_count()," clips=",clips)
	camera=Camera3D.new();camera.far=650.0;add_child(camera);camera.current=true
	get_viewport().msaa_3d=Viewport.MSAA_2X
func _physics_process(_delta:float)->void:
	if not is_instance_valid(player) or not is_instance_valid(camera) or not is_instance_valid(anim):return
	var speed:=Vector2(player.velocity.x,player.velocity.z).length()
	var role:="idle" if speed<0.1 else ("walk" if speed<4.5 else "run")
	var desired:=str(clips[role])
	if desired!=active_clip:
		anim.play(desired,0.15);active_clip=desired
	if speed>0.1:
		actor.rotation.y=atan2(player.velocity.x,player.velocity.z)
	if "--valley-capture" in OS.get_cmdline_user_args():return
	cave_inside=player.position.z<CAVE_START and player.position.z>CAVE_END and absf(player.position.x-cave_x(player.position.z))<3.0
	var target:=player.position+Vector3(0,0.65,0)
	var wanted:=target+(Vector3(0,1.0,2.4) if cave_inside else Vector3(0,3.8,7.8))
	var q:=PhysicsRayQueryParameters3D.create(target,wanted,3,[player.get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		wanted=hit["position"]+Vector3(hit["normal"])*0.15
	camera.position=wanted
	camera.look_at(target+Vector3(0,0,-1.5))
func _ready()->void:
	rng.seed=SEED
	ground_noise.seed=SEED
	ground_noise.frequency=0.035
	ground_noise.fractal_octaves=3
	var f:=FileAccess.open("res://assets/vendor/quality_catalog.json",FileAccess.READ)
	if f==null:push_error("No asset catalog");get_tree().quit(2);return
	catalog=JSON.parse_string(f.get_as_text())
	for role:String in catalog:
		if role.ends_with("_color") or role.ends_with("_normal") or role.ends_with("_rough"):continue
		var packed:=load(catalog[role]) as PackedScene
		if packed==null:push_error("Missing imported asset "+role);get_tree().quit(2);return
		templates[role]=packed
	lighting();build_terrain();build_distant();build_water();build_bridge();build_cave();populate();make_player()
	print("QUALITY_READY models=",model_count," roles=",counts," rejected=",rejected)
	var args:=OS.get_cmdline_user_args()
	if "--valley-test" in args:await test_valley()
	elif "--valley-capture" in args:await capture_valley(args)
func test_valley()->void:
	for i in range(90):await get_tree().physics_frame
	var ground_ok:=player.is_on_floor()
	var rig_ok:=skeleton.get_bone_count()>10 and clips.size()==3 and anim.is_playing()
	var start:=player.position.x
	player.set("speed",3.0)
	Input.action_press("move_right")
	for i in range(24):await get_tree().physics_frame
	var walking_ok:bool=active_clip==str(clips["walk"]) and anim.is_playing()
	player.set("speed",6.0)
	for i in range(24):await get_tree().physics_frame
	var running_ok:bool=active_clip==str(clips["run"]) and anim.is_playing()
	Input.action_release("move_right")
	var moved:=player.position.x>start+1.0
	player.position=Vector3(river_x(BRIDGE_Z)-7,deck_y+1.4,BRIDGE_Z)
	player.velocity=Vector3.ZERO
	for i in range(80):await get_tree().physics_frame
	var bridge_ok:=player.is_on_floor() and absf(player.position.y-deck_y-1.01)<0.3
	Input.action_press("move_right")
	for i in range(110):await get_tree().physics_frame
	Input.action_release("move_right")
	var crossing:=player.position.x>river_x(BRIDGE_Z)+3 and player.is_on_floor()
	var contacts_ok:=true
	for record:Dictionary in placement_records:
		if absf(float(record["contact_error"]))>0.20:contacts_ok=false
	var overlaps:=0
	for i in range(occupied.size()):
		for j in range(i):
			if Rules.overlap(occupied[i],occupied[j]):overlaps+=1
	var origin:=Vector3(cave_x(10),surface_y(cave_x(10),10)+1.0,10)
	var ceiling:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin,origin+Vector3(0,8,0),2))
	var wall:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin,origin+Vector3(8,0,0),2))
	var cave_collision:=not ceiling.is_empty() and not wall.is_empty()
	player.position=Vector3(-38,surface_y(-38,37)+1.3,37);player.velocity=Vector3.ZERO
	for i in range(80):await get_tree().physics_frame
	Input.action_press("move_forward")
	for i in range(455):await get_tree().physics_frame
	Input.action_release("move_forward")
	var traversed:=player.position.z<CAVE_END and player.is_on_floor()
	var ok:bool=ground_ok and moved and bridge_ok and crossing and model_count>150 and contacts_ok and overlaps==0 and rig_ok and walking_ok and running_ok and cave_collision and traversed
	ok=ok and int(counts.get("fern",0))>0 and int(counts.get("scan_rock",0))>0 and int(counts.get("sapling",0))>0
	print("QUALITY_TEST ground=",ground_ok," move=",moved," bridge=",bridge_ok," cross=",crossing," models=",model_count," contacts=",contacts_ok," overlaps=",overlaps," rig=",rig_ok," walk=",walking_ok," run=",running_ok," cave_collision=",cave_collision," cave_traversed=",traversed," end=",player.position," PASS=",ok)
	var args:=OS.get_cmdline_user_args()
	var index:=args.find("--report")
	if index>=0 and index+1<args.size():
		var report:=FileAccess.open(args[index+1],FileAccess.WRITE)
		if report!=null:report.store_string(JSON.stringify({"accepted":placement_records,"rejected":rejected,"overlaps":overlaps,"counts":counts,"rig_bones":skeleton.get_bone_count(),"clips":clips,"cave_traversed":traversed}, "  "))
	get_tree().quit(0 if ok else 1)
func capture_valley(args:PackedStringArray)->void:
	if DisplayServer.get_name()=="headless":get_tree().quit(2);return
	var out:=args[args.find("--valley-capture")+1]
	var views: Array[Array]=[
		["01-camp",Vector3(-34,h(-34,64)+5.0,64),Vector3(-18,5,30)],
		["02-river-bridge",Vector3(-24,12,32),Vector3(10,5,6)],
		["03-forest",Vector3(36,h(36,5)+5,5),Vector3(52,h(52,-24)+1.5,-24)],
		["04-summit",Vector3(88,h(88,-63)+9,-68),Vector3(15,8,25)],
		["05-cave-mouth",Vector3(-39,surface_y(-39,46)+2.8,46),Vector3(-38,surface_y(-38,32)+2.2,32)],
		["06-cave-interior",Vector3(cave_x(25),surface_y(cave_x(25),25)+2.2,25),Vector3(cave_x(10),surface_y(cave_x(10),10)+1.8,10)],
		["07-character",Vector3(-26,surface_y(-26,58)+2.0,61.5),Vector3(-26,surface_y(-26,58)+0.95,58)],
		["08-material-detail",Vector3(-27,surface_y(-27,48)+1.8,51),Vector3(-27,surface_y(-27,48)+0.5,46)]
	]
	for view:Array in views:
		if str(view[0])=="06-cave-interior":
			player.position=Vector3(cave_x(18),surface_y(cave_x(18),18)+0.9,18);player.velocity=Vector3.ZERO
		elif str(view[0])=="07-character":
			player.position=Vector3(-26,surface_y(-26,58)+0.9,58);player.velocity=Vector3.ZERO;actor.rotation.y=0.0
		camera.position=view[1];camera.look_at(view[2])
		await get_tree().create_timer(0.75).timeout
		await RenderingServer.frame_post_draw
		var error:=get_viewport().get_texture().get_image().save_png(out+"/"+str(view[0])+".png")
		print("VALLEY_CAPTURE ",view[0]," error=",error," camera=",camera.position)
		if error!=OK:get_tree().quit(1);return
	get_tree().quit(0)
