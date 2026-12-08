extends "res://scripts/battle_hero_v06.gd"
# New ability layer, only used by playable scene. Keep old controller physics and audits.
const AimGait=preload("res://scripts/aim_lower_body.gd")
var aim_gait:=AimGait.new()
var legacy_aim_slide:bool=false
# Opt-in comparison in the normal scene; keep the shipped gait as default.
const AimLayerV094=preload("res://scripts/aim_animation_layer.gd")
const V094_CLIPS:Dictionary={"forward":"Walking_A","backward":"Walking_Backwards",
	"left":"Running_Strafe_Left","right":"Running_Strafe_Right"}
var aim_layer_v094:=AimLayerV094.new()
var use_aim_v094:bool=false
var use_aim_v094_contact:bool=true
var aim_v094_animated_ticks:int=0
const TREAD:String="River_Tread_Authored"
const AIM:String="River_Bow_Aim"
const RELEASE:String="River_Bow_Release"
const WALK_SPEED:float=3.8
const SPRINT_SPEED:float=6.2
var sprint_requested:bool=false
const SWIM_SPEED:float=2.35
const SWIM_SPRINT_SPEED:float=3.65
var swim_sprint_ticks:int=0
var swim_normal_ticks:int=0
var swim_sprint_distance:float=0.0
var swim_normal_distance:float=0.0
var swim_sprint_seen:int=0
var swim_sprint_released:int=0
var locomotion_mode:String="idle"
var swimming_mode:String="stroke"
var still_water_time:float=0
var tread_samples:int=0
var tread_stable_samples:int=0
var tread_bad_frames:int=0
var tread_max_pitch:float=0
var tread_head_clearance:float=999
var tread_resume_count:int=0
var sprint_ticks:int=0
var normal_ticks:int=0
var sprint_distance:float=0
var normal_distance:float=0
var aim_target:Vector3=Vector3.ZERO
var aim_charge:float=0
var aim_starts:int=0
var aim_cancels:int=0
var shots_requested:int=0
var shot_pending:Dictionary={}
var bow_drawn:bool=false
var bow_release_pending:bool=false
var bow_pose_bad:int=0
var bow_pose_samples:int=0
var ability_admission:Dictionary={}
var aim_alignment_samples:int=0
var aim_alignment_fallbacks:int=0
var aim_alignment_peak:float=0.0
var view_aim_active:bool=false
var view_aim_forward:=Vector3.FORWARD
var view_stance_offset:float=0.0
var view_facing_samples:int=0
var view_facing_bad:int=0
var view_facing_min_dot:float=1.0
var view_arrow_min_dot:float=1.0
var view_arrow_backwards:int=0
var view_target_min_m:float=999.0
var view_alignment_bad:int=0
var view_aim_yaw_bins:Dictionary={}
func set_view_aim(target:Vector3,forward:Vector3)->void:
	aim_target=target
	view_aim_forward=Vector3(forward.x,0,forward.z).normalized()
	view_aim_active=true
func view_stance_yaw()->float:
	return atan2(view_aim_forward.x,view_aim_forward.z)+view_stance_offset
func measure_view_aim()->void:
	if not view_aim_active:return
	var f:=forward_vector()
	f.y=0
	var dot_value:=f.normalized().dot(view_aim_forward)
	view_facing_samples+=1
	view_facing_min_dot=minf(view_facing_min_dot,dot_value)
	if dot_value<.45:view_facing_bad+=1
	var bin:=int(fposmod(atan2(view_aim_forward.x,view_aim_forward.z),TAU)/TAU*8.0)
	view_aim_yaw_bins[bin]=true
	var target_dot:float=(aim_target-global_position).dot(view_aim_forward)
	view_target_min_m=minf(view_target_min_m,target_dot)
	var rest:=audit.pos("hand.l")+Vector3.UP*.052
	var draw:=audit.pos("hand.r")
	var arrow:=rest-draw
	var center:=draw+arrow.normalized()*maxf(.83,arrow.length()+.13)*.5
	var flat:=Vector3(arrow.x,0,arrow.z).normalized()
	var arrow_dot:=flat.dot(view_aim_forward)
	view_arrow_min_dot=minf(view_arrow_min_dot,arrow_dot)
	if arrow_dot<0.0:view_arrow_backwards+=1
	if rad_to_deg(arrow.normalized().angle_to(launch_direction(center)))>15.0:view_alignment_bad+=1
