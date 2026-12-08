extends Node3D
const Actor=preload("res://scripts/river_actor.gd")
const Water=preload("res://scripts/river_water_profile.gd")
const PAINTED_WATER=preload("res://shaders/painted_water.gdshader")
const SIZE:float=24.0
const STEP:float=1.0
const START:=Vector2(-8.2,2.0)
const WATER_HALF:float=6.15
var travel_sign:float=1.0
var start_z:float=2.0
var depth_report:Dictionary={}
const GRASS:Array[Color]=[Color("#8aaf63"),Color("#92b76d"),Color("#83a95e"),Color("#799e58"),Color("#8cac64")]
const LEAF:Array[Color]=[Color("#477c54"),Color("#60934e"),Color("#719e55"),Color("#3e7150"),Color("#56864d")]
const STONE:Array[Color]=[Color("#818b83"),Color("#98a094"),Color("#707f7e"),Color("#9b9e87")]
var rng:=RandomNumberGenerator.new()
var catalog:Dictionary={}
var prefabs:Dictionary={}
var materials:Dictionary={}
var occupied:Array[Vector3]=[]
var prop_count:int=0
var rejected:int=0
var contact_max:float=0.0
var river:Area3D
var player:Actor
var camera:Camera3D
var water_fx:Node3D
var wake_a:MeshInstance3D
var wake_b:MeshInstance3D
var splash:Array[MeshInstance3D]=[]
var status_label:Label
var auto_mode:bool=true
var automated:bool=false
var capture_path:String=""
var capture_requested:Dictionary={}
var capture_count:int=0
var phase:String="intro"
var phase_time:float=0.0
var total_time:float=0.0
var phase_log:Array[String]=[]
var finish_pending:bool=false
var last_state:String=""
var swim_time:float=0.0
var visual_ready:bool=false
func river_x(z:float)->float:
	return Water.center(z)
func h(x:float,z:float)->float:
	return Water.height(x,z)
func surface_y(x:float,z:float)->float:
	return Water.surface(x,z)
func mat(color:Color)->StandardMaterial3D:
	var key:=color.to_html()
	if materials.has(key):return materials[key] as StandardMaterial3D
	var m:=StandardMaterial3D.new()
	m.albedo_color=color;m.roughness=0.96;m.metallic=0.0;m.metallic_specular=0.25
	materials[key]=m;return m
func triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,color:Color)->void:
	st.set_smooth_group(-1)
	for p:Vector3 in [a,b,c]:
		st.set_color(color.srgb_to_linear())
		st.add_vertex(p)
func land_color(x:float,z:float)->Color:
	var d:=absf(x-river_x(z))
	var r:float=sin(x*0.37+z*0.29)*0.5+0.5
	var variation:float=sin(x*13.73+z*8.927)*0.5+0.5
	var col:Color=Color("#86a960").lerp(Color("#98b871"),r*0.55).lerp(Color("#829c5d"),variation*0.12)
	var shore:float=surface_y(x,z)
	if d<7.0:
		col=col.lerp(Color("#c3ae83").lerp(Color("#a4a087"),r*0.25),1.0-smoothstep(6.0,7.0,d))
	if shore<0.08:
		col=Color("#7b9788").lerp(Color("#b1a482"),smoothstep(-1.4,0.08,shore))
	if shore< -1.4:col=Color("#466b68").lerp(Color("#68837b"),r*0.25)
	# Worn grass at the combat clearing, not a tiled floor.
	var path:=Vector2(x,z).distance_to(Vector2(-7.8,2.0))
	if path<2.65:col=col.lerp(Color("#b6b279"),(1.0-path/2.65)*0.42)
	return col
func build_ground()->void:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ix in range(48):
		for iz in range(48):
			var x:float=-SIZE+ix;var z:float=-SIZE+iz
			var a:=Vector3(x,h(x,z),z);var b:=Vector3(x+1,h(x+1,z),z)
			var c:=Vector3(x,h(x,z+1),z+1);var d:=Vector3(x+1,h(x+1,z+1),z+1)
			triangle(st,a,b,c,land_color(x+0.33,z+0.33))
			triangle(st,b,d,c,land_color(x+0.67,z+0.67))
	st.generate_normals()
	var n:=MeshInstance3D.new();n.name="FacetedTerrain";n.mesh=st.commit()
	var m:=StandardMaterial3D.new();m.vertex_color_use_as_albedo=true;m.roughness=1.0;m.metallic_specular=0.12
	n.material_override=m;add_child(n);n.create_trimesh_collision()
