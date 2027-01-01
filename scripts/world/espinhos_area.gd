extends Area2D

@onready var collision: CollisionShape2D = $collision
@onready var espinho: Sprite2D = $espinho

# Evita multiplos danos em areas sobrepostas apenas para o Player
var _player_atingido: bool = false
var _overlapping_player: Node2D = null


func _ready() -> void:
	set_physics_process(false)
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_overlapping_player):
		_overlapping_player = null
		set_physics_process(false)
		return
	if not _player_atingido:
		_try_damage_player(_overlapping_player)


func _on_body_entered(body: Node2D) -> void:
	# CASO 1: Se for o Esqueleto ou inimigo comum no grupo "Enemies" (nunca insta-kill no Boss)
	if body.is_in_group("boss") or body.name == "Boss":
		return
	if body.is_in_group("Enemies") and body.has_method("die"):
		body.die()
		return

	# CASO 2: Se for o Player
	if body.is_in_group("player") and body.has_method("damage"):
		_overlapping_player = body
		set_physics_process(true)
		_try_damage_player(body)


func _try_damage_player(body: Node2D) -> void:
	if _player_atingido or not is_instance_valid(body):
		return
	if body.get("is_dead") == true:
		return
	if body.get("_dash_timer") != null and float(body.get("_dash_timer")) > 0.0:
		return
	var was_invencivel: bool = body.get("invencivel") == true
	if was_invencivel:
		return

	_player_atingido = true
	body.damage(global_position)

	# So reposiciona se o dano nao matou o player e ele nao estava invencivel
	if not body.is_dead and not was_invencivel:
		var tree := get_tree()
		if tree == null:
			_player_atingido = false
			return
		await tree.create_timer(0.15).timeout
		if not is_inside_tree() or not is_instance_valid(self):
			return
		if not is_instance_valid(body) or body.is_dead:
			_player_atingido = false
			return

		var safe_pos: Variant = _resolve_safe_respawn_position()
		if safe_pos is Vector2:
			if body.has_method("respawn_at"):
				body.respawn_at(safe_pos as Vector2, false)
			else:
				body.global_position = safe_pos as Vector2
				body.velocity = Vector2.ZERO

		_player_atingido = false
	else:
		_player_atingido = false


func _resolve_safe_respawn_position() -> Variant:
	var tree := get_tree()
	if tree == null:
		return null

	# Verifica primeiro se o player esta em uma Arena de Boss ativa
	var active_arena: Node = _find_active_boss_arena(tree)
	if is_instance_valid(active_arena):
		if active_arena.has_method("get_safe_respawn_position"):
			return active_arena.call("get_safe_respawn_position")
		if active_arena.has_method("_obter_centro_arena"):
			return (active_arena.call("_obter_centro_arena") as Vector2) + Vector2(0.0, -40.0)
		if active_arena is Node2D:
			return (active_arena as Node2D).global_position + Vector2(0.0, -40.0)

	# Caso contrario, usa o ultimo checkpoint da fase sem resetar Boss injustamente
	var game := tree.get_first_node_in_group("game")
	if is_instance_valid(game) and game.has_method("get_last_checkpoint"):
		return game.get_last_checkpoint()

	return null


func _find_active_boss_arena(tree: SceneTree) -> Node:
	for arena in tree.get_nodes_in_group("boss_arena"):
		if is_instance_valid(arena) and _is_arena_active(arena):
			return arena

	var current_scene := tree.current_scene
	if is_instance_valid(current_scene):
		var fallback := current_scene.find_child("ArenaBoss", true, false)
		if is_instance_valid(fallback) and _is_arena_active(fallback):
			return fallback

	return null


func _is_arena_active(arena: Node) -> bool:
	var active_prop: Variant = arena.get("is_active")
	if active_prop is bool and active_prop:
		return true
	var legacy_prop: Variant = arena.get("_arena_ativa")
	if legacy_prop is bool and legacy_prop:
		return true
	return false


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_atingido = false
		if body == _overlapping_player:
			_overlapping_player = null
			set_physics_process(false)
