extends RefCounted
# Gameplay melee hit volume. Conservative capsule/range + cone, not exact sword mesh intersection.
const RANGE:float=1.72
const DOT_MIN:float=0.48
const HEIGHT_LIMIT:float=0.70
static func active(clip:String,t:float)->bool:
	if clip=="1H_Melee_Attack_Stab":return t>=0.32 and t<=0.64
	return t>=0.25 and t<=0.64
static func contact(origin:Vector3,forward:Vector3,target:Vector3,normalized_time:float,clip:String,blocked:bool,already_hit:bool,alive:bool)->String:
	if not alive:return "dead"
	if already_hit:return "duplicate"
	if not active(clip,normalized_time):return "inactive"
	if blocked:return "obstructed"
	if absf(target.y-origin.y)>HEIGHT_LIMIT:return "height"
	var to:=Vector3(target.x-origin.x,0,target.z-origin.z)
	if to.length()>RANGE or to.length()<0.05:return "range"
	var face:=Vector3(forward.x,0,forward.z).normalized()
	if face.dot(to.normalized())<DOT_MIN:return "facing"
	return "hit"
