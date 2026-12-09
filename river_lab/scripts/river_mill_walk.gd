extends "res://scripts/river_playable.gd"
## Independent walking slice. Existing playable scene, combat fixtures, terrain, and water are preserved.
const MillHero=preload("res://scripts/mill_walk_hero.gd")
const BRIDGE_Z:float=12.0
const BRIDGE_BOARD_COUNT:=40
const BRIDGE_BOARD_PITCH:=.35
const BRIDGE_LENGTH:=BRIDGE_BOARD_COUNT*BRIDGE_BOARD_PITCH
const WET_Z:float=5.3
const MILL:=Vector2(8.35,2.35)
const HANDLE:=Vector2(8.0,5.25)
const DECK:=0.80
const CHANNEL := Vector2(-9.0, 9.0)
var channel_repaired := false
var channel_bed: Array[MeshInstance3D] = []
var pond_resident: Node3D
var resident_clips: AnimationPlayer
var departure_logged := false
var ready_frame := 0
var input_ready_logged := false
var pool: MeshInstance3D
var channel_plank: MeshInstance3D
var music_enabled := true
var audio_enabled := DisplayServer.get_name() != "headless"
var startup_time := 0.0
var flow_sound: AudioStreamPlayer3D
var mill_sound: AudioStreamPlayer3D
var volume_label: Label
var mix_db := -6.0
var sound_players: Array[Node] = []
var wheel:Node3D
var lit_windows:Array[MeshInstance3D]=[]
var lever:Node3D
var neighbor: Node3D
var neighbor_clips: AnimationPlayer
var flour_sack: Node3D
var review_camera_locked := false
var review_frame_announced := false
var delivery_started := false
var delivery_complete := false
var mill_running:bool=false
var action_hint:Label
var local_time:float=0.0

func create_player_actor()->Actor:
	return MillHero.new()

func encounter_point(index:int)->Vector2:
	# Encounters remain upstream; neither crossing asks the player to fight.
	return Vector2(-10.5 if index==0 else 10.5,-14.0)

func place(role:String,x:float,z:float,height:float,angle:float,variation:int)->void:
	if absf(x)<11.0 and z>1.0 and z<14.0:
		# Leave both bank approaches and the landmark silhouette legible.
		if absf(z-BRIDGE_Z)<1.9 or absf(z-WET_Z)<1.55 or absf(absf(x)-8.8)<1.50 or Vector2(x,z).distance_to(MILL)<4.0:
			rejected+=1
			return
	super.place(role,x,z,height,angle,variation)

func land_color(x:float,z:float)->Color:
	var col:=super.land_color(x,z)
	if x > 4.8 and x < 8.3 and absf(z-WET_Z) < 1.65:
		return Color("#b58255")
	if z>WET_Z-.65 and z<BRIDGE_Z+1.7 and absf(x)>6.55:
		var shoulder:=1.0-smoothstep(.55,1.42,absf(absf(x)-8.5))
		var from_shore:=1.0-smoothstep(6.9,9.2,absf(x))
		var junction:=maxf(1.0-smoothstep(.40,1.45,absf(z-BRIDGE_Z)),1.0-smoothstep(.30,1.05,absf(z-WET_Z)))
		return col.lerp(Color("#c2a474"),maxf(shoulder*.70,from_shore*junction*.78))
	return col

func box(parent:Node3D,size:Vector3,pos:Vector3,color:String)->MeshInstance3D:
	var part:=MeshInstance3D.new()
	var mesh:=BoxMesh.new();mesh.size=size
	part.mesh=mesh
	part.material_override=mat(Color(color))
	parent.add_child(part);part.position=pos
	return part

func solid_box(size:Vector3,pos:Vector3,layer:int=1)->StaticBody3D:
	var body:=StaticBody3D.new();body.collision_layer=layer
	add_child(body);body.position=pos
	var shape:=BoxShape3D.new();shape.size=size
	var collider:=CollisionShape3D.new();collider.shape=shape
	body.add_child(collider)
	return body

