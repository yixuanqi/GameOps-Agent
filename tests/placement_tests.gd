extends SceneTree
const Rules=preload("res://scripts/placement_rules.gd")
var failed:int=0
var total:int=0
func _initialize()->void:
	var occupied:Array[Vector3]=[Vector3(0,0,1)]
	check(absf(Rules.triangle_height(0,2,4,10,0.25,0.25)-1.5)<0.001,"lower triangle contact")
	check(absf(Rules.triangle_height(0,2,4,10,0.75,0.75)-6.5)<0.001,"upper triangle contact")
	check(Rules.clearance(Vector2(1.2,0),0.6,20,20,occupied,0.1,0.5)=="overlap","overlapping footprint rejected")
	check(Rules.clearance(Vector2(20,0),0.6,1.0,20,occupied,0.1,0.5)=="route","walkable corridor protected")
	check(Rules.clearance(Vector2(20,0),0.6,20,7.0,occupied,0.1,0.5)=="water","water clearance")
	check(Rules.clearance(Vector2(20,0),0.6,20,20,occupied,0.8,0.5)=="slope","steep footprint rejected")
	check(Rules.clearance(Vector2(20,0),0.6,20,20,occupied,0.1,0.5)=="","valid footprint")
	if "--force-red" in OS.get_cmdline_user_args():check(false,"intentional failure")
	print("PLACEMENT_TEST total=",total," failed=",failed)
	quit(0 if failed==0 else 1)
func check(ok:bool,description:String)->void:
	total+=1
	if not ok:failed+=1
	print("RULE ", "PASS" if ok else "FAIL"," ",description)
