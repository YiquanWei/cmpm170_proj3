extends CanvasLayer

signal start_requested
signal defend_requested
signal restart_requested
signal menu_requested

const CYAN := Color(0.2, 0.9, 1.0)
const ORANGE := Color(1.0, 0.3, 0.12)

@onready var game: Control = $Game
@onready var start_screen: Control = $StartScreen
@onready var end_screen: Control = $EndScreen
@onready var build: Control = $Build
var feedback_left := 0.0

var respawn_label: Label

func _ready() -> void:
	$StartScreen/Frame/Margin/Content/Start.pressed.connect(func(): start_requested.emit())
	$EndScreen/Frame/Margin/Content/Buttons/Again.pressed.connect(func(): restart_requested.emit())
	$EndScreen/Frame/Margin/Content/Buttons/Menu.pressed.connect(func(): menu_requested.emit())
	$Build/Bottom/Defend.pressed.connect(func(): defend_requested.emit())
	$Game/Clock/Penalty.hide()

func _process(delta: float) -> void:
	feedback_left = maxf(0, feedback_left - delta)
	$Game/Feedback.visible = game.visible and feedback_left > 0

func show_start() -> void:
	game.hide()
	build.hide()
	end_screen.hide()
	start_screen.show()
	$StartScreen/Frame/Margin/Content/Start.grab_focus()

func show_build() -> void:
	start_screen.hide()
	end_screen.hide()
	game.hide()
	build.show()
	get_viewport().gui_release_focus()

func update_build(placed: int, budget: int) -> void:
	$Build/Count.text = "BLOCKS  %d / %d" % [placed, budget]
	$Build/Bottom/Defend.disabled = placed == 0

func show_game() -> void:
	build.hide()
	start_screen.hide()
	end_screen.hide()
	game.show()
	get_viewport().gui_release_focus()

func set_best(seconds: float) -> void:
	$StartScreen/Frame/Margin/Content/Footer.text = "PERSONAL BEST  " + format_time(seconds)

func update_game(seconds: float, intercepted: int, target: int, health: int, max_health: int, best: float) -> void:
	$Game/Clock/Time.text = format_time(seconds)
	$Game/Blocks.text = "BLOCKS LEFT  %03d" % (target - intercepted)
	$Game/Misses.text = "BEST  %s" % format_time(best)
	$Game/Bottom/Status.text = "BASE INTEGRITY  %d / %d" % [health, max_health]
	$Game/Bottom/Status.modulate = ORANGE if health == 1 else CYAN
	$Game/Bottom/Recharge.value = 100.0 * health / max_health
	$Game/Bottom/Prompt.text = "A / D OR ARROWS TO MOVE THE WALL"

func notify_intercept() -> void:
	$Game/Feedback.text = "RICOCHET — BLOCK BROKEN"
	$Game/Feedback.modulate = CYAN
	feedback_left = 0.8

func notify_base_hit() -> void:
	$Game/Feedback.text = "BASE HIT — INTEGRITY LOST"
	$Game/Feedback.modulate = ORANGE
	feedback_left = 1.3

func show_end(broken: int, total: int, seconds: float, best: float, record: bool) -> void:
	game.hide()
	build.hide()
	start_screen.hide()
	end_screen.show()
	var content := $EndScreen/Frame/Margin/Content
	content.get_node("Title").text = "NEW PERSONAL BEST" if record else "BASE LOST"
	content.get_node("Title").modulate = CYAN if record else ORANGE
	content.get_node("Subtitle").text = "A new record. Can you hold out longer?" if record else "Rebuild your defence. Challenge your best."
	content.get_node("Results").text = "SURVIVAL TIME    %s\nPERSONAL BEST    %s\nBLOCKS BROKEN    %03d / %03d" % [format_time(seconds), format_time(best), broken, total]
	content.get_node("Buttons/Again").grab_focus()
	set_best(best)

func format_time(seconds: float) -> String:
	var tenths := int(maxf(0.0, seconds) * 10.0)
	return "%02d:%02d.%d" % [tenths / 600, (tenths / 10) % 60, tenths % 10]
	

func update_respawn(blocks_left: int, timers: Array) -> void:
	$Game/Blocks.text = "BLOCKS LEFT  %03d" % blocks_left
	if respawn_label == null:
		respawn_label = get_node_or_null("Game/Respawn") as Label
		if respawn_label == null:
			respawn_label = $Game/Blocks.duplicate() as Label
			respawn_label.name = "Respawn"
			$Game.add_child(respawn_label)
			respawn_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
			respawn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	respawn_label.visible = not timers.is_empty()
	if timers.is_empty():
		return
	var clock_bottom: float = $Game/Clock.get_global_rect().end.y
	respawn_label.offset_top = clock_bottom + 8.0
	respawn_label.offset_bottom = respawn_label.offset_top + respawn_label.get_combined_minimum_size().y
	var soonest := INF
	for t: float in timers:
		soonest = minf(soonest, t)
	respawn_label.text = "RESPAWN  %.1f" % soonest if soonest > 0.0 else "RESPAWN  CLEARING"
	respawn_label.modulate = CYAN
