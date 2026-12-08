extends "res://scripts/river_scene.gd"
# V0.6 creature encounter scene; V0.4 and V0.5 remain unchanged regression targets.
const Fighter=preload("res://scripts/battle_hero_v06.gd")
const Creature=preload("res://scripts/creature_enemy.gd")
const Life=preload("res://scripts/river_life_v06.gd")
const Melee=preload("res://scripts/melee_rules.gd")
const CONTACT_LIMIT:float=.22
var hero:Fighter
var guards:Array[Creature]=[]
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
	super.place(role,x,z,height,angle,variation)
func land_color(x:float,z:float)->Color:
	var col:=super.land_color(x,z)
	for i in range(2):
		var d:=Vector2(x,z).distance_to(encounter_point(i))
		if d<3.0:col=col.lerp(Color("#b4b27d"),(1.0-d/3.0)*.33)
	return col
func _ready()->void:
	super._ready()
	if not visual_ready:return
	hero=player as Fighter
	if hero==null or not hero.configure("hero",100,34,Color.WHITE) or not hero.tune_combat():
		push_error("Battle hero setup failed");get_tree().quit(2);return
	for i in range(2):
		var e:=Creature.new();e.name="WaterSlime" if i==0 else "RiverOtter";add_child(e)
		var p:=encounter_point(i)
		e.setup("slime" if i==0 else "otter","guard_a" if i==0 else "guard_b",Vector3(p.x,surface_y(p.x,p.y)+(.56 if i==0 else .52),p.y))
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
	scene_ok=true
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
		if d<6.0 and visible_target(e,hero):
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
	if clip in ["Slime_Bounce","Otter_Pounce"]:return t>=.30 and t<=.64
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
	var event:Dictionary={"time":total_time,"from":a.fighter_id,"to":b.fighter_id,"swing":a.swing_id,"clip":clip,"normalized_time":t,"range_m":distance_xz(a.position,b.position),"blade_gap_m":gap,"contact_limit_m":limit,"contact_method":"actual_sword_vertices_vs_creature_ellipsoid" if a==hero else "animated_creature_vertices_vs_hero_capsule","before":change["before"],"after":change["after"],"damage":change["damage"],"reaction":change["reaction"],"same_dry_bank":true,"crossed_river":hero.exited_water}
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
		if phase=="river_rapids":focus=life.rock_positions[0]
		focus.y=0.0
		var wanted:=focus+Vector3(-2.20,2.65,3.2)
		wanted.y=maxf(wanted.y,surface_y(wanted.x,wanted.z)+.8)
		if phase_time<.06:camera.position=wanted
		else:camera.position=camera.position.lerp(wanted,minf(1.0,delta*8.0))
		camera.look_at(focus);return
	super.update_camera(delta)