func has_playable_tile(x: float, z: float) -> bool:
	return x >= -24.0 and x < 24.0 and z >= -24.0 and z < 24.0

func build_distant()->void:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ix in range(40):
		for iz in range(40):
			var x:float=-80.0+ix*4.0;var z:float=-80.0+iz*4.0
			if has_playable_tile(x,z):continue
			var pts:Array[Vector3]=[]
			for p:Vector2 in [Vector2(x,z),Vector2(x+4,z),Vector2(x,z+4),Vector2(x+4,z+4)]:
				var edge:=maxf(absf(p.x),absf(p.y))
				var w:=smoothstep(24.0,45.0,edge)
				var ridge:=4.0+13.0*pow(absf(sin(p.x*0.087+p.y*0.056)*cos(p.y*0.105)),1.3)+4.0*cos(p.x*0.05-p.y*0.12)
				var y:=lerpf(h(clampf(p.x,-24,24),clampf(p.y,-24,24)),ridge,w)
				pts.append(Vector3(p.x,y,p.y))
			var t:=clampf((pts[0].y+pts[3].y)/28.0,0.0,1.0)
			var color:=Color("#829d86").lerp(Color("#a3b6a3"),t)
			triangle(st,pts[0],pts[1],pts[2],color)
			triangle(st,pts[1],pts[3],pts[2],color.lightened(0.025))
	st.generate_normals()
	var n:=MeshInstance3D.new();n.name="FacetedMountainBackdrop";n.mesh=st.commit()
	var m:=StandardMaterial3D.new();m.vertex_color_use_as_albedo=true;m.roughness=1.0;m.metallic_specular=0.1;n.material_override=m;add_child(n)
func water_triangle(st:SurfaceTool,a:Vector2,b:Vector2,c:Vector2)->void:
	if h(a.x,a.y)>=0 and h(b.x,b.y)>=0 and h(c.x,c.y)>=0:return
	for p:Vector2 in [a,b,c]:
		st.set_normal(Vector3.UP)
		st.set_uv2(Vector2(Water.WATER_Y-h(p.x,p.y),0.0))
		st.add_vertex(Vector3(p.x,Water.WATER_Y,p.y))
func build_river()->void:
	# The signed depth interpolates on the identical triangle diagonal as the terrain.
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ix in range(48):
		for iz in range(48):
			var x:float=-SIZE+ix;var z:float=-SIZE+iz
			var a:=Vector2(x,z);var b:=Vector2(x+1,z);var c:=Vector2(x,z+1);var d:=Vector2(x+1,z+1)
			water_triangle(st,a,b,c);water_triangle(st,b,d,c)
	var n:=MeshInstance3D.new();n.name="HandPaintedWater";n.mesh=st.commit()
	var material:=ShaderMaterial.new();material.shader=PAINTED_WATER;n.material_override=material
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(n)
	river=Area3D.new();river.name="WaterBroadPhase";river.collision_layer=0;river.collision_mask=1;river.monitoring=true;add_child(river)
	for iz in range(24):
		var z:float=-23.0+iz*2.0
		var c:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(12.4,3.7,2.08)
		c.shape=shape;c.position=Vector3(river_x(z),-1.05,z);river.add_child(c)
func water_overlaps(body:Node3D)->bool:
	return river.overlaps_body(body)
