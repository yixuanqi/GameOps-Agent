extends Node3D
# Original deterministic 256 m static terrain fallback experiment. Not Terrain3D validation.
const SIZE: float = 128.0
const STEP: float = 2.0
const BRIDGE_Z: float = 16.0
const SEED: int = 20261208
var rng := RandomNumberGenerator.new()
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
func h(x: float, z: float) -> float:
	var d := x - river_x(z)
	var hill := 44.0 * exp(-pow((x-78.0)/49.0,2.0)-pow((z+54.0)/62.0,2.0))
	var west := 19.0 * exp(-pow((x+85.0)/32.0,2.0)-pow((z+40.0)/70.0,2.0))
	var ripple := 0.70*sin(x*0.105+z*0.038)+0.35*cos(z*0.14-x*0.09)
	return 3.0 + (hill + west + ripple)*(1.0-exp(-pow(d/13.0,2.0))) - 4.6*exp(-pow(d/6.0,2.0))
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
	var c := Color("#688451").lerp(Color("#9caa68"),clampf(0.5+0.35*sin(x*0.08+z*0.11),0,1))
	if elevation>22.0: c=c.lerp(Color("#75806a"),clampf((elevation-22.0)/25.0,0,0.7))
	if slope>2.0: c=c.lerp(Color("#8f8876"),clampf((slope-2.0)/2.5,0,0.85))
	if d<10.0: c=c.lerp(Color("#b2a17e"),clampf((10.0-d)/4.0,0,1))
	var dist:=path_distance(x,z)
	if dist<3.8 and d>7.0: c=c.lerp(Color("#b3a07a"),clampf((3.8-dist)/1.5,0,1))
	return c
func emit_vertex(st: SurfaceTool,x: float,z: float) -> void:
	st.set_color(vertex_color(x,z))
	st.set_normal(Vector3(h(x-0.5,z)-h(x+0.5,z),1.0,h(x,z-0.5)-h(x,z+0.5)).normalized())
	st.set_uv(Vector2(x,z)*0.05)
	st.add_vertex(Vector3(x,h(x,z),z))
func build_terrain() -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ix in range(128):
		for iz in range(128):
			var x: float=-SIZE+ix*STEP
			var z: float=-SIZE+iz*STEP
			emit_vertex(st,x,z);emit_vertex(st,x+STEP,z);emit_vertex(st,x,z+STEP)
			emit_vertex(st,x+STEP,z);emit_vertex(st,x+STEP,z+STEP);emit_vertex(st,x,z+STEP)
	st.index()
	var mesh:=st.commit()
	var terrain:=MeshInstance3D.new()
	terrain.name="Terrain"
	terrain.mesh=mesh
	var m:=mat(Color.WHITE)
	m.vertex_color_use_as_albedo=true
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
	shader.code="shader_type spatial; render_mode cull_disabled; void fragment(){float wave=sin(UV.y*8.0-TIME*2.0+sin(UV.x*3.0))*0.5+0.5; float foam=pow(wave,9.0)*0.25; ALBEDO=mix(vec3(0.10,0.34,0.40),vec3(0.24,0.57,0.57),wave)+foam; ROUGHNESS=0.24; METALLIC=0.08;}"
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
	deck_y=maxf(h(left,BRIDGE_Z),h(right,BRIDGE_Z))+0.45
	span(Vector3(left,deck_y,BRIDGE_Z),Vector3(right,deck_y,BRIDGE_Z),3.6)
	span(Vector3(left-5.0,h(left-5.0,BRIDGE_Z)+0.1,BRIDGE_Z),Vector3(left,deck_y,BRIDGE_Z),3.6)
	span(Vector3(right,deck_y,BRIDGE_Z),Vector3(right+5.0,h(right+5.0,BRIDGE_Z)+0.1,BRIDGE_Z),3.6)
	for i in range(45):
		var x:=left+i*0.5
		box_at(Vector3(x,deck_y+0.19,BRIDGE_Z),Vector3(0.46,0.10,3.8),Color("#b38a58").lerp(Color("#7f5c40"),rng.randf_range(0,0.55)))
	for side:float in [-1.0,1.0]:
		box_at(Vector3(cx,deck_y+1.0,BRIDGE_Z+side*1.75),Vector3(22.0,0.14,0.14),Color("#664e3b"))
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
	n.position+=Vector3(x-(b.position.x+b.size.x*0.5),h(x,z)-b.position.y,z-(b.position.z+b.size.z*0.5))
	counts[role]=int(counts.get(role,0))+1
	model_count+=1
func populate() -> void:
	for i in range(470):
		var x:=rng.randf_range(-116,116);var z:=rng.randf_range(-116,116)
		var cluster:=sin(x*0.055+z*0.06)*cos(z*0.047-x*0.014)
		if absf(x-river_x(z))<12 or path_distance(x,z)<4 or cluster<-0.12:continue
		if Vector2(x,z).distance_to(Vector2(78,-54))<14:continue
		place(["tree_a","tree_b","tree_c"][i%3],x,z,rng.randf_range(4.0,9.0),rng.randf_range(0,TAU))
	for i in range(210):
		var x:=rng.randf_range(-105,105);var z:=rng.randf_range(-105,105)
		if absf(x-river_x(z))<7 or path_distance(x,z)<2.0:continue
		place(["bush_a","bush_b"][i%2],x,z,rng.randf_range(0.45,1.35),rng.randf_range(0,TAU))
	for i in range(105):
		var z:=rng.randf_range(-115,115)
		var x:=river_x(z)+rng.randf_range(7.0,12.0)*(-1.0 if i%2==0 else 1.0)
		if absf(z-BRIDGE_Z)<7:continue
		place(["rock_a","rock_b","rock_c"][i%3],x,z,rng.randf_range(0.5,2.1),rng.randf_range(0,TAU))
	for i in range(4):
		place("pillar",75.0+i*2.8,-55.0,4.2,0.0)
	place("arch",79,-59,5.0,0.0)
	place("wall",73,-59,3.2,PI/2.0)
	place("wall",85,-59,3.2,PI/2.0)
	place("floor",79,-55,0.25,0.0)
