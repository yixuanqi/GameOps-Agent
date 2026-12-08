extends "res://scripts/river_life.gd"
# Same fish meshes and anchored rocks; add depth-constrained flee and regroup,
# denser hand-painted wakes and pooled spray (no per-frame allocations of nodes).
var hero:Node3D
var flee_events:int=0
var regroup_events:int=0
var flee_frames:int=0
var reeds_count:int=0
var max_avoidance:float=0.0
func setup(scene:Node3D,packed:PackedScene)->void:
	super.setup(scene,packed)
	hero=scene.get("player") as Node3D
	var sign:float=scene.get("travel_sign")
	var start:float=scene.get("start_z")
	for i in range(fish.size()):
		var record:Dictionary=fish[i]
		record["avoid"]=Vector2.ZERO;record["fleeing"]=false;record["scattered"]=false
		# Each replay crosses a real school on the destination side.
		if i>=6:
			record["side"]=sign;record["z0"]=start-7.0+float(i-6)*.48;record["lane"]=3.60+float(i%3)*.14
		else:
			record["side"]=-sign;record["z0"]=start+2.0+float(i)*.53
	for origin:Vector3 in rock_positions:
		for i in range(6):
			var d:=mesh_node(self,drop_mesh,white,origin,Vector3.ONE)
			spray.append({"node":d,"origin":origin+Vector3(0,0,.13),"phase":float(i)/6.0+origin.z*.13,"angle":float(i)*TAU/6.0+.25,"scale":.95+.25*float(i%3)})
		var plane:=PlaneMesh.new();plane.size=Vector2(1.46,2.80)
		var fm:=ShaderMaterial.new();fm.shader=foam_shader;fm.render_priority=2
		var fo:=mesh_node(self,plane,fm,origin+Vector3(0,.048,-.90),Vector3.ONE)
		foam.append({"node":fo,"rock":true,"origin":origin,"phase":origin.z*.13})
	make_reeds()
func make_reeds()->void:
	var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var green:Color=Color("#71944f");var gold:Color=Color("#9cb36a")
	for i in range(22):
		var z:float=-21.0+float(i)*2.0
		if z> -10.0 and z<6.0:continue
		var side:float=-1.0 if i%2==0 else 1.0
		var x:=Water.center(z)+side*6.1
		var y:=Water.surface(x,z)
		if y<-.25:continue
		reeds_count+=1
		for j in range(6):
			var a:=float(j)*TAU/6.0
			var base:=Vector3(x+cos(a)*.14,y+.02,z+sin(a)*.14)
			var tip:=base+Vector3(cos(a)*.26,.52+.12*sin(float(i+j)),sin(a)*.26)
			var width:=Vector3(-sin(a)*.042,0,cos(a)*.042)
			s.set_smooth_group(-1)
			for p:Vector3 in [base-width,base+width,tip]:
				s.set_color((green if j%2==0 else gold).srgb_to_linear());s.add_vertex(p)
	s.generate_normals()
	var n:=MeshInstance3D.new();n.name="RiverReeds";n.mesh=s.commit()
	var m:=StandardMaterial3D.new();m.vertex_color_use_as_albedo=true;m.cull_mode=BaseMaterial3D.CULL_DISABLED;m.roughness=1
	n.material_override=m;add_child(n)
func valid_fish_position(p:Vector3)->bool:
	for q:Vector2 in [Vector2.ZERO,Vector2(.20,0),Vector2(-.20,0),Vector2(0,.46),Vector2(0,-.46)]:
		if Water.depth(p.x+q.x,p.z+q.y)<absf(p.y)+.16:return false
	for rock:Vector3 in rock_positions:
		if Vector2(rock.x,rock.z).distance_to(Vector2(p.x,p.z))<.72:return false
	return p.y+.14<0
