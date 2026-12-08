extends "res://scripts/upstream_shoal.gd"

const MorningSound=preload("res://scripts/morning_sound.gd")
const TABLE := Vector2(-7.10,5.98)
enum Meal { EMPTY, POURING, DOUGH }
var meal := Meal.EMPTY
var bowl: Node3D
var dough: MeshInstance3D
var flour_stream: MeshInstance3D
var mill_dust: MeshInstance3D
var mill_flour: MeshInstance3D
var cloth_voice := AudioStreamPlayer3D.new()
var tune_voice := AudioStreamPlayer3D.new()
var samples := {}
var bag_home := Vector3.ZERO
var waiting: Tween
var may_greet := true
var morning_age := 0.
var mixes := 0

func setup_sound() -> void:
	var enabled := audio_enabled
	audio_enabled=false
	super.setup_sound()
	audio_enabled=enabled
	if enabled:
		sound_players[0].play()
		sound_players[1].play()

func apply_volume() -> void:
	super.apply_volume()
	get_tree().set_meta("morning_mix",Vector2(1.0 if music_enabled else 0.0,mix_db))

func _ready() -> void:
	var saved: Vector2=get_tree().get_meta("morning_mix",Vector2(1,-6))
	music_enabled=saved.x>0
	mix_db=saved.y
	super._ready()
	if not scene_ok: return
	var top := ground(TABLE)+Vector3.UP*.63
	box(self,Vector3(.93,.10,1.02),top,"#a77c53")
	for x: float in [-.34,.34]:
		for z: float in [-.38,.38]:
			box(self,Vector3(.09,.58,.09),top+Vector3(x,-.33,z),"#846345")
	bowl=Node3D.new()
	add_child(bowl)
	bowl.position=top+Vector3.UP*.06
	oval(bowl,Vector3.UP*.10,Vector3(.76,.22,.76),"#aa7456")
	var lip := TorusMesh.new()
	lip.inner_radius=.30
	lip.outer_radius=.39
	var rim := MeshInstance3D.new()
	rim.mesh=lip
	rim.material_override=mat(Color("#d5ac79"))
	bowl.add_child(rim)
	rim.position.y=.20
	oval(bowl,Vector3.UP*.185,Vector3(.61,.06,.61),"#80533d")
	dough=oval(bowl,Vector3.UP*.27,Vector3(.63,.35,.60),"#f3dba0")
	dough.hide()
	flour_stream=oval(bowl,Vector3.UP*.52,Vector3(.15,.56,.15),"#fff0c2")
	flour_stream.hide()
	var outlet := ground(Vector2(7.35,4.57))
	var chute := box(self,Vector3(.40,.12,.81),outlet+Vector3(0,.86,-.37),"#946d4c")
	chute.rotation.x=.25
	mill_dust=oval(self,outlet+Vector3.UP*.59,Vector3(.13,.40,.14),"#f5dea7")
	mill_dust.hide()
	box(self,Vector3(.7,.12,.55),outlet+Vector3.UP*.23,"#986d49")
	mill_flour=oval(self,outlet+Vector3.UP*.36,Vector3(.64,.29,.48),"#fff0c2")
	mill_flour.hide()
	bag_home=flour_sack.position
	for key in ["cloth","opening","pour","ending"]:
		samples[key]=MorningSound.sample(key)
	for voice in [cloth_voice,tune_voice]:
		add_child(voice)
		voice.position=bowl.position
		voice.unit_size=5.
	print("MORNING_READY music=",music_enabled," volume=",mix_db)

func signal_story(event: String) -> void:
	if test_trace: print("MORNING_EVENT ",event)

func play_sound(kind: String, music: bool) -> void:
	var voice := tune_voice if music else cloth_voice
	if audio_enabled and (not music or music_enabled):
		voice.stream=samples[kind]
		voice.play()
	signal_story(kind)

