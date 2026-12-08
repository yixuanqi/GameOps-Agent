extends "res://scripts/river_mill_walk.gd"

const TREE := Vector2(-6.55, 16.45)
const PICKUP := Vector2(-8.25, 16.4)
const NEST := Vector2(-7.85, 20.25)
const CART := Vector2(-8.12, 7.28)
const REACH := 1.28
enum Fruit { AT_TREE, CARRIED, AT_NEST, ON_CART }
var fruit := Fruit.AT_TREE
var basket: Node3D
var nest_animal: Node3D
var animal_clips: AnimationPlayer
var answer: AudioStreamPlayer3D
var canal: AudioStreamPlayer3D
var answered := false
var test_trace := false
var mouse_verified := false

func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, surface_y(p.x, p.y), p.y)

func place(role: String, x: float, z: float, height: float, angle: float, variation: int) -> void:
	if z > 13.3 and z < 21.7 and absf(x+8.25) < 2.3:
		rejected += 1
		return
	super.place(role,x,z,height,angle,variation)

func _ready() -> void:
	super._ready()
	if not scene_ok: return
	test_trace = "--mill-trace" in OS.get_cmdline_user_args()
	make_bend()
	make_fruit_basket()
	var rack := ground(Vector2(-7.22,7.4))+Vector3.UP*.39
	box(self,Vector3(.59,.1,.8),rack,"#aa7954")
	make_pear_sound()
	print("PEAR_BEND_READY manual=", not auto_mode)

func oval(parent: Node3D, pos: Vector3, size: Vector3, color: String) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 9
	mesh.rings = 3
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat(Color(color))
	parent.add_child(part)
	part.position = pos
	part.scale = size
	return part

func limb(parent: Node3D, a: Vector3, b: Vector3, radius: float, tip: float, color: String) -> void:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 7
	mesh.height = a.distance_to(b)
	mesh.bottom_radius = radius
	mesh.top_radius = tip
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat(Color(color))
	parent.add_child(part)
	part.position = (a+b)*.5
	part.quaternion = Quaternion(Vector3.UP, a.direction_to(b))

func pear(parent: Node3D, at: Vector3, s: float) -> void:
	oval(parent,at,Vector3(.28,.36,.28)*s,"#edb348")
	oval(parent,at+Vector3.UP*.14*s,Vector3(.16,.21,.16)*s,"#e9b449")
	limb(parent,at+Vector3.UP*.20*s,at+Vector3(.035,.31,.01)*s,.019*s,.012*s,"#6a5435")

func make_bend() -> void:
	var tree := Node3D.new()
	add_child(tree)
	tree.position = ground(TREE)
	var fork := Vector3(.05,1.55,0)
	limb(tree,Vector3.ZERO,fork,.32,.22,"#87654a")
	solid_box(Vector3(.5,1.5,.52),tree.position+Vector3.UP*.75,2)
	for side: float in [-1.,1.]:
		var tip := Vector3(.34*side,3.15+side*.18,side*1.12)
		limb(tree,fork,tip,.22,.11,"#8e684a")
		oval(tree,tip+Vector3.UP*.34,Vector3(2.05,1.48,1.84),"#739d53" if side<0 else "#91ae55")
		oval(tree,tip+Vector3(.58,.53,side*.42),Vector3(1.38,1.14,1.35),"#a6bc66")
		for offset: float in [-.42,.13,.64]:
			pear(tree,tip+Vector3(-.77,-.19+absf(offset)*.22,offset),1.25)
	orbit_camera.register_prop(tree,"tree_pear")
	# Keep the channel tight to the existing bank; the walk follows its upstream lip.
	for i in range(23):
		var t := i/22.0
		var p := Vector2(-7.45+1.30*sin(t*PI*.83),12.05+7.75*t)
		var water := oval(self,ground(p)+Vector3.UP*.047,Vector3(.53,.075,.86),"#559d95")
		water.rotation.y = .37*cos(t*PI)
	var bed := ground(NEST)
	oval(self,bed+Vector3.UP*.08,Vector3(1.5,.18,1.2),"#aa985c")
	for i in range(9):
		var theta := TAU*i/9
		var straw := oval(self,bed+Vector3(.66*cos(theta),.16,.53*sin(theta)),Vector3(.56,.18,.22),"#c5b875")
		straw.rotation.y = -theta+PI*.5
	nest_animal = preload("res://assets/quaternius/pond_alpaca.glb").instantiate()
	add_child(nest_animal)
	nest_animal.position = ground(NEST+Vector2(-1.32,-1.02))
	nest_animal.scale = Vector3.ONE*.255
	nest_animal.rotation.y = .96
	animal_clips = nest_animal.find_children("*","AnimationPlayer",true,false)[0]
	animal_clips.get_animation("Graze").loop_mode = Animation.LOOP_LINEAR
	animal_clips.play("Look")

