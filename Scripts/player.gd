extends CharacterBody3D

@export var speed := 5.0
@export var sprint_speed := 8.0
@export var jump_velocity := 5.0
@export var sensitivity := 0.003

@export_group("Sons")
@export var footstep_sounds: Array[AudioStream] = []
@export var step_interval := 0.5          # segundos entre passos andando
@export var sprint_step_interval := 0.34  # segundos entre passos correndo
@export var land_min_speed := 4.0         # velocidade de queda mínima para tocar o pouso
@export var jump_start := 0.0   # segundo do arquivo em que o impacto começa

@onready var head: Node3D = $Head
@onready var step_player: AudioStreamPlayer = $StepPlayer
@onready var jump_player: AudioStreamPlayer = $JumpPlayer
@onready var land_player: AudioStreamPlayer = $LandPlayer

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var step_timer := 0.0
var last_step := -1
var was_on_floor := false
var fall_speed := 0.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * sensitivity)
		head.rotate_x(-event.relative.y * sensitivity)
		head.rotation.x = clamp(head.rotation.x, -1.5, 1.5)
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _physics_process(delta: float) -> void:
	var jumped := false
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_key_pressed(KEY_SPACE):
		velocity.y = jump_velocity
		jumped = true

	var input := Vector2(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
	)
	var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var s := sprint_speed if Input.is_key_pressed(KEY_SHIFT) else speed
	velocity.x = dir.x * s
	velocity.z = dir.z * s

	# Guarda a velocidade de queda antes do move_and_slide, que zera ao pousar.
	fall_speed = velocity.y
	move_and_slide()

	_update_sounds(delta, jumped)

func _update_sounds(delta: float, jumped: bool) -> void:
	var on_floor := is_on_floor()

	if jumped:
		_play_jump()
	elif on_floor and not was_on_floor and fall_speed < -land_min_speed:
		_play(land_player, 0.05)
		step_timer = step_interval # evita um passo junto com o pouso

	var horizontal := Vector2(velocity.x, velocity.z).length()
	if on_floor and horizontal > 0.5:
		step_timer -= delta
		if step_timer <= 0.0:
			_play_footstep()
			step_timer = sprint_step_interval if Input.is_key_pressed(KEY_SHIFT) else step_interval
	else:
		step_timer = 0.0 # o próximo passo toca assim que voltar a andar

	was_on_floor = on_floor

func _play_jump() -> void:
	if jump_player.stream == null:
		return
	jump_player.pitch_scale = randf_range(0.95, 1.05)
	jump_player.play(jump_start)

func _play_footstep() -> void:
	if footstep_sounds.is_empty():
		return
	var i := randi() % footstep_sounds.size()
	if footstep_sounds.size() > 1 and i == last_step:
		i = (i + 1) % footstep_sounds.size() # não repete o mesmo som em seguida
	last_step = i
	step_player.stream = footstep_sounds[i]
	_play(step_player, 0.1)

func _play(p: AudioStreamPlayer, pitch_variation := 0.0) -> void:
	if p.stream == null:
		return
	p.pitch_scale = randf_range(1.0 - pitch_variation, 1.0 + pitch_variation)
	p.play()