func sample_depth_geometry()->Dictionary:
	var samples:Array[Dictionary]=[]
	var min_center:float=999.0;var maximum_error:float=0.0;var missing:int=0;var shallow_count:int=0
	for z:int in range(-20,21):
		for k:int in range(-12,13):
			var x:float=river_x(z)+float(k)*0.5
			var predicted:=surface_y(x,z)
			var q:=PhysicsRayQueryParameters3D.create(Vector3(x,15,z),Vector3(x,-8,z),1,[player.get_rid()])
			var hit:=get_world_3d().direct_space_state.intersect_ray(q)
			if hit.is_empty():missing+=1;continue
			var actual:float=Vector3(hit["position"]).y
			maximum_error=maxf(maximum_error,absf(actual-predicted))
			var depth:=maxf(0.0,Water.WATER_Y-actual)
			if k==0:min_center=minf(min_center,depth)
			if depth>0.05 and depth<0.50:shallow_count+=1
			samples.append({"x":x,"z":z,"offset_m":float(k)*0.5,"collision_height":actual,"predicted_height":predicted,"depth_m":depth})
	var launch_x:float=river_x(start_z)-travel_sign*0.6
	var jump_landing_depth:float=Water.depth(launch_x,start_z)
	return {"samples":samples,"sample_count":samples.size(),"missing":missing,"minimum_center_depth":min_center,"max_geometry_error_m":maximum_error,"shallow_sample_count":shallow_count,"jump_zone_depth":jump_landing_depth,"pass":missing==0 and min_center>=2.4 and maximum_error<0.035 and shallow_count>0 and jump_landing_depth>=2.0}
func bounds(n:Node3D)->AABB:
	var result:=AABB();var found:bool=false
	for item:Node in n.find_children("*","MeshInstance3D",true,false):
		var mi:=item as MeshInstance3D
		if mi.mesh==null:continue
		var a:AABB=mi.global_transform*mi.get_aabb()
		result=result.merge(a) if found else a;found=true
	return result
func recolor(n:Node3D,role:String,box:AABB,variation:int)->void:
	var is_tree:=role.begins_with("tree")
	for item:Node in n.find_children("*","MeshInstance3D",true,false):
		var mi:=item as MeshInstance3D
		if mi.mesh==null:continue
		for k in range(mi.mesh.get_surface_count()):
			var color:Color=LEAF[variation%LEAF.size()]
			if role.begins_with("rock"):color=STONE[(variation+k)%STONE.size()]
			elif is_tree:
				var arrays:Array=mi.mesh.surface_get_arrays(k)
				var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
				var avg:float=0.0
				for v:Vector3 in vertices:avg+=(mi.global_transform*v).y
				avg/=maxi(vertices.size(),1)
				var original:=mi.mesh.surface_get_material(k)
				var original_name:String=original.resource_name.to_lower() if original!=null else ""
				if original_name.contains("bark") or original_name.contains("trunk") or (avg-box.position.y)/maxf(box.size.y,0.001)<0.36:
					color=Color("#806246").lerp(Color("#a1855d"),float(variation%4)/7.0)
				else:color=color.lerp(Color("#86ae63"),float(k%3)*0.10)
			else:color=color.lerp(Color("#a4b66e"),0.20)
			mi.set_surface_override_material(k,mat(color))
func place(role:String,x:float,z:float,height:float,angle:float,variation:int)->void:
	var n:Node3D=(prefabs[role] as PackedScene).instantiate() as Node3D
	add_child(n)
	var b:=bounds(n)
	if b.size.y<=0.001:n.free();rejected+=1;return
	n.scale=Vector3.ONE*height/b.size.y;n.rotation.y=angle
	b=bounds(n)
	var is_tree:=role.begins_with("tree")
	# conservative trunk+canopy separation, extra space in playable corridor
	var radius:=maxf(0.3,maxf(b.size.x,b.size.z)*0.5*(0.66 if is_tree else 0.85))
	var d:=absf(x-river_x(z))
	if is_tree and x>-16.5-radius and x<2.0+radius and z>-2.5-radius and z<11.0+radius:
		n.free();rejected+=1;return
	if d<6.4+radius or (x>-11.6-radius and x<11.6+radius and z>-9.0-radius and z<5.1+radius):
		n.free();rejected+=1;return
	var y:=surface_y(x,z);var spread:float=0.0
	var sample_r:=minf(radius,0.50) if is_tree else radius
	for q:Vector2 in [Vector2(sample_r,0),Vector2(-sample_r,0),Vector2(0,sample_r),Vector2(0,-sample_r)]:
		spread=maxf(spread,absf(surface_y(x+q.x,z+q.y)-y))
	if spread>0.48:
		n.free();rejected+=1;return
	for v:Vector3 in occupied:
		if Vector2(v.x,v.y).distance_to(Vector2(x,z))<v.z+radius+0.16:
			n.free();rejected+=1;return
	n.position+=Vector3(x-b.get_center().x,y-b.position.y-0.035,z-b.get_center().z)
	var actual:=bounds(n);contact_max=maxf(contact_max,absf(actual.position.y-y))
	occupied.append(Vector3(x,z,radius));prop_count+=1
	recolor(n,role,actual,variation)
	if is_tree or role.begins_with("rock"):
		var body:=StaticBody3D.new();body.collision_layer=2;body.collision_mask=0;add_child(body)
		var collider:=CollisionShape3D.new();var shape:=CylinderShape3D.new()
		shape.radius=clampf(height*0.07,0.16,0.34) if is_tree else maxf(0.15,radius*0.80)
		shape.height=height*0.85;collider.shape=shape;body.add_child(collider);body.position=Vector3(x,y+shape.height*0.5,z)
