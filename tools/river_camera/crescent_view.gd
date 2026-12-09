extends Node
# Render identity copies in the same world. Keep the actual window and gameplay materials intact.
const ID_LAYER:=1<<17
const ORIGINAL_LAYER:=1<<16
var world
var vp:=SubViewport.new()
var camera:=Camera3D.new()
var live:Camera3D
var diagnostics:String
var count:=0
var report:FileAccess

func setup(scene,folder:String):
	world=scene
	diagnostics=folder
	for layer in world.get_children():
		if layer is CanvasLayer:layer.hide()
	live=world.orbit_camera.camera
	report=FileAccess.open(folder+"/bank.csv",FileAccess.WRITE)
	report.store_line("ms,x,z,state,animal_x,animal_y,animal_z,visit,clip,clip_time,pond,mill,meal,mixes,alpaca_px,wheel_px,bowl_px,ground_px,actor_px")
	live.cull_mask &= ~ID_LAYER
	vp.size=Vector2i(320,180)
	vp.world_3d=live.get_world_3d()
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(vp)
	vp.add_child(camera)
	camera.cull_mask=(live.cull_mask & ~ORIGINAL_LAYER)|ID_LAYER
	camera.make_current()
	for node in world.pond_resident.find_children("*","MeshInstance3D",true,false):tag(node,Color.MAGENTA)
	for node in world.hero.visual.find_children("*","MeshInstance3D",true,false):tag(node,Color.CYAN)
	for node in world.bowl.get_children():
		if node is MeshInstance3D and node!=world.dough and node!=world.flour_stream:tag(node,Color.GREEN)
	for mesh in world.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh is CylinderMesh and Vector2(mesh.global_position.x+7.9,mesh.global_position.z-7.4).length()<.75:
			tag(mesh,Color.RED)
	var terrain:MeshInstance3D=world.get_node("FacetedTerrain")
	var copy:=MeshInstance3D.new()
	copy.mesh=terrain.mesh
	terrain.add_child(copy)
	copy.layers=ID_LAYER
	copy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.layers=ORIGINAL_LAYER
	var shader:=Shader.new()
	shader.code="shader_type spatial;render_mode unshaded;uniform vec2 anchor;varying vec2 p;void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}void fragment(){float d=distance(p,anchor);ALBEDO=d>.24&&d<.88?vec3(1.,1.,0.):vec3(.13);}"
	var marker:=ShaderMaterial.new()
	marker.shader=shader
	copy.material_override=marker
	RenderingServer.frame_pre_draw.connect(func():
		camera.global_transform=live.global_transform
		camera.fov=live.fov
		camera.near=live.near
		marker.set_shader_parameter("anchor",Vector2(world.hero.position.x,world.hero.position.z)))
	RenderingServer.frame_post_draw.connect(observe)

func tag(source:MeshInstance3D,color:Color):
	var copy:=MeshInstance3D.new()
	copy.mesh=source.mesh
	copy.skin=source.skin
	var skeleton:=source.get_node_or_null(source.skeleton)
	source.add_child(copy)
	if skeleton:copy.skeleton=copy.get_path_to(skeleton)
	copy.layers=ID_LAYER
	copy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	source.layers=ORIGINAL_LAYER
	var paint:=StandardMaterial3D.new()
	paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color=color
	copy.material_override=paint

func observe():
	var img:=vp.get_texture().get_image()
	if not img:return
	count+=1
	if count==12 or count%80==0:img.save_png(diagnostics+"/layers-"+str(count)+".png")
	var counts:=[0,0,0,0,0]
	for y in img.get_height():
		for x in img.get_width():
			var c:=img.get_pixel(x,y)
			if c.r>.65 and c.b>.65 and c.g<.35:counts[0]+=1
			elif c.r>.65 and c.g<.35 and c.b<.35:counts[1]+=1
			elif c.g>.65 and c.r<.35 and c.b<.35:counts[2]+=1
			elif c.r>.65 and c.g>.65 and c.b<.35:counts[3]+=1
			elif c.g>.65 and c.b>.65 and c.r<.35:counts[4]+=1
	var animal:Vector3=world.pond_resident.global_position
	var h=world.hero
	report.store_csv_line(PackedStringArray([Time.get_ticks_msec(),h.position.x,h.position.z,h.state,animal.x,animal.y,animal.z,world.visit,world.resident_clips.current_animation,world.resident_clips.current_animation_position,world.channel_repaired,world.mill_running,world.meal,world.mixes]+counts))
	report.flush()