func tune_combat()->bool:
	if not super.tune_combat():return false
	for clip:String in [TREAD,AIM,RELEASE]:
		if not anim.has_animation(clip):
			push_error("Missing dedicated ability clip "+clip);return false
		anim.get_animation(clip).loop_mode=Animation.LOOP_LINEAR if clip==TREAD else Animation.LOOP_NONE
		var r:=swim_audit.scan(clip)
		ability_admission[clip]=r
		if not bool(r.get("valid",false)) or int(r.get("penetration_frames",1))!=0:
			push_error("Ability pose rejected "+clip+" "+str(r.get("min_core_clearance_m")));return false
	anim.stop();skeleton.reset_bone_poses()
	anim.play(AIM,0.0);anim.advance(0);anim.seek(.45,true);skeleton.force_update_all_bone_transforms()
	if not aim_gait.setup(self,skeleton,visual):push_error("Aim lower-body rig admission failed");return false
	legacy_aim_slide="--legacy-aim-slide" in OS.get_cmdline_user_args()
	use_aim_v094=not legacy_aim_slide and "--aim-v094" in OS.get_cmdline_user_args()
	use_aim_v094_contact=not "--aim-v094-no-contact" in OS.get_cmdline_user_args()
	if use_aim_v094 and not aim_layer_v094.setup(skeleton,anim,V094_CLIPS):
		push_error("V0.9.4 aim preview requires the four imported directional clips")
		return false
	anim.stop();skeleton.reset_bone_poses()
	active_clip="";play_clip("Idle");anim.advance(0)
	return true
func land_move_speed()->float:
	return SPRINT_SPEED if sprint_requested else WALK_SPEED
func update_land_pose(dir:Vector2)->void:
	if state=="land" and dir.length()>.12:
		locomotion_mode="sprint" if sprint_requested else "run"
		play_clip("Running_A",.10)
		anim.speed_scale=1.45 if sprint_requested else 1.0
	else:
		locomotion_mode="wade" if state=="wade" else "idle"
		super.update_land_pose(dir)
		anim.speed_scale=1.0
func begin_swim()->void:
	swimming_mode="stroke";still_water_time=0
	super.begin_swim()
func swim_move_speed(dir:Vector2)->float:
	return SWIM_SPRINT_SPEED if sprint_requested and dir.length()>.12 and state=="swim" else SWIM_SPEED
func swim_target_height(floor_y:float,dir:Vector2)->float:
	# Upright treading target keeps head above surface without floating feet on the bed.
	var y:float=.09 if dir.length()<.06 else WATER_Y-.015
	return maxf(y,floor_y+HALF+.025)
func update_swim_pose(delta:float,dir:Vector2)->void:
	var previous:=swimming_mode
	if dir.length()<.06:
		still_water_time+=delta
		anim.speed_scale=1.0
		if still_water_time>=.08:
			if swimming_mode!="tread":
				swimming_mode="tread";play_clip(TREAD,.10)
			visual.rotation.x=lerpf(visual.rotation.x,.06,minf(1.0,delta*13.0))
		else:super.update_swim_pose(delta,dir)
	else:
		still_water_time=0
		if swimming_mode=="tread":
			tread_resume_count+=1;play_clip("River_Swim_Authored",.12)
		swimming_mode="sprint_stroke" if sprint_requested and dir.length()>.12 else "stroke"
		if previous!="sprint_stroke" and swimming_mode=="sprint_stroke":swim_sprint_seen+=1
		super.update_swim_pose(delta,dir)
		anim.speed_scale=1.55 if swimming_mode=="sprint_stroke" else 1.0
	if previous=="sprint_stroke" and swimming_mode!="sprint_stroke":swim_sprint_released+=1
