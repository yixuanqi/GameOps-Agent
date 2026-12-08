extends Resource
# Maps semantic joints to imported skeleton names. No gameplay code needs
# to know a vendor's naming scheme. Retargeting of rest axes is separate.
@export var bone_names:Dictionary={}
const LEGS:Array[String]=["LeftUpperLeg","LeftLowerLeg","LeftFoot","RightUpperLeg","RightLowerLeg","RightFoot"]
const HUMANOID:Array[String]=["Hips","Spine","Chest","Head","LeftUpperArm","LeftLowerArm","LeftHand","RightUpperArm","RightLowerArm","RightHand","LeftUpperLeg","LeftLowerLeg","LeftFoot","RightUpperLeg","RightLowerLeg","RightFoot"]
func resolve(rig:Skeleton3D,required:Array[String])->Dictionary:
	var result:Dictionary={}
	var used:Dictionary={}
	for semantic:String in required:
		if not bone_names.has(semantic):return {}
		var index:=rig.find_bone(str(bone_names[semantic]))
		if index<0 or used.has(index):return {}
		result[semantic]=index
		used[index]=true
	return result
static func kaykit()->Resource:
	var profile:Resource=load("res://character_system/rig_profile.gd").new()
	profile.bone_names={"Hips":"hips","Spine":"spine","Chest":"chest","Head":"head","LeftUpperArm":"upperarm.l","LeftLowerArm":"lowerarm.l","LeftHand":"hand.l","RightUpperArm":"upperarm.r","RightLowerArm":"lowerarm.r","RightHand":"hand.r","LeftUpperLeg":"upperleg.l","LeftLowerLeg":"lowerleg.l","LeftFoot":"foot.l","RightUpperLeg":"upperleg.r","RightLowerLeg":"lowerleg.r","RightFoot":"foot.r"}
	return profile
