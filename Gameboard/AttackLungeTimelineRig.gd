@tool
class_name AttackLungeTimelineRig
extends Node2D

## Editor-scrubbable AnimationPlayer rig for directional board attacks.
## Open res://Scenes/VFX/AttackLungeEditor.tscn, select AnimationPlayer, and scrub/edit
## keyframes frame-by-frame in Godot's Animation dock. Saving updates AttackLungeTimeline.tres,
## which CombatUtil.run_attack_lunge() samples dynamically in EVERY direction (melee & ranged).

@export_group("Editor Preview")
## Direction used in the 2D editor viewport preview (e.g. (1, 0) Right, (-1, 0) Left, (0, -1) Up, (0, 1) Down).
@export var preview_direction: Vector2 = Vector2(1.0, 0.0):
	set(value):
		preview_direction = value
		apply_preview_pose()
@export var preview_spacing: float = 118.0:
	set(value):
		preview_spacing = value
		apply_preview_pose()
@export var preview_card_scale: Vector2 = Vector2(0.5, 0.5):
	set(value):
		preview_card_scale = value
		apply_preview_pose()
@export var defender_flash_color: Color = Color(2.35, 2.35, 2.45, 1.0)

@export_group("Attacker Keyframe Tracks")
## Pixels along attack direction: negative = pull back, positive = forward slam.
@export var forward_offset: float = 0.0:
	set(value):
		forward_offset = value
		apply_preview_pose()
## Pixels perpendicular to attack direction (apex tremor & hitstop shudder).
@export var perp_offset: float = 0.0:
	set(value):
		perp_offset = value
		apply_preview_pose()
## Vertical lift offset in pixels (negative = up).
@export var lift_y: float = 0.0:
	set(value):
		lift_y = value
		apply_preview_pose()
## Scale multiplier along the attack axis.
@export var scale_parallel: float = 1.0:
	set(value):
		scale_parallel = value
		apply_preview_pose()
## Scale multiplier perpendicular to the attack axis.
@export var scale_perpendicular: float = 1.0:
	set(value):
		scale_perpendicular = value
		apply_preview_pose()
## Rotation tilt in degrees (automatically flips sign for left vs right attacks).
@export var tilt_degrees: float = 0.0:
	set(value):
		tilt_degrees = value
		apply_preview_pose()
@export_range(0.0, 1.0, 0.01) var shadow_alpha: float = 0.0:
	set(value):
		shadow_alpha = value
		apply_preview_pose()
@export var shadow_offset_y: float = 0.0:
	set(value):
		shadow_offset_y = value
		apply_preview_pose()

@export_group("Defender Keyframe Tracks")
## Pixels knocking defender backward along attack direction.
@export var defender_knockback: float = 0.0:
	set(value):
		defender_knockback = value
		apply_preview_pose()
## Pixels shaking defender perpendicular to attack direction.
@export var defender_shake: float = 0.0:
	set(value):
		defender_shake = value
		apply_preview_pose()
## White impact flash intensity (0 = normal, 1 = full defender_flash_color).
@export_range(0.0, 1.0, 0.01) var defender_flash: float = 0.0:
	set(value):
		defender_flash = value
		apply_preview_pose()
@export var defender_scale_parallel: float = 1.0:
	set(value):
		defender_scale_parallel = value
		apply_preview_pose()
@export var defender_scale_perpendicular: float = 1.0:
	set(value):
		defender_scale_perpendicular = value
		apply_preview_pose()


func _ready() -> void:
	apply_preview_pose()


## Method-track marker inside AttackLungeTimeline.tres. Move this keyframe in the Animation dock
## to change the exact frame where damage numbers & HP updates fire!
func on_impact_frame() -> void:
	pass


func apply_preview_pose() -> void:
	if not is_inside_tree():
		return
	var attacker := get_node_or_null("PreviewAttacker") as Node2D
	var defender := get_node_or_null("PreviewDefender") as Node2D
	var dir := preview_direction.normalized() if preview_direction.length_squared() > 0.0001 else Vector2.RIGHT
	var perp := Vector2(-dir.y, dir.x)
	var is_horizontal := absf(dir.x) >= absf(dir.y)
	var horiz_sign := 1.0 if dir.x >= 0.0 else -1.0

	if attacker != null:
		attacker.position = dir * forward_offset + perp * perp_offset + Vector2(0.0, lift_y)
		attacker.scale = preview_card_scale * (
			Vector2(scale_parallel, scale_perpendicular)
			if is_horizontal else
			Vector2(scale_perpendicular, scale_parallel)
		)
		attacker.rotation = deg_to_rad(tilt_degrees * horiz_sign) if is_horizontal else deg_to_rad(tilt_degrees)
		attacker.z_index = 2
		var shadow := attacker.get_node_or_null("BoardDropShadow") as ColorRect
		if shadow != null:
			shadow.visible = shadow_alpha > 0.001
			shadow.modulate.a = shadow_alpha
			shadow.position = -shadow.size * 0.5 + Vector2(0.0, 18.0 + shadow_offset_y)

	if defender != null:
		var defender_rest := dir * preview_spacing
		defender.position = defender_rest + dir * defender_knockback + perp * defender_shake
		defender.scale = preview_card_scale * (
			Vector2(defender_scale_parallel, defender_scale_perpendicular)
			if is_horizontal else
			Vector2(defender_scale_perpendicular, defender_scale_parallel)
		)
		defender.modulate = Color.WHITE.lerp(defender_flash_color, clampf(defender_flash, 0.0, 1.0))
		defender.z_index = 1
