extends Node
# Diagnostic viewport shares the world and skeletons with the real camera.
# The normal window never renders the coloured copies or the foot probes.
const DIAG := 1 << 19
const HERO := 1 << 18
var vp: SubViewport
var view: Camera3D
var live: Camera3D
var world
var ground_id:ShaderMaterial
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
	# Draw the real terrain and the five inlaid bank treads in the diagnostic
	# viewport. Only fragments inside a foot-sized neighbourhood change colour.
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec2 foot_xz;
varying vec3 position_world;
void vertex(){position_world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	float d=distance(position_world.xz,foot_xz);
	ALBEDO=(d>.18 && d<.75)?vec3(1.,0.,1.):vec3(.12,.12,.12);
}
"""
	ground_id=ShaderMaterial.new()
	ground_id.shader=shader
	for node in world.get_children():
		var src:=node as MeshInstance3D
		if not src or not src.mesh: continue
		var bounds:=src.get_aabb()
		var tread:=src.mesh is ArrayMesh and bounds.position.x>5.4 and bounds.end.x<8.0 and bounds.position.z>4.0 and bounds.end.z<6.6
		if src.name!="FacetedTerrain" and not tread: continue
		var copy:=MeshInstance3D.new()
		copy.mesh=src.mesh
		src.add_child(copy)
		copy.layers=DIAG
		copy.material_override=ground_id
		copy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		src.layers=HERO
	log_file=FileAccess.open(directory+"/continuity.csv",FileAccess.WRITE)
	log_file.store_line("ms,x,z,hero_pixels,ground_pixels,ground_block,chest_reference")
	RenderingServer.frame_pre_draw.connect(prepare_frame)
	RenderingServer.frame_post_draw.connect(read_frame)

func prepare_frame():
	if world.hero.position.x < 4.5: return
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	view.global_transform=live.global_transform
	view.fov=live.fov
	view.near=live.near
	var p:Vector3=world.hero.global_position
	ground_id.set_shader_parameter("foot_xz",Vector2(p.x,p.z))

func read_frame():
	if vp.render_target_update_mode!=SubViewport.UPDATE_ALWAYS or world.hero.position.x<5.5: return
	var img:=vp.get_texture().get_image()
	if img==null: return
	if count==20 or count%120==119: img.save_png(directory+"/diagnostic-%05d.png"%count)
	img.resize(160,90,Image.INTERPOLATE_NEAREST)
	var visible:=0
	var ground:=0
	var block:=false
	var prev_row:=PackedByteArray()
	prev_row.resize(160)
	for y in range(90):
		var left:=false
		var up_left:=false
		for x in range(160):
			var c:=img.get_pixel(x,y)
			if c.r<.25 and c.g>.75 and c.b>.75: visible+=1
			var on_ground:=c.r>.72 and c.g<.25 and c.b>.72
			if on_ground:
				ground+=1
				if left and up_left and prev_row[x]!=0: block=true
			up_left=prev_row[x]!=0
			prev_row[x]=int(on_ground)
			left=on_ground
	var chest:Vector3=world.hero.audit.pos("chest")
	var torso:=false
	if not view.is_position_behind(chest):
		var centre:=Vector2i(view.unproject_position(chest)*.5)
		for dy in range(-2,3):
			for dx in range(-2,3):
				var sample:=centre+Vector2i(dx,dy)
				if not Rect2i(Vector2i.ZERO,img.get_size()).has_point(sample): continue
				var c:=img.get_pixelv(sample)
				if c.r<.25 and c.g>.75 and c.b>.75: torso=true
	var score:=minf(float(visible)/20.0,float(ground)/20.0) if block and torso else 0.0
	if score<worst_score:
		worst_score=score
		root_image().save_png(directory+"/worst-clean.png")
		vp.get_texture().get_image().save_png(directory+"/worst-id.png")
	log_file.store_csv_line(PackedStringArray([Time.get_ticks_msec(),world.hero.position.x,world.hero.position.z,visible,ground,int(block),int(torso)]))
	log_file.flush()
	count+=1

func root_image()->Image:
	return get_tree().root.get_texture().get_image()
