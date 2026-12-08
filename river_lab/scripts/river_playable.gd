extends "res://scripts/river_scene.gd"
# V0.7 playable-first scene. Native imported enemies, no auto replay unless requested.
const Fighter=preload("res://scripts/playable_hero_v08.gd")
const Archery=preload("res://scripts/river_archery.gd")
const Creature=preload("res://scripts/imported_enemy.gd")
const Whitewater=preload("res://scripts/shore_whitewater.gd")
const Life=preload("res://scripts/river_life_v06.gd")
const Melee=preload("res://scripts/melee_rules.gd")
const CONTACT_LIMIT:float=.22
const CameraRig=preload("res://scripts/third_person_camera_rig.gd")
var orbit_camera:CameraRig
var left_down:bool=false
var left_drag:bool=false
var left_path:Vector2=Vector2.ZERO
var left_started_ms:int=0
var drag_count:int=0
var drag_attack_baseline:int=0
var drag_false_attacks:int=0
var aim_center_frames:int=0
var aim_view_fallbacks:int=0
var aim_motion_pixels:float=0
var aim_sweep_captures:Dictionary={}
var aim_walk_input_ticks:Dictionary={"w":0,"s":0,"a":0,"d":0}
var hero:Fighter
var guards:Array[Creature]=[]
var whitewater:Whitewater
var archery:Archery
var ability_test:bool=false
var ability_stage:int=0
var ability_time:float=0
var ability_start_hp:int=0
var arrow_damage_events:Array[Dictionary]=[]
var aim_pressed:bool=false
var aim_released:bool=false
var right_held:bool=false
var aim_capture_samples:int=0
var aim_capture_recoveries:int=0
var aim_capture_injected:bool=false
var aim_capture_test_recovered:bool=false
var aim_capture_yaw:float=0.0
var aim_capture_pitch:float=0.0
var aim_capture_view_moved:bool=false
var crosshair:Label
var sprint_logged:bool=false
var sprint_release_logged:bool=false
var bow_held_logged:bool=false
var no_aim_in_water:bool=false
var sprint_release_ticks:int=0
var input_smoke:bool=false
var manual_start:=Vector3.ZERO
var manual_move_m:float=0.0
var idle_before_input_m:float=0.0
var action_source:String=""
var pending_attack:float=0.0
var pending_jump:float=0.0
var input_seen:Dictionary={"move":0,"keyboard_attack":0,"mouse_attack":0,"jump":0}
var action_swings:Dictionary={"keyboard_attack":0,"mouse_attack":0}
var manual_jump_count:int=0
var manual_started:bool=false
var held:Dictionary={}
var manual_move_ticks:int=0
var logged_move:bool=false
var manual_move_axis_seen:bool=false
var last_manual_state:String=""
var manual_hint:Label
var fps_label:Label
var hit_pause:float=0.0
var hitstop_count:int=0
var hitstop_frames:int=0
var hero_hit_clips:Dictionary={}
var benchmark:bool=false
var frame_ms:Array[float]=[]
var physics_ms:Array[float]=[]
var last_frame_usec:int=0
var life:Life
var combat_events:Array[Dictionary]=[]
var swing_attempts:Dictionary={}
var defeat_order:Array[String]=[]
var combat_hit_keys:Dictionary={}
var hit_sparks:Array[Dictionary]=[]
var spark_material:StandardMaterial3D
var battle_hud:Label
var near_done_t:float=-1.0
var far_done_t:float=-1.0
var water_entry_t:float=-1.0
var dry_exit_t:float=-1.0
var scene_ok:bool=false
var victory:bool=false
var fight_start:float=0.0
var rendered_names:Array[String]=[]
func create_player_actor()->Actor:
	return Fighter.new()
func encounter_point(index:int)->Vector2:
	var x:float=(-9.10 if index==0 else 9.20)*travel_sign
	var z:float=start_z-2.15 if index==0 else start_z-7.30
	return Vector2(x,z)
func place(role:String,x:float,z:float,height:float,angle:float,variation:int)->void:
	# Preserve both clearings and their camera approaches, not just river crossing.
	for i in range(2):
		var center:=encounter_point(i)
		if Vector2(x,z).distance_to(center)<4.2+height*.40:
			rejected+=1;return
	var before:=get_child_count()
	super.place(role,x,z,height,angle,variation)
	if role.begins_with("tree") and get_child_count()==before+2:
		var tree:=get_child(before) as Node3D
		var collider:=get_child(before+1) as StaticBody3D
		if tree!=null and collider!=null:orbit_camera.register_tree_body(collider,tree)
func land_color(x:float,z:float)->Color:
	var col:=super.land_color(x,z)
	for i in range(2):
		var d:=Vector2(x,z).distance_to(encounter_point(i))
		if d<3.0:col=col.lerp(Color("#b4b27d"),(1.0-d/3.0)*.33)
	return col
func recolor(n:Node3D,role:String,box:AABB,variation:int)->void:
	super.recolor(n,role,box,variation)
	if orbit_camera!=null:orbit_camera.register_prop(n,role)
func _ready()->void:
	orbit_camera=CameraRig.new();orbit_camera.name="ThirdPersonCameraRig";add_child(orbit_camera)
	super._ready()
	if not visual_ready:return
	var args:=OS.get_cmdline_user_args()
	var capture_index:=args.find("--manual-captures")
	if capture_index>=0 and capture_index+1<args.size() and DisplayServer.get_name()!="headless":capture_path=args[capture_index+1]
	input_smoke="--input-smoke" in args
	ability_test="--ability-test" in args
	auto_mode=automated or "--demo" in args or bool(get_tree().get_meta("river_demo_mode",false))
	if input_smoke or ability_test:auto_mode=false
	hero=player as Fighter
	orbit_camera.configure(camera,hero)
	if hero==null or not hero.configure("hero",100,34,Color.WHITE) or not hero.tune_combat():
		push_error("Battle hero setup failed");get_tree().quit(2);return
	for i in range(2):
		var e:=Creature.new();e.name="WaterSlime" if i==0 else "LittleFox";add_child(e)
		var p:=encounter_point(i)
		e.setup("slime" if i==0 else "fox","guard_a" if i==0 else "guard_b",Vector3(p.x,surface_y(p.x,p.y)+(.61 if i==0 else .52),p.y))
		if not e.source_ok:push_error("Mature model import failed");get_tree().quit(2);return
		guards.append(e)
	benchmark="--benchmark" in OS.get_cmdline_user_args()
	if benchmark and DisplayServer.get_name()!="headless":
		Engine.max_fps=0
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# Same hand-painted depth shader; slightly clearer mid-water in this candidate for fish silhouettes.
	var water_mesh:=get_node("HandPaintedWater") as MeshInstance3D
	var old:=water_mesh.material_override as ShaderMaterial
	var derived:=Shader.new()
	derived.code=old.shader.code.replace("ALPHA=mix(0.47,0.985,smoothstep(0.025,1.65,depth));","ALPHA=mix(0.38,0.94,smoothstep(0.025,2.25,depth));")
	var wm:=ShaderMaterial.new();wm.shader=derived;water_mesh.material_override=wm
	life=Life.new();life.name="RiverLife";add_child(life);life.setup(self,prefabs["rock_a"])
	make_battle_hud()
	make_sparks()
	whitewater=Whitewater.new();whitewater.name="BankWhitewater";add_child(whitewater);whitewater.setup()
	archery=Archery.new();archery.name="Archery";add_child(archery)
	if not archery.setup(self,hero):push_error("Bow/arrow asset setup failed");get_tree().quit(2);return
	if not auto_mode:
		var spawn:=Vector2(-9.1*travel_sign,start_z+3.3)
		hero.position=Vector3(spawn.x,surface_y(spawn.x,spawn.y)+.88,spawn.y)
		phase="manual";manual_start=hero.position
		make_manual_hud()
	scene_ok=true
	print("PLAYABLE_READY manual=",not auto_mode," os_input_smoke=",input_smoke," start=",hero.position)
	print("BATTLE_READY hero_hp=",hero.hp," enemies=",guards.size())