func can_aim()->bool:
	return hp>0 and state=="land" and is_on_floor() and Water.depth(position.x,position.z)<=Water.DRY_DEPTH
func set_aim_target(target:Vector3)->void:
	aim_target=target
func begin_bow(target:Vector3)->bool:
	if not can_aim():return false
	aim_gait.reset();aim_layer_v094.reset()
	view_aim_active=false
	# Choose the side-on stance once from the actual left/right grip positions.
	var left_x:float=visual.to_local(audit.pos("hand.l")).x
	var right_x:float=visual.to_local(audit.pos("hand.r")).x
	view_stance_offset=deg_to_rad(-50.0 if left_x>right_x else 50.0)
	aim_target=target;aim_charge=0;aim_starts+=1;bow_drawn=true
	input_buffer=0;velocity=Vector3.ZERO
	transition("bow_aim");audit.set_equipped(false)
	play_clip(AIM,.10)
	return true
func release_bow()->bool:
	if state!="bow_aim" or not bow_drawn:return false
	bow_drawn=false;bow_release_pending=true
	transition("bow_release");play_clip(RELEASE,.055)
	return true
func cancel_bow()->void:
	if bow_drawn or state in ["bow_aim","bow_release"]:aim_cancels+=1
	aim_gait.reset();aim_layer_v094.reset()
	view_aim_active=false
	bow_drawn=false;bow_release_pending=false;shot_pending.clear()
	if state in ["bow_aim","bow_release"]:
		transition("land");audit.set_equipped(true);play_clip("Idle",.10)
func take_damage(amount:int,source:String)->Dictionary:
	cancel_bow()
	return super.take_damage(amount,source)
func launch_direction(origin:Vector3)->Vector3:
	var d:=aim_target-origin
	if d.length()<.25:d=Vector3(land_direction.x,0,land_direction.y)*8.0
	var v:=d.normalized()*lerpf(14.0,25.0,aim_charge)
	v.y+=minf(2.1,d.length()*.15)
	return v.normalized()
func rotate_bone_to(bone:int,from:Vector3,to:Vector3)->void:
	if from.length_squared()<.00000001 or to.length_squared()<.00000001:return
	var q:=Quaternion(from.normalized(),to.normalized())
	var parent:=skeleton.get_bone_parent(bone)
	var parent_q:=Quaternion.IDENTITY
	if parent>=0:parent_q=skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone,(parent_q.inverse()*q*parent_q*skeleton.get_bone_pose_rotation(bone)).normalized())
	skeleton.force_update_all_bone_transforms()
func solve_arm(side:String,target_world:Vector3,pole_style:int=0)->void:
	var wrist:int=audit.indices["hand."+side]
	var lower:int=audit.indices["lowerarm."+side]
	var upper:=skeleton.get_bone_parent(lower)
	if upper<0:return
	var a:=skeleton.get_bone_global_pose(upper).origin
	var b:=skeleton.get_bone_global_pose(lower).origin
	var c:=skeleton.get_bone_global_pose(wrist).origin
	var l1:=a.distance_to(b);var l2:=b.distance_to(c)
	if l1<.0001 or l2<.0001:return
	var t:=skeleton.to_local(target_world)-a
	if t.length()<.0001:return
	var dir:=t.normalized()
	var epsilon:=minf(l1,l2)*.015
	var dist:=clampf(t.length(),absf(l1-l2)+epsilon,l1+l2-epsilon)
	var along:float=(l1*l1-l2*l2+dist*dist)/(2.0*dist)
	var bend:Vector3=(b-a)-dir*(b-a).dot(dir)
	if pole_style>0:
		# Use the actual shoulder side and a low elbow pole instead of folding toward the helmet.
		var outward:=skeleton.to_global(a)-global_position
		outward.y=0.0
		var pole:=outward.normalized()+Vector3.DOWN*(.65 if pole_style==1 else .15)
		if pole_style==2:pole+=Vector3(land_direction.x,0,land_direction.y)*.50
		var local:=skeleton.global_basis.inverse()*pole
		bend=local-dir*local.dot(dir)
	if bend.length_squared()<.00000001:bend=dir.cross(Vector3.UP)
	if bend.length_squared()<.00000001:bend=dir.cross(Vector3.RIGHT)
	var elbow:=a+dir*along+bend.normalized()*sqrt(maxf(0.0,l1*l1-along*along))
	rotate_bone_to(upper,b-a,elbow-a)
	var actual_elbow:=skeleton.get_bone_global_pose(lower).origin
	var actual_hand:=skeleton.get_bone_global_pose(wrist).origin
	rotate_bone_to(lower,actual_hand-actual_elbow,a+dir*dist-actual_elbow)