func lighting() -> void:
	var world:=WorldEnvironment.new();var e:=Environment.new()
	var sky:=Sky.new();var sky_mat:=ProceduralSkyMaterial.new()
	sky_mat.sky_top_color=Color("#629ac0");sky_mat.sky_horizon_color=Color("#dbe0cf")
	sky_mat.ground_bottom_color=Color("#687467");sky_mat.ground_horizon_color=Color("#dbe0cf")
	sky.sky_material=sky_mat;e.sky=sky;e.background_mode=Environment.BG_SKY
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("#c6d9df");e.ambient_light_energy=0.7
	e.fog_enabled=true;e.fog_light_color=Color("#c6d4cb");e.fog_density=0.0038
	world.environment=e;add_child(world)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-47,-35,0);sun.light_energy=1.15;sun.light_color=Color("#ffe2b3");sun.shadow_enabled=true;sun.directional_shadow_max_distance=90;add_child(sun)
func make_player() -> void:
	player=CharacterBody3D.new();player.name="Player";player.set_script(input_script)
	var col:=CollisionShape3D.new();var shape:=CapsuleShape3D.new();shape.height=1.6;shape.radius=0.35;col.shape=shape;player.add_child(col)
	var mi:=MeshInstance3D.new();var mesh:=CapsuleMesh.new();mesh.height=1.6;mesh.radius=0.35;mi.mesh=mesh;mi.material_override=mat(Color("#db7947"));player.add_child(mi)
	add_child(player);player.position=Vector3(-26,h(-26,58)+1.2,58)
	player.set("speed",6.0)
	player.floor_snap_length=0.5
	camera=Camera3D.new();camera.far=360;add_child(camera);camera.current=true
func _process(_delta:float)->void:
	if is_instance_valid(player) and is_instance_valid(camera) and not "--valley-capture" in OS.get_cmdline_user_args():
		camera.position=player.position+Vector3(0,5.5,10)
		camera.look_at(player.position+Vector3(0,0.6,-3))
func _ready()->void:
	rng.seed=SEED
	var f:=FileAccess.open("res://assets/vendor/catalog.json",FileAccess.READ)
	if f==null:push_error("No asset catalog");get_tree().quit(2);return
	catalog=JSON.parse_string(f.get_as_text())
	for role:String in catalog:
		var packed:=load(catalog[role]) as PackedScene
		if packed==null:push_error("Missing imported asset "+role);get_tree().quit(2);return
		templates[role]=packed
	lighting();build_terrain();build_water();build_bridge();populate();make_player()
	print("VALLEY_READY models=",model_count," roles=",counts)
	var args:=OS.get_cmdline_user_args()
	if "--valley-test" in args:await test_valley()
	elif "--valley-capture" in args:await capture_valley(args)
func test_valley()->void:
	for i in range(90):await get_tree().physics_frame
	var ground_ok:=player.is_on_floor()
	var start:=player.position.x
	Input.action_press("move_right")
	for i in range(24):await get_tree().physics_frame
	Input.action_release("move_right")
	var moved:=player.position.x>start+1.0
	player.position=Vector3(river_x(BRIDGE_Z)-7,deck_y+1.3,BRIDGE_Z)
	player.velocity=Vector3.ZERO
	for i in range(80):await get_tree().physics_frame
	var bridge_ok:=player.is_on_floor() and absf(player.position.y-deck_y-0.96)<0.3
	Input.action_press("move_right")
	for i in range(110):await get_tree().physics_frame
	Input.action_release("move_right")
	var crossing:=player.position.x>river_x(BRIDGE_Z)+3 and player.is_on_floor()
	var ok:=ground_ok and moved and bridge_ok and crossing and model_count>150 and counts.size()==12 and h(78,-54)-h(-26,58)>30
	print("VALLEY_TEST ground=",ground_ok," move=",moved," bridge=",bridge_ok," cross=",crossing," models=",model_count," roles=",counts.size()," relief=",h(78,-54)-h(-26,58)," PASS=",ok)
	get_tree().quit(0 if ok else 1)
func capture_valley(args:PackedStringArray)->void:
	if DisplayServer.get_name()=="headless":get_tree().quit(2);return
	var out:=args[args.find("--valley-capture")+1]
	var views: Array[Array]=[
		["01-camp",Vector3(-35,10,65),Vector3(-7,7,9)],
		["02-river-bridge",Vector3(-24,12,32),Vector3(10,5,6)],
		["03-forest",Vector3(36,h(36,-8)+7,5),Vector3(58,h(58,-27)+2,-27)],
		["04-summit",Vector3(88,h(88,-63)+9,-68),Vector3(15,8,25)]
	]
	for view:Array in views:
		camera.position=view[1];camera.look_at(view[2])
		await get_tree().create_timer(0.75).timeout
		await RenderingServer.frame_post_draw
		var error:=get_viewport().get_texture().get_image().save_png(out+"/"+str(view[0])+".png")
		print("VALLEY_CAPTURE ",view[0]," error=",error," camera=",camera.position)
		if error!=OK:get_tree().quit(1);return
	get_tree().quit(0)
