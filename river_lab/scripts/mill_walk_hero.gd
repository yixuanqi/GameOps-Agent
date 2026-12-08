extends "res://scripts/playable_hero_v08.gd"
# A channel can remain wet underneath a genuinely supported dry deck.
# This correction is local to the mill scene; crossing water underneath is unchanged.
func read_water()->void:
	super.read_water()
	if not is_on_floor():return
	var q:=PhysicsRayQueryParameters3D.create(position,position-Vector3.UP*(HALF+.16),1,[get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and hit["collider"].has_meta("mill_dry_deck"):
		depth_m=0.0
		forward_depth=0.0