func align_bow_pose(delta:float)->void:
	# Aim pose uses real skinned joints, not an arrow detached from the two hands.
	var rest:=audit.pos("hand.l")+Vector3.UP*.052
	var draw:=audit.pos("hand.r")
	var d:=rest-draw
	if d.length()<.05:return
	var desired:=launch_direction(rest)
	var horizontal:=Vector2(d.x,d.z)
	var aim_horizontal:=Vector2(desired.x,desired.z)
	if not view_aim_active and horizontal.length()>.03 and aim_horizontal.length()>.03:
		var correction:=angle_difference(atan2(horizontal.x,horizontal.y),atan2(aim_horizontal.x,aim_horizontal.y))
		visual.rotation.y+=clampf(correction,-delta*28.0,delta*28.0)
		skeleton.force_update_all_bone_transforms()
	rest=audit.pos("hand.l")+Vector3.UP*.052;draw=audit.pos("hand.r")
	var middle:Vector3=(rest+draw)*.5
	var original_length:float=clampf(rest.distance_to(draw),.27,.65)
	var saved:Dictionary={}
	for side:String in ["l","r"]:
		var lower:int=audit.indices["lowerarm."+side]
		var upper:=skeleton.get_bone_parent(lower)
		saved[lower]=skeleton.get_bone_pose_rotation(lower)
		if upper>=0:saved[upper]=skeleton.get_bone_pose_rotation(upper)
	var best:Dictionary={}
	var best_angle:float=999.0
	# Low aim needs both hands below the helmet; choose among real reachable stance centers
	# and outward elbow poles. No pose is accepted with distal head penetration.
	var flat:=Vector3(desired.x,0,desired.z).normalized()
	var centers:Array[Vector3]=[middle,middle+Vector3.DOWN*.12,middle+Vector3.DOWN*.22,middle+Vector3.DOWN*.12+flat*.16,middle+Vector3.DOWN*.28+flat*.10,middle+flat*.20]
	if desired.y<-.25:
		centers=[middle+Vector3.DOWN*.14,middle+Vector3.DOWN*.24,middle+Vector3.DOWN*.18+flat*.12,middle,middle+Vector3.DOWN*.31,middle+flat*.18]
	if view_aim_active:
		# Search around the real upper-body reach, never rotate the actor to satisfy IK.
		var chest:=audit.pos("chest")
		centers.append_array([chest+flat*.12+Vector3.DOWN*.15,chest+flat*.23+Vector3.DOWN*.10,chest+flat*.08+Vector3.DOWN*.26,chest+flat*.22+Vector3.DOWN*.25])
	var solved:bool=false
	for center_candidate:Vector3 in centers:
		for pole:int in [0,1,2]:
			for length:float in [original_length,.42,.31,.55,.24]:
				for bone:int in saved:skeleton.set_bone_pose_rotation(bone,saved[bone])
				skeleton.force_update_all_bone_transforms()
				var wish:=launch_direction(center_candidate)
				for i:int in range(4):
					wish=launch_direction(center_candidate+wish*(.415-length*.5))
				var wanted_l:=center_candidate+wish*length*.5-Vector3.UP*.052
				var wanted_r:=center_candidate-wish*length*.5
				solve_arm("l",wanted_l,pole);solve_arm("r",wanted_r,pole)
				var actual_rest:=audit.pos("hand.l")+Vector3.UP*.052
				var actual_draw:=audit.pos("hand.r")
				var actual:=actual_rest-actual_draw
				if actual.length()<.20:continue
				var axis:=actual.normalized()
				var center:=actual_draw+axis*(maxf(.83,actual.length()+.13)*.5)
				var angle:=rad_to_deg(axis.angle_to(launch_direction(center)))
				if angle>=best_angle:continue
				var safety:=swim_audit.measure()
				if not bool(safety.get("valid",false)) or int(safety.get("inside_vertices",1))>0:continue
				best_angle=angle;best.clear()
				for bone:int in saved:best[bone]=skeleton.get_bone_pose_rotation(bone)
				if angle<3.0:solved=true;break
			if solved:break
		if solved:break
	if best.is_empty():
		aim_alignment_fallbacks+=1
		for bone:int in saved:skeleton.set_bone_pose_rotation(bone,saved[bone])
	else:
		for bone:int in best:skeleton.set_bone_pose_rotation(bone,best[bone])
		aim_alignment_samples+=1
		if state_time>.18:aim_alignment_peak=maxf(aim_alignment_peak,best_angle)
	skeleton.force_update_all_bone_transforms()
