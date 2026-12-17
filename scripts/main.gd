extends Node
## Entry point: builds the Game (title card first).
const GameScript = preload("res://scripts/game.gd")

func _ready() -> void:
	var g := GameScript.new()
	g.name = "Game"
	add_child(g)