func make_battle_hud()->void:
	var layer:=CanvasLayer.new();add_child(layer)
	battle_hud=Label.new();battle_hud.position=Vector2(26,79)
	var style:=LabelSettings.new();style.font_size=16;style.font_color=Color("#f7ecd0");style.outline_size=6;style.outline_color=Color("#253e36")
	battle_hud.label_settings=style;layer.add_child(battle_hud)
func make_sparks()->void:
	spark_material=StandardMaterial3D.new();spark_material.albedo_color=Color("#ffdc97")
	spark_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var mesh:=BoxMesh.new();mesh.size=Vector3(.035,.035,.15)
	for i in range(12):
		var n:=MeshInstance3D.new();n.mesh=mesh;n.material_override=spark_material;n.visible=false
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(n)
		hit_sparks.append({"node":n,"time":1.0,"velocity":Vector3.ZERO})
func emit_hit(target:CharacterBody3D)->void:
	for i in range(hit_sparks.size()):
		var record:Dictionary=hit_sparks[i];var n:MeshInstance3D=record["node"]
		var angle:float=float(i)*TAU/float(hit_sparks.size())
		var v:=Vector3(cos(angle)*1.4,.45+float(i%4)*.27,sin(angle)*1.4)
		n.position=target.position+Vector3(0,.16,0);n.look_at(n.position+v,Vector3.UP)
		n.visible=true;record["time"]=0.0;record["velocity"]=v
func update_sparks(delta:float)->void:
	for record:Dictionary in hit_sparks:
		var n:MeshInstance3D=record["node"]
		if not n.visible:continue
		record["time"]=float(record["time"])+delta
		if float(record["time"])>.28:n.visible=false;continue
		var v:Vector3=record["velocity"];n.position+=v*delta
		record["velocity"]=v+Vector3.DOWN*3.5*delta
		n.scale=Vector3.ONE*(1.0-float(record["time"])*2.0)
func same_dry_bank(a:CharacterBody3D,b:CharacterBody3D)->bool:
	var da:=a.position.x-river_x(a.position.z)
	var db:=b.position.x-river_x(b.position.z)
	return da*db>0 and Water.depth(a.position.x,a.position.z)<=.08 and Water.depth(b.position.x,b.position.z)<=.08
func distance_xz(a:Vector3,b:Vector3)->float:
	return Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z))
func visible_target(a:CharacterBody3D,b:CharacterBody3D)->bool:
	var exclude:Array[RID]=[a.get_rid(),b.get_rid()]
	var query:=PhysicsRayQueryParameters3D.create(a.position+Vector3.UP*.12,b.position+Vector3.UP*.12,3,exclude)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()
func guard_input(e:Creature,delta:float)->void:
	var direction:=Vector2.ZERO;var attack:bool=false
	if e.alive() and hero.alive() and e.state=="land" and same_dry_bank(e,hero):
		var d:=distance_xz(e.position,hero.position)
		if d<(6.0 if auto_mode else 3.8) and visible_target(e,hero):
			e.face(hero.position)
			var to:=Vector2(hero.position.x-e.position.x,hero.position.z-e.position.z).normalized()
			if d>1.38:
				var next:=e.position+Vector3(to.x,0,to.y)*.55
				if Water.depth(next.x,next.z)<=.03:direction=to*clampf((d-1.25)*1.8,.24,1.0)
			elif e.attack_cooldown<=0.0 and e.forward_vector().dot(Vector3(to.x,0,to.y))>.88:attack=true
	e.advance(delta,direction,attack)
func auto_fight(e:Creature)->Dictionary:
	var direction:=Vector2.ZERO;var attack:bool=false
	if hero.state=="land" and hero.alive() and e.alive():
		hero.face(e.position)
		var d:=distance_xz(hero.position,e.position)
		var to:=Vector2(e.position.x-hero.position.x,e.position.z-hero.position.z).normalized()
		var desired:=hero.next_attack_range()
		if e.hit_count==0:
			if d>1.45:direction=to*clampf((d-1.30)*2.0,.24,1.0)
		else:
			if d>desired+.07:
				direction=to*clampf((d-desired)*2.4,.23,1.0)
			elif hero.attack_cooldown<=0.0 and hero.forward_vector().dot(Vector3(to.x,0,to.y))>.90:attack=true
	return {"axis":direction,"attack":attack}
func contact_active(clip:String,t:float)->bool:
	if clip in ["Slime_Bounce","Fox_Pounce"]:return t>=.30 and t<=.64
	return Melee.active(clip,t)