func scatter()->void:
	# Deliberate composition: frame the clearing, leave the action and camera path open.
	var anchors:Array[Vector3]=[Vector3(-13.5,0,4.0),Vector3(-15.5,0,-4),Vector3(-12.8,0,-11),Vector3(8.2,0,-9),Vector3(10.8,0,-5.5),Vector3(8.5,0,9),Vector3(13.5,0,1),Vector3(17,0,-14)]
	for i in range(anchors.size()):
		var p:=anchors[i]
		place(["tree_oak","tree_pine_a","tree_pine_b"][i%3],p.x,p.z,4.8+float(i%3)*0.65,rng.randf_range(0,TAU),i)
	for i in range(200):
		var x:=rng.randf_range(-22.0,22.0);var z:=rng.randf_range(-22.0,22.0)
		var density:=sin(x*0.31+z*0.21)*cos(z*0.23)
		if density<-0.25:continue
		place(["tree_pine_a","tree_pine_b","tree_oak"][i%3],x,z,rng.randf_range(3.2,6.2),rng.randf_range(0,TAU),i)
	for i in range(120):
		var x:=rng.randf_range(-21.0,21.0);var z:=rng.randf_range(-21.0,21.0)
		place("bush",x,z,rng.randf_range(0.42,1.0),rng.randf_range(0,TAU),i)
	for i in range(70):
		var z:=rng.randf_range(-22.0,22.0)
		var x:=river_x(z)+rng.randf_range(6.65,10.2)*(-1.0 if i%2==0 else 1.0)
		place("rock_a" if i%2==0 else "rock_b",x,z,rng.randf_range(0.38,1.45),rng.randf_range(0,TAU),i)
func make_details()->void:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(480):
		var x:=rng.randf_range(-22,22);var z:=rng.randf_range(-22,22)
		var d:=absf(x-river_x(z))
		if d<6.0 or (x>-9.6 and x<4.6 and absf(z-2)<1.4) or (x>-3.2 and x<3.2):continue
		var center:=Vector3(x,surface_y(x,z)+0.018,z)
		var col:Color=Color("#648b49").lerp(Color("#a7bd69"),rng.randf())
		for j in range(4):
			var angle:=rng.randf_range(0,TAU)
			var dir:=Vector3(cos(angle),0,sin(angle));var side:=Vector3(-dir.z,0,dir.x)*0.045
			var tip:=center+dir*rng.randf_range(0.08,0.22)+Vector3.UP*rng.randf_range(0.17,0.42)
			triangle(st,center-side,center+side,tip,col)
		if i%9==0 and d>4.7:
			var c:=center+Vector3.UP*0.26
			for j in range(5):
				var a:=float(j)*TAU/5.0
				var p:=c+Vector3(cos(a),0.02,sin(a))*0.08
				var q:=c+Vector3(cos(a+0.85),0.02,sin(a+0.85))*0.08
				triangle(st,c,p,q,Color("#ecd28b") if i%2==0 else Color("#e4e4bb"))
	st.generate_normals()
	var n:=MeshInstance3D.new();n.name="LowpolyGrassAndFlowers";n.mesh=st.commit()
	var m:=StandardMaterial3D.new();m.vertex_color_use_as_albedo=true;m.roughness=1.0;m.cull_mode=BaseMaterial3D.CULL_DISABLED
	n.material_override=m;add_child(n)
