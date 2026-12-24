extends Node
## The skin's living touch: every button's end gems glow and dim, and a lilac light washes over
## it (ui/living_button.gdshader). Each button gets its own material, so the shader knows the
## button's size; a button that changes size is told again.

const SHADER := preload("res://ui/living_button.gdshader")


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is Button:
		# deferred, so a screen that gives its own touch (its _ready runs first) is seen here
		node.ready.connect(_attach_later.bind(node), CONNECT_ONE_SHOT)


func _attach_later(button: Button) -> void:
	_attach.call_deferred(button)


## The button may be gone by now (a screen left while it was still being made), and a freed object
## does not pass as a `Button` argument, so it is not typed.
func _attach(button: Variant) -> void:
	if not is_instance_valid(button) or button.has_meta("own_touch"):
		return
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("active", 0.0)
	material.set_shader_parameter("ripple", 0.0)
	button.material = material
	_fit(button)
	button.resized.connect(_fit.bind(button))
	# the living touch responds smoothly to both mouse hover and keyboard focus
	button.mouse_entered.connect(_ease.bind(button, 1.0))
	button.mouse_exited.connect(_ease.bind(button, 0.0))
	button.focus_entered.connect(_ease.bind(button, 1.0))
	button.focus_exited.connect(_ease.bind(button, 0.0))
	button.pressed.connect(_ripple.bind(button))


func _ripple(button: Button) -> void:
	var material := button.material as ShaderMaterial
	if material == null:
		return
	var tween := button.create_tween()
	tween.tween_method(func(value: float) -> void: material.set_shader_parameter("ripple", value),
		0.01, 1.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _ease(button: Button, to: float) -> void:
	var material := button.material as ShaderMaterial
	var tween := button.create_tween()
	var from: Variant = material.get_shader_parameter("active")
	tween.tween_method(func(value: float) -> void: material.set_shader_parameter("active", value),
		from, to, 0.25)


func _fit(button: Button) -> void:
	(button.material as ShaderMaterial).set_shader_parameter("size", button.size)
