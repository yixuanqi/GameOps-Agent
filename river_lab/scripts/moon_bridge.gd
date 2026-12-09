extends "res://scripts/flour_morning.gd"

# Cross from the upstream shoal to the village side of the old channel.
const SHOAL := Vector2(8.4,26.2)
const VILLAGE := Vector2(-8.25,13.95)
const SECTIONS := 18
const WIDTH := .88
const LEAF_FIRST := 4
const LEAF_END := 6
const RAISED_ANGLE := .82
var leaf := Node3D.new()
var plate: MeshInstance3D
var sealed := false
var lowered := 0.
var partial_reported := false
var hinge_motion := AnimationPlayer.new()
var bearing := Vector3.ZERO
var tread_dir := Vector3.RIGHT

func crest(t:float) -> Vector3:
	var p:=SHOAL.lerp(VILLAGE,t)
	p.y-=1.45*sin(PI*t)
	var y:=lerpf(surface_y(SHOAL.x,SHOAL.y),surface_y(VILLAGE.x,VILLAGE.y),t)
	return Vector3(p.x,y+.045+.48*sin(PI*t),p.y)

func edge(t:float,side:float)->Vector3:
	var tangent:=crest(minf(1.,t+.002))-crest(maxf(0.,t-.002))
	return crest(t)+Vector3(-tangent.z,0,tangent.x).normalized()*side*WIDTH

func segment(i:int,parent:Node3D)->CollisionShape3D:
	var a:=float(i)/SECTIONS
	var b:=float(i+1)/SECTIONS
	var points:=PackedVector3Array()
	for y in [0.,-.19]:
		for p in [edge(a,-1),edge(b,-1),edge(b,1),edge(a,1)]:
			points.append(parent.to_local(p+Vector3.UP*y))
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in [0,1,2,0,2,3,4,6,5,4,7,6,0,4,5,0,5,1,1,5,6,1,6,2,2,6,7,2,7,3,3,7,4,3,4,0]:
		st.add_vertex(points[n])
	st.generate_normals()
	var visible:=MeshInstance3D.new()
	visible.mesh=st.commit()
	visible.material_override=mat(Color("#a97851") if i%2 else Color("#bd9367"))
	parent.add_child(visible)
	var body:=StaticBody3D.new()
	body.set_meta("mill_dry_deck",true)
	body.set_meta("shoal_support","walk")
	parent.add_child(body)
	var collision:=CollisionShape3D.new()
	var hull:=ConvexPolygonShape3D.new()
	hull.points=points
	collision.shape=hull
	body.add_child(collision)
	return collision

func reed_anchor(point:Vector2)->Vector2:
	if point.y>11.35 and point.y<13.0:
		return point+Vector2(-.20,1.95)
	if point.y>10.5 and point.y<11.35 and point.x> -10.6:
		return point+Vector2(-1.65,2.85)
	return point

func _ready()->void:
	super._ready()
	add_child(leaf)
	# The rear wooden handgrips sit behind the two wheels, above grass level.
	for x:float in [-8.22,-7.58]:
		limb(self,Vector3(x,1.15,7.65),Vector3(x,1.46,8.14),.046,.052,"#8d6249")
	var first:=LEAF_FIRST
	var last:=LEAF_END
	# One rigid leaf. All its pieces share the same hinge and lock together.
	bearing=crest(float(first)/SECTIONS)
	var direction:=crest(float(last)/SECTIONS)-bearing
	leaf.position=bearing
	var closed_basis:=Basis(Vector3.UP,-atan2(direction.z,direction.x))
	leaf.basis=closed_basis
	var animation:=Animation.new()
	animation.length=1.
	var track:=animation.add_track(Animation.TYPE_ROTATION_3D)
	animation.track_set_path(track,NodePath("MoonLeaf"))
	animation.track_insert_key(track,0.,(closed_basis*Basis(Vector3.BACK,RAISED_ANGLE)).get_rotation_quaternion())
	animation.track_insert_key(track,1.,closed_basis.get_rotation_quaternion())
	var library:=AnimationLibrary.new()
	library.add_animation("lower",animation)
	leaf.name="MoonLeaf"
	add_child(hinge_motion)
	hinge_motion.add_animation_library("",library)
	for i in SECTIONS:
		var moving:=i>=first and i<last
		var collision:=segment(i,leaf if moving else self)
		if moving:
			# Fix the support in its final transform before the visual hinge moves.
			collision.get_parent().reparent(self,true)
		if moving:
			collision.add_to_group("moon_leaf_collision")
			collision.disabled=true
	# Rounded pale wood on both cheeks makes the moving nose visible from the side.
	for side:float in [-1.,1.]:
		var nose:=leaf.to_local(edge(float(last)/SECTIONS,side*.90))
		oval(leaf,nose+Vector3.UP*.045,Vector3(.28,.17,.17),"#e4c494")
	for t:float in [.12,.68,.85]:
		for side:float in [-1.,1.]:
			var top:=edge(t,side)-Vector3.UP*.20
			var bottom:=Vector3(top.x,surface_y(top.x,top.z)-.06,top.z)
			limb(self,bottom,top,.13,.12,"#82684c")
	var start:=crest(0.)
	tread_dir=(crest(.12)-start).slide(Vector3.UP).normalized()
	plate=box(self,Vector3(1.55,.055,1.20),start+tread_dir*1.02+Vector3.UP*.11,"#d6ad77")
	plate.rotation.y=-atan2(tread_dir.z,tread_dir.x)
	hinge_motion.play("lower")
	hinge_motion.pause()
	hinge_motion.seek(0.,true)

func _physics_process(delta:float)->void:
	super._physics_process(delta)
	if not is_instance_valid(plate):return
	var offset:=hero.position-crest(0.)
	var along:=offset.dot(tread_dir)
	var across:=absf(offset.dot(tread_dir.cross(Vector3.UP)))
	var on_tread:bool=hero.is_on_floor() and across<.72 and along>.20 and along<2.10 and absf(offset.y)<1.6
	if on_tread and along>=1.64:sealed=true
	var target:=1. if sealed else (clampf((along-.20)/1.44,0.,.99) if on_tread else 0.)
	lowered=move_toward(lowered,target,delta*1.35)
	hinge_motion.seek(lowered,true)
	if OS.get_environment("RIVER_WINDOW_EVIDENCE")=="1" and not sealed:
		if not partial_reported and lowered>.16:
			partial_reported=true
			mill_event("MOON_PARTIAL")
		elif partial_reported and lowered<.025:
			partial_reported=false
			mill_event("MOON_RESTORED")
	plate.rotation.z=-.065*lowered
	if sealed and lowered>=1. and not leaf.has_meta("locked"):
		leaf.set_meta("locked",true)
		for collision in get_tree().get_nodes_in_group("moon_leaf_collision"):
			collision.set_deferred("disabled",false)
		if OS.get_environment("RIVER_WINDOW_EVIDENCE")=="1":mill_event("MOON_LOCKED")
