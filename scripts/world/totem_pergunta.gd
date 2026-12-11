extends Area2D

# Arraste o arquivo .tscn do elemento que quer sumonar para cá no Inspetor
@export var cena_para_sumonar: PackedScene

@onready var painel_pergunta: Control = $CanvasLayer/Panel
@onready var botao_certo: Button = $CanvasLayer/Panel/Button
@onready var botao_errado: Button = $CanvasLayer/Panel/Button2

var player_no_alcance: bool = false
var player_ref: Node2D = null


func _ready() -> void:
	botao_certo.pressed.connect(_on_resposta_certa)
	botao_errado.pressed.connect(_on_resposta_errada)


func _process(_delta: float) -> void:
	if player_no_alcance and Input.is_action_just_pressed("Interact"):
		abrir_pergunta()


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		player_no_alcance = true
		player_ref = body


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		player_no_alcance = false
		fechar_pergunta()


func abrir_pergunta() -> void:
	painel_pergunta.visible = true


func fechar_pergunta() -> void:
	painel_pergunta.visible = false


func _on_resposta_certa() -> void:
	fechar_pergunta()
	sumonar_elemento()
	queue_free()


func _on_resposta_errada() -> void:
	if is_instance_valid(player_ref) and player_ref.has_method("damage"):
		player_ref.damage(global_position)
	fechar_pergunta()


func sumonar_elemento() -> void:
	if cena_para_sumonar:
		var instancia := cena_para_sumonar.instantiate()
		instancia.global_position = global_position
		get_parent().add_child(instancia)