func light_scene()->void:
	var world:=WorldEnvironment.new();var e:=Environment.new()
	var sky:=Sky.new();var sm:=ProceduralSkyMaterial.new()
	sm.sky_top_color=Color("#81b8d1");sm.sky_horizon_color=Color("#b9d6d4")
	sm.ground_bottom_color=Color("#7c9b82");sm.ground_horizon_color=Color("#b9d6d4")
	sky.sky_material=sm;e.sky=sky;e.background_mode=Environment.BG_SKY
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("#dbe7eb");e.ambient_light_energy=0.47;e.ambient_light_sky_contribution=0.0
	e.fog_enabled=true;e.fog_light_color=Color("#c3d8d5");e.fog_density=0.0040;e.fog_sky_affect=0.10
	world.environment=e;add_child(world)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-49,-42,0);sun.light_color=Color("#fff0d2");sun.light_energy=0.82
	sun.shadow_enabled=true;sun.directional_shadow_max_distance=65;add_child(sun)
func make_wake()->MeshInstance3D:
	var n:=MeshInstance3D.new();var m:=PlaneMesh.new();m.size=Vector2(2.1,2.1);n.mesh=m
	var sh:=Shader.new()
	sh.code="""shader_type spatial;
	render_mode unshaded,blend_mix,depth_draw_never,cull_disabled;
	uniform float life:hint_range(0.0,1.0)=0.0;
	void fragment(){
		vec2 p=(UV-vec2(0.5))*2.0;
		float angle=atan(p.y,p.x);
		float d=abs(length(p)-0.66-0.035*sin(angle*5.0));
		float line=1.0-smoothstep(0.016,0.052,d);
		float broken=smoothstep(-0.30,0.55,sin(angle*3.0+life*2.4));
		ALBEDO=vec3(0.74,0.94,0.87);
		ALPHA=line*broken*(1.0-life)*0.65;
	}"""
	var fm:=ShaderMaterial.new();fm.shader=sh;n.material_override=fm;n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;water_fx.add_child(n);n.visible=false
	return n
func make_fx()->void:
	water_fx=Node3D.new();add_child(water_fx)
	wake_a=make_wake();wake_b=make_wake()
	for i in range(9):
		var n:=MeshInstance3D.new();var m:=SphereMesh.new();m.radius=0.045;m.height=0.09;m.radial_segments=6;m.rings=3;n.mesh=m;n.material_override=mat(Color("#c4e7dc"));water_fx.add_child(n);n.visible=false;splash.append(n)
func update_fx()->void:
	var wet:bool=player.state=="swim"
	wake_a.visible=wet;wake_b.visible=wet
	if wet:
		var t:float=player.state_time
		for i in range(2):
			var ring:MeshInstance3D=wake_a if i==0 else wake_b
			var f:float=fposmod(t*1.25+float(i)*0.5,1.0)
			ring.position=Vector3(player.position.x-player.land_direction.x*f*0.65,0.04,player.position.z-player.land_direction.y*f*0.65)
			ring.scale=Vector3(0.65+f*0.90,1.0,0.55+f*1.15)
			(ring.material_override as ShaderMaterial).set_shader_parameter("life",f)
	for i in range(splash.size()):
		var n:=splash[i]
		var t:float=player.state_time
		n.visible=wet and t<0.55
		if n.visible:
			var a:=float(i)*TAU/float(splash.size())
			n.position=Vector3(player.swim_start.x+cos(a)*t*1.75,maxf(0.04,3.2*t-5.8*t*t),player.swim_start.z+sin(a)*t*1.75)
func make_hud()->void:
	var layer:=CanvasLayer.new();add_child(layer)
	var label:=Label.new();label.position=Vector2(26,22);label.text="RIVER LAB   /   PAINTED WATER"
	var settings:=LabelSettings.new();settings.font_size=18;settings.font_color=Color("#f8f4db");settings.outline_size=5;settings.outline_color=Color("#2c4c3b")
	label.label_settings=settings;layer.add_child(label)
	status_label=Label.new();status_label.position=Vector2(26,50)
	var small:=LabelSettings.new();small.font_size=13;small.font_color=Color("#f7f7e6");small.outline_size=5;small.outline_color=Color("#2c4c3b");status_label.label_settings=small;layer.add_child(status_label)
	var footer:=Label.new();footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT);footer.position=Vector2(26,675);footer.text="M  manual   /   WASD  move   /   J or LMB  attack   /   SPACE  jump   /   R  replay"
	footer.label_settings=small;layer.add_child(footer)
