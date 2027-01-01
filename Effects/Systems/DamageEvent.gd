class_name DamageEvent
extends RefCounted

## Mutable damage payload passed through the DamageSystem middleware pipeline.

var source_card: BaseCard = null
var target_card: BaseCard = null
var original_target: BaseCard = null
var amount: int = 0
var is_combat: bool = false
var is_reflected: bool = false

var prevented: bool = false
var prevent_reason: String = ""
var redirected_to: BaseCard = null
var absorbed_by_artifact: int = 0
var hp_damage_dealt: int = 0
var excess_damage: int = 0
var target_died: bool = false
var woke_from_sleep: bool = false
var revealed_from_face_down: bool = false
var tick_id: int = 0
