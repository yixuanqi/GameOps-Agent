extends SceneTree
func _initialize():call_deferred("scan")
func scan():
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await physics_frame
	var w=current_scene
	var space:PhysicsDirectSpaceState3D=w.get_world_3d().direct_space_state
	var f:=FileAccess.open(OS.get_environment("CRESCENT_SECTIONS"),FileAccess.WRITE)
	f.store_line("x,z,lateral,ground,hit,collider,body_hits")
	var capsule:=CapsuleShape3D.new()
	capsule.height=1.70
	capsule.radius=.32
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=capsule
	q.collision_mask=3
	q.exclude=[w.hero.get_rid()]
	var failures:=0
	for i in range(1,w.BANK_PATH.size()):
		var a:Vector2=w.BANK_PATH[i-1]
		var b:Vector2=w.BANK_PATH[i]
		for j in range(9):
			for offset:float in [-.65,-.33,0.,.33,.65]:
				var p:=a.lerp(b,j/8.)+a.direction_to(b).orthogonal()*offset
				var g:Vector3=w.ground(p)
				var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(g+Vector3.UP*2.,g-Vector3.UP*.5,1,[w.hero.get_rid()]))
				if hit.is_empty():push_error("No ground");quit(1);return
				q.transform=Transform3D(Basis.IDENTITY,hit.position+Vector3.UP*.95)
				var overlaps:=space.intersect_shape(q,8)
				if hit.collider.get_parent().name!="FacetedTerrain" or absf(hit.position.y-g.y)>.035 or g.y<.18 or not overlaps.is_empty():failures+=1
				f.store_csv_line(PackedStringArray([p.x,p.y,offset,g.y,hit.position.y,hit.collider.get_parent().name,overlaps.size()]))
	f.close()
	print("CRESCENT_SECTIONS failures=",failures)
	quit(1 if failures else 0)
