extends "res://scripts/river_pear_bend.gd"

const ShoalHero = preload("res://scripts/shoal_hero.gd")
const ShoalSound = preload("res://scripts/shoal_sound.gd")
const FORD := 29.0
const WALK := 37.0
const TROUGH := Vector2(9.45, 30.8)
var local_water: MeshInstance3D
var local_area: Area3D
var drained := false
var trough: Node3D
var stream_ends: Array[Node3D] = []
var landings: Array[Vector3] = []
var fixed_review: Camera3D
var soundtrack: Node3D
var tilt := 0.0
var motif_count := 0

func create_player_actor() -> Actor:
	return ShoalHero.new()

func place(role: String, x: float, z: float, height: float, angle: float, variation: int) -> void:
	if z >= 21.7 and absf(x+8.3) < 2.0:
		return
	super.place(role,x,z,height,angle,variation)

func has_playable_tile(x: float, z: float) -> bool:
	return super.has_playable_tile(x,z) or (z >= 24 and z < 44 and x >= -16 and x < 16)

func h(x: float, z: float) -> float:
	if z <= 24:
		return super.h(x,z)
	var bend := 1.5*sin((z-24)*.33)
	var shelf := super.h(x-bend,z)
	var rim := maxf(smoothstep(12.5,16.0,absf(x)),smoothstep(40.,44.,z))
	var ridge := 4.+13.*pow(absf(sin(x*.087+z*.056)*cos(z*.105)),1.3)+4.*cos(x*.05-z*.12)
	var boundary := lerpf(super.h(clampf(x,-24,24),24),ridge,smoothstep(24.,45.,maxf(absf(x),absf(z))))
	return lerpf(shelf,boundary,rim)

func surface_y(x: float, z: float) -> float:
	if z <= 24:
		return super.surface_y(x,z)
	var a := floorf(x)
	var b := floorf(z)
	var u := x-a
	var v := z-b
	if u+v <= 1.:
		return h(a,b)+(h(a+1,b)-h(a,b))*u+(h(a,b+1)-h(a,b))*v
	return h(a+1,b+1)+(h(a,b+1)-h(a+1,b+1))*(1-u)+(h(a+1,b)-h(a+1,b+1))*(1-v)

func shoal_level(z: float) -> float:
	return -1.58*smoothstep(24.,28.,z) if channel_repaired else 0.

func shoal_depth(p: Vector3) -> float:
	return maxf(0.,shoal_level(p.z)-surface_y(p.x,p.z))