func make_bridge()->void:
	var platform:=solid_box(Vector3(BRIDGE_LENGTH,.18,2.0),Vector3(0,DECK-.09,BRIDGE_Z))
	platform.name="MillBridgeDeck";platform.set_meta("mill_dry_deck",true)
	for i:int in range(BRIDGE_BOARD_COUNT):
		var centre:float=-BRIDGE_LENGTH*.5+(i+.5)*BRIDGE_BOARD_PITCH
		box(self,Vector3(BRIDGE_BOARD_PITCH,.18,2.05),Vector3(centre,DECK-.09,BRIDGE_Z),"#ac7950" if i%3 else "#c09262")
	for side:float in [-1.0,1.0]:
		var rail_z:=BRIDGE_Z+side*1.0
		solid_box(Vector3(12.9,.53,.11),Vector3(0,DECK+.25,rail_z),2)
		box(self,Vector3(13.0,.10,.10),Vector3(0,DECK+.5,rail_z),"#754e37")
		for i:int in range(7):
			var x:float=-6.4+float(i)*2.13
			box(self,Vector3(.14,.64,.14),Vector3(x,DECK+.23,rail_z),"#81553e")
		for x:float in [-4.3,4.3]:
			var foot:=surface_y(x,rail_z)
			box(self,Vector3(.31,DECK-foot,.31),Vector3(x,(DECK+foot)*.5,rail_z),"#79503b")

func make_mill()->void:
	var floor:=surface_y(MILL.x,MILL.y)
	var building:=Node3D.new();building.name="OldWatermill"
	add_child(building);building.position=Vector3(MILL.x,floor,MILL.y)
	box(building,Vector3(3.2,2.25,3.1),Vector3(0,1.1,0),"#efcb94")
	box(building,Vector3(3.35,.39,3.22),Vector3(0,.14,0),"#797b69")
	# The wall keeps its movement layer. Only exploration queries the eaves.
	solid_box(Vector3(3.2,2.25,3.1),building.position+Vector3(0,1.1,0),2 | (1<<8))
	for side:float in [-1.0,1.0]:
		var roof:=box(building,Vector3(2.19,.19,3.72),Vector3(side*.90,2.76,0),"#a85b48")
		roof.rotation.z=side*-.52
		var eave := solid_box(roof.mesh.size,roof.global_position,1<<8)
		eave.rotation = roof.rotation
		for z:float in [-1.51,1.51]:
			box(building,Vector3(.15,2.20,.16),Vector3(side*1.57,1.16,z),"#98654d")
	box(building,Vector3(.1,1.42,.67),Vector3(1.62,.74,0),"#7c553c")
	for z:float in [-.84,.72]:
		box(building,Vector3(.10,.62,.69),Vector3(-1.63,1.62,z),"#8f5e44")
		lit_windows.append(box(building,Vector3(.11,.46,.52),Vector3(-1.68,1.62,z),"#726b59"))
	for x:float in [-.95,.60]:
		box(building,Vector3(.69,.60,.13),Vector3(x,1.52,1.58),"#8f5e44")
		lit_windows.append(box(building,Vector3(.49,.42,.14),Vector3(x,1.52,1.64),"#726b59"))
	wheel=Node3D.new();wheel.name="Waterwheel"
	add_child(wheel);wheel.position=Vector3(6.25,1.23,2.40)
	for i:int in range(10):
		var spoke:=Node3D.new();wheel.add_child(spoke);spoke.rotation.x=TAU*i/10.0
		box(spoke,Vector3(.19,1.14,.13),Vector3(0,.60,0),"#83563a")
		box(spoke,Vector3(.62,.21,.38),Vector3(0,1.24,0),"#b38049" if i%2==0 else "#93613d")
	# Preserve the exposed end and seat the inner axle 40 mm inside the west wall.
	box(wheel,Vector3(.92,.32,.32),Vector3(.08,0,0),"#694833")
	lever=Node3D.new();add_child(lever);lever.position=Vector3(HANDLE.x,surface_y(HANDLE.x,HANDLE.y),HANDLE.y)
	box(lever,Vector3(.33,.8,.32),Vector3(0,.37,0),"#765339")
	box(lever,Vector3(.51,.14,.13),Vector3(0,.8,0),"#d59b53")