func _bow_advance(delta:float,axis:Vector2)->void:
	sim_time+=delta;state_time+=delta
	var direction:=Vector2(aim_target.x-position.x,aim_target.z-position.z)
	if direction.length()>.08:
		land_direction=direction.normalized()
		# The two-hand constraint below owns the visual archery stance yaw.
	if view_aim_active:
		land_direction=Vector2(view_aim_forward.x,view_aim_forward.z)
		visual.rotation.y=view_stance_yaw()
	visual.rotation.x=0
	var move:=axis.limit_length(1.0)*1.10 if state=="bow_aim" else Vector2.ZERO
	var next:=position+Vector3(move.x,0,move.y)*delta
	if Water.depth(next.x,next.z)>Water.DRY_DEPTH:move=Vector2.ZERO
	velocity.x=move.x;velocity.z=move.y;velocity.y=0 if is_on_floor() else velocity.y-11*delta
	var previous_position:=global_position
	move_and_slide()
	if Water.depth(position.x,position.z)>Water.DRY_DEPTH:
		cancel_bow();return
	if state=="bow_aim":aim_charge=minf(1.0,aim_charge+delta/.65)
	if use_aim_v094 and state=="bow_aim":
		# A completed held-bow clip may not write again. Never blend on top of last frame's overlay.
		for bone:int in aim_gait.neutral_rotations:
			skeleton.set_bone_pose_rotation(bone,aim_gait.neutral_rotations[bone])
	anim.advance(delta);skeleton.force_update_all_bone_transforms()
	var displacement:=global_position-previous_position
	if use_aim_v094:
		if state=="bow_aim" and is_on_floor():
			var planar_speed:=Vector3(displacement.x,0,displacement.z)/maxf(delta,.001)
			var local:=visual.global_basis.orthonormalized().inverse()*planar_speed
			aim_layer_v094.apply(delta,Vector2(local.x,local.z))
			if use_aim_v094_contact:aim_gait.correct_imported_contact(delta,displacement,true)
			if planar_speed.length()>.05 and aim_layer_v094.weight>0:aim_v094_animated_ticks+=1
		else:
			aim_layer_v094.reset();aim_gait.correct_imported_contact(delta,Vector3.ZERO,false)
	elif not legacy_aim_slide:
		aim_gait.apply(delta,displacement,state=="bow_aim" and is_on_floor())
	if state=="bow_aim" or bow_release_pending:
		align_bow_pose(delta)
		measure_view_aim()
	var audit_pose:=swim_audit.measure()
	bow_pose_samples+=1
	if int(audit_pose.get("inside_vertices",1))>0:bow_pose_bad+=1
	if state=="bow_release" and bow_release_pending and state_time>=.07:
		bow_release_pending=false;shots_requested+=1
		shot_pending={"target":aim_target,"charge":aim_charge,"number":shots_requested}
	if state=="bow_release" and state_time>=.40:
		aim_gait.reset();aim_layer_v094.reset()
		view_aim_active=false
		transition("land");audit.set_equipped(true);play_clip("Idle",.10)
	record_frame()
