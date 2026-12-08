extends Node3D

# "static" faz o nível sobreviver ao reload_current_scene().
static var level := 1
# Fica verdadeiro depois do primeiro início; sobrevive ao reload da cena.
static var intro_seen := false

const INTRO_TEXT := "COMO JOGAR\n\nObjetivo: encontre o fragmento em cada caverna.\n\nMonte o portal com 20 Fragmentos para escapar.\n\nW A S D  -  andar\nShift  -  correr\nEspaço  -  pular\nMouse  -  olhar\nR  -  gerar outro mundo (no mesmo nível)\nEsc  -  soltar o mouse\n\nAperte qualquer tecla para começar"
const MAX_ATTEMPTS := 6
const FINAL_LEVEL := 20

@export var seed_value := 0
@onready var grid_map: GridMap = $GridMap
@onready var player: CharacterBody3D = $Player

var exit_pos := Vector3.ZERO
var won := false
var win_screen: Control
var win_msg: Label
var intro_active := false
var intro_screen: Control

func _difficulty() -> Dictionary:
	var l := level - 1 # nível 1 = 0
	var max_dist := 14 + l * 6 # use aqui a sua fórmula ajustada
	return {
		"size": Vector3i(clampi(24 + l * 2, 24, 48), clampi(12 + l, 12, 20), clampi(24 + l * 2, 24, 48)),
		"fill_chance": minf(0.42 + l * 0.1, 0.46),
		"tries": clampi(3 + l * 3, 3, 40),
		"min_dist": int(max_dist * 0.75),
		"max_dist": max_dist,
	}

func _show_intro() -> void:
	intro_active = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	intro_screen = Control.new()
	layer.add_child(intro_screen)
	intro_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.85)
	intro_screen.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var msg := Label.new()
	msg.text = INTRO_TEXT
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	msg.add_theme_font_size_override("font_size", 28)
	intro_screen.add_child(msg)
	msg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _start_game() -> void:
	intro_active = false
	intro_seen = true
	intro_screen.get_parent().queue_free() # remove a camada da introdução
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().paused = false
	
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	player.process_mode = Node.PROCESS_MODE_PAUSABLE

	var d := _difficulty()
	var world_size: Vector3i = d["size"]

	var base_seed := seed_value if seed_value != 0 else randi()
	print("Nível ", level, " | Seed: ", base_seed)

	var rng := RandomNumberGenerator.new()
	var data: Array = []
	var region: Array[Vector3i] = []
	var route := {}

	for attempt in MAX_ATTEMPTS:
		rng.seed = base_seed + attempt
		data = Cave3DGenerator.generate(world_size, rng, d["fill_chance"])
		region = Cave3DGenerator.keep_largest_region(data, world_size)
		# Na última tentativa aceita um mínimo menor, para nunca travar.
		var min_d: int = d["min_dist"] if attempt < MAX_ATTEMPTS - 1 else 8
		route = Cave3DGenerator.find_route(data, region, rng, world_size, d["tries"], min_d, d["max_dist"])
		if not route.is_empty():
			print("Mundo aceito na tentativa ", attempt + 1)
			break

	if route.is_empty():
		push_warning("Nenhuma rota caminhável nesse mundo.")
		set_process(false)
		get_tree().reload_current_scene.call_deferred()
		return

	grid_map.clear()
	for x in world_size.x:
		for y in world_size.y:
			for z in world_size.z:
				if data[x][y][z] == 1:
					grid_map.set_cell_item(Vector3i(x, y, z), 0)

	var spawn: Vector3i = route["spawn"]
	var exit_cell: Vector3i = route["exit"]
	print("Distância até o orbe: ", route["dist"], " (alvo: ", d["max_dist"], ")")

	player.position = grid_map.map_to_local(spawn) + Vector3(0, 0.4, 0)
	exit_pos = grid_map.map_to_local(exit_cell)
	_place_exit_beacon(exit_pos)
	_create_ui()
	if not intro_seen:
		_show_intro()

func _place_exit_beacon(pos: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(0.3, 0.8, 1.0)
	light.omni_range = 1.0
	light.light_energy = 0.5
	light.position = pos
	add_child(light)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.8, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.3, 0.8, 1.0)
	mat.emission_energy_multiplier = 1.0

	var sphere := SphereMesh.new()
	sphere.radius = 0.1
	sphere.height = 0.2
	sphere.material = mat

	var orb := MeshInstance3D.new()
	orb.mesh = sphere
	orb.position = pos
	add_child(orb)

func _create_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	# Dica no canto da tela
	var hud_label := Label.new()
	hud_label.text = "Nível %d/%d  |  Encontre o fragmento de Portal!   (R: novo mundo)" % [level, FINAL_LEVEL]
	hud_label.position = Vector2(20, 20)
	layer.add_child(hud_label)

	# Tela de vitória (começa escondida)
	win_screen = Control.new()
	win_screen.visible = false
	layer.add_child(win_screen)
	win_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	win_screen.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	win_msg = Label.new()
	win_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	win_msg.add_theme_font_size_override("font_size", 40)
	win_screen.add_child(win_msg)
	win_msg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(_delta: float) -> void:
	if not won and player.position.distance_to(exit_pos) < 0.9:
		_win()

func _win() -> void:
	won = true
	if level >= FINAL_LEVEL:
		level = 1
		intro_seen = false # a próxima partida mostra as instruções de novo
		win_msg.text = "Parabéns, você conseguiu todos os Fragmentos!\n\nAperte R para jogar de novo"
	else:
		level += 1 # só vencer aumenta a dificuldade
		win_msg.text = "Você escapou!\n\nAperte R para o nível %d" % level
	win_screen.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true

func _unhandled_input(event: InputEvent) -> void:
	if intro_active:
		var key: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode != KEY_ESCAPE
		var click: bool = event is InputEventMouseButton and event.pressed
		if key or click:
			_start_game()
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_R:
		get_tree().paused = false
		get_tree().reload_current_scene()
