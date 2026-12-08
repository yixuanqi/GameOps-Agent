extends Node3D
# Original faceted fish geometry + actual submerged movement + pooled painted rapids.
const Water=preload("res://scripts/river_water_profile.gd")
var world:Node3D
var fish:Array[Dictionary]=[]
var spray:Array[Dictionary]=[]
var foam:Array[Dictionary]=[]
var rock_positions:Array[Vector3]=[]
var rock_contacts:float=0.0
var fish_invalid_frames:int=0
var fish_sample_frames:int=0
var spray_active_frames:int=0
var foam_invalid_frames:int=0
var flow_distance:float=0.0
var clock:float=0.0
var fish_materials:Array[StandardMaterial3D]=[]
var white:StandardMaterial3D
var drop_mesh:SphereMesh
var foam_shader:Shader
func color_material(c:Color)->StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.albedo_color=c;m.roughness=.82;m.metallic=0.0;m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m
func mesh_node(parent:Node3D,mesh:Mesh,material:Material,where:Vector3,sz:Vector3)->MeshInstance3D:
	var n:=MeshInstance3D.new();n.mesh=mesh;n.material_override=material
	parent.add_child(n);n.position=where;n.scale=sz;n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n
func fin_mesh(points:Array[Vector3])->ArrayMesh:
	var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p:Vector3 in points:s.add_vertex(p)
	s.generate_normals()
	return s.commit()
func make_fish(i:int,side:float,z0:float,angle:float)->void:
	var n:=Node3D.new();n.name="Fish_%02d"%i;add_child(n)
	var body:=SphereMesh.new();body.radius=.12;body.height=.24;body.radial_segments=8;body.rings=4
	var m:=fish_materials[i%fish_materials.size()]
	mesh_node(n,body,m,Vector3.ZERO,Vector3(.73,.86,2.12))
	mesh_node(n,body,fish_materials[2],Vector3(0,-.055,.015),Vector3(.52,.40,1.80))
	var tail:=Node3D.new();n.add_child(tail);tail.position=Vector3(0,0,-.20)
	var fin:=fin_mesh([Vector3(0,0,.025),Vector3(0,.115,-.20),Vector3(0,0,-.135),Vector3(0,0,.025),Vector3(0,0,-.135),Vector3(0,-.115,-.20)])
	mesh_node(tail,fin,m,Vector3.ZERO,Vector3.ONE)
	var dorsal:=fin_mesh([Vector3(0,.045,.07),Vector3(0,.16,-.05),Vector3(0,.065,-.13)])
	mesh_node(n,dorsal,m,Vector3.ZERO,Vector3.ONE)
	for sign:float in [-1.0,1.0]:
		var pectoral:=fin_mesh([Vector3(sign*.045,-.025,.07),Vector3(sign*.14,-.035,-.06),Vector3(sign*.045,-.045,-.09)])
		mesh_node(n,pectoral,m,Vector3.ZERO,Vector3.ONE)
		var eye:=SphereMesh.new();eye.radius=.020;eye.height=.040;eye.radial_segments=6;eye.rings=3
		mesh_node(n,eye,fish_materials[3],Vector3(sign*.062,.026,.16),Vector3.ONE)
	n.scale=Vector3.ONE*(.86+float(i%3)*.13)
	fish.append({"node":n,"tail":tail,"side":side,"z0":z0,"phase":angle,"lane":4.02+float(i%3)*.12,"previous":Vector3.ZERO,"travel":0.0,"yaw":0.0,"index":i})
