extends RefCounted
# V0.9.3 lower-body layer: actual ankle targets and alternating world-space
# support/swing phases. No root motion, no changes to arm animation tracks.
const STEP_DISTANCE:float=.28
const LIFT:float=.115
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
var authored_support:int=-1
var authored_anchor:=Vector3.ZERO
var authored_contact_weight:float=0.0
var authored_contact_ticks:int=0
var authored_support_switches:int=0
var authored_previous_direction:=Vector2.ZERO
func setup(body:CharacterBody3D,rig:Skeleton3D,model_root:Node3D)->bool:
	actor=body;sk=rig;visual=model_root;visual_y=visual.position.y
	sk.force_update_all_bone_transforms()
	for side:String in SIDES:
		var thigh:=sk.find_bone("upperleg."+side)
		var shin:=sk.find_bone("lowerleg."+side)
		var foot:=sk.find_bone("foot."+side)
		if thigh<0 or shin<0 or foot<0:return false
		if sk.get_bone_parent(shin)!=thigh or sk.get_bone_parent(foot)!=shin:return false
		legs.append({"thigh":thigh,"shin":shin,"foot":foot})
		for bone:int in [thigh,shin,foot]:
			neutral_rotations[bone]=sk.get_bone_pose_rotation(bone)
		neutral_foot_basis[foot]=sk.get_bone_global_pose(foot).basis.orthonormalized().get_rotation_quaternion()
		var local:=visual.to_local(foot_world(legs.size()-1))
		neutral_offsets.append(local)
		# Ankle reference comes from the actual admitted standing pose; actor capsule
		# extends .85m below its origin. This is not an exact sole-mesh measurement.
		ankle_clearances.append(clampf(local.y+.85,.025,.32))
		anchors.append(Vector3.ZERO);previous_feet.append(Vector3.ZERO)
	return true
func foot_world(index:int)->Vector3:
	return sk.to_global(sk.get_bone_global_pose(int(legs[index]["foot"])).origin)
func ground_target(index:int,lead:Vector3=Vector3.ZERO)->Vector3:
	var p:=visual.to_global(neutral_offsets[index])+lead
	p.y=float(actor.get("world").call("surface_y",p.x,p.z))+ankle_clearances[index]
	return p
func reset()->void:
	if is_instance_valid(visual):visual.position.y=visual_y
	active=false;swing=-1;next_leg=0;swing_time=0;crouch=0
	authored_support=-1;authored_contact_weight=0.0
	authored_previous_direction=Vector2.ZERO
func rotate_joint(bone:int,from:Vector3,to:Vector3)->void:
	if from.length_squared()<.00000001 or to.length_squared()<.00000001:return
	var q:=Quaternion(from.normalized(),to.normalized())
	var parent:=sk.get_bone_parent(bone)
	var parent_q:=Quaternion.IDENTITY
	if parent>=0:parent_q=sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone,(parent_q.inverse()*q*parent_q*sk.get_bone_pose_rotation(bone)).normalized())
	sk.force_update_all_bone_transforms()
func solve_leg(index:int,target:Vector3,preserve_authored:bool=false)->void:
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
	var along:float=(l1*l1-l2*l2+length*length)/(2.0*length)
	# Knees bend forward relative to the body, including lateral/backward steps.
	var original_foot:=sk.get_bone_global_pose(foot).basis.orthonormalized().get_rotation_quaternion()
	var pole:=(b-a) if preserve_authored else sk.global_basis.inverse()*visual.global_basis.z.normalized()
	var bend:=pole-axis*pole.dot(axis)
	if bend.length_squared()<.00000001:
		var fallback:=sk.global_basis.inverse()*visual.global_basis.z.normalized() if preserve_authored else b-a
		bend=fallback-axis*fallback.dot(axis)
	if bend.length_squared()<.00000001:bend=axis.cross(Vector3.RIGHT)
	var knee:=a+axis*along+bend.normalized()*sqrt(maxf(0,l1*l1-along*along))
	rotate_joint(upper,b-a,knee-a)
	var actual_knee:=sk.get_bone_global_pose(lower).origin
	var actual_foot:=sk.get_bone_global_pose(foot).origin
	rotate_joint(lower,actual_foot-actual_knee,a+axis*length-actual_knee)
	var parent_q:=sk.get_bone_global_pose(lower).basis.orthonormalized().get_rotation_quaternion()
	var wanted:Quaternion=original_foot if preserve_authored else neutral_foot_basis[foot]
	sk.set_bone_pose_rotation(foot,(parent_q.inverse()*wanted).normalized())
	sk.force_update_all_bone_transforms()
func start_step(index:int,v:Vector3,moving:bool)->void:
	swing=index;next_leg=1-index;swing_time=0
	swing_duration=clampf(STEP_DISTANCE/maxf(v.length(),.65),.23,.40) if moving else .20
	swing_from=anchors[index]
	swing_to=ground_target(index,v*(swing_duration+.12) if moving else Vector3.ZERO)