func hit_attempt(a,b)->void:
	if not a.alive() or not b.alive() or not a.state.begins_with("attack"):return
	if not same_dry_bank(a,b):return
	var t:float=a.normalized_attack_time()
	var clip:String=a.active_clip
	if not contact_active(clip,t):return
	var key:String=a.fighter_id+":"+str(a.swing_id)+":"+b.fighter_id
	var reason:String=Melee.contact(a.position,a.forward_vector(),b.position,t,clip,not visible_target(a,b),combat_hit_keys.has(key),b.alive())
	if reason!="hit":
		if not swing_attempts.has(key):swing_attempts[key]={"from":a.fighter_id,"to":b.fighter_id,"clip":clip,"best_gap":999.0,"reason":reason}
		return
	var gap:float=hero.weapon_gap(b as Creature) if a==hero else (a as Creature).strike_gap(hero.position)
	var limit:float=CONTACT_LIMIT if a==hero else .12
	if not swing_attempts.has(key):swing_attempts[key]={"from":a.fighter_id,"to":b.fighter_id,"clip":clip,"best_gap":gap,"reason":"geometry_gap"}
	var row:Dictionary=swing_attempts[key];row["best_gap"]=minf(float(row["best_gap"]),gap)
	if gap>limit:return
	combat_hit_keys[key]=true;a.swing_hit[b.fighter_id]=true
	var change:Dictionary
	if b==hero:change=hero.take_damage(a.damage,a.fighter_id)
	else:change=(b as Creature).take_damage(a.damage,a.fighter_id,a.position)
	if change.is_empty():return
	a.hit_count+=1;row["reason"]="hit"
	hit_pause=.050;hitstop_count+=1
	if a==hero:hero_hit_clips[clip]=int(hero_hit_clips.get(clip,0))+1
	var event:Dictionary={"time":total_time,"from":a.fighter_id,"to":b.fighter_id,"swing":a.swing_id,"clip":clip,"normalized_time":t,"range_m":distance_xz(a.position,b.position),"blade_gap_m":gap,"contact_limit_m":limit,"contact_method":"actual_sword_vertices_vs_posed_imported_bounds" if a==hero else "imported_skin_strike_vertices_vs_hero_capsule","before":change["before"],"after":change["after"],"damage":change["damage"],"reaction":change["reaction"],"same_dry_bank":true,"crossed_river":hero.exited_water}
	combat_events.append(event)
	print("BATTLE_HIT ",JSON.stringify(event));emit_hit(b)
	if a.fighter_id=="guard_a" and b.fighter_id=="hero":request_capture("02-near-enemy-hit")
	if a.fighter_id=="hero" and b.fighter_id=="guard_a":request_capture("03-near-hero-hit")
	if a.fighter_id=="guard_b" and b.fighter_id=="hero":request_capture("12-far-enemy-hit")
	if a.fighter_id=="hero" and b.fighter_id=="guard_b":request_capture("13-far-hero-hit")
	if b.hp==0 and b.fighter_id!="hero":
		defeat_order.append(b.fighter_id)
		if b.fighter_id=="guard_a":near_done_t=total_time
		else:far_done_t=total_time
		print("BATTLE_DEFEAT ",b.fighter_id," t=",total_time," from=",a.fighter_id)
func update_camera(delta:float)->void:
	if not scene_ok:
		super.update_camera(delta);return
	if not auto_mode:
		orbit_camera.update(delta,hero.state in ["bow_aim","bow_release"] or aim_pressed,hero.state=="bow_release" or (hit_pause>0.0 and hero.state=="bow_aim"))
		return
	if phase in ["intro","near_fight","near_victory","far_fight","far_victory","done"]:
		var enemy:Creature=guards[1] if phase in ["far_fight","far_victory","done"] else guards[0]
		if not auto_mode:
			enemy=guards[0] if distance_xz(hero.position,guards[0].position)<distance_xz(hero.position,guards[1].position) else guards[1]
		if not auto_mode and (hero.state in ["swim","shore_exit","wade","jump"] or distance_xz(hero.position,enemy.position)>4.0):
			super.update_camera(delta);return
		var focus:Vector3=(hero.position+enemy.position)*.5+Vector3(0,.14,0)
		var wanted:=focus+Vector3(-travel_sign*2.9,2.15,3.95)
		if phase=="intro":wanted=focus+Vector3(-travel_sign*3.6,2.7,4.8)
		var excludes:Array[RID]=[hero.get_rid(),guards[0].get_rid(),guards[1].get_rid()]
		var q:=PhysicsRayQueryParameters3D.create(focus,wanted,3,excludes)
		var hit:=get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():wanted=hit["position"]+Vector3(hit["normal"])*.25
		wanted.y=maxf(wanted.y,surface_y(wanted.x,wanted.z)+1.10)
		if total_time<.05:camera.position=wanted
		else:camera.position=camera.position.lerp(wanted,minf(1.0,delta*7.0))
		camera.look_at(focus);return
	if phase=="river_fish" or phase=="river_rapids":
		var focus:=life.focus_point()
		if phase=="river_rapids":focus=whitewater.focus_point(1.0,-travel_sign)
		focus.y=0.0
		var wanted:=focus+Vector3(-2.20,2.65,3.2)
		if phase=="river_rapids":wanted=focus+Vector3(-travel_sign*2.2,1.65,3.0)
		wanted.y=maxf(wanted.y,surface_y(wanted.x,wanted.z)+.8)
		if phase_time<.06:camera.position=wanted
		else:camera.position=camera.position.lerp(wanted,minf(1.0,delta*8.0))
		camera.look_at(focus);return
	super.update_camera(delta)
func make_manual_hud()->void:
	for layer:Node in get_children():
		if layer is CanvasLayer:
			for n:Node in layer.get_children():
				if n is Label and (n as Label).text.begins_with("M  manual"):
					(n as Label).text="WASD MOVE  SHIFT SPRINT / SWIM FAST  LMB TAP SWORD / DRAG CAMERA  RMB AIM / RELEASE  SPACE JUMP  F1 DEMO  R RESTART"
	var layer:=CanvasLayer.new();add_child(layer)
	manual_hint=Label.new();manual_hint.position=Vector2(26,111)
	var style:=LabelSettings.new();style.font_size=15;style.font_color=Color("#f6f2d9");style.outline_size=5;style.outline_color=Color("#2b463f")
	manual_hint.label_settings=style;manual_hint.text="PLAY MODE  /  Move toward the slime. Cross the river to find the fox.";layer.add_child(manual_hint)
	fps_label=Label.new();fps_label.position=Vector2(1090,20);fps_label.label_settings=style;layer.add_child(fps_label)
	crosshair=Label.new();crosshair.text="+";var aim_style:=LabelSettings.new();aim_style.font_size=32;aim_style.font_color=Color("#fff8df");aim_style.outline_size=5;aim_style.outline_color=Color("#18382e");crosshair.label_settings=aim_style;crosshair.mouse_filter=Control.MOUSE_FILTER_IGNORE;crosshair.visible=false;layer.add_child(crosshair)