func _ready()->void:
	super._ready()
	if not scene_ok:return
	add_child(preload("res://scripts/river_pause.gd").new())
	make_bridge();make_mill()
	make_landings()
	make_pond()
	make_neighbor()
	setup_sound()
	orbit_camera.yaw=-PI*.50
	orbit_camera.pitch = .32
	battle_hud.hide()
	action_hint=Label.new();action_hint.position=Vector2(26,101)
	action_hint.add_theme_color_override("font_shadow_color",Color("#343a29"))
	action_hint.add_theme_constant_override("shadow_offset_x",2)
	action_hint.add_theme_constant_override("shadow_offset_y",2)
	manual_hint.get_parent().add_child(action_hint)
	ready_frame = Engine.get_physics_frames()
	mill_event("MILL_WALK_READY manual=%s spawn=%s" % [str(not auto_mode), str(hero.position)])

func open_mill_gate()->bool:
	if mill_running or hero.state!="land" or Vector2(hero.position.x,hero.position.z).distance_to(HANDLE)>1.7:
		return false
	mill_running=true
	startup_time = 0.0
	if audio_enabled:
		flow_sound.play()
	sound_players[0].stop()
	for pane:MeshInstance3D in lit_windows:pane.material_override=mat(Color("#f5bb62"))
	lever.rotation.x=.28
	return true

func _unhandled_input(event:InputEvent)->void:
	if event is InputEventKey and event.pressed and not event.echo and scene_ok:
		if event.physical_keycode == KEY_F9 and "--mill-trace" in OS.get_cmdline_user_args():
			review_camera_locked = not review_camera_locked
			review_frame_announced = false
			if review_camera_locked and not get_tree().has_meta("mill_return_camera"):
				get_tree().set_meta("mill_return_camera", orbit_camera.camera.global_transform)
			for child in get_children():
				if child is CanvasLayer:
					child.visible = not child.visible
			return
		if event.physical_keycode in [KEY_MINUS, KEY_EQUAL]:
			mix_db = clampf(mix_db + (3.0 if event.physical_keycode == KEY_EQUAL else -3.0), -48.0, 0.0)
			apply_volume()
			return
		if event.physical_keycode == KEY_M:
			music_enabled = not music_enabled
			apply_volume()
			return
		if event.physical_keycode==KEY_E:
			if not channel_repaired and hero.state == "land" and Vector2(hero.position.x, hero.position.z).distance_to(CHANNEL) < 1.55:
				channel_repaired = true
				for segment in channel_bed:
					segment.material_override = mat(Color("#489b9c"))
				start_pond_drink()
				pool.material_override = mat(Color("#52a49a"))
				channel_plank.rotation.z = PI * .45
				return
			open_mill_gate()
			return
		if event.physical_keycode in [KEY_F1, KEY_R]:
			return
	super._unhandled_input(event)

func update_mill(delta:float)->void:
	if mill_running:
		var previous := startup_time
		startup_time += delta
		var speed := smoothstep(.35, 1.7, startup_time)
		wheel.rotate_x(delta * .84 * speed)
		mill_sound.pitch_scale = maxf(.25, speed)
		if audio_enabled and previous < .85 and startup_time >= .85:
			mill_sound.play()
		if audio_enabled and previous < 3.0 and startup_time >= 3.0:
			sound_players[0].play()

