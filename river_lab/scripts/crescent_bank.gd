extends "res://scripts/upstream_shoal.gd"

# The centre line is shared by ground colour, terrain cuts and hoof placement.
const BANK_PATH := [Vector2(-7.18,12.32),Vector2(-7.9,12.72),Vector2(-9.2,12.98),
	Vector2(-10.55,12.58),Vector2(-11.60,11.70),Vector2(-12.12,10.58),
	Vector2(-12.12,9.43),Vector2(-11.60,8.42),Vector2(-10.65,7.60),Vector2(-9.55,7.02)]
const DRINK := Vector2(-6.95,11.75)
enum Visit { POND, OUTBOUND, REST, INBOUND, DRINK_EDGE }
var visit := Visit.POND
var waypoint := 0
var dwell := 0.
var player_seen := false
var drink_pending := false
var drink_observed := false
var pond_clips_ready := false

func in_bank(x:float,z:float)->bool:
	return x >= -14 and x <= -6 and z >= 6 and z <= 15

func bank_distance(p:Vector2)->float:
	var distance:=INF
	for i in range(1,BANK_PATH.size()):
		var near_point:=Geometry2D.get_closest_point_to_segment(p,BANK_PATH[i-1],BANK_PATH[i])
		distance=minf(distance,p.distance_to(near_point))
	return distance

func h(x:float,z:float)->float:
	var base:=super.h(x,z)
	if not in_bank(x,z):return base
	var p:=Vector2(x,z)
	var dip:float=smoothstep(9.1,11.2,-x)*(1.-smoothstep(.92,2.25,bank_distance(p)))
	# The inward shoulder separates the old direct path from this hollow.
	var shoulder:=Vector2((x+10.25)/1.25,(z-10.25)/2.10).length()
	return lerpf(base,.23,dip)+.44*(1.-smoothstep(.12,1.,shoulder))

func surface_y(x:float,z:float)->float:
	if not in_bank(x,z):return super.surface_y(x,z)
	var a:=floorf(x)
	var b:=floorf(z)
	var u:=x-a
	var v:=z-b
	if u+v<=1.:return h(a,b)+(h(a+1,b)-h(a,b))*u+(h(a,b+1)-h(a,b))*v
	return h(a+1,b+1)+(h(a,b+1)-h(a+1,b+1))*(1.-u)+(h(a+1,b)-h(a+1,b+1))*(1.-v)

func land_color(x:float,z:float)->Color:
	var color:=super.land_color(x,z)
	if not in_bank(x,z):return color
	var distance:=bank_distance(Vector2(x,z))
	return color.lerp(Color("#c7b887"),.83*(1.-smoothstep(.46,1.14,distance)))

func place(role:String,x:float,z:float,height:float,angle:float,variation:int)->void:
	if in_bank(x,z) and bank_distance(Vector2(x,z))<1.9:
		rejected+=1
		return
	super.place(role,x,z,height,angle,variation)

func reed_anchor(point:Vector2)->Vector2:
	return point