func advance(delta:float,axis:Vector2,attack:bool,jump:bool)->void:
	if state in ["bow_aim","bow_release"]:
		_bow_advance(delta,axis);return
	var before:=position;var previous:=state
	super.advance(delta,axis,attack,jump)
	if previous=="land" and state=="land" and axis.length()>.90:
		var distance:=Vector2(position.x-before.x,position.z-before.z).length()
		if sprint_requested:sprint_ticks+=1;sprint_distance+=distance
		else:normal_ticks+=1;normal_distance+=distance
	if previous=="swim" and state=="swim" and axis.length()>.90:
		var moved:=Vector2(position.x-before.x,position.z-before.z).length()
		if swimming_mode=="sprint_stroke":swim_sprint_ticks+=1;swim_sprint_distance+=moved
		else:swim_normal_ticks+=1;swim_normal_distance+=moved
	if state=="swim" and swimming_mode=="tread":
		tread_samples+=1
		var pose:=swim_audit.measure()
		if int(pose.get("inside_vertices",1))>0:tread_bad_frames+=1
		if still_water_time>=.30:
			tread_stable_samples+=1;tread_max_pitch=maxf(tread_max_pitch,absf(visual.rotation.x))
			var height:=audit.pos("head").y-WATER_Y
			tread_head_clearance=minf(tread_head_clearance,height)
func pop_shot()->Dictionary:
	var s:=shot_pending.duplicate(true);shot_pending.clear();return s
func abilities_report()->Dictionary:
	return {"aim_v094_preview":use_aim_v094,"aim_v094_animated_ticks":aim_v094_animated_ticks,"aim_gait":aim_gait.report(),"view_facing_samples":view_facing_samples,"view_facing_bad":view_facing_bad,"view_facing_min_dot":view_facing_min_dot,"view_arrow_min_dot":view_arrow_min_dot,"view_arrow_backwards":view_arrow_backwards,"view_target_min_m":view_target_min_m,"view_alignment_bad":view_alignment_bad,"view_aim_yaw_bins":view_aim_yaw_bins.size(),"aim_alignment_samples":aim_alignment_samples,"aim_alignment_fallbacks":aim_alignment_fallbacks,"aim_alignment_peak_deg":aim_alignment_peak,"swim_sprint_ticks":swim_sprint_ticks,"swim_normal_ticks":swim_normal_ticks,"swim_sprint_speed_mps":swim_sprint_distance*60/maxi(swim_sprint_ticks,1),"swim_normal_speed_mps":swim_normal_distance*60/maxi(swim_normal_ticks,1),"swim_sprint_seen":swim_sprint_seen,"swim_sprint_released":swim_sprint_released,"tread_samples":tread_samples,"tread_stable_samples":tread_stable_samples,"tread_bad_frames":tread_bad_frames,"tread_max_pitch_rad":tread_max_pitch,"tread_head_clearance_m":tread_head_clearance,"tread_resume_count":tread_resume_count,"sprint_ticks":sprint_ticks,"normal_ticks":normal_ticks,"sprint_speed_mps":sprint_distance*60/maxi(sprint_ticks,1),"normal_speed_mps":normal_distance*60/maxi(normal_ticks,1),"aim_starts":aim_starts,"aim_cancels":aim_cancels,"shots_requested":shots_requested,"bow_pose_bad_frames":bow_pose_bad,"bow_pose_samples":bow_pose_samples,"clip_admission":ability_admission}