func _physics_process(delta:float)->void:
	super._physics_process(delta)
	if not scene_ok:return
	update_mill(delta)
	if mill_running and not delivery_started and hero.position.x < -8.0 and hero.position.z < 10.1:
		deliver_flour()
	if OS.get_environment("RIVER_WINDOW_EVIDENCE") == "1" and not input_ready_logged and Engine.get_physics_frames() - ready_frame >= 60 and Engine.get_frames_drawn() > 4:
		input_ready_logged = true
		mill_event("MILL_WINDOW_SETTLED")

	if not departure_logged and Vector2(hero.position.x, hero.position.z).distance_to(Vector2(-9.1, 5.3)) > 1.0:
		departure_logged = true
		mill_event("MILL_MANUAL_DEPART %s" % str(hero.position))

	if "--mill-trace" in OS.get_cmdline_user_args() and Engine.get_physics_frames() % 5 == 0:
		print("MILL_TRACE ", hero.position.x, " ", hero.position.z, " ", hero.state, " ", mill_running, " ", channel_repaired, " ", orbit_camera.view_yaw)
	manual_hint.text="WASD move   /   Left drag to look   /   Esc pause"
	action_hint.text=""
	if Vector2(hero.position.x,hero.position.z).distance_to(CHANNEL)<1.55:
		action_hint.text = "Water fills the pond." if channel_repaired else "E  /  Clear the old channel"
	if Vector2(hero.position.x,hero.position.z).distance_to(HANDLE)<1.7:
		action_hint.text="The wheel is turning again." if mill_running else "E  /  Open the mill sluice"

func setup_sound() -> void:
	for stem in ["music", "river", "wheel"]:
		var stream := load("res://assets_mill/%s.ogg" % stem) as AudioStreamOggVorbis
		stream.loop = true
		var voice
		if stem == "music":
			voice = AudioStreamPlayer.new()
		else:
			voice = AudioStreamPlayer3D.new()
			voice.position = Vector3(0, .4, WET_Z) if stem == "river" else wheel.position
			voice.unit_size = 7.0
		add_child(voice)
		voice.stream = stream
		sound_players.append(voice)
		if stem == "wheel":
			mill_sound = voice
		elif audio_enabled:
			voice.play()
	flow_sound = AudioStreamPlayer3D.new()
	flow_sound.stream = sound_players[1].stream
	flow_sound.position = wheel.position
	flow_sound.unit_size = 3.5
	add_child(flow_sound)
	sound_players.append(flow_sound)
	volume_label = Label.new()
	volume_label.position = Vector2(26, 131)
	manual_hint.get_parent().add_child(volume_label)
	apply_volume()

func start_pond_drink()->void:
	var edge := Vector3(-6.95, surface_y(-6.95, 11.75), 11.75)
	resident_clips.play("Walk", .15)
	var approach := create_tween()
	approach.tween_property(pond_resident, "position", edge, 1.25)
	approach.tween_callback(func(): resident_clips.play("Graze", .2))

func apply_volume() -> void:
	for voice in sound_players:
		voice.volume_db = -80.0 if mix_db <= -48.0 else mix_db
	if not music_enabled:
		sound_players[0].volume_db = -80
	volume_label.text = ("M  Music %s     " % ("on" if music_enabled else "off")) + "Volume  - / =   %s" % ("Muted" if mix_db <= -48.0 else "%d dB" % int(mix_db))

func _exit_tree() -> void:
	for voice in sound_players:
		voice.stop()
		voice.stream = null
	sound_players.clear()

func update_camera(delta: float) -> void:
	super.update_camera(delta)
	if is_instance_valid(orbit_camera) and is_instance_valid(orbit_camera.camera):
		orbit_camera.camera.fov = lerpf(60.0, 49.0, orbit_camera.aim_blend)
		if review_camera_locked:
			orbit_camera.camera.global_transform = get_tree().get_meta("mill_return_camera")
			var head_low := Vector2(pond_resident.position.x, pond_resident.position.z).distance_to(Vector2(-6.95,11.75)) < .035 and resident_clips.current_animation == "Graze" and resident_clips.current_animation_position >= 3.20 and resident_clips.current_animation_position < 4.25
			if not review_frame_announced and (not channel_repaired or head_low):
				review_frame_announced = true
				print("MILL_REVIEW_FRAME_READY")

