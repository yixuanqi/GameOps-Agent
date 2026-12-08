extends "res://scripts/mill_walk_hero.gd"

func read_water() -> void:
	super.read_water()
	if position.z <= 24.0:
		return
	var ahead := position + Vector3(land_direction.x, 0, land_direction.y) * .4
	depth_m = world.shoal_depth(position)
	forward_depth = world.shoal_depth(ahead)
	if is_on_floor() and world.dry_shoal_support(self):
		depth_m = 0.0
		forward_depth = 0.0

func shore_approach(dir: Vector2) -> bool:
	if position.z <= 24.0:
		return super.shore_approach(dir)
	shore_pose=swim_audit.shore_probe(dir,world)
	var head: Dictionary=shore_pose["head"]
	var torso: Dictionary=shore_pose["torso"]
	return minf(head.minimum_depth,torso.minimum_depth)<.32 or (forward_depth<depth_m and minf(head.predicted_depth,torso.predicted_depth)<.30)

func swim_target_height(floor_y: float, dir: Vector2) -> float:
	if position.z <= 24.0:
		return super.swim_target_height(floor_y, dir)
	return maxf(world.shoal_level(position.z) - .015, world.surface_y(position.x, position.z) + HALF + .025)
