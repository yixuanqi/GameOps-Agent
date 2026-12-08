extends RefCounted
# V0.9.3 lower-body layer: actual ankle targets and alternating world-space
# support/swing phases. No root motion, no changes to arm animation tracks.
const Contact=preload("res://scripts/boot_ground_contact.gd")
const STEP_DISTANCE:float=.24
const LIFT:float=.115
const MAX_PELVIS_DROP:float=.24
const SIDES:Array[String]=["l","r"]
var actor:CharacterBody3D
var sk:Skeleton3D
var visual:Node3D
var neutral_rotations:Dictionary={}
var neutral_foot_basis:Dictionary={}
var neutral_offsets:Array[Vector3]=[]
var ankle_clearances:Array[float]=[]
var legs:Array[Dictionary]=[]
var anchors:Array[Vector3]=[]
var previous_feet:Array[Vector3]=[]
var active:bool=false
var swing:int=-1
var next_leg:int=0
var swing_time:float=0.0
var swing_duration:float=.30
var swing_from:=Vector3.ZERO
var swing_to:=Vector3.ZERO
var visual_y:float=0.0
var crouch:float=0.0
var movement_frames:int=0
var stance_samples:int=0
var stance_slip:float=0.0
var stance_peak:float=0.0
var plant_error_sum:float=0.0
var max_plant_error:float=0.0
var max_lift:float=0.0
var steps:Array[int]=[0,0]
var settle_frames:int=0
var travel:float=0.0
var max_ankle_delta:float=0.0
var trace:Array[Dictionary]=[]
var contact:=Contact.new()
var legacy_sole:bool=false
var sole_samples:int=0
var sole_penetration_frames:int=0
var sole_float_frames:int=0
var sole_min:float=999.0
var sole_support_max:float=0.0
var sole_support_sum:float=0.0
var pelvis_max_drop:float=0.0
var leg_reach_clamps:int=0
var active_support:int=-1
var idle_grounding:bool=false
var idle_samples:int=0
func setup(body:CharacterBody3D,rig:Skeleton3D,model_root:Node3D)->bool:
	actor=body;sk=rig;visual=model_root;visual_y=visual.position.y
	legacy_sole="--legacy-aim-sole" in OS.get_cmdline_user_args()
	if not contact.setup(body,rig,model_root):return false
	sk.force_update_all_bone_transforms()
	for side:String in SIDES:
		var thigh:=sk.find_bone("upperleg."+side)
		var shin:=sk.find_bone("lowerleg."+side)
		var foot:=sk.find_bone("foot."+side)
		if thigh<0 or shin<0 or foot<0:return false
		if sk.get_bone_parent(shin)!=thigh or sk.get_bone_parent(foot)!=shin:return false
		legs.append({"thigh":thigh,"shin":shin,"foot":foot})
		var toe:=sk.find_bone("toes."+side)
		for bone:int in [thigh,shin,foot,toe]:
			neutral_rotations[bone]=sk.get_bone_pose_rotation(bone)
		neutral_foot_basis[foot]=sk.get_bone_global_pose(foot).basis.orthonormalized().get_rotation_quaternion()
		var local:=visual.to_local(foot_world(legs.size()-1))
		neutral_offsets.append(local)
		# Ankle reference comes from the actual admitted standing pose; actor capsule
		# extends .85m below its origin. This is not an exact sole-mesh measurement.
		ankle_clearances.append(clampf(local.y+.85,.025,.32) if legacy_sole else contact.world_clearance(legs.size()-1,foot_world(legs.size()-1)))
		anchors.append(Vector3.ZERO);previous_feet.append(Vector3.ZERO)
	return true
func foot_world(index:int)->Vector3:
	return sk.to_global(sk.get_bone_global_pose(int(legs[index]["foot"])).origin)
func ground_target(index:int,lead:Vector3=Vector3.ZERO)->Vector3:
	var p:=visual.to_global(neutral_offsets[index])+lead
	if not legacy_sole:return contact.grounded_target(index,p)
	p.y=float(actor.get("world").call("surface_y",p.x,p.z))+ankle_clearances[index]
	return p
