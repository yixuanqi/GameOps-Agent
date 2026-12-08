extends RefCounted
# Units are meters. Reject unsafe candidate before accepting a model.
static func triangle_height(h00:float,h10:float,h01:float,h11:float,u:float,v:float)->float:
	if u+v<=1.0:
		return h00+(h10-h00)*u+(h01-h00)*v
	return h11+(h01-h11)*(1.0-u)+(h10-h11)*(1.0-v)
static func overlap(a:Vector3,b:Vector3,gap:float=0.12)->bool:
	return Vector2(a.x,a.y).distance_to(Vector2(b.x,b.y)) < a.z+b.z+gap
static func clearance(center:Vector2,radius:float,route_dist:float,water_dist:float,occupied:Array[Vector3],spread:float,max_spread:float)->String:
	if route_dist<radius+1.3: return "route"
	if water_dist<radius+6.8: return "water"
	if spread>max_spread:return "slope"
	var body:=Vector3(center.x,center.y,radius)
	for other in occupied:
		if overlap(body,other):return "overlap"
	return ""