func _input(event:InputEvent)->void:
	if not scene_ok or auto_mode:return
	if event is InputEventKey:
		if event.physical_keycode==KEY_SHIFT:
			held[KEY_SHIFT]=event.pressed
		if event.physical_keycode in [KEY_W,KEY_A,KEY_S,KEY_D]:
			held[event.physical_keycode]=event.pressed
			if event.pressed and not event.echo:input_seen["move"]+=1;manual_started=true
		if event.pressed and not event.echo:
			if event.physical_keycode==KEY_J and not right_held:
				input_seen["keyboard_attack"]+=1;pending_attack=1.25;action_source="keyboard_attack";manual_started=true
			if event.physical_keycode==KEY_SPACE:
				input_seen["jump"]+=1;pending_jump=.60;manual_started=true
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			right_held=event.pressed
			if event.pressed:
				left_down=false;left_drag=false;pending_attack=0
				aim_pressed=true;manual_started=true
				if hero.can_aim():sync_pointer_owner(true)
			else:
				aim_released=true
				if DisplayServer.get_name()!="headless":Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		elif event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed and not right_held:
				left_down=true;left_drag=false;left_path=Vector2.ZERO
				left_started_ms=Time.get_ticks_msec();drag_attack_baseline=int(input_seen["mouse_attack"])
			elif not event.pressed and left_down:
				if left_drag:
					drag_count+=1
					drag_false_attacks+=int(input_seen["mouse_attack"])-drag_attack_baseline
					if input_smoke:print("OS_CAMERA_DRAG_DONE ",drag_count," yaw=",orbit_camera.yaw)
					request_capture("camera-orbit")
				elif not right_held and Time.get_ticks_msec()-left_started_ms<=500:
					input_seen["mouse_attack"]+=1;pending_attack=1.25;action_source="mouse_attack";manual_started=true
				left_down=false;left_drag=false
				if not right_held and DisplayServer.get_name()!="headless":Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion:
		if right_held and (hero.state=="bow_aim" or aim_pressed):
			orbit_camera.orbit(event.screen_relative,true)
			aim_motion_pixels+=event.screen_relative.length()
		elif left_down:
			left_path+=event.relative
			if not left_drag and left_path.length()>=8.0:
				left_drag=true;pending_attack=0
				orbit_camera.orbit(left_path);left_path=Vector2.ZERO
				if DisplayServer.get_name()!="headless":Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
			elif left_drag:orbit_camera.orbit(event.relative)
func sync_pointer_owner(pending:bool=false)->void:
	if DisplayServer.get_name()=="headless" or auto_mode or not scene_ok:return
	var aiming:bool=right_held and (hero.state=="bow_aim" or pending)
	var wants_capture:bool=aiming or (left_down and left_drag and not right_held)
	var wanted:=Input.MOUSE_MODE_CAPTURED if wants_capture else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode!=wanted:
		Input.mouse_mode=wanted
		if aiming and not pending:
			aim_capture_recoveries+=1
			if input_smoke and aim_capture_injected:
				aim_capture_test_recovered=true
				aim_capture_yaw=orbit_camera.view_yaw;aim_capture_pitch=orbit_camera.view_pitch
				print("OS_AIM_CAPTURE_RESTORED")
	if aiming and not pending and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:aim_capture_samples+=1
func _notification(what:int)->void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		held.clear();left_down=false;left_drag=false;right_held=false
		aim_pressed=false;aim_released=false;pending_attack=0;pending_jump=0
		if is_instance_valid(hero):hero.cancel_bow()
		if DisplayServer.get_name()!="headless":Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
func _unhandled_input(event:InputEvent)->void:
	if automated and not input_smoke:return
	if event is InputEventKey and event.pressed and not event.echo:
		if input_smoke and event.physical_keycode==KEY_F9 and hero.state=="bow_aim" and right_held:
			aim_capture_injected=true;Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
			print("OS_AIM_CAPTURE_FAULT_INJECTED");return
		if input_smoke and event.physical_keycode==KEY_F10:
			finish_input_smoke();return
		if event.physical_keycode==KEY_F1:
			get_tree().set_meta("river_demo_mode",not auto_mode);get_tree().reload_current_scene()
		if event.physical_keycode==KEY_R:
			get_tree().set_meta("river_demo_mode",false);get_tree().reload_current_scene()
func camera_aim_forward()->Vector3:
	var f:=-camera.global_basis.z
	f.y=0
	return f.normalized() if f.length()>.001 else Vector3(-sin(orbit_camera.view_yaw),0,-cos(orbit_camera.view_yaw))
