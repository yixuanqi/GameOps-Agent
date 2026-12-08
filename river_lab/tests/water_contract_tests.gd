extends SceneTree
const Water=preload("res://scripts/river_water_profile.gd")
var failed:int=0
var total:int=0
func check(ok:bool,name:String)->void:
	total+=1
	if not ok:failed+=1
	print("WATER_RULE ", "PASS" if ok else "FAIL"," ",name)
func old_state(previous:String,d:float,_forward:float,_gap:float,y:float,vy:float,area:bool,_frames:int)->String:
	# Reproduction of V0.2 advance predicate (including its broad-phase dependence).
	if previous=="swim":
		if not area and -d> -0.25:return "land"
		return "swim"
	if area and y<=0.35 and d>0.55 and vy<=0:return "swim"
	return "land"
func policy(previous:String,d:float,f:float,g:float,y:float,vy:float,a:bool,frames:int)->String:
	if "--legacy-policy" in OS.get_cmdline_user_args():return old_state(previous,d,f,g,y,vy,a,frames)
	return Water.state_for(previous,d,f,g,y,vy,a,frames)
func _initialize()->void:
	check(policy("land",2.2,2.0,1.0,0.2,-1.0,true,0)=="swim","deep descent enters")
	check(policy("land",2.2,2.0,1.0,1.8,-1.0,true,0)!="swim","airborne above surface")
	check(policy("land",0.6,0.6,0.0,0.2,-1.0,true,0)=="wade","shallow water not swim")
	check(policy("swim",0.65,0.4,0.1,0.4,0.0,true,3)=="wade","leave swim despite stale area overlap")
	check(policy("swim",0.0,0.0,0.05,0.9,0.0,true,0)=="land","hard dry guard immediate")
	check(policy("swim",0.8,0.9,0.3,0.1,0.0,true,1)=="swim","hysteresis no chatter")
	check(policy("wade",0.85,0.95,0.05,0.1,0.0,true,0)=="wade","exit band cannot reenter")
	check(policy("wade",1.25,1.3,0.3,0.2,-0.1,true,0)=="swim","deep water reentry")
	check(policy("swim",1.8,1.7,0.6,0.1,0.0,false,0)=="swim","single broad-phase dropout not exit")
	check(policy("land",0.0,0.0,0.0,0.9,0.0,true,0)=="land","dry area false positive")
	var min_center:float=999
	for z:int in range(-20,21):
		min_center=minf(min_center,Water.depth(Water.center(z),z))
	check(min_center>=2.4,"continuous deep center channel")
	check(Water.depth(Water.center(0)+5.5,0)<0.5,"shallow shore")
	print("WATER_RULE_SUMMARY total=",total," failed=",failed)
	quit(0 if failed==0 else 1)