func make_fruit_basket() -> void:
	basket = Node3D.new()
	add_child(basket)
	basket.position = ground(PICKUP)
	var weave := CylinderMesh.new()
	weave.radial_segments = 12
	weave.top_radius = .38
	weave.bottom_radius = .27
	weave.height = .31
	var bowl := MeshInstance3D.new()
	bowl.mesh = weave
	bowl.material_override = mat(Color("#ab7848"))
	basket.add_child(bowl)
	bowl.position.y = .165
	var arc := TorusMesh.new()
	arc.inner_radius = .31
	arc.outer_radius = .355
	arc.rings = 14
	arc.ring_segments = 5
	var handle := MeshInstance3D.new()
	handle.mesh = arc
	handle.material_override = mat(Color("#755537"))
	basket.add_child(handle)
	handle.rotation.z = PI*.5
	handle.position.y = .31
	for i in range(3):
		pear(basket,Vector3(.16*cos(i*TAU/3),.34,.16*sin(i*TAU/3)),.83)

func transfer(destination: Fruit, parent: Node3D, at: Vector3, size: float) -> void:
	fruit = destination
	basket.reparent(parent,false)
	basket.position = at
	basket.rotation = Vector3.ZERO
	basket.scale = Vector3.ONE*size
	if test_trace: print("PEAR_CHOICE ",Fruit.keys()[fruit])

func nearby(point: Vector2) -> bool:
	return hero.state=="land" and Vector2(hero.position.x,hero.position.z).distance_to(point) <= REACH

func _unhandled_input(event: InputEvent) -> void:
	if scene_ok and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_E:
		if fruit==Fruit.AT_TREE and nearby(PICKUP):
			transfer(Fruit.CARRIED,hero.visual,Vector3(-.42,.06,.23),.82)
			return
		if fruit==Fruit.CARRIED and nearby(NEST):
			transfer(Fruit.AT_NEST,self,ground(NEST)+Vector3.UP*.15,.9)
			animal_clips.play("Walk",.15)
			var approach := create_tween()
			approach.tween_property(nest_animal,"position",ground(NEST+Vector2(-.66,-.46)),1.1)
			approach.tween_callback(func(): animal_clips.play("Graze",.2))
			return
		if fruit==Fruit.CARRIED and nearby(CART):
			transfer(Fruit.ON_CART,self,ground(Vector2(-7.22,7.4))+Vector3.UP*.46,.76)
			return
	super._unhandled_input(event)

func make_pear_sound() -> void:
	canal = AudioStreamPlayer3D.new()
	add_child(canal)
	canal.position = ground(Vector2(-6.4,14.8))
	canal.stream = sound_players[1].stream
	canal.unit_size = 4.
	if audio_enabled: canal.play(1.1)
	answer = AudioStreamPlayer3D.new()
	add_child(answer)
	answer.position = ground(TREE)+Vector3.UP*2.5
	answer.unit_size = 5.
	var stream := AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=16000
	var pcm := PackedByteArray()
	pcm.resize(2*16000)
	for i in range(16000):
		var t := float(i)/16000
		var age := t if t<.39 else t-.39
		var hz := 784.0 if t<.39 else 659.255
		var env := minf(1.,age/.022)*exp(-age*9.)*minf(1.,(1.-t)/.06)
		pcm.encode_s16(2*i,roundi(8000*env*sin(TAU*hz*age)))
	stream.data=pcm
	answer.stream=stream
	apply_volume()

func apply_volume() -> void:
	super.apply_volume()
	if is_instance_valid(canal):
		canal.volume_db = -80 if mix_db<=-48 else mix_db-4
	if is_instance_valid(answer):
		answer.volume_db = mix_db-7 if music_enabled and mix_db>-48 else -80

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not scene_ok or not is_instance_valid(answer): return
	if OS.get_environment("RIVER_WINDOW_EVIDENCE")=="1" and not mouse_verified and orbit_camera.orbit_radians>.15 and absf(angle_difference(-PI*.5, orbit_camera.view_yaw))>.12:
		mouse_verified=true
		mill_event("PEAR_NATIVE_MOUSE_ORBIT yaw=%f" % orbit_camera.view_yaw)
	var distance := Vector2(hero.position.x,hero.position.z).distance_to(TREE)
	if distance > 6: answered=false
	if not answered and distance < 3.1:
		answered=true
		if audio_enabled: answer.play()
		if test_trace: print("PEAR_CALL ",mill_running," ",music_enabled)
	if fruit==Fruit.AT_TREE and nearby(PICKUP):
		action_hint.text="E  /  Lift pear basket"
	elif fruit==Fruit.CARRIED:
		action_hint.text="E  /  Leave pears in the grass nest" if nearby(NEST) else ("E  /  Set pears on the cart" if nearby(CART) else "Pear basket  /  Grass nest or village cart")
	if test_trace and Engine.get_physics_frames()%15==0:
		print("PEAR_STATE ",Fruit.keys()[fruit]," ",basket.get_parent().name)
		print("PEAR_RETURN ",pool.material_override.albedo_color.to_html(false)," ",resident_clips.current_animation," ",wheel.rotation.x," ",flour_sack.scale.y," ",delivery_started," ",animal_clips.current_animation," ",animal_clips.current_animation_position)

func _exit_tree() -> void:
	for voice: AudioStreamPlayer3D in [answer,canal]:
		if is_instance_valid(voice):
			voice.stop()
			voice.stream=null
	super._exit_tree()