func cursor_target()->Vector3:
	var screen:=get_viewport().get_visible_rect().size*.5
	var origin:=camera.project_ray_origin(screen);var dir:=camera.project_ray_normal(screen)
	var forward:=camera_aim_forward()
	var ray:=PhysicsRayQueryParameters3D.create(origin,origin+dir*100.0,7,[hero.get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	# A camera ray can hit ground or a trunk BETWEEN the camera and actor. That
	# point is not a legal forward aim point. Keep the ray's direction, not the
	# behind-actor intersection. Physical projectile collisions still apply.
	var candidate:Vector3=hit["position"] if not hit.is_empty() else origin+dir*60.0
	if (candidate-hero.global_position).dot(forward)>=1.25:return candidate
	aim_view_fallbacks+=1
	var along:float=maxf(.05,dir.dot(forward))
	var t:float=(1.65-(origin-hero.global_position).dot(forward))/along
	return origin+dir*maxf(t,0.0)
func arrow_contact(collider:Object,amount:int,point:Vector3,id:int)->bool:
	for enemy:Creature in guards:
		if collider!=enemy or not enemy.alive():continue
		var change:=enemy.take_damage(amount,"hero_bow",hero.position)
		if change.is_empty():return false
		arrow_damage_events.append({"shot_id":id,"target":enemy.fighter_id,"before":change["before"],"after":change["after"],"damage":change["damage"],"position":str(point)})
		emit_hit(enemy)
		if not enemy.alive() and not defeat_order.has(enemy.fighter_id):
			defeat_order.append(enemy.fighter_id)
		print("BOW_DAMAGE ",JSON.stringify(arrow_damage_events[-1]))
		return true
	return false
func run_ability_test(delta:float)->void:
	ability_time+=delta
	if ability_stage==0 and hero.is_on_floor():
		ability_start_hp=guards[0].hp
		if hero.begin_bow(guards[0].position):ability_stage=1;ability_time=0
	elif ability_stage==1:
		hero.set_aim_target(guards[0].position)
		if hero.aim_charge>=.95:
			hero.release_bow();ability_stage=2;ability_time=0
	elif ability_stage==2 and hero.state=="land" and archery.landed>=1:
		if not hero.begin_bow(hero.position+Vector3(1,-1,0)):return
		ability_stage=3;ability_time=0
	elif ability_stage==3 and hero.aim_charge>=.20:
		hero.release_bow();ability_stage=4;ability_time=0
	elif ability_stage==4 and archery.landed>=2 and hero.state=="land":
		finish_ability_test()
	if total_time>16:finish_ability_test()
func finish_ability_test()->void:
	var a:=archery.report();var abilities:=hero.abilities_report()
	var checks:Dictionary={"held_then_released":hero.aim_starts==2 and hero.shots_requested==2 and a["fired"]==2,"actual_flight":a["flight_samples"]>4 and a["max_travel_m"]>1.0,"actual_enemy_damage":a["hits"]==1 and arrow_damage_events.size()==1 and guards[0].hp==ability_start_hp-34,"blocked_or_ground":a["blocked_shots"]>=1,"no_sword_and_bow":a["visible_weapon_conflicts"]==0,"pose_admission":hero.bow_pose_bad==0 and hero.bow_pose_samples>20,"nocked_geometry":a["nock_samples"]>10 and a["max_nock_error_m"]<.01 and a["max_rest_error_m"]<.02,"release_direction":a["max_release_angle_deg"]<15.0 and hero.aim_alignment_samples>10}
	var ok:bool=true
	for name:String in checks:ok=ok and bool(checks[name])
	var report:Dictionary={"checks":checks,"stage":ability_stage,"archery":a,"abilities":abilities,"damage":arrow_damage_events}
	print("ABILITIES_RESULT ",JSON.stringify(report)," PASS=",ok)
	var args:=OS.get_cmdline_user_args();var idx:=args.find("--report")
	if idx>=0 and idx+1<args.size():
		var out:=FileAccess.open(args[idx+1],FileAccess.WRITE)
		if out!=null:out.store_string(JSON.stringify(report,"  "))
	finish_pending=true;get_tree().quit(0 if ok else 1)
func finish_input_smoke()->void:
	var checks:Dictionary={"default_manual":not auto_mode,"idle_stationary":idle_before_input_m<.05,"os_movement":int(input_seen["move"])>=2 and manual_move_m>1.0 and manual_move_ticks>10,"os_keyboard_attack":int(action_swings["keyboard_attack"])>=1,"os_mouse_attack":int(action_swings["mouse_attack"])>=1,"os_jump":manual_jump_count>=1 and hero.jump_peak>.55}
	var abilities:=hero.abilities_report();var a:=archery.report()
	checks["os_sprint"]=hero.sprint_ticks>=10 and hero.normal_ticks>=10 and float(abilities["sprint_speed_mps"])>float(abilities["normal_speed_mps"])*1.30 and sprint_release_ticks>=10
	checks["os_right_mouse_bow"]=hero.aim_starts>=1 and hero.shots_requested==1 and a["fired"]==1 and a["flight_samples"]>0 and a["aim_visible_frames"]>5 and a["visible_weapon_conflicts"]==0
	checks["camera_drag_not_attack"]=drag_count>=1 and drag_false_attacks==0 and orbit_camera.orbit_radians>.20
	checks["camera_center_reticle"]=aim_center_frames>5
	checks["arrow_nock_and_rest"]=a["nock_samples"]>5 and a["max_nock_error_m"]<.01 and a["max_rest_error_m"]<.02
	checks["release_direction"]=a["max_release_angle_deg"]<15.0 and hero.aim_alignment_samples>5
	checks["camera_safe"]=orbit_camera.unsafe_samples==0 and orbit_camera.hard_samples>5
	checks["aim_pointer_recovery"]=aim_capture_samples>=60 and aim_capture_test_recovered and aim_capture_view_moved and aim_capture_recoveries>=1
	checks["aim_walk_os"]=hero.aim_gait.movement_frames>=72 and hero.aim_gait.steps[0]>=1 and hero.aim_gait.steps[1]>=1
	for key:String in aim_walk_input_ticks:checks["aim_walk_os"]=bool(checks["aim_walk_os"]) and int(aim_walk_input_ticks[key])>=18
	checks["aim_composition"]=orbit_camera.composition_samples>=30 and orbit_camera.composition_bad==0 and orbit_camera.min_aim_distance>3.2
	checks["aim_orbit_facing"]=hero.view_facing_samples>=60 and hero.view_facing_bad==0 and hero.view_arrow_backwards==0 and hero.view_target_min_m>1.0 and hero.view_aim_yaw_bins.size()>=7 and aim_motion_pixels>=1900.0
	var ok:bool=true
	for name:String in checks:ok=ok and bool(checks[name])
	var r:Dictionary={"aim_capture_samples":aim_capture_samples,"aim_capture_recoveries":aim_capture_recoveries,"aim_capture_view_moved":aim_capture_view_moved,"aim_walk_input_ticks":aim_walk_input_ticks,"aim_motion_pixels":aim_motion_pixels,"aim_view_fallbacks":aim_view_fallbacks,"aim_sweep_capture_bins":aim_sweep_captures.size(),"camera":orbit_camera.report(),"drag_count":drag_count,"drag_false_attacks":drag_false_attacks,"aim_center_frames":aim_center_frames,"checks":checks,"mode":"manual","abilities":abilities,"archery":a,"sprint_release_ticks":sprint_release_ticks,"events":input_seen,"actual_swings":action_swings,"movement_m":manual_move_m,"movement_ticks":manual_move_ticks,"idle_drift_m":idle_before_input_m,"jump_m":hero.jump_peak,"jump_count":manual_jump_count,"attack_count":hero.attack_count}
	print("OS_INPUT_RESULT ",JSON.stringify(r)," PASS=",ok)
	var args:=OS.get_cmdline_user_args();var idx:=args.find("--report")
	if idx>=0 and idx+1<args.size():
		var out:=FileAccess.open(args[idx+1],FileAccess.WRITE)
		if out!=null:out.store_string(JSON.stringify(r,"  "))
	finish_pending=true
	get_tree().quit(0 if ok else 1)
func _process(_delta:float)->void:
	if not scene_ok or finish_pending or not benchmark:return
	var now:=Time.get_ticks_usec()
	if last_frame_usec>0 and total_time>1.0 and frame_ms.size()<30000:
		frame_ms.append(float(now-last_frame_usec)/1000.0)
	last_frame_usec=now
func frame_stats(values:Array[float])->Dictionary:
	if values.is_empty():return {"samples":0}
	var data:=values.duplicate();data.sort()
	var mid:float=data[int(data.size()*.5)]
	return {"samples":data.size(),"p50_ms":mid,"p95_ms":data[mini(data.size()-1,int(data.size()*.95))],"max_ms":data[-1],"median_fps":1000.0/maxf(.001,mid)}
func _physics_process(delta:float)->void:
	if not scene_ok or finish_pending:return
	var tick_start:=Time.get_ticks_usec()
	total_time+=delta
	if hit_pause>0.00001:
		hit_pause=maxf(0,hit_pause-delta);hitstop_frames+=1
		life.update(delta);whitewater.update(delta);update_sparks(delta);update_camera(delta)
		archery.update(delta)
		return
	phase_time+=delta
	var axis:=Vector2.ZERO;var attack:bool=false;var jump:bool=false
	if auto_mode:
		match phase:
			"intro":
				if phase_time>.40:request_capture("01-near-encounter")
				if phase_time>.72 and hero.is_on_floor():change_phase("near_fight")
			"near_fight":
				if guards[0].alive():
					var choice:=auto_fight(guards[0]);axis=choice["axis"];attack=choice["attack"]
				else:change_phase("near_victory")
			"near_victory":
				if guards[0].state_time>.27 and guards[0].state_time<.53:request_capture("03a-near-smoke")
				if guards[0].death_finished and phase_time>.35:request_capture("04-near-defeated")
				if guards[0].death_finished and phase_time>1.05 and hero.state=="land":change_phase("run")
			"run":
				if absf(hero.position.z-start_z)>.10:axis=Vector2(0,signf(start_z-hero.position.z))
				else:
					axis=Vector2(travel_sign,0)
					if travel_sign*(hero.position.x-river_x(hero.position.z))>-7.2:request_capture("05-run-to-river")
					if travel_sign*(hero.position.x-river_x(hero.position.z))>-5.85 and hero.is_on_floor():change_phase("jump");jump=true
			"jump":
				axis=Vector2(travel_sign,0)
				if hero.state=="jump" and hero.state_time>.35:request_capture("06-jump")
				if hero.state=="swim":change_phase("swim")
			"swim":
				axis=Vector2(0,-1)
				if phase_time>.15:request_capture("07-entry-splash")
				if phase_time>.90 and phase_time<1.60:
					axis=Vector2.ZERO
					if phase_time>1.42:request_capture("08a-water-idle")
				hero.sprint_requested=phase_time>2.05 and phase_time<2.60
				if phase_time>2.10:request_capture("08-swim")
				if phase_time>3.80:change_phase("exit")
			"exit":
				hero.sprint_requested=false
				axis=Vector2(travel_sign,0)
				if hero.state=="shore_exit" and hero.state_time>.065:request_capture("09-shore-transition")
				if hero.state=="wade" and hero.state_time>.14:request_capture("10-wade")
				if hero.exited_water and hero.is_on_floor() and surface_y(hero.position.x,hero.position.z)>.55 and absf(hero.position.x-river_x(hero.position.z))>6.45:
					request_capture("11-far-bank");change_phase("far_fight")
			"far_fight":
				if guards[1].alive():
					var choice:=auto_fight(guards[1]);axis=choice["axis"];attack=choice["attack"]
				else:change_phase("far_victory")
			"far_victory":
				if guards[1].state_time>.27 and guards[1].state_time<.53:request_capture("13a-far-smoke")
				if guards[1].death_finished and phase_time>.35:request_capture("14-far-defeated")
				if guards[1].death_finished and phase_time>1.05:change_phase("river_fish");victory=true
			"river_fish":
				if phase_time>.65:request_capture("15-fish-school")
				if phase_time>1.60:change_phase("river_rapids")
			"river_rapids":
				if phase_time>.65:request_capture("16-flowing-rapids")
				if phase_time>1.60:change_phase("done")
			"done":
				if phase_time>.65:
					if automated:finish_battle()
					# In the interactive version, hold the victory scene until R is pressed.
	else:
		# Update the actual rendered aim camera before projecting a target or solving a pose.
		update_camera(delta)
		axis=Vector2(float(bool(held.get(KEY_D,false)))-float(bool(held.get(KEY_A,false))),float(bool(held.get(KEY_S,false)))-float(bool(held.get(KEY_W,false)))).limit_length(1.0)
		if axis.length()<.01:axis=Input.get_vector("move_left","move_right","move_forward","move_back")
		axis=orbit_camera.movement(axis)
		hero.sprint_requested=bool(held.get(KEY_SHIFT,false)) or Input.is_physical_key_pressed(KEY_SHIFT)
		pending_attack=maxf(0,pending_attack-delta);pending_jump=maxf(0,pending_jump-delta)
		if not ability_test:
			if aim_pressed:
				aim_pressed=false
				if hero.begin_bow(cursor_target()):
					hero.set_view_aim(cursor_target(),camera_aim_forward())
					sync_pointer_owner()
					pending_attack=0;pending_jump=0
					if input_smoke:print("OS_BOW_AIM_STARTED")
				elif DisplayServer.get_name()!="headless":Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
			if (right_held or aim_released) and hero.state=="bow_aim":hero.set_view_aim(cursor_target(),camera_aim_forward())
			if aim_released:
				aim_released=false;hero.release_bow()
		attack=pending_attack>0 and hero.state=="land" and not right_held
		jump=pending_jump>0 and hero.state=="land" and not right_held
		if attack and hero.state=="land":
			var nearest:Creature=guards[0] if distance_xz(hero.position,guards[0].position)<distance_xz(hero.position,guards[1].position) else guards[1]
			if nearest.alive() and distance_xz(hero.position,nearest.position)<1.6:
				var aim:=Vector2(nearest.position.x-hero.position.x,nearest.position.z-hero.position.z)
				if aim.length()>.01:hero.land_direction=aim.normalized();hero.visual.rotation.y=atan2(aim.x,aim.y)
		victory=not guards[0].alive() and not guards[1].alive()
	if ability_test:
		run_ability_test(delta)
		if finish_pending:return
		axis=Vector2.ZERO;attack=false;jump=false
	var prior_swing:=hero.swing_id;var prior_state:=hero.state;var prior_position:=hero.position
	hero.advance(delta,axis,attack,jump)
	if hero.state=="swim" and not hero.can_aim():no_aim_in_water=true
	if not auto_mode:
		if hero.sprint_ticks>=10 and input_smoke and not sprint_logged:
			sprint_logged=true;print("OS_SPRINT_PROGRESS ",hero.sprint_ticks)
		if sprint_logged and not hero.sprint_requested and axis.length()>.90 and hero.state=="land":
			sprint_release_ticks+=1
			if sprint_release_ticks>=10 and not sprint_release_logged:
				sprint_release_logged=true;print("OS_SPRINT_RELEASED")
		if hero.state=="bow_aim" and hero.aim_charge>=.45 and input_smoke and not bow_held_logged:
			bow_held_logged=true;print("OS_BOW_HELD");request_capture("bow-nocked-aim")
		if input_smoke and hero.state=="bow_aim" and hero.aim_gait.active and distance_xz(hero.position,prior_position)>.004:
			for key:int in [KEY_W,KEY_S,KEY_A,KEY_D]:
				if not bool(held.get(key,false)):continue
				var name:=OS.get_keycode_string(key).to_lower()
				aim_walk_input_ticks[name]=int(aim_walk_input_ticks.get(name,0))+1
				if int(aim_walk_input_ticks[name])==18:
					print("OS_AIM_WALK_",name.to_upper());request_capture("bow-walk-"+name)
		if is_instance_valid(crosshair):
			crosshair.visible=hero.state=="bow_aim"
			crosshair.position=(get_viewport().get_visible_rect().size-crosshair.size)*.5
			if crosshair.visible:
				aim_center_frames+=1
				if input_smoke and aim_motion_pixels>150.0:
					var bin:=int(fposmod(orbit_camera.view_yaw,TAU)/TAU*8.0)
					if not aim_sweep_captures.has(bin):
						aim_sweep_captures[bin]=true
						request_capture("bow-orbit-"+str(bin))
				if input_smoke and hero.view_aim_yaw_bins.size()>=7 and aim_motion_pixels>=1900.0 and not has_meta("os_aim_sweep_logged"):
					set_meta("os_aim_sweep_logged",true);print("OS_AIM_SWEEP_DONE ",hero.view_aim_yaw_bins.size())
		sync_pointer_owner()
		if input_smoke and aim_capture_test_recovered and not aim_capture_view_moved and hero.state=="bow_aim":
			if absf(angle_difference(aim_capture_yaw,orbit_camera.view_yaw))>.12 and absf(aim_capture_pitch-orbit_camera.view_pitch)>.035:
				aim_capture_view_moved=true;print("OS_AIM_CAMERA_MOVED_AFTER_RESTORE")
		if axis.length()>.05 and prior_state in ["land","wade","swim"] and hero.state in ["land","wade","swim"]:
			manual_move_ticks+=1
			manual_move_m+=distance_xz(hero.position,prior_position)
		if not manual_started:idle_before_input_m=maxf(idle_before_input_m,distance_xz(hero.position,manual_start))
		if input_smoke and manual_move_m>1.2 and not logged_move:
			logged_move=true;print("OS_MOVE_PROGRESS ",manual_move_m)
		if hero.swing_id!=prior_swing and action_swings.has(action_source):
			action_swings[action_source]+=1;pending_attack=0.0
			if input_smoke:print("OS_ATTACK_STARTED ",action_source," swing=",hero.swing_id)
		if hero.state=="jump" and prior_state!="jump":
			manual_jump_count+=1;pending_jump=0
			if input_smoke:print("OS_JUMP_STARTED")
		if input_smoke and prior_state.begins_with("attack") and hero.state=="land":print("OS_ATTACK_RECOVERED ",action_source)
		if input_smoke and prior_state=="jump" and hero.state!="jump":print("OS_JUMP_COMPLETED ",hero.jump_peak)
		if is_instance_valid(fps_label):fps_label.text=str(Engine.get_frames_per_second())+" FPS"
		if is_instance_valid(manual_hint):
			manual_hint.text="VICTORY  /  R to restart" if victory else ("DEFEATED  /  R to restart" if not hero.alive() else ("Cross the river and defeat the little fox." if not guards[0].alive() else "Move toward the slime. J / mouse to attack."))
	for e:Creature in guards:guard_input(e,delta)
	# Both participants are advanced before resolving contacts. No scripted HP edits or kill timers.
	for e:Creature in guards:
		hit_attempt(e,hero)
		hit_attempt(hero,e)
	if hero.entered_water and water_entry_t<0.0:water_entry_t=total_time
	if hero.exited_water and dry_exit_t<0.0:dry_exit_t=total_time
	life.update(delta);whitewater.update(delta);update_sparks(delta)
	if auto_mode:update_camera(delta)
	update_fx();archery.update(delta)
	if hero.state=="swim" and hero.swimming_mode=="sprint_stroke":
		wake_a.scale*=Vector3(1.25,1.0,1.65);wake_b.scale*=Vector3(1.25,1.0,1.65)
	if input_smoke and archery.fired>0 and not has_meta("os_arrow_logged"):
		set_meta("os_arrow_logged",true);print("OS_BOW_FIRED");request_capture("bow-release")
	status_label.text=("AUTO  /  " if auto_mode else "MANUAL  /  ")+(("TREAD WATER" if hero.swimming_mode=="tread" else ("SWIM SPRINT" if hero.swimming_mode=="sprint_stroke" else "SWIM")) if hero.state=="swim" else ("SPRINT" if hero.state=="land" and hero.locomotion_mode=="sprint" else hero.state.to_upper()))+"  •  "+hero.active_clip
	battle_hud.text="HERO %d/%d     GUARDS %d/2    %s"%[hero.hp,hero.max_hp,defeat_order.size(),"VICTORY" if victory else ("DEFEATED" if not hero.alive() else phase.replace("_"," ").to_upper())]
	if physics_ms.size()<30000:physics_ms.append(float(Time.get_ticks_usec()-tick_start)/1000.0)
	if input_smoke and total_time>65.0:finish_input_smoke();return
	if automated and (total_time>55.0 or not hero.alive()):
		print("BATTLE_TIMEOUT phase=",phase," hero=",hero.position," hp=",hero.hp," guards=",guards[0].hp,",",guards[1].hp," attempts=",JSON.stringify(swing_attempts))
		write_battle_report(false)
		get_tree().quit(4)
func finish_battle()->void:
	if capture_path!="" and capture_count<capture_requested.size():return
	finish_pending=true
	write_battle_report(true)
func write_battle_report(completed:bool)->void:
	var valid_events:bool=true
	var keys:Dictionary={}
	var health:Dictionary={"hero":100,"guard_a":64,"guard_b":64}
	var min_contact:float=999.0;var max_contact:float=-999.0
	for e:Dictionary in combat_events:
		var key:=str(e["from"])+":"+str(e["swing"])+":"+str(e["to"])
		var target:String=e["to"]
		if keys.has(key) or int(e["before"])!=int(health[target]) or int(e["after"])!=maxi(0,int(e["before"])-int(e["damage"])):valid_events=false
		if float(e["range_m"])>Melee.RANGE or float(e["blade_gap_m"])>float(e["contact_limit_m"]) or not contact_active(e["clip"],e["normalized_time"]):valid_events=false
		keys[key]=true;health[target]=e["after"]
		min_contact=minf(min_contact,float(e["blade_gap_m"]));max_contact=maxf(max_contact,float(e["blade_gap_m"]))
	var life_result:=life.report()
	var motion:=hero.audit.report()
	var depth:=sample_depth_geometry()
	var pose:=hero.swim_audit.report()
	var creature_reports:Array[Dictionary]=[guards[0].report(),guards[1].report()]
	var abilities:=hero.abilities_report()
	var checks:Dictionary={
		"completed":completed and phase=="done",
		"two_enemies":guards.size()==2 and guards[0].hp==0 and guards[1].hp==0 and guards[0].death_finished and guards[1].death_finished,
		"mutual_combat":guards[0].hit_count>=1 and guards[1].hit_count>=1 and hero.hit_count>=4 and hero.hits_received>=2 and hero.hp>0 and hero.hp<hero.max_hp,
		"valid_hit_ledger":valid_events and keys.size()==combat_events.size() and int(health["hero"])==hero.hp and int(health["guard_a"])==guards[0].hp and int(health["guard_b"])==guards[1].hp,
		"ordered_encounters":defeat_order==["guard_a","guard_b"] and near_done_t>0 and water_entry_t>near_done_t and dry_exit_t>water_entry_t and far_done_t>dry_exit_t,
		"attacks_and_rig":hero.attack_count>=4 and hero.attack_drift<.06 and hero.audit.live_severe==0 and hero_hit_clips.size()>=2,
		"distinct_creatures":guards[0].species=="slime" and guards[1].species=="fox" and guards[0].pose_motion>.01 and guards[1].pose_motion>.01 and guards[0].source_ok and guards[1].source_ok and guards[0].contact_samples>100 and guards[1].contact_samples>100,
		"telegraph_and_hitstop":guards[0].telegraph_frames>10 and guards[1].telegraph_frames>10 and hitstop_count==combat_events.size() and hitstop_frames>=hitstop_count*2 and hitstop_frames<=hitstop_count*4,
		"creature_motion":guards[0].attack_displacement>.10 and guards[1].attack_displacement>.10 and guards[0].max_wet_depth<.08 and guards[1].max_wet_depth<.08,
		"jump_swim":hero.jump_peak>.55 and hero.water_contact and hero.swim_distance>3.0 and hero.swim_bone_motion>.02 and hero.swim_entries==1 and hero.swim_exits==1,
		"shore_quality":hero.shore_exit_count==1 and hero.wade_seen and hero.shore_hazard_frames==0 and hero.shore_dry_geometry_frames==0 and hero.max_dry_swim_frames==0 and hero.swim_audit.live_bad==0 and hero.exited_water,
		"depth":bool(depth["pass"]),
		"aquatic_life":bool(life_result["pass"]),
		"shore_whitewater":bool(whitewater.report()["pass"]),
		"water_idle":hero.tread_stable_samples>=12 and hero.tread_max_pitch<.28 and hero.tread_head_clearance>.10 and hero.tread_bad_frames==0 and hero.tread_resume_count>=1 and no_aim_in_water,
		"water_sprint":hero.swim_sprint_ticks>=15 and hero.swim_normal_ticks>=30 and hero.swim_sprint_seen>=1 and hero.swim_sprint_released>=1 and float(abilities["swim_sprint_speed_mps"])>float(abilities["swim_normal_speed_mps"])*1.35,
		"cute_source_derivative":guards[1].cute_bones.size()==2 and guards[0].cute_palette_surfaces>0 and guards[1].cute_palette_surfaces>0,
		"death_smoke_cleanup":guards[0].death_cleanup_ok() and guards[1].death_cleanup_ok(),
		"captures":capture_path=="" or capture_count==19
	}
	var ok:bool=true
	for k:String in checks:ok=ok and bool(checks[k])
	var report:Dictionary={"checks":checks,"time_s":total_time,"phase":phase,"phases":phase_log,"hero_hp":hero.hp,"hero_hits":hero.hit_count,"hero_received":hero.hits_received,"enemy_hp":[guards[0].hp,guards[1].hp],"enemy_hits":[guards[0].hit_count,guards[1].hit_count],"defeat_order":defeat_order,"near_defeat_s":near_done_t,"water_entry_s":water_entry_t,"dry_exit_s":dry_exit_t,"far_defeat_s":far_done_t,"max_blade_gap_m":max_contact,"min_blade_gap_m":min_contact,"hit_events":combat_events,"swing_attempts":swing_attempts,"river_life":life_result,"jump_m":hero.jump_peak,"swim_distance_m":hero.swim_distance,"shore_hazard_frames":hero.shore_hazard_frames,"swim_pose_penetration_frames":hero.swim_audit.live_bad,"captures":capture_count,"props":prop_count,"reverse":travel_sign<0}
	report["abilities"]=abilities;report["shore_whitewater"]=whitewater.report();report["creatures"]=creature_reports;report["hitstop_count"]=hitstop_count;report["hitstop_frames"]=hitstop_frames;report["hero_hit_clips"]=hero_hit_clips;report["attack_blends"]=hero.attack_blends
	report["timing"]={"benchmark":benchmark,"render_wall":frame_stats(frame_ms),"physics_cpu":frame_stats(physics_ms),"renderer":RenderingServer.get_current_rendering_method(),"gpu":RenderingServer.get_video_adapter_name()}
	print("BATTLE_RESULT ",JSON.stringify(report)," PASS=",ok)
	var args:=OS.get_cmdline_user_args();var idx:=args.find("--report")
	if idx>=0 and idx+1<args.size():
		var f:=FileAccess.open(args[idx+1],FileAccess.WRITE)
		if f!=null:f.store_string(JSON.stringify(report,"  "))
		var stem:String=args[idx+1].get_basename()
		for item:Array in [["-shore.json",hero.shore_trace],["-motion.json",motion],["-swim-pose.json",pose],["-depth.json",depth],["-enemy-motion.json",creature_reports]]:
			var detail:=FileAccess.open(stem+str(item[0]),FileAccess.WRITE)
			if detail!=null:detail.store_string(JSON.stringify(item[1],"  "))
	if completed:get_tree().quit(0 if ok else 1)