func update(delta:float)->void:
	clock+=delta
	var hero_wet:bool=is_instance_valid(hero) and str(hero.get("state")) in ["swim","shore_exit","wade"]
	for record:Dictionary in fish:
		var n:Node3D=record["node"];var tail:Node3D=record["tail"]
		var i:int=record["index"];var ph:float=record["phase"];var side:float=record["side"]
		var z:float=float(record["z0"])+2.05*sin(clock*.43+ph)
		var lane:float=float(record["lane"])+.12*sin(clock*.78+ph)
		var base:=Vector3(Water.center(z)+side*lane,-.20-.035*float(i%3)+.025*sin(clock*2.0+ph),z)
		var avoid:Vector2=record["avoid"];var target:=Vector2.ZERO
		var distance:float=Vector2(base.x,base.z).distance_to(Vector2(hero.position.x,hero.position.z))
		if hero_wet and distance<3.0:
			var strength:=1.0-smoothstep(.65,3.0,distance)
			var dz:=base.z-hero.position.z
			var escape_dir:float=signf(dz) if absf(dz)>.10 else (-1.0 if i%2==0 else 1.0)
			target=Vector2(.96*strength,escape_dir*1.55*strength)
			if not bool(record["fleeing"]):flee_events+=1
			record["fleeing"]=true;record["scattered"]=true;flee_frames+=1
		else:
			record["fleeing"]=false
		avoid=avoid.lerp(target,minf(1.0,delta*(4.4 if bool(record["fleeing"]) else 1.2)))
		if bool(record["scattered"]) and not bool(record["fleeing"]) and avoid.length()<.08:
			regroup_events+=1;record["scattered"]=false
		record["avoid"]=avoid
		max_avoidance=maxf(max_avoidance,avoid.length())
		z+=avoid.y
		var p:=Vector3(Water.center(z)+side*maxf(2.4,lane-avoid.x),base.y,z)
		if not valid_fish_position(p):
			# Smoothly constrain toward deeper stream center instead of leaving water.
			for k in range(1,8):
				p.x=Water.center(z)+side*maxf(1.6,lane-avoid.x-float(k)*.25)
				if valid_fish_position(p):break
		if not valid_fish_position(p):
			var prev:Vector3=record["previous"]
			if valid_fish_position(prev):p=prev
		if clock>delta+.0001:
			var old:Vector3=record["previous"];var move:=p-old
			record["travel"]=float(record["travel"])+move.length()
			if Vector2(move.x,move.z).length()>.0002:record["yaw"]=lerp_angle(float(record["yaw"]),atan2(move.x,move.z),minf(1.0,delta*5.2))
		n.position=p;n.rotation.y=float(record["yaw"])+.055*sin(clock*8.5+ph)
		tail.rotation.y=.50*sin(clock*(12.5 if bool(record["fleeing"]) else 8.5)+ph)
		record["previous"]=p;fish_sample_frames+=1
		if not valid_fish_position(p):fish_invalid_frames+=1
	for record:Dictionary in spray:
		var n:MeshInstance3D=record["node"];var origin:Vector3=record["origin"]
		var t:float=fposmod(clock*1.65+float(record["phase"]),1.0);var a:float=record["angle"]
		var y:float=.018+.47*sin(t*PI)
		n.position=origin+Vector3(cos(a)*t*.60,y,-t*.75+sin(a)*t*.23)
		n.scale=Vector3.ONE*(float(record["scale"])*(.5+.85*sin(t*PI)))
		n.visible=t<.86 and Water.depth(n.position.x,n.position.z)>.025
		if n.visible and y>.08:spray_active_frames+=1
	for record:Dictionary in foam:
		var n:MeshInstance3D=record["node"];var material:=n.material_override as ShaderMaterial
		var phase:float=fposmod(clock*.80+float(record["phase"]),1.0)
		material.set_shader_parameter("phase",phase);material.set_shader_parameter("rock_mode",1.0 if record["rock"] else 0.0)
		if record["rock"]:continue
		var z:float=fposmod(float(record["z0"])+23.0-clock*.72,46.0)-23.0
		var x:=Water.center(z)+float(record["side"])*float(record["offset"])
		if Water.depth(x,z)<.16:x=Water.center(z)+float(record["side"])*4.25
		n.position=Vector3(x,.026,z);n.rotation.y=.13*sin(z*.27)
		if Water.depth(x,z)<=.04:foam_invalid_frames+=1
		if clock>delta+.0001 and absf(z-float(record["previous_z"]))<1.0:flow_distance+=absf(z-float(record["previous_z"]))
		record["previous_z"]=z
func report()->Dictionary:
	var r:=super.report()
	r["flee_events"]=flee_events;r["regroup_events"]=regroup_events;r["flee_frames"]=flee_frames
	r["max_avoidance_m"]=max_avoidance;r["reed_clusters"]=reeds_count
	r["pass"]=bool(r["pass"]) and flee_events>0 and regroup_events>0 and max_avoidance>.12 and reeds_count>=6
	return r
