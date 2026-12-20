class_name DeadBody
extends Node2D
## A body left on the floor after a kill. Reported with R / REPORT.

var victim_id := 0
var victim_name := ""
var color := Color.RED
var facing := 1.0
var killer_id := -1
var time_of_death := 0.0
var room_name := ""
var _spawn := 0.0


func setup(victim: Actor, killer: Actor, t: float, room: String) -> void:
	victim_id = victim.id
	victim_name = victim.pname
	color = victim.color()
	facing = victim.facing
	killer_id = killer.id if killer else -1
	time_of_death = t
	room_name = room
	position = victim.position


func _ready() -> void:
	scale = Vector2(1.4, 0.4)
	var t := create_tween()
	t.tween_property(self, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	# blood-ish splat particles (stylised, purple-red droplets)
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = 18
	p.lifetime = 0.6
	p.explosiveness = 1.0
	p.direction = Vector2(0, -1)
	p.spread = 80
	p.initial_velocity_min = 80
	p.initial_velocity_max = 200
	p.gravity = Vector2(0, 500)
	p.scale_amount_min = 3
	p.scale_amount_max = 6
	p.color = color.darkened(0.2)
	p.position = Vector2(0, -20)
	add_child(p)
	p.emitting = true


func _draw() -> void:
	CrewArt.draw_body(self, color, facing)