func greet() -> void:
	may_greet=false
	neighbor_clips.play("PickUp",.12)
	play_sound("cloth",false)
	waiting=create_tween()
	var hand := neighbor.position+Vector3(-.19,.76,-.11)
	waiting.tween_property(flour_sack,"position",hand,.34)
	for i in range(2):
		waiting.tween_property(flour_sack,"rotation:z",.38,.12)
		waiting.parallel().tween_property(flour_sack,"position:y",hand.y+.13,.12)
		waiting.tween_property(flour_sack,"rotation:z",-.20,.14)
		waiting.parallel().tween_property(flour_sack,"position:y",hand.y,.14)
	waiting.tween_callback(func(): play_sound("opening",true))
	var toward := Vector2(HANDLE.x-neighbor.position.x,HANDLE.y-neighbor.position.z)
	waiting.tween_property(neighbor,"rotation:y",atan2(toward.x,toward.y),.48)
	waiting.tween_interval(.55)
	waiting.tween_property(flour_sack,"position",bag_home,.37)
	waiting.parallel().tween_property(flour_sack,"rotation:z",0.,.37)
	waiting.tween_callback(func(): neighbor_clips.play("Idle",.14))

func deliver_flour() -> void:
	if waiting and waiting.is_running(): waiting.kill()
	flour_sack.position=bag_home
	flour_sack.rotation=Vector3.ZERO
	super.deliver_flour()

func mix_dough() -> void:
	meal=Meal.POURING
	mixes+=1
	signal_story("lift_from_cart")
	var cart_pos := flour_sack.position
	var cart_size := flour_sack.scale
	var seq := create_tween()
	neighbor_clips.play("PickUp",.15)
	seq.tween_property(flour_sack,"position",bowl.position+Vector3(.48,1.29,.0),.60)
	seq.parallel().tween_property(neighbor,"position",ground(TABLE+Vector2(.52,.29)),.60)
	seq.tween_property(flour_sack,"rotation:z",2.45,.4)
	seq.tween_callback(func():
		flour_stream.show()
		play_sound("pour",false))
	seq.tween_interval(.35)
	seq.tween_callback(func():
		dough.scale=Vector3(.16,.05,.16)
		dough.show())
	seq.tween_property(dough,"scale",Vector3(.63,.35,.60),.65)
	seq.tween_callback(func():
		flour_stream.hide()
		play_sound("ending",true))
	seq.tween_property(flour_sack,"position",cart_pos,.45)
	seq.parallel().tween_property(flour_sack,"rotation:z",0.,.45)
	seq.parallel().tween_property(flour_sack,"scale",cart_size*Vector3(1,.27,1),.45)
	seq.tween_callback(func():
		neighbor_clips.play("Idle",.14)
		meal=Meal.DOUGH
		signal_story("dough"))

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not is_instance_valid(bowl): return
	morning_age+=delta
	var distance := Vector2(hero.position.x,hero.position.z).distance_to(TABLE)
	if distance>5.: may_greet=true
	if not mill_running and may_greet and distance<2.8 and morning_age>1.6 and (not waiting or not waiting.is_running()):
		greet()
	if mill_running and not mill_flour.visible:
		mill_dust.show()
		mill_flour.show()
		mill_flour.scale=Vector3(.1,.04,.1)
		create_tween().tween_property(mill_flour,"scale",Vector3(.64,.29,.48),1.5)
		signal_story("mill_output")
	if delivery_complete and meal==Meal.EMPTY and distance<2.7:
		mix_dough()
	cloth_voice.volume_db=mix_db if mix_db> -48 else -80
	tune_voice.volume_db=mix_db if music_enabled and mix_db> -48 else -80
	if (cloth_voice.playing or tune_voice.playing) and distance<4.:
		sound_players[0].volume_db=minf(sound_players[0].volume_db,mix_db-12.)
	if test_trace and Engine.get_physics_frames()%15==0:
		print("MORNING_STATE ",Meal.keys()[meal]," ",mixes," ",dough.visible," ",delivery_complete," ",mill_flour.visible)