func make_landings() -> void:
	for bank_sign: float in [-1.0]:
		for step in range(4):
			var x := 5.9 * bank_sign + .64*bank_sign*step
			for edge: float in [-1.0, 1.0]:
				var z := WET_Z + edge * (.73 + .14 * step)
				var path_stone := box(self, Vector3(.58,.13,.42), Vector3(x,surface_y(x,z)+.055,z), "#82918f" if step < 2 else "#d7c6a0")
				path_stone.rotation.y = bank_sign * edge * .22
				path_stone.rotation.z = atan((surface_y(x+.2,z)-surface_y(x-.2,z))/.4)

	# Two curved shoulders flare toward open water. The middle stays clear.
	for side: float in [-1.0, 1.0]:
		for i in range(5):
			var x := 5.55 + i*.52
			var z := WET_Z + side*(1.28 + .075*pow(i-2,2))
			var size := Vector3(.70,.42+.07*abs(i-2),.50)
			var border := box(self,size,Vector3(x,surface_y(x,z)+size.y*.35,z),"#635f51")
			border.rotation.y = side*(i-2)*.14
	for i in range(5):
		var x := 5.72 + .46*i
		var half_width := 1.11-.04*i
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Inlaid treads follow the same triangle-sampled bank as the actor's feet.
		for col in range(3):
			for row in range(12):
				var x0 := x-.22+col*.145
				var x1 := x0+.145
				var z0 := WET_Z-half_width+2*half_width*row/12
				var z1 := z0+2*half_width/12
				for point: Vector2 in [Vector2(x0,z0),Vector2(x1,z0),Vector2(x0,z1),Vector2(x1,z0),Vector2(x1,z1),Vector2(x0,z1)]:
					st.set_normal(Vector3.UP)
					st.add_vertex(Vector3(point.x,surface_y(point.x,point.y)+.018,point.y))
		var tread := MeshInstance3D.new()
		tread.mesh=st.commit()
		tread.material_override=mat(Color("#ae8865" if i%2 else "#c7a67e"))
		add_child(tread)

func make_pond() -> void:
	var pond := Vector2(-7.45, 10.85)
	var bank := surface_y(pond.x, pond.y)
	pool = box(self, Vector3(1.90,.09,2.05), Vector3(pond.x,bank+.07,pond.y), "#98704c")
	for i in range(10):
		var point := Vector2(-5.45,7.80).lerp(pond, float(i)/10)
		var segment := box(self, Vector3(.43,.08,.35), Vector3(point.x,surface_y(point.x,point.y)+.07,point.y), "#9b7957")
		channel_bed.append(segment)
	channel_plank = box(self, Vector3(.18,.55,.85), Vector3(-8.50,bank+.26,8.65), "#ac794d")
	pond_resident = preload("res://assets/quaternius/pond_alpaca.glb").instantiate()
	add_child(pond_resident)
	pond_resident.position = Vector3(-6.75, surface_y(-6.75, 12.25), 12.25)
	pond_resident.scale = Vector3.ONE * .255
	pond_resident.rotation.y = -2.80
	resident_clips = pond_resident.find_children("*","AnimationPlayer",true,false)[0]
	for clip in ["Look","Walk","Graze"]:
		resident_clips.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	resident_clips.play("Look")

func mill_event(message: String) -> void:
	print(message)
	if OS.get_environment("RIVER_WINDOW_EVIDENCE") == "1":
		var path := "user://mill-window-events.txt"
		var file := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
		if file:
			file.seek_end()
			file.store_line(message)
			file.close()