func _unhandled_input(event:InputEvent)->void:
	if automated:return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode==KEY_M:
			if auto_mode:auto_mode=false
			else:get_tree().reload_current_scene()
		if event.physical_keycode==KEY_R:get_tree().reload_current_scene()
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
		life.update(delta);update_sparks(delta);update_camera(delta)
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
				if phase_time>1.25:request_capture("08-swim")
				if phase_time>3.10:change_phase("exit")
			"exit":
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
		axis=Input.get_vector("move_left","move_right","move_forward","move_back")
		attack=Input.is_action_just_pressed("attack");jump=Input.is_action_just_pressed("jump")
		if attack and hero.state=="land":
			var nearest:Creature=guards[0] if distance_xz(hero.position,guards[0].position)<distance_xz(hero.position,guards[1].position) else guards[1]
			if nearest.alive() and distance_xz(hero.position,nearest.position)<1.6:hero.face(nearest.position)
		victory=not guards[0].alive() and not guards[1].alive()
	hero.advance(delta,axis,attack,jump)
	for e:Creature in guards:guard_input(e,delta)
	# Both participants are advanced before resolving contacts. No scripted HP edits or kill timers.
	for e:Creature in guards:
		hit_attempt(e,hero)
		hit_attempt(hero,e)
	if hero.entered_water and water_entry_t<0.0:water_entry_t=total_time
	if hero.exited_water and dry_exit_t<0.0:dry_exit_t=total_time
	life.update(delta);update_sparks(delta);update_camera(delta);update_fx()
	status_label.text=("AUTO  /  " if auto_mode else "MANUAL  /  ")+hero.state.to_upper()+"  •  "+hero.active_clip
	battle_hud.text="HERO %d/%d     GUARDS %d/2    %s"%[hero.hp,hero.max_hp,defeat_order.size(),"VICTORY" if victory else ("DEFEATED" if not hero.alive() else phase.replace("_"," ").to_upper())]
	if physics_ms.size()<30000:physics_ms.append(float(Time.get_ticks_usec()-tick_start)/1000.0)
	if automated and (total_time>45.0 or not hero.alive()):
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
	var checks:Dictionary={
		"completed":completed and phase=="done",
		"two_enemies":guards.size()==2 and guards[0].hp==0 and guards[1].hp==0 and guards[0].death_finished and guards[1].death_finished,
		"mutual_combat":guards[0].hit_count>=1 and guards[1].hit_count>=1 and hero.hit_count>=4 and hero.hits_received>=2 and hero.hp>0 and hero.hp<hero.max_hp,
		"valid_hit_ledger":valid_events and keys.size()==combat_events.size() and int(health["hero"])==hero.hp and int(health["guard_a"])==guards[0].hp and int(health["guard_b"])==guards[1].hp,
		"ordered_encounters":defeat_order==["guard_a","guard_b"] and near_done_t>0 and water_entry_t>near_done_t and dry_exit_t>water_entry_t and far_done_t>dry_exit_t,
		"attacks_and_rig":hero.attack_count>=4 and hero.attack_drift<.06 and hero.audit.live_severe==0 and hero_hit_clips.size()>=2,
		"distinct_creatures":guards[0].species=="slime" and guards[1].species=="otter" and guards[0].pose_motion>1.0 and guards[1].pose_motion>1.0 and guards[0].contact_samples>100 and guards[1].contact_samples>100,
		"telegraph_and_hitstop":guards[0].telegraph_frames>10 and guards[1].telegraph_frames>10 and hitstop_count==combat_events.size() and hitstop_frames>=hitstop_count*2 and hitstop_frames<=hitstop_count*4,
		"creature_motion":guards[0].attack_displacement>.10 and guards[1].attack_displacement>.10 and guards[0].max_wet_depth<.08 and guards[1].max_wet_depth<.08,
		"jump_swim":hero.jump_peak>.55 and hero.water_contact and hero.swim_distance>3.0 and hero.swim_bone_motion>.02 and hero.swim_entries==1 and hero.swim_exits==1,
		"shore_quality":hero.shore_exit_count==1 and hero.wade_seen and hero.shore_hazard_frames==0 and hero.shore_dry_geometry_frames==0 and hero.max_dry_swim_frames==0 and hero.swim_audit.live_bad==0 and hero.exited_water,
		"depth":bool(depth["pass"]),
		"aquatic_life":bool(life_result["pass"]),
		"captures":capture_path=="" or capture_count==16
	}
	var ok:bool=true
	for k:String in checks:ok=ok and bool(checks[k])
	var report:Dictionary={"checks":checks,"time_s":total_time,"phase":phase,"phases":phase_log,"hero_hp":hero.hp,"hero_hits":hero.hit_count,"hero_received":hero.hits_received,"enemy_hp":[guards[0].hp,guards[1].hp],"enemy_hits":[guards[0].hit_count,guards[1].hit_count],"defeat_order":defeat_order,"near_defeat_s":near_done_t,"water_entry_s":water_entry_t,"dry_exit_s":dry_exit_t,"far_defeat_s":far_done_t,"max_blade_gap_m":max_contact,"min_blade_gap_m":min_contact,"hit_events":combat_events,"swing_attempts":swing_attempts,"river_life":life_result,"jump_m":hero.jump_peak,"swim_distance_m":hero.swim_distance,"shore_hazard_frames":hero.shore_hazard_frames,"swim_pose_penetration_frames":hero.swim_audit.live_bad,"captures":capture_count,"props":prop_count,"reverse":travel_sign<0}
	report["creatures"]=creature_reports;report["hitstop_count"]=hitstop_count;report["hitstop_frames"]=hitstop_frames;report["hero_hit_clips"]=hero_hit_clips;report["attack_blends"]=hero.attack_blends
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