func make_rock(packed:PackedScene,z:float,side:float,offset:float,height:float)->void:
	var x:=Water.center(z)+side*offset
	var n:=packed.instantiate() as Node3D
	add_child(n)
	var b:AABB=world.call("bounds",n)
	if b.size.y<0.001:
		n.queue_free();return
	n.scale=Vector3.ONE*height/b.size.y;n.rotation.y=z*.17
	b=world.call("bounds",n)
	var y:=Water.surface(x,z)
	n.position+=Vector3(x-b.get_center().x,y-b.position.y-.06,z-b.get_center().z)
	b=world.call("bounds",n)
	rock_contacts=maxf(rock_contacts,absf(b.position.y-y))
	world.call("recolor",n,"rock_a",b,int(absf(z)))
	var col:=StaticBody3D.new();col.collision_layer=2;col.collision_mask=0;add_child(col);col.position=Vector3(x,y+height*.42,z)
	var c:=CollisionShape3D.new();var shape:=CylinderShape3D.new();shape.radius=maxf(.12,minf(b.size.x,b.size.z)*.32);shape.height=height*.84;c.shape=shape;col.add_child(c)
	rock_positions.append(Vector3(x,0,z))
	# Foam wraps around an actual obstacle, short streaks move with the current.
	var plane:=PlaneMesh.new();plane.size=Vector2(1.70,2.25)
	var fm:=ShaderMaterial.new();fm.shader=foam_shader;fm.render_priority=2
	var fo:=mesh_node(self,plane,fm,Vector3(x,.035,z-.30),Vector3.ONE)
	foam.append({"node":fo,"rock":true,"origin":Vector3(x,0,z),"offset":offset,"side":side,"phase":float(rock_positions.size())*.19})
	for i in range(9):
		var d:=mesh_node(self,drop_mesh,white,Vector3(x,.03,z),Vector3.ONE)
		spray.append({"node":d,"origin":Vector3(x,0,z+.13),"phase":float(i)/9.0+z*.11,"angle":float(i)*TAU/9.0,"scale":.65+.35*float(i%3)})
func setup(scene:Node3D,packed:PackedScene)->void:
	world=scene
	fish_materials=[color_material(Color("#e9a05c")),color_material(Color("#d9c5a1")),color_material(Color("#f7e5b9")),color_material(Color("#213b42")),color_material(Color("#7faaa2"))]
	white=color_material(Color("#d9f4e4"));white.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mesh=SphereMesh.new();drop_mesh.radius=.045;drop_mesh.height=.090;drop_mesh.radial_segments=6;drop_mesh.rings=3
	foam_shader=Shader.new()
	foam_shader.code="""shader_type spatial;
	render_mode unshaded,blend_mix,depth_draw_never,cull_disabled;
	uniform float phase=0.0;
	uniform float rock_mode=0.0;
	varying vec2 uv;
	void vertex(){uv=UV;}
	void fragment(){
		vec2 p=(uv-vec2(.5))*2.0;
		float radius=length(vec2(p.x,p.y*.78));
		float arc=1.0-smoothstep(.022,.085,abs(radius-.60-.06*sin(atan(p.y,p.x)*5.0+phase*5.0)));
		float broken=smoothstep(-.50,.4,sin(atan(p.y,p.x)*3.0+phase*5.0));
		float trail=(1.0-smoothstep(.035,.12,abs(p.x+.12*sin(p.y*8.0+phase*4.0))))*(1.0-smoothstep(.18,1.0,abs(p.y)));
		float brush=max(arc*broken*.68,trail*.37);
		brush*=1.0-smoothstep(.65,1.0,radius);
		ALBEDO=vec3(.81,.96,.87);ALPHA=brush*mix(.46,.87,rock_mode);
	}"""
	# Two schools visible through shallower water and a smaller group on the opposite bank.
	for i in range(10):
		var side:float=-1.0 if i<6 else 1.0
		var k:int=i if i<6 else i-6
		var z0:float=3.5+float(k)*.56 if i<6 else -5.0+float(k)*.65
		make_fish(i,side,z0,float(k)*.24+(0.4 if i<6 else 1.2))
	# Avoid the tested crossing and wading corridor (-10..5) and combat clearings.
	make_rock(packed,8.4,-1,4.86,1.18)
	make_rock(packed,10.8,1,4.95,1.35)
	make_rock(packed,-13.8,1,4.83,1.28)
	make_rock(packed,-16.2,-1,4.96,1.16)
	make_rock(packed,16.0,-1,4.82,1.29)
	for i in range(18):
		var side:float=-1.0 if i%2==0 else 1.0
		var plane:=PlaneMesh.new();plane.size=Vector2(.56,1.12)
		var fm:=ShaderMaterial.new();fm.shader=foam_shader;fm.render_priority=1
		var n:=mesh_node(self,plane,fm,Vector3.ZERO,Vector3.ONE)
		foam.append({"node":n,"rock":false,"side":side,"offset":4.67+.13*float(i%3),"phase":float(i)*.217,"z0":-21.0+float(i)*2.43,"previous_z":0.0})
	print("RIVER_LIFE_READY fish=",fish.size()," rock_obstacles=",rock_positions.size()," droplets=",spray.size()," foam=",foam.size())