func reset()->void:
	if is_instance_valid(visual):visual.position.y=visual_y
	active=false;swing=-1;next_leg=0;swing_time=0;crouch=0;active_support=-1;idle_grounding=false
func rotate_joint(bone:int,from:Vector3,to:Vector3)->void:
	if from.length_squared()<.00000001 or to.length_squared()<.00000001:return
	var q:=Quaternion(from.normalized(),to.normalized())
	var parent:=sk.get_bone_parent(bone)
	var parent_q:=Quaternion.IDENTITY
	if parent>=0:parent_q=sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone,(parent_q.inverse()*q*parent_q*sk.get_bone_pose_rotation(bone)).normalized())
	sk.force_update_all_bone_transforms()
func solve_leg(index:int,target:Vector3)->void:
	var leg:Dictionary=legs[index]
	var upper:int=leg["thigh"];var lower:int=leg["shin"];var foot:int=leg["foot"]
	var a:=sk.get_bone_global_pose(upper).origin
	var b:=sk.get_bone_global_pose(lower).origin
	var c:=sk.get_bone_global_pose(foot).origin
	var l1:=a.distance_to(b);var l2:=b.distance_to(c)
	if minf(l1,l2)<.0001:return
	var d:=sk.to_local(target)-a
	if d.length()<.00001:return
	var axis:=d.normalized()
	var eps:=minf(l1,l2)*.012
	var length:=clampf(d.length(),absf(l1-l2)+eps,l1+l2-eps)
	if d.length()>l1+l2:leg_reach_clamps+=1
	var along:float=(l1*l1-l2*l2+length*length)/(2.0*length)
	# Knees bend forward relative to the body, including lateral/backward steps.
	var pole:=sk.global_basis.inverse()*visual.global_basis.z.normalized()
	var bend:=pole-axis*pole.dot(axis)
	if bend.length_squared()<.00000001:bend=(b-a)-axis*(b-a).dot(axis)
	if bend.length_squared()<.00000001:bend=axis.cross(Vector3.RIGHT)
	var knee:=a+axis*along+bend.normalized()*sqrt(maxf(0,l1*l1-along*along))
	rotate_joint(upper,b-a,knee-a)
	var actual_knee:=sk.get_bone_global_pose(lower).origin
	var actual_foot:=sk.get_bone_global_pose(foot).origin
	rotate_joint(lower,actual_foot-actual_knee,a+axis*length-actual_knee)
	var parent_q:=sk.get_bone_global_pose(lower).basis.orthonormalized().get_rotation_quaternion()
	var wanted:Quaternion=neutral_foot_basis[foot] if legacy_sole else contact.target_pose_rotation(index,target)
	sk.set_bone_pose_rotation(foot,(parent_q.inverse()*wanted).normalized())
	sk.force_update_all_bone_transforms()
func start_step(index:int,v:Vector3,moving:bool)->void:
	swing=index;next_leg=1-index;swing_time=0
	swing_duration=clampf(STEP_DISTANCE/maxf(v.length(),.65),.23,.40) if moving else .20
	swing_from=anchors[index]
	swing_to=ground_target(index,v*(swing_duration+.08) if moving else Vector3.ZERO)
func fit_pelvis(targets:Array[Vector3],preferred_drop:float)->void:
	# Solve both leg reach bounds against the actual thigh/knee/ankle distances.
	# Body physics stays authoritative; only visual pelvis height is corrected.
	visual.position.y=visual_y-preferred_drop
	visual.force_update_transform();sk.force_update_all_bone_transforms()
	var extra:float=0.0
	for i:int in range(2):
		var leg:Dictionary=legs[i]
		var a:=sk.to_global(sk.get_bone_global_pose(int(leg["thigh"])).origin)
		var b:=sk.to_global(sk.get_bone_global_pose(int(leg["shin"])).origin)
		var c:=foot_world(i)
		var reach:float=(a.distance_to(b)+b.distance_to(c))*.982
		var horizontal:=Vector2(a.x-targets[i].x,a.z-targets[i].z).length()
		var vertical:float=sqrt(maxf(.0001,reach*reach-horizontal*horizontal))
		extra=maxf(extra,a.y-targets[i].y-vertical)
	var drop:float=clampf(preferred_drop+extra,0.0,MAX_PELVIS_DROP)
	visual.position.y=visual_y-drop
	visual.force_update_transform();sk.force_update_all_bone_transforms()
	pelvis_max_drop=maxf(pelvis_max_drop,drop)