func change_phase(next:String)->void:
	phase=next;phase_time=0.0;phase_log.append(next);print("DEMO_PHASE ",next," t=",total_time)
func create_player_actor()->Actor:
	return Actor.new()
func _ready()->void:
	rng.seed=729161
	var args:=OS.get_cmdline_user_args()
	automated="--verify" in args or "--capture" in args
	if "--capture" in args:
		var idx:=args.find("--capture")
		if idx+1>=args.size() or DisplayServer.get_name()=="headless":get_tree().quit(2);return
		capture_path=args[idx+1]
	auto_mode=not "--manual" in args
	if "--reverse" in args:travel_sign=-1.0;start_z=-2.0
	var f:=FileAccess.open("res://assets/catalog.json",FileAccess.READ)
	if f==null:push_error("Missing locked lowpoly assets; execute acquire_assets.py");get_tree().quit(2);return
	catalog=JSON.parse_string(f.get_as_text())
	var allowed:Array[String]=["tree_pine_a","tree_pine_b","tree_oak","bush","rock_a","rock_b","hero"]
	if catalog.size()!=allowed.size():push_error("Asset whitelist size mismatch");get_tree().quit(2);return
	for role:String in allowed:
		var path:String=str(catalog.get(role,""))
		if not (path.begins_with("res://assets/kenney/") or (role=="hero" and path=="res://assets/Knight_River.glb")):
			push_error("Asset style admission failed "+role);get_tree().quit(2);return
		var scene:=load(path) as PackedScene
		if scene==null:push_error("Model missing "+role);get_tree().quit(2);return
		prefabs[role]=scene
	light_scene();build_ground();build_distant();build_river();scatter();make_details();make_fx()
	player=create_player_actor();player.name="Hero";add_child(player)
	if not player.setup(self,prefabs["hero"],Vector3(-8.8*travel_sign,surface_y(-8.8*travel_sign,start_z)+1.05,start_z)):
		push_error("Rig setup failed");get_tree().quit(2);return
	camera=Camera3D.new();camera.name="DemoCamera";camera.fov=47.0;camera.near=0.12;camera.far=165;add_child(camera);camera.current=true
	get_viewport().msaa_3d=Viewport.MSAA_2X
	make_hud()
	visual_ready=true
	print("RIVER_SCENE_READY props=",prop_count," rejected=",rejected," contact_max=",contact_max)
func _unhandled_input(event:InputEvent)->void:
	if automated:return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode==KEY_M:auto_mode=not auto_mode
		if event.physical_keycode==KEY_R:get_tree().reload_current_scene()