func apply(delta:float,displacement:Vector3,allow_move:bool)->void:
	var flat:=Vector3(displacement.x,0,displacement.z)
	var v:=flat/maxf(delta,.001)
	var moving:bool=allow_move and v.length()>.08
	if moving:
		movement_frames+=1;travel+=flat.length()
	if not active and not moving:return
	# Always reset only lower-limb animation tracks. The bow animation may already
	# have reached its final key, so previous IK must not accumulate.
	for bone:int in neutral_rotations:sk.set_bone_pose_rotation(bone,neutral_rotations[bone])
	sk.force_update_all_bone_transforms()
	if not active:
		active=true
		for i:int in range(2):
			anchors[i]=foot_world(i);previous_feet[i]=anchors[i]
			anchors[i].y=ground_target(i).y
		start_step(next_leg,v,true)
	if moving or swing>=0:crouch=move_toward(crouch,.065,delta*.60)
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
					active=false;settle_frames+=1;reset();return
	var moving_leg:=swing
	var targets:Array[Vector3]=[anchors[0],anchors[1]]
	if swing>=0:
		swing_time+=delta
		var remaining:=maxf(0.0,swing_duration-swing_time)
		var desired:=ground_target(swing,v*(remaining+.12) if moving else Vector3.ZERO)
		swing_to=swing_to.lerp(desired,minf(1.0,delta*20.0))
		var t:=clampf(swing_time/swing_duration,0,1)
		var target:=swing_from.lerp(swing_to,smoothstep(0,1,t))
		target.y=maxf(target.y,float(actor.get("world").call("surface_y",target.x,target.z))+ankle_clearances[swing])+LIFT*sin(t*PI)
		targets[swing]=target
		if t>=1.0:
			anchors[swing]=swing_to;targets[swing]=swing_to
			steps[swing]+=1;swing=-1
	for i:int in range(2):solve_leg(i,targets[i])
	var actual:Array[Vector3]=[foot_world(0),foot_world(1)]
	for i:int in range(2):
		var d:=Vector2(actual[i].x-previous_feet[i].x,actual[i].z-previous_feet[i].z).length()
		max_ankle_delta=maxf(max_ankle_delta,d)
		if moving and i!=moving_leg:
			stance_samples+=1;stance_slip+=d;stance_peak=maxf(stance_peak,d)
			var error:=Vector2(actual[i].x-targets[i].x,actual[i].z-targets[i].z).length()
			plant_error_sum+=error;max_plant_error=maxf(max_plant_error,error)
		if i==moving_leg:
			var floor_y:float=float(actor.get("world").call("surface_y",actual[i].x,actual[i].z))+ankle_clearances[i]
			max_lift=maxf(max_lift,actual[i].y-floor_y)
		previous_feet[i]=actual[i]
	if trace.size()<2400:
		trace.append({"root":str(actor.global_position),"left":str(actual[0]),"right":str(actual[1]),"swing":moving_leg,"moving":moving,"speed":v.length()})
func correct_imported_contact(delta:float,displacement:Vector3,grounded:bool)->void:
	var direction:=Vector2(displacement.x,displacement.z)
	if not grounded or direction.length()/maxf(delta,.001)<.05:
		authored_support=-1;authored_contact_weight=0.0
		authored_previous_direction=Vector2.ZERO
		return
	var feet:Array[Vector3]=[foot_world(0),foot_world(1)]
	var grounds:Array[float]=[]
	for index:int in range(2):
		var p:=feet[index]
		grounds.append(float(actor.get("world").call("surface_y",p.x,p.z))+ankle_clearances[index])
	var low:int=0 if feet[0].y-grounds[0]<=feet[1].y-grounds[1] else 1
	var transfer:=authored_support<0
	if not transfer and low!=authored_support:
		# Transfer only once the authored swing visibly moves above the other foot.
		var gap:=feet[authored_support].y-grounds[authored_support]-(feet[low].y-grounds[low])
		transfer=gap>.03
	if not transfer:
		var raw:=feet[authored_support]
		# A sharp reversal or unreachable anchor releases the constraint; it never drags the character.
		transfer=Vector2(raw.x-authored_anchor.x,raw.z-authored_anchor.z).length()>.29 or (authored_previous_direction.length_squared()>0 and direction.normalized().dot(authored_previous_direction)<-.35)
	if transfer:
		authored_support=low
		authored_anchor=Vector3(feet[low].x,grounds[low],feet[low].z)
		authored_contact_weight=0.0
		authored_support_switches+=1
	authored_previous_direction=direction.normalized()
	authored_contact_weight=move_toward(authored_contact_weight,1.0,delta*15.0)
	solve_leg(authored_support,feet[authored_support].lerp(authored_anchor,authored_contact_weight),true)
	authored_contact_ticks+=1
func report()->Dictionary:
	return {"authored_contact_ticks":authored_contact_ticks,"authored_support_switches":authored_support_switches,"moving_frames":movement_frames,"steps_left":steps[0],"steps_right":steps[1],"travel_m":travel,"stance_samples":stance_samples,"stance_mean_slip_per_tick_m":stance_slip/maxi(stance_samples,1),"stance_peak_slip_m":stance_peak,"mean_plant_error_m":plant_error_sum/maxi(stance_samples,1),"max_plant_error_m":max_plant_error,"max_lift_m":max_lift,"settled_count":settle_frames,"active":active,"swing":swing,"ankle_clearances_m":ankle_clearances,"max_ankle_delta_m":max_ankle_delta}