func support_name(actor: Node3D) -> String:
	if not actor.is_on_floor():
		return "-"
	var ray := PhysicsRayQueryParameters3D.create(actor.position,actor.position-Vector3.UP*1.03,1,[actor.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return str(hit.collider.get_meta("shoal_support","-")) if not hit.is_empty() else "-"

func dry_shoal_support(actor: Node3D) -> bool:
	var support := support_name(actor)
	return support=="walk" or (support=="stone" and channel_repaired)

func water_overlaps(body: Node3D) -> bool:
	return super.water_overlaps(body) or (is_instance_valid(local_area) and local_area.overlaps_body(body))

func make_bank() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-16,16):
		for z in range(24,44):
			var a := Vector3(x,h(x,z),z)
			var b := Vector3(x+1,h(x+1,z),z)
			var c := Vector3(x,h(x,z+1),z+1)
			var d := Vector3(x+1,h(x+1,z+1),z+1)
			var color := land_color(x+.5,z+.5)
			if absf(absf(x+.5)-8.3)<1.35 or absf(z+.5-FORD)<1.25:
				color=color.lerp(Color("#c4ac80"),.66)
			triangle(st,a,b,c,color)
			triangle(st,b,d,c,color.lightened(.025))
	st.generate_normals()
	var bank := MeshInstance3D.new()
	bank.mesh=st.commit()
	bank.material_override=get_node("FacetedTerrain").material_override
	add_child(bank)
	bank.create_trimesh_collision()
	local_water=MeshInstance3D.new()
	add_child(local_water)
	local_water.material_override=get_node("HandPaintedWater").material_override
	local_water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	refresh_water()
	local_area=Area3D.new()
	local_area.collision_layer=0
	local_area.collision_mask=1
	add_child(local_area)
	var shape := BoxShape3D.new()
	shape.size=Vector3(17,4,20)
	var detector := CollisionShape3D.new()
	detector.shape=shape
	detector.position=Vector3(0,-1,34)
	local_area.add_child(detector)

func refresh_water() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(24,44):
		for x in range(-9,9):
			for p: Vector2 in [Vector2(x,z),Vector2(x+1,z),Vector2(x,z+1),Vector2(x+1,z),Vector2(x+1,z+1),Vector2(x,z+1)]:
				var level := shoal_level(p.y)
				st.set_normal(Vector3.UP)
				st.set_uv2(Vector2(level-h(p.x,p.y),0))
				st.add_vertex(Vector3(p.x,level,p.y))
	local_water.mesh=st.commit()
	drained=channel_repaired

func stone_y(x: float) -> float:
	return clampf(.72-(7.4-absf(x))*.47,-1.32,.72)

func make_crossings() -> void:
	for i in range(20):
		var x := -7.6+i*.8
		var a := stone_y(x-.4)
		var b := stone_y(x+.4)
		var angle := atan2(b-a,.8)
		var size := Vector3(Vector2(.8,b-a).length()+.015,.25,1.55)
		var center := Vector3(x,(a+b)*.5-.125/cos(angle),FORD)
		var body := solid_box(size,center)
		body.rotation.z=angle
		body.set_meta("shoal_support","stone")
		var stone := box(self,size-Vector3(.018,0,.04),center,"#e6d8ac" if i%3 else "#d8d1ad")
		stone.rotation.z=angle
	for i in range(36):
		var x := -7.875+.45*i
		box(self,Vector3(.44,.16,1.65),Vector3(x,.76,WALK),"#a98159" if i%4 else "#c39b70")
	var deck := solid_box(Vector3(16.2,.16,1.65),Vector3(0,.76,WALK))
	deck.set_meta("shoal_support","walk")
	for side: int in [-1,1]:
		var pitch := -side*atan2(.58,2.2)
		var ramp_size := Vector3(Vector2(2.2,.58).length(),.14,1.65)
		var ramp_center := Vector3(side*9.17,.48,WALK)
		var ramp := solid_box(ramp_size,ramp_center)
		ramp.rotation.z=pitch
		ramp.set_meta("shoal_support","walk")
		box(self,ramp_size,ramp_center,"#ad8964").rotation.z=pitch
	for sign_z: float in [-1.,1.]:
		box(self,Vector3(15.7,.09,.1),Vector3(0,1.39,WALK+sign_z*.87),"#8c694a")
		for x in [-7,-4,-1,2,5,7]:
			var bottom := surface_y(x,WALK)
			box(self,Vector3(.17,1.45-bottom,.17),Vector3(x,(1.45+bottom)*.5,WALK+sign_z*.87),"#896949")

func make_rock() -> void:
	# Two joined irregular stone rings, open through their full thickness.
	for side: int in [-1,1]:
		var cx := 3.0+1.55*side
		for i in range(11):
			var t := TAU*i/11
			var part := oval(self,Vector3(cx+1.68*cos(t),2.50+2.59*sin(t),34.1+.18*sin(t*3+side)),Vector3(1.52,1.72,1.78),"#d9d7bd" if i%3 else "#bfbfa9")
			part.rotation.z=t
			part.create_convex_collision()
		oval(self,Vector3(cx,-1.5,34.1),Vector3(3.4,3.4,1.95),"#aaa894")
	for side: int in [-1,1]:
		for i in range(4):
			var x := side*(5.2+.6*i)
			var z := FORD+1.22+.13*i
			oval(self,ground(Vector2(x,z))+Vector3.UP*.07,Vector3(.62,.33,.48),"#d5c9a6")

func water_spout(pos: Vector3, size: Vector3) -> MeshInstance3D:
	return oval(self,pos,size,"#77c2bb")

func make_trough() -> void:
	var base := ground(TROUGH)
	oval(self,base+Vector3.UP*.12,Vector3(.85,.38,.62),"#817b67")
	trough=Node3D.new()
	add_child(trough)
	trough.position=base+Vector3.UP*.23
	trough.rotation.y=-PI*.5
	box(trough,Vector3(3.25,.12,.56),Vector3.ZERO,"#98704c")
	for z: float in [-.29,.29]:
		box(trough,Vector3(3.25,.18,.085),Vector3(0,.08,z),"#b18656")
	box(trough,Vector3(3.0,.025,.23),Vector3(0,.079,0),"#74b9b0")
	for side: int in [-1,1]:
		var p := ground(TROUGH+Vector2(-.95,side*2.72))
		if side<0:
			oval(self,p+Vector3.UP*.07,Vector3(1.16,.25,1.08),"#a7a58f")
			oval(self,p+Vector3.UP*.185,Vector3(.76,.055,.69),"#5b9698")
		else:
			var tube := TorusMesh.new()
			tube.inner_radius=.34
			tube.outer_radius=.52
			var log_end := MeshInstance3D.new()
			log_end.mesh=tube
			log_end.material_override=mat(Color("#886344"))
			add_child(log_end)
			log_end.position=p+Vector3.UP*.18
			oval(self,p+Vector3.UP*.12,Vector3(.65,.09,.65),"#504a3c")
		landings.append(p+Vector3.UP*(.20 if side<0 else .16))
		var jet := Node3D.new()
		add_child(jet)
		for i in range(7):
			water_spout(Vector3.ZERO,Vector3.ONE).reparent(jet)
		jet.hide()
		stream_ends.append(jet)

func show_outlet(index: int, side: int, active: bool) -> void:
	var jet := stream_ends[index]
	jet.visible=active
	if not active: return
	var lip := trough.to_global(Vector3(side*1.60,.09,0))
	var mouth := landings[index]
	var previous := lip
	for i in range(6):
		var t := (i+1)/6.0
		var next := lip.lerp(mouth,t)+Vector3.UP*(.16*sin(PI*t))
		var bead := jet.get_child(i) as MeshInstance3D
		var length := previous.distance_to(next)
		bead.position=(previous+next)*.5
		bead.quaternion=Quaternion(Vector3.UP,previous.direction_to(next))
		bead.scale=Vector3(.105,length+.065,.105)
		previous=next
	var impact := jet.get_child(6) as MeshInstance3D
	impact.position=mouth
	var spread := .25+.09*sin(local_time*12.)
	impact.scale=Vector3(spread,.075,spread)

func _unhandled_input(event: InputEvent) -> void:
	if test_trace and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F8:
		if is_instance_valid(fixed_review):
			orbit_camera.camera.make_current()
			fixed_review.queue_free()
			fixed_review=null
		else:
			fixed_review=Camera3D.new()
			add_child(fixed_review)
			var center := ground(TROUGH)
			fixed_review.position=center+Vector3(-5.6,3.9,0)
			fixed_review.look_at(center+Vector3.UP*.25)
			fixed_review.fov=55
			fixed_review.make_current()
		print("SHOAL_FIXED_CAMERA ",is_instance_valid(fixed_review))
		return
	super._unhandled_input(event)

func _ready() -> void:
	super._ready()
	if not scene_ok: return
	make_bank()
	make_crossings()
	make_rock()
	make_trough()
	soundtrack=ShoalSound.new()
	add_child(soundtrack)
	soundtrack.position=ground(TROUGH)
	print("SHOAL_READY")

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not is_instance_valid(trough): return
	if drained!=channel_repaired: refresh_water()
	var p := Vector2(hero.position.x,hero.position.z)
	var offset := p-TROUGH
	var end := 0
	if hero.is_on_floor() and absf(offset.x)<.78 and absf(offset.y)>.54 and absf(offset.y)<1.65:
		end=1 if offset.y>0 else -1
	tilt=move_toward(tilt,-end*.14,delta*.65)
	trough.basis=Basis(Vector3.UP,-PI*.5)*Basis(Vector3.BACK,tilt)
	show_outlet(0,-1,tilt>.055)
	show_outlet(1,1,tilt<-.055)
	var upstream := smoothstep(22.,28.,p.y)
	sound_players[0].volume_db=mix_db-50*upstream if music_enabled and mix_db> -48 else -80
	if motif_count==0 and p.y>24.7:
		motif_count+=1
		if music_enabled and audio_enabled: soundtrack.motif.play()
	soundtrack.mix(music_enabled,mix_db,offset.length(),end,audio_enabled)
	if test_trace and Engine.get_physics_frames()%10==0:
		print("SHOAL ",hero.position.x," ",hero.position.z," ",hero.state," ",support_name(hero)," ",end," ",tilt," ",motif_count," ",channel_repaired," ",mill_running," ",music_enabled)
