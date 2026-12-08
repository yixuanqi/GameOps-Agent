extends RefCounted
# One authoritative terrain/depth profile in metres, sampled on the same triangles as collision.
const SIZE:float=24.0
const WATER_Y:float=0.0
const ENTER_DEPTH:float=1.15
const EXIT_DEPTH:float=0.72
const DRY_DEPTH:float=0.08
const EXIT_FRAMES:int=3
static func center(z:float)->float:
	return 0.65*sin(z*0.14)+0.25*sin(z*0.31)
static func height(x:float,z:float)->float:
	var d:=absf(x-center(z))
	var bed:= -2.65+0.08*sin(z*0.23)
	var channel:float=bed
	if d>2.30:channel=lerpf(bed,-0.85,clampf((d-2.30)/2.15,0.0,1.0))
	if d>4.45:channel=lerpf(-0.85,0.80,smoothstep(4.45,6.55,d))
	var outer:=smoothstep(10.0,23.0,d)
	var hills:=1.7+1.9*sin(z*0.13+x*0.08)*cos(x*0.13)+1.1*cos(z*0.22)
	return channel+outer*maxf(0.1,hills)+0.09*sin(z*0.29+x*0.23)*smoothstep(6.55,10.0,d)
static func surface(x:float,z:float)->float:
	var xx:=clampf(x,-SIZE,SIZE-0.001);var zz:=clampf(z,-SIZE,SIZE-0.001)
	var x0:=floorf(xx);var z0:=floorf(zz)
	var u:=xx-x0;var v:=zz-z0
	var a:=height(x0,z0);var b:=height(x0+1,z0);var c:=height(x0,z0+1);var d:=height(x0+1,z0+1)
	if u+v<=1.0:return a+(b-a)*u+(c-a)*v
	return d+(c-d)*(1.0-u)+(b-d)*(1.0-v)
static func depth(x:float,z:float)->float:
	if absf(x)>SIZE or absf(z)>SIZE:return 0.0
	return maxf(0.0,WATER_Y-surface(x,z))
static func state_for(previous:String,depth_m:float,forward_depth:float,support_gap:float,body_y:float,vertical_speed:float,broad_phase:bool,shallow_frames:int)->String:
	# Broad phase alone is never a swim or exit criterion. Immediate hard dry guard.
	if previous=="swim":
		if depth_m<=0.30:return "land" if depth_m<=DRY_DEPTH and support_gap<=0.20 else "wade"
		if shallow_frames>=EXIT_FRAMES and (depth_m<=EXIT_DEPTH or (depth_m<0.94 and forward_depth<=0.40 and support_gap<=0.22)):
			return "wade"
		return "swim"
	if broad_phase and depth_m>=ENTER_DEPTH and body_y<=WATER_Y+0.38 and vertical_speed<=0.25:return "swim"
	if depth_m<=DRY_DEPTH:return "land"
	return "wade"
