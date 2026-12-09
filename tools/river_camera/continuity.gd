extends Node
# Diagnostic viewport shares the world and skeletons with the real camera.
# The normal window never renders the coloured copies or the foot probes.
const DIAG := 1 << 19
const HERO := 1 << 18
var vp: SubViewport
var view: Camera3D
var live: Camera3D
var world
var points: Array[MeshInstance3D] = []
var log_file: FileAccess
var directory: String
var count := 0
var worst_score:=INF

func setup(scene, folder: String):
	world=scene
	directory=folder
	live=world.orbit_camera.camera
	live.cull_mask &= ~DIAG
	vp=SubViewport.new()
	vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
	vp.size=Vector2i(320,180)
	vp.world_3d=live.get_world_3d()
	add_child(vp)
	view=Camera3D.new()
	view.cull_mask=(live.cull_mask & ~HERO) | DIAG
	vp.add_child(view)
	view.make_current()
	var teal:=StandardMaterial3D.new()
	teal.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	teal.albedo_color=Color.CYAN
	for node in world.hero.visual.find_children("*","MeshInstance3D",true,false):
		var src:=node as MeshInstance3D
		var copy:=MeshInstance3D.new()
		copy.mesh=src.mesh
		copy.skin=src.skin
		var skel:=src.get_node_or_null(src.skeleton)
		src.add_child(copy)
		if skel: copy.skeleton=copy.get_path_to(skel)
		copy.layers=DIAG
		copy.material_override=teal
		copy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		src.layers=HERO
	var pink:=StandardMaterial3D.new()
	pink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	pink.albedo_color=Color.MAGENTA
	for i in range(8):
		var mi:=MeshInstance3D.new()
		var mesh:=SphereMesh.new()
		mesh.radius=.048
		mesh.height=.025
		mi.mesh=mesh
		mi.material_override=pink
		mi.layers=DIAG
		mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		points.append(mi)
	log_file=FileAccess.open(directory+"/continuity.csv",FileAccess.WRITE)
	log_file.store_line("ms,x,z,hero_pixels,local_ground_points")
	RenderingServer.frame_pre_draw.connect(prepare_frame)
	RenderingServer.frame_post_draw.connect(read_frame)

func prepare_frame():
	if world.hero.position.x < 4.5: return
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	view.global_transform=live.global_transform
	view.fov=live.fov
	view.near=live.near
	var p:Vector3=world.hero.global_position
	for i in range(8):
		var direction:=Vector2.from_angle(i*TAU/8.0)*.55
		var x:=p.x+direction.x
		var z:=p.z+direction.y
		var ray:=PhysicsRayQueryParameters3D.create(Vector3(x,p.y+1.0,z),Vector3(x,p.y-3.0,z),1,[world.hero.get_rid()])
		var support:Dictionary=world.get_world_3d().direct_space_state.intersect_ray(ray)
		points[i].visible=not support.is_empty()
		if points[i].visible: points[i].global_position=support.position+Vector3.UP*.025

func read_frame():
	if vp.render_target_update_mode!=SubViewport.UPDATE_ALWAYS or world.hero.position.x<5.5: return
	var img:=vp.get_texture().get_image()
	if img==null: return
	if count==20 or count%120==119: img.save_png(directory+"/diagnostic-%05d.png"%count)
	var ground:=0
	for point in points:
		if not point.visible or view.is_position_behind(point.global_position): continue
		var pix:=Vector2i(view.unproject_position(point.global_position))
		if not Rect2i(Vector2i.ZERO,img.get_size()).has_point(pix): continue
		var c:=img.get_pixelv(pix)
		if c.r>.65 and c.b>.65 and c.g<.4: ground+=1
	img.resize(80,45,Image.INTERPOLATE_NEAREST)
	var visible:=0
	for y in range(45):
		for x in range(80):
			var c:=img.get_pixel(x,y)
			if c.r<.25 and c.g>.75 and c.b>.75: visible+=1
	var score:=minf(float(visible)/5.0,float(ground)/2.0)
	if score<worst_score:
		worst_score=score
		root_image().save_png(directory+"/worst-clean.png")
		vp.get_texture().get_image().save_png(directory+"/worst-id.png")
	log_file.store_csv_line(PackedStringArray([Time.get_ticks_msec(),world.hero.position.x,world.hero.position.z,visible,ground]))
	log_file.flush()
	count+=1

func root_image()->Image:
	return get_tree().root.get_texture().get_image()
