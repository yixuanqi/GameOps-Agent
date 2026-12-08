extends SceneTree
const R=preload("res://scripts/melee_rules.gd")
var total:int=0
var failed:int=0
func check(ok:bool,label:String)->void:
	total+=1
	if not ok:failed+=1
	print("MELEE_RULE ","PASS" if ok else "FAIL"," ",label)
func _initialize()->void:
	var o:=Vector3.ZERO;var f:=Vector3(0,0,1);var hit:=Vector3(0,0,1.25);var clip:="1H_Melee_Attack_Stab"
	check(R.contact(o,f,hit,.45,clip,false,false,true)=="hit","valid active facing target")
	check(R.contact(o,f,hit,.15,clip,false,false,true)=="inactive","windup cannot damage")
	check(R.contact(o,f,hit,.9,clip,false,false,true)=="inactive","recovery cannot damage")
	check(R.contact(o,f,Vector3(0,0,3),.45,clip,false,false,true)=="range","out of reach")
	check(R.contact(o,f,Vector3(0,0,-1.25),.45,clip,false,false,true)=="facing","behind attacker")
	check(R.contact(o,f,Vector3(1.25,0,0),.45,clip,false,false,true)=="facing","side target")
	check(R.contact(o,f,hit,.45,clip,true,false,true)=="obstructed","solid obstruction")
	check(R.contact(o,f,hit,.45,clip,false,true,true)=="duplicate","one hit per swing")
	check(R.contact(o,f,hit,.45,clip,false,false,false)=="dead","dead target cannot be damaged")
	check(R.contact(o,f,Vector3(0,1.1,1.25),.45,clip,false,false,true)=="height","height separation")
	print("MELEE_RULE_SUMMARY total=",total," failed=",failed)
	quit(0 if failed==0 else 1)