func make_neighbor() -> void:
	var floor_y := surface_y(-7.6,6.55)
	neighbor = preload("res://assets/mill_neighbor.glb").instantiate()
	add_child(neighbor)
	neighbor.position = Vector3(-7.6,floor_y,6.55)
	neighbor.rotation.y = -PI*.5
	neighbor.scale = Vector3.ONE*.87
	neighbor_clips = neighbor.find_children("*","AnimationPlayer",true,false)[0]
	for clip in ["Idle","Walking_A"]:
		neighbor_clips.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	neighbor_clips.play("Idle")
	# A low bakery handcart keeps the delivered sack visible on later visits.
	var cart := Node3D.new()
	add_child(cart)
	cart.position = Vector3(-7.9,surface_y(-7.9,7.4),7.4)
	box(cart,Vector3(.85,.13,1.06),Vector3(0,.36,0),"#9b6440")
	for x: float in [-.39,.39]:
		box(cart,Vector3(.10,.22,1.10),Vector3(x,.46,0),"#b88659")
		box(cart,Vector3(.08,.08,.58),Vector3(x,.36,.79),"#80543c")
		var wheel_mesh := CylinderMesh.new()
		wheel_mesh.top_radius=.24
		wheel_mesh.bottom_radius=.24
		wheel_mesh.height=.10
		wheel_mesh.radial_segments=10
		var cart_wheel := MeshInstance3D.new()
		cart_wheel.mesh=wheel_mesh
		cart_wheel.material_override=mat(Color("#604b39"))
		cart.add_child(cart_wheel)
		cart_wheel.position=Vector3(x,.24,0)
		cart_wheel.rotation.z=PI*.5
	flour_sack = Node3D.new()
	add_child(flour_sack)
	flour_sack.position=Vector3(-8.05,floor_y+.08,6.53)
	flour_sack.scale=Vector3(1,.13,1)
	var radii := [.22,.38,.34,.11,.18]
	var heights := [0.,.17,.54,.66,.76]
	for i in range(4):
		var cloth := CylinderMesh.new()
		cloth.bottom_radius=radii[i]
		cloth.top_radius=radii[i+1]
		cloth.height=heights[i+1]-heights[i]
		cloth.radial_segments=9
		var panel := MeshInstance3D.new()
		panel.mesh=cloth
		panel.material_override=mat(Color("#966943" if i==2 else "#e2c598"))
		flour_sack.add_child(panel)
		panel.position.y=(heights[i+1]+heights[i])*.5
	# Three pale grains make the full flour sack distinct from the cart boards.
	for i in range(3):
		var grain := box(flour_sack,Vector3(.04,.15,.07),Vector3(-.35,.28+i*.065,(i%2-.5)*.095),"#fff2cf")
		grain.rotation.x=.55 if i%2 else -.55

func deliver_flour() -> void:
	delivery_started=true
	var sequence := create_tween()
	sequence.tween_interval(.25)
	sequence.tween_property(flour_sack,"scale",Vector3.ONE,.45)
	sequence.tween_callback(func(): neighbor_clips.play("PickUp",.12))
	sequence.tween_interval(.38)
	sequence.tween_property(flour_sack,"position",neighbor.position+Vector3(-.30,.70,0),.42)
	sequence.tween_callback(func(): neighbor_clips.play("Walking_A",.12))
	sequence.tween_property(neighbor,"position",Vector3(-7.65,surface_y(-7.65,7.05),7.05),.65)
	sequence.parallel().tween_property(flour_sack,"position",Vector3(-7.95,neighbor.position.y+.70,7.05),.65)
	sequence.tween_property(flour_sack,"position",Vector3(-7.90,surface_y(-7.9,7.4)+.44,7.40),.35)
	sequence.tween_callback(func():
		neighbor_clips.play("Idle",.15)
		delivery_complete=true
		mill_event("MILL_FLOUR_DELIVERED"))