func solve_contact(targets:Array[Vector3],swing_leg:int,preferred_drop:float,measure:bool=true)->void:
	var adjusted:Array[Vector3]=targets.duplicate()
	if not legacy_sole:
		fit_pelvis(adjusted,preferred_drop)
	for i:int in range(2):solve_leg(i,adjusted[i])
	if not legacy_sole:
		# Correct the final posed mesh, not just the reference ankle patch.
		for iteration:int in range(3):
			var poses:=contact.bone_poses()
			var needs:bool=false
			for i:int in range(2):
				var gap:=contact.minimum_gap(i,poses)
				if i==swing_leg:
					if gap<0.001:adjusted[i].y+=.006-gap;needs=true
				elif absf(gap-.006)>.003:
					adjusted[i].y+=clampf(.006-gap,-.12,.12);needs=true
			if not needs:break
			fit_pelvis(adjusted,preferred_drop)
			for i:int in range(2):solve_leg(i,adjusted[i])
	if not measure:return
	var final_poses:=contact.bone_poses()
	var frame_min:float=999.0
	var support_max:float=-999.0
	for i:int in range(2):
		var gap:=contact.minimum_gap(i,final_poses)
		frame_min=minf(frame_min,gap)
		if i!=swing_leg:support_max=maxf(support_max,gap)
	sole_samples+=1;sole_min=minf(sole_min,frame_min)
	sole_support_max=maxf(sole_support_max,support_max)
	sole_support_sum+=maxf(0.0,support_max)
	if frame_min<-.018:sole_penetration_frames+=1
	if support_max>.035:sole_float_frames+=1
	active_support=1-swing_leg if swing_leg>=0 else -1
func apply_idle_ground(delta:float)->void:
	# Normal idle has no locomotion phase. Use actual neutral ankle XZ and
	# solve contact without starting the aim walk or changing the source arms.
	if legacy_sole:return
	idle_grounding=true
	for bone:int in neutral_rotations:sk.set_bone_pose_rotation(bone,neutral_rotations[bone])
	sk.force_update_all_bone_transforms()
	var targets:Array[Vector3]=[ground_target(0),ground_target(1)]
	solve_contact(targets,-1,.018)
	idle_samples+=1