func update_camera(delta:float)->void:
	var p:Vector3=player.position
	var wet:bool=player.state=="swim"
	var focus:=p+Vector3(0.55,0.35,0.0)
	var offset:=Vector3(-4.8,3.25,6.9)
	if phase=="intro":offset=Vector3(-4.5,3.5,6.7)
	if player.state.begins_with("attack"):offset=Vector3(-3.9,2.65,5.6)
	if wet:offset=Vector3(-2.9,1.9,4.1);focus=p+Vector3(0,0.18,-0.15)
	if player.state=="shore_exit":offset=Vector3(-2.9,1.95,4.1);focus=p+Vector3(0,0.24,0)
	if player.state=="wade":offset=Vector3(-3.8,2.65,5.2);focus=p+Vector3(0,0.3,0)
	var wanted:=p+offset
	wanted.y=maxf(wanted.y,surface_y(wanted.x,wanted.z)+1.1)
	var ray:=PhysicsRayQueryParameters3D.create(focus,wanted,3,[player.get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():wanted=hit["position"]+Vector3(hit["normal"])*0.25
	if total_time<0.05:camera.position=wanted
	else:camera.position=camera.position.lerp(wanted,minf(1.0,delta*6.0))
	camera.look_at(focus)
func request_capture(name:String)->void:
	if capture_path=="" or capture_requested.has(name):return
	capture_requested[name]=true
	call_deferred("capture_frame",name)
func capture_frame(name:String)->void:
	await RenderingServer.frame_post_draw
	var path:=capture_path+"/"+name+".png"
	var error:=get_viewport().get_texture().get_image().save_png(path)
	if error!=OK:push_error("Capture failed "+name);get_tree().quit(3);return
	capture_count+=1;print("RIVER_CAPTURE ",name," state=",player.state," clip=",player.active_clip," pos=",player.position)
func _physics_process(delta:float)->void:
	if not visual_ready:return
	total_time+=delta;phase_time+=delta
	if finish_pending:return
	var axis:=Vector2.ZERO;var attack:bool=false;var jump:bool=false
	if auto_mode:
		match phase:
			"intro":
				if phase_time>0.38:request_capture("01-clearing")
				if phase_time>0.8 and player.is_on_floor():change_phase("attack_a");attack=true
			"attack_a":
				if player.state=="attack_a":
					if player.state_time>player.attack_durations[0]*0.20:request_capture("02a-attack-a-windup")
					if player.state_time>player.attack_durations[0]*0.42:request_capture("02-attack-a")
					if player.state_time>player.attack_durations[0]*0.65:request_capture("02b-attack-a-impact")
					if player.state_time>player.attack_durations[0]*0.85:request_capture("02c-attack-a-recovery")
				if player.attack_count==1 and player.state=="land":change_phase("attack_b");attack=true
			"attack_b":
				if player.state=="attack_b":
					if player.state_time>player.attack_durations[1]*0.20:request_capture("03a-attack-b-windup")
					if player.state_time>player.attack_durations[1]*0.42:request_capture("03-attack-b")
					if player.state_time>player.attack_durations[1]*0.65:request_capture("03b-attack-b-impact")
					if player.state_time>player.attack_durations[1]*0.85:request_capture("03c-attack-b-recovery")
				if player.attack_count==2 and player.state=="land":change_phase("run")
			"run":
				axis=Vector2(travel_sign,0)
				if travel_sign*(player.position.x-river_x(player.position.z))>-5.85:change_phase("jump");jump=true
			"jump":
				axis=Vector2(travel_sign,0)
				if player.state=="jump" and player.state_time>0.35:request_capture("04-jump")
				if player.state=="swim":change_phase("swim")
			"swim":
				axis=Vector2(0,-1)
				if phase_time>0.18:request_capture("05-splash")
				if phase_time>1.0:request_capture("06-swim")
				if phase_time>2.1:request_capture("07-swim-stroke")
				if phase_time>3.1:change_phase("exit")
			"exit":
				axis=Vector2(travel_sign,0)
				if player.state=="shore_exit":
					if player.state_time>0.025:request_capture("07a-shore-exit-start")
					if player.state_time>0.10:request_capture("07aa-shore-exit-upright")
				if player.state=="wade" and player.state_time>0.08:request_capture("07b-wade-exit")
				if player.exited_water and player.is_on_floor() and surface_y(player.position.x,player.position.z)>0.55 and absf(player.position.x-river_x(player.position.z))>6.45:
					change_phase("done");axis=Vector2.ZERO
			"done":
				if phase_time>0.45:request_capture("08-bank-exit")
				if phase_time>0.95:
					if automated:finish_demo()
					else:
						get_tree().reload_current_scene()
						return
	else:
		axis=Input.get_vector("move_left","move_right","move_forward","move_back")
		attack=Input.is_action_just_pressed("attack");jump=Input.is_action_just_pressed("jump")
	player.advance(delta,axis,attack,jump)
	update_camera(delta);update_fx()
	status_label.text=("AUTO  /  " if auto_mode else "MANUAL  /  ")+player.state.to_upper()+"  •  "+player.active_clip
	if automated and total_time>24.0:
		push_error("Demo stage timeout "+phase+" pos="+str(player.position));get_tree().quit(4)
func finish_demo()->void:
	if capture_path!="" and capture_count<capture_requested.size():return
	finish_pending=true
	var overlaps:int=0
	for i in range(occupied.size()):
		for j in range(i):
			var a:Vector3=occupied[i];var b:Vector3=occupied[j]
			if Vector2(a.x,a.y).distance_to(Vector2(b.x,b.y))<a.z+b.z+0.15:overlaps+=1
	depth_report=sample_depth_geometry()
	var motion:Dictionary=player.audit.report()
	var checks:Dictionary={
		"rig":player.skeleton.get_bone_count()>10 and player.anim.has_animation("River_Swim_Authored"),
		"attack_twice":player.attack_count==2,
		"attack_stationary":player.attack_drift<0.06,
		"jump":player.jump_peak>0.55,
		"real_water_contact":player.water_contact,
		"swim_distance":player.swim_distance>3.0,
		"swim_bone_motion":player.swim_bone_motion>0.02,
		"exit":player.exited_water and player.state=="land" and surface_y(player.position.x,player.position.z)>0.55 and absf(player.position.x-river_x(player.position.z))>6.4,
		"placement":prop_count>=35 and contact_max<0.12 and overlaps==0,
		"style":catalog.size()==7,
		"capture":capture_path=="" or capture_count==17,
		"depth_geometry":bool(depth_report["pass"]),
		"wade_transition":player.wade_seen and player.swim_entries==1 and player.swim_exits==1 and player.max_wade_pitch<0.12,
		"dry_swim_frames":player.max_dry_swim_frames==0,
		"motion_geometry":player.audit.sword.size()>=12 and player.audit.live_frames>15,
		"swim_pose_geometry":player.swim_audit.live_samples>60 and player.swim_audit.live_bad==0,
		"shore_envelope":player.shore_hazard_frames==0 and player.shore_dry_geometry_frames==0,
		"shore_transition":player.shore_exit_count==1
	}
	var ok:bool=true
	for name:String in checks:ok=ok and bool(checks[name])
	if "--force-red" in OS.get_cmdline_user_args():checks["deliberate_failure"]=false;ok=false
	var report:Dictionary={"checks":checks,"phases":phase_log,"props":prop_count,"rejected":rejected,"contact_max":contact_max,"overlaps":overlaps,"attack_drift":player.attack_drift,"jump_peak":player.jump_peak,"swim_distance":player.swim_distance,"swim_bone_motion":player.swim_bone_motion,"captures":capture_count,"elapsed_simulation_s":total_time,"swim_source":"original same-rig authored keyframes"}
	report["shore_trace_samples"]=player.shore_trace.size()
	report["swim_pose_samples"]=player.swim_audit.live_samples
	report["swim_pose_penetration_frames"]=player.swim_audit.live_bad
	report["swim_pose_min_clearance_m"]=player.swim_audit.live_min
	report["shore_hazard_frames"]=player.shore_hazard_frames
	report["shore_dry_geometry_frames"]=player.shore_dry_geometry_frames
	report["shore_exit_count"]=player.shore_exit_count
	report["shore_exit_reason"]=player.exit_reason
	report["shore_exit_max_dry_fraction"]=player.max_exit_dry_fraction
	report["shore_max_dry_swim_frames"]=player.max_dry_swim_frames
	report["swim_entries"]=player.swim_entries;report["swim_exits"]=player.swim_exits
	report["max_wade_pitch_rad"]=player.max_wade_pitch
	report["motion_proxy_admitted"]=motion["proxy_admitted"]
	report["live_proxy_severe_frames"]=motion["live_severe_frames"]
	report["selected_clips"]=motion["selected"]
	report["depth_minimum_m"]=depth_report["minimum_center_depth"]
	report["depth_geometry_error_m"]=depth_report["max_geometry_error_m"]
	report["depth_sample_count"]=depth_report["sample_count"]
	report["reverse"]=travel_sign<0
	print("RIVER_RESULT ",JSON.stringify(report)," PASS=",ok)
	var args:=OS.get_cmdline_user_args();var idx:=args.find("--report")
	if idx>=0 and idx+1<args.size():
		var f:=FileAccess.open(args[idx+1],FileAccess.WRITE)
		if f!=null:f.store_string(JSON.stringify(report,"  "))
		var stem:String=args[idx+1].get_basename()
		for item:Array in [["-depth.json",depth_report],["-shore.json",player.shore_trace],["-motion.json",motion],["-swim-pose.json",player.swim_audit.report()]]:
			var details:=FileAccess.open(stem+str(item[0]),FileAccess.WRITE)
			if details!=null:details.store_string(JSON.stringify(item[1],"  "))
	get_tree().quit(0 if ok else 1)
