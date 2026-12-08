extends CharacterBody3D
@export var speed: float = 4.0
var input_events_seen: int = 0
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		input_events_seen += 1
func _physics_process(delta: float) -> void:
	var direction := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	velocity.x = direction.x * speed
	velocity.z = direction.y * speed
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	move_and_slide()
