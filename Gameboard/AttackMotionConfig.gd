class_name AttackMotionConfig
extends Resource

## Inspector-editable motion tuning for board unit attack lunges and defender hit reactions.
## Edit Assets/Animations/DefaultAttackMotion.tres in the Godot Inspector to tweak live feel.

@export_group("Windup & Pull-Back")
@export_range(16.0, 140.0, 1.0, "suffix:px") var pullback_distance: float = 72.0
@export_range(-40.0, 20.0, 0.5, "suffix:px") var windup_lift_y: float = -6.0
@export_range(1.0, 1.5, 0.01) var windup_scale_mult: float = 1.22
@export_range(0.0, 15.0, 0.2, "suffix:deg") var windup_tilt_degrees: float = 3.2
@export_range(0.05, 0.6, 0.01, "suffix:s") var windup_duration: float = 0.25

@export_group("Apex Tremor")
@export_range(0.0, 12.0, 0.5, "suffix:px") var tremor_amplitude: float = 3.5
@export_range(0.0, 8.0, 0.2, "suffix:deg") var tremor_tilt_degrees: float = 2.5
@export_range(0.01, 0.1, 0.002, "suffix:s") var tremor_step_duration: float = 0.032

@export_group("Body Slam & Range Cap")
## Maximum forward lunge distance from the attacker's slot. Caps ranged (2-tile) attacks so the card
## punches cleanly in the target's direction without flying all the way across the board.
@export_range(24.0, 220.0, 1.0, "suffix:px") var max_forward_lunge_distance: float = 76.0
## Minimum gap kept from defender's center on adjacent melee contact (prevents full overlap).
@export_range(16.0, 100.0, 1.0, "suffix:px") var contact_stop_offset: float = 52.0
@export_range(0.03, 0.25, 0.005, "suffix:s") var slam_duration: float = 0.08
@export_range(1.0, 1.35, 0.01) var strike_scale_parallel: float = 1.14
@export_range(0.9, 1.25, 0.01) var strike_scale_perpendicular: float = 1.08

@export_group("Impact & Rebound")
@export_range(0.0, 0.15, 0.005, "suffix:s") var hitstop_duration: float = 0.053
@export_range(0.0, 8.0, 0.5, "suffix:px") var hitstop_shudder_amplitude: float = 2.5
@export_range(0.08, 0.5, 0.01, "suffix:s") var retract_duration: float = 0.22

@export_group("Defender Hit Reaction")
@export_range(0.0, 32.0, 0.5, "suffix:px") var defender_knockback_distance: float = 13.0
@export_range(0.0, 12.0, 0.5, "suffix:px") var defender_shake_amplitude: float = 4.5
@export var defender_flash_color: Color = Color(2.35, 2.35, 2.45, 1.0)