func _ready()->void:
	super._ready()
	if not scene_ok:return
	# Soft reed fans occupy the shoulders only. No movement or hard camera body.
	for point: Vector2 in [Vector2(-8.90,14.05),Vector2(-9.95,11.49),Vector2(-10.62,11.05),Vector2(-11.01,10.45),Vector2(-10.99,9.83),Vector2(-13.25,10.7),Vector2(-12.89,8.42),Vector2(-9.65,11.12),Vector2(-10.13,10.95),Vector2(-10.40,10.60),Vector2(-10.57,10.16),Vector2(-10.58,9.71),Vector2(-10.36,9.25),Vector2(-8.77,7.28),Vector2(-8.69,7.12),Vector2(-8.67,7.40)]:
		var fan:=Node3D.new()
		add_child(fan)
		fan.position=ground(reed_anchor(point))
		for i in range(4):
			var theta:=i*2.4+point.x
			var inner:=1.-smoothstep(.65,2.08,point.distance_to(Vector2(-10.25,10.30)))
			var tall:=.75+.24*cos(i*1.3)+1.40*inner
			if point.y<7.5:tall=1.38+.08*i
			var foot:=Vector3(.17*cos(theta),0,.17*sin(theta))
			if point.y<7.5:foot*=.50
			var stalk:=box(fan,Vector3(.044,tall,.052),foot+Vector3.UP*(tall*.46),"#84984f")
			stalk.rotation.z=.12*cos(theta)
			if i%2==0:
				var tip:=foot+Vector3(-.06*tall*cos(theta),tall*.91,0)
				oval(fan,tip,Vector3(.075,.17,.075),"#ab8657").rotation.z=stalk.rotation.z
			var leaf:=oval(fan,foot+Vector3(.11*cos(theta),tall*.55,.11*sin(theta)),Vector3(.14+.11*inner,tall*.84,.11+.065*inner),"#a7b867")
			if point.y<7.5:leaf.scale*=Vector3(1.25,1.,1.25)
			leaf.rotation.z=.29*cos(theta)
			leaf.rotation.x=.29*sin(theta)
		orbit_camera.register_prop(fan,"bush")
	resident_clips.play("Graze",.2)
	pond_clips_ready=true

func start_pond_drink()->void:
	drink_pending=true
	drink_observed=false
	if visit==Visit.POND:
		change_visit(Visit.DRINK_EDGE)
	elif visit==Visit.OUTBOUND:
		begin_return()

func change_visit(next:Visit)->void:
	visit=next
	dwell=0.
	resident_clips.play("Graze" if visit in [Visit.POND,Visit.REST] else "Walk",.19)

func begin_return()->void:
	waypoint=maxi(0,waypoint-1)
	change_visit(Visit.INBOUND)

func step_to(target:Vector2,delta:float)->bool:
	var here:=Vector2(pond_resident.position.x,pond_resident.position.z)
	var next:=here.move_toward(target,.96*delta)
	var travel:=next-here
	if travel.length_squared()>.000001:
		pond_resident.rotation.y=lerp_angle(pond_resident.rotation.y,atan2(travel.x,travel.y),minf(1.,delta*7.))
	pond_resident.position=ground(next)
	return next.distance_to(target)<.007

func _physics_process(delta:float)->void:
	super._physics_process(delta)
	if not pond_clips_ready:return
	dwell+=delta
	var player:=Vector2(hero.position.x,hero.position.z)
	var close_to_pond:bool=player.distance_to(BANK_PATH[0])<4.7 and player.y>11.25
	match visit:
		Visit.POND:
			if channel_repaired and not drink_observed:
				pond_resident.rotation.y=lerp_angle(pond_resident.rotation.y,-2.80,minf(1.,delta*5.))
				if resident_clips.current_animation=="Graze" and Vector2(pond_resident.position.x,pond_resident.position.z).distance_to(DRINK)<.025 and resident_clips.current_animation_position>=3.2 and resident_clips.current_animation_position<4.25:
					drink_observed=true
					if test_trace:print("CRESCENT_DRINK ",pond_resident.position)
			if not close_to_pond:player_seen=false
			if close_to_pond and not player_seen and dwell>1.5 and (not channel_repaired or drink_observed):
				player_seen=true
				waypoint=0
				change_visit(Visit.OUTBOUND)
		Visit.OUTBOUND:
			if step_to(BANK_PATH[waypoint],delta):
				waypoint+=1
				if waypoint==BANK_PATH.size():change_visit(Visit.REST)
		Visit.REST:
			if dwell>3.5 or drink_pending:begin_return()
		Visit.INBOUND:
			if step_to(BANK_PATH[waypoint],delta):
				waypoint-=1
				if waypoint<0:change_visit(Visit.DRINK_EDGE if channel_repaired else Visit.POND)
		Visit.DRINK_EDGE:
			if step_to(DRINK,delta):
				drink_pending=false
				drink_observed=false
				change_visit(Visit.POND)