func apply(delta:float,displacement:Vector3,allow_move:bool)->void:
	var flat:=Vector3(displacement.x,0,displacement.z)
	var v:=flat/maxf(delta,.001)
	var moving:bool=allow_move and v.length()>.08
	if moving:
		movement_frames+=1;travel+=flat.length()
	if not active and not moving:
		if not legacy_sole:apply_idle_ground(delta)
		return
	# Always reset only lower-limb animation tracks. The bow animation may already
	# have reached its final key, so previous IK must not accumulate.
	for bone:int in neutral_rotations:sk.set_bone_pose_rotation(bone,neutral_rotations[bone])
	sk.force_update_all_bone_transforms()
	if not active:
		active=true
		for i:int in range(2):
			anchors[i]=foot_world(i);previous_feet[i]=anchors[i]
			anchors[i]=contact.grounded_target(i,anchors[i]) if not legacy_sole else Vector3(anchors[i].x,ground_target(i).y,anchors[i].z)
		start_step(next_leg,v,true)
	if moving or swing>=0:crouch=move_toward(crouch,.050,delta*.60)
	visual.position.y=visual_y-crouch;visual.force_update_transform()
	sk.force_update_all_bone_transforms()
	if swing<0:
		if moving:start_step(next_leg,v,true)
		else:
			var left_error:=Vector2(anchors[0].x-ground_target(0).x,anchors[0].z-ground_target(0).z).length()
			var right_error:=Vector2(anchors[1].x-ground_target(1).x,anchors[1].z-ground_target(1).z).length()
			if maxf(left_error,right_error)>.065:start_step(0 if left_error>right_error else 1,Vector3.ZERO,false)
			else:
				# The final stance is close to the neutral pose. Restore the original
				# pelvis height smoothly instead of abruptly snapping back.
				crouch=move_toward(crouch,0.0,delta*1.2)
				visual.position.y=visual_y-crouch;visual.force_update_transform()
				if crouch<=.001:
					active=false;settle_frames+=1;reset()
					if not legacy_sole:apply_idle_ground(delta)
					return
	var moving_leg:=swing
	var targets:Array[Vector3]=[anchors[0],anchors[1]]
	if swing>=0:
		swing_time+=delta
		var remaining:=maxf(0.0,swing_duration-swing_time)
		var desired:=ground_target(swing,v*(remaining+.08) if moving else Vector3.ZERO)
		swing_to=swing_to.lerp(desired,minf(1.0,delta*20.0))
		var t:=clampf(swing_time/swing_duration,0,1)
		var target:=swing_from.lerp(swing_to,smoothstep(0,1,t))
		var ground_y:float=contact.grounded_target(swing,target).y if not legacy_sole else float(actor.get("world").call("surface_y",target.x,target.z))+ankle_clearances[swing]
		target.y=maxf(target.y,ground_y)+LIFT*sin(t*PI)
		targets[swing]=target
		if t>=1.0:
			anchors[swing]=swing_to;targets[swing]=swing_to
			steps[swing]+=1;swing=-1
	solve_contact(targets,moving_leg,crouch)
	var actual:Array[Vector3]=[foot_world(0),foot_world(1)]
	for i:int in range(2):
		var d:=Vector2(actual[i].x-previous_feet[i].x,actual[i].z-previous_feet[i].z).length()
		max_ankle_delta=maxf(max_ankle_delta,d)
		if moving and i!=moving_leg:
			stance_samples+=1;stance_slip+=d;stance_peak=maxf(stance_peak,d)
			var error:=Vector2(actual[i].x-targets[i].x,actual[i].z-targets[i].z).length()
			plant_error_sum+=error;max_plant_error=maxf(max_plant_error,error)
		if i==moving_leg:
			var floor_y:float=contact.grounded_target(i,actual[i]).y if not legacy_sole else float(actor.get("world").call("surface_y",actual[i].x,actual[i].z))+ankle_clearances[i]
			max_lift=maxf(max_lift,actual[i].y-floor_y)
		previous_feet[i]=actual[i]
	if trace.size()<2400:
		trace.append({"root":str(actor.global_position),"left":str(actual[0]),"right":str(actual[1]),"swing":moving_leg,"moving":moving,"speed":v.length()})
func report()->Dictionary:
	return {"sole_geometry":contact.report(),"legacy_sole":legacy_sole,"sole_samples":sole_samples,"sole_penetration_frames":sole_penetration_frames,"sole_float_frames":sole_float_frames,"sole_min_gap_m":sole_min,"sole_support_max_gap_m":sole_support_max,"sole_support_mean_gap_m":sole_support_sum/maxi(sole_samples,1),"pelvis_max_drop_m":pelvis_max_drop,"leg_reach_clamps":leg_reach_clamps,"idle_samples":idle_samples,"moving_frames":movement_frames,"steps_left":steps[0],"steps_right":steps[1],"travel_m":travel,"stance_samples":stance_samples,"stance_mean_slip_per_tick_m":stance_slip/maxi(stance_samples,1),"stance_peak_slip_m":stance_peak,"mean_plant_error_m":plant_error_sum/maxi(stance_samples,1),"max_plant_error_m":max_plant_error,"max_lift_m":max_lift,"settled_count":settle_frames,"active":active,"swing":swing,"ankle_clearances_m":ankle_clearances,"max_ankle_delta_m":max_ankle_delta}