func update(delta:float)->void:
	clock+=delta
	for record:Dictionary in fish:
		var n:Node3D=record["node"];var tail:Node3D=record["tail"]
		var i:int=record["index"];var ph:float=record["phase"];var side:float=record["side"]
		var z:float=record["z0"]+2.3*sin(clock*.43+ph)
		var lane:float=record["lane"]+.16*sin(clock*.78+ph)
		var x:=Water.center(z)+side*lane
		var y:float=-.20-.035*float(i%3)+.025*sin(clock*2.0+ph)
		var p:=Vector3(x,y,z)
		if clock>delta+.0001:
			var old:Vector3=record["previous"]
			var move:=p-old
			record["travel"]=float(record["travel"])+move.length()
			if Vector2(move.x,move.z).length()>.0002:record["yaw"]=lerp_angle(float(record["yaw"]),atan2(move.x,move.z),minf(1.0,delta*4.0))
		n.position=p;n.rotation.y=float(record["yaw"])+.055*sin(clock*8.5+ph)
		tail.rotation.y=.50*sin(clock*8.5+ph)
		record["previous"]=p
		fish_sample_frames+=1
		var valid:bool=true
		for q:Vector2 in [Vector2.ZERO,Vector2(.20,0),Vector2(-.20,0),Vector2(0,.46),Vector2(0,-.46)]:
			if Water.depth(p.x+q.x,p.z+q.y)<absf(y)+.16:valid=false
		if y+.14>=0.0 or not valid:fish_invalid_frames+=1
	for record:Dictionary in spray:
		var n:MeshInstance3D=record["node"];var origin:Vector3=record["origin"]
		var t:float=fposmod(clock*1.45+float(record["phase"]),1.0)
		var a:float=record["angle"]
		var y:float=.018+.31*sin(t*PI)
		n.position=origin+Vector3(cos(a)*t*.46,y,-t*.50+sin(a)*t*.16)
		n.scale=Vector3.ONE*(float(record["scale"])*(.45+.65*sin(t*PI)))
		n.visible=t<.84
		if n.visible and y>.08:spray_active_frames+=1
	for record:Dictionary in foam:
		var n:MeshInstance3D=record["node"]
		var material:=n.material_override as ShaderMaterial
		var phase:float=fposmod(clock*.62+float(record["phase"]),1.0)
		material.set_shader_parameter("phase",phase)
		material.set_shader_parameter("rock_mode",1.0 if record["rock"] else 0.0)
		if record["rock"]:continue
		var z:float=fposmod(float(record["z0"])+23.0-clock*.52,46.0)-23.0
		var x:=Water.center(z)+float(record["side"])*float(record["offset"])
		if Water.depth(x,z)<.16:x=Water.center(z)+float(record["side"])*4.25
		n.position=Vector3(x,.026,z);n.rotation.y=.13*sin(z*.27)
		if Water.depth(x,z)<=.04:foam_invalid_frames+=1
		if clock>delta+.0001 and absf(z-float(record["previous_z"]))<1.0:flow_distance+=absf(z-float(record["previous_z"]))
		record["previous_z"]=z
func focus_point()->Vector3:
	var center:=Vector3.ZERO
	for i in range(6):center+=(fish[i]["node"] as Node3D).position
	return center/6.0
func report()->Dictionary:
	var distances:Array[float]=[]
	for record:Dictionary in fish:distances.append(float(record["travel"]))
	var min_travel:float=999.0
	for d:float in distances:min_travel=minf(min_travel,d)
	return {"fish_count":fish.size(),"fish_travel_m":distances,"min_fish_travel_m":min_travel,"fish_sample_frames":fish_sample_frames,"fish_invalid_frames":fish_invalid_frames,"river_rocks":rock_positions.size(),"rock_contact_max_m":rock_contacts,"spray_pool":spray.size(),"spray_active_frames":spray_active_frames,"foam_count":foam.size(),"foam_flow_m":flow_distance,"foam_invalid_frames":foam_invalid_frames,"pass":fish.size()==10 and min_travel>2.0 and fish_invalid_frames==0 and rock_positions.size()==5 and rock_contacts<.12 and spray_active_frames>100 and flow_distance>10.0 and foam_invalid_frames==0}
