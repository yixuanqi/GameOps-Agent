extends "res://tests/mill_wall_seam.gd"

func run() -> void:
	change_scene_to_file(SCENE)
	await scene_changed
	await physics_frame
	await physics_frame
	mill = current_scene.find_child("OldWatermill", true, false)
	var coincident := 0
	for x: float in [-1.55, 1.55]:
		for side: float in [-1.0, 1.0]:
			for y: float in [.75, 1.25, 1.90]:
				var start := mill.to_global(Vector3(x,y,side*1.65))
				var end := mill.to_global(Vector3(x,y,side*1.49))
				var depths: Array[float] = []
				for node in mill.find_children("*","MeshInstance3D",true,false):
					var part := node as MeshInstance3D
					if not part.is_visible_in_tree(): continue
					var faces := part.mesh.get_faces()
					var local_hits: Array[float] = []
					for i in range(0,faces.size(),3):
						var hit = Geometry3D.segment_intersects_triangle(start,end,part.to_global(faces[i]),part.to_global(faces[i+1]),part.to_global(faces[i+2]))
						if hit != null:
							var depth := absf(mill.to_local(hit).z)
							if not local_hits.any(func(d): return absf(d-depth)<.0001): local_hits.append(depth)
					depths.append_array(local_hits)
				depths.sort()
				print("POST_SECTION x=",x," y=",y," side=",side," depths=",depths)
				if depths.size()==2 and absf(depths[1]-depths[0])<EPS: coincident+=1
				if depths.size()!=2 or absf(depths[0]-1.55)>EPS or absf(depths[1]-1.59)>EPS:
					faults.append("post trim or wall outside declared joint")
	var deck := current_scene.find_child("MillBridgeDeck",true,false) as StaticBody3D
	for x: float in [-6.98,6.63]:
		for z: float in [11.2,12.0,12.8]:
			var from := Vector3(x,.86,z)
			var ray := PhysicsRayQueryParameters3D.create(from,from-Vector3.UP*.25,deck.collision_layer)
			var hit := deck.get_world_3d().direct_space_state.intersect_ray(ray)
			print("BRIDGE_SUPPORT ",from," collider=",hit.get("collider")," y=",hit.get("position"))
	var cam := Camera3D.new()
	current_scene.add_child(cam)
	cam.make_current()
	var directory := OS.get_environment("POST_FRAMES")
	for i in range(25):
		var angle := lerpf(-.62,.62,float(i)/24.0)
		var target := mill.to_global(Vector3(1.55,1.3,-1.55))
		cam.global_position = target+Vector3(sin(angle)*2.5,.38,-cos(angle)*2.5)
		cam.look_at(target)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(directory+"/%03d.png"%i)!=OK:
			push_error("capture failed"); quit(2); return
	print("POST_SECTIONS samples=12 coincident=",coincident," failures=",faults.size())
	quit(0 if faults.is_empty() else 1)
