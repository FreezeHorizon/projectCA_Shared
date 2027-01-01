@abstract
class_name BaseCard
extends Node2D

const GameConstantsRef := preload("res://Shared/CardManager/GameConstants.gd")

# --- Signals ---
signal card_flipped(card_instance: BaseCard, is_now_face_up: bool)
signal health_changed(new_health: int, old_health: int, card_instance: BaseCard)
signal died(card_instance: BaseCard) # This signal means "I have completed my death process and am being removed"


var animation_player: AnimationPlayer

# --- Properties (Initialized by initialize_card_from_database) ---
var card_name: String = "Unknown"    # User-facing name, or the db_key
var db_key: String = ""              # The key from CardDatabase (e.g., "Bilwis")
var card_data: CardData = null       # Cloned Resource Composition template for this instance
var equipped_artifact: ArtifactData = null # Currently equipped ArtifactData layer (null if none)

var base_attack: int = 0
var base_health: int = 1
var base_cost: int = 0
var base_move_range: int = 1
var base_attack_range: int = 1

var current_attack: int
var current_health: int
var max_health: int = 1
var current_cost: int
var current_move_range: int
var current_attack_range: int

var card_type_enum: GameConstants.CardType # MODIFIED: Use specific enum type
var faction_enum: GameConstants.Faction   # MODIFIED: Use specific enum type

var atlas_path_info: String = ""
var atlas_region_info: Array = [] # [x, y, w, h]

# --- Internal State Variables ---
var can_retaliate: bool = true # Default: most units can retaliate
var card_is_in_slot: Node2D = null # Reference to the CardSlot node if on board
var last_known_grid_position: Vector2i = Vector2i(-1, -1)
var is_emperor_card: bool = false
var is_player_card: bool = true #
var is_entering_board_face_down: bool = false
# NEW Action Economy
var has_move_action_available: bool = true
var has_attack_action_available: bool = true
var has_flip_action_available: bool = true
var has_flipped_up_this_turn: bool = false
var base_attacks_per_turn: int = 1
var attacks_remaining: int = 1
var revealed_to_players: Array[int] = []
const BOARD_SHADOW_SHADER_PATH := "res://Assets/Shaders/Card/board_card_shadow.gdshader"
static var cached_board_shadow_shader: Shader = null
const CLIENT_ASSET_PRELOADER_PATH := "res://Scripts/CardAssetPreloader.gd"
static var client_preloader_checked: bool = false
static var cached_client_preloader_script: Variant = null
static var cached_client_resources: Dictionary = {}
const BADGE_MOVE_RANGE_PATH := "res://Assets/Battle/VFX/EF_UI01_01_A.png"
const BADGE_ATTACK_RANGE_PATH := "res://Assets/Battle/VFX/EF_UI02_01_A.png"
const BADGE_DOUBLE_ATTACK_PATH := "res://Assets/Battle/VFX/EF_UI03_01_A.png"
const ARTIFACT_TIMER_ICON_PATH := "res://Assets/Battle/battle_btn_time.png"
const ARTIFACT_BADGE_FONT_PATH := "res://Assets/Fonts/Ca_font-Regular.ttf"

const STATUS_ICON_PATHS := {
	GameConstants.StatusType.CHARGE: "res://Assets/StatusIcons/charge.png",
	GameConstants.StatusType.INVISIBILITY: "res://Assets/StatusIcons/invisibility.png",
	GameConstants.StatusType.SACRED_SHIELD: "res://Assets/StatusIcons/sacred_shield.png",
	GameConstants.StatusType.TAUNT: "res://Assets/StatusIcons/taunt.png",
	GameConstants.StatusType.SLUMBER: "res://Assets/StatusIcons/slumber.png",
	GameConstants.StatusType.BLINDNESS: "res://Assets/StatusIcons/blindness.png",
	GameConstants.StatusType.PARALYZED: "res://Assets/StatusIcons/paralysis.png",
	GameConstants.StatusType.GROUNDED: "res://Assets/StatusIcons/grounded.png",
	GameConstants.StatusType.SILENCED: "res://Assets/StatusIcons/silence.png",
	GameConstants.StatusType.NEGATIVE_EFFECT_IMMUNE: "res://Assets/StatusIcons/debuff_immune.png",
	GameConstants.StatusType.CURSE_IMMUNE: "res://Assets/StatusIcons/curse_immune.png",
	GameConstants.StatusType.UNTARGETABLE: "res://Assets/StatusIcons/untargetable.png",
	GameConstants.StatusType.DAMAGE_IMMUNITY: "res://Assets/StatusIcons/damage_immune.png",
	GameConstants.StatusType.CANNOT_ATTACK: "res://Assets/StatusIcons/cant_actively_attack.png",
	GameConstants.StatusType.IGNORE_RETALIATION: "res://Assets/StatusIcons/ignore_retaliation.png",
	GameConstants.StatusType.CRIPPLED: "res://Assets/StatusIcons/crippled.png",
}

var synced_status_ids: Array[int] = []
var synced_sealed_layers: int = 0
var synced_artifact_info: Dictionary = {}
var had_synced_artifact: bool = false
var last_synced_artifact_turns: int = 0
var is_board_lift_active: bool = false
var is_animating_move: bool = false
var board_lift_tween: Tween = null
var board_shadow_rect: ColorRect = null

# 'performed_action_type' might become less central, or track the *last* major board action.
# Let's keep it for now as it can inform visuals or other logic.
enum ActionType { NONE, ENTER, MOVE, ATTACK, FLIP, SPELL_CAST }

var performed_action_type: ActionType = ActionType.NONE # Tracks the last major action

# --- Node References ---
# State machine is fundamental. Path must be correct in Card.tscn & EnemyCard.tscn
@onready var state_machine: Node = $CardStateMachine 
var _is_face_down: bool = false
@export var is_face_down: bool:
	get: return _is_face_down
	set(value):
		if _is_face_down == value: return
		var old_face_down_state = _is_face_down 
		_is_face_down = value
		if not GameConstantsRef.silent_simulation: print(name, " property is_face_down set to: ", _is_face_down, " by setter.")
		
		if is_inside_tree(): 
			_update_visual_state()

			if is_instance_valid(card_is_in_slot) and not old_face_down_state and _is_face_down:
				if not GameConstantsRef.silent_simulation: print(name, ": Was face-up on board, now flipped face-down. Resetting stats.")
				reset_dynamic_stats_to_base()
				has_attack_action_available = false 
			elif old_face_down_state and not _is_face_down:
				if not GameConstantsRef.silent_simulation: print(name, ": Flipped face-up.")
				if not has_attack_action_available: 
					has_attack_action_available = true 
					if not GameConstantsRef.silent_simulation: print(name, ": Now face-up, attack action is potentially available.")
			
			# It signals that this specific card instance has flipped, and what its new state is.
			emit_signal("card_flipped", self, not _is_face_down)


#-----------------------------------------------------------------------------
# LIFECYCLE METHODS
#-----------------------------------------------------------------------------
func _ready() -> void:
	animation_player = get_node_or_null("AnimationPlayer")
	add_to_group("AllCards") 
	if not has_meta("original_y"):
		set_meta("original_y", position.y)
	_update_visual_state()

#-----------------------------------------------------------------------------
# PUBLIC METHODS - DATA & STATE MANAGEMENT
#-----------------------------------------------------------------------------
func initialize_card_from_database(database_key: String, card_data_dict: Dictionary, apply_visuals: bool = true) -> void:
	self.db_key = database_key
	self.card_name = card_data_dict.get("displayName", database_key) 
	
	base_attack = card_data_dict.get("attack", 0)
	base_health = card_data_dict.get("health", 1)
	if base_health <= 0: base_health = 1 
	base_cost = card_data_dict.get("apCost", 0) 
	base_move_range = card_data_dict.get("moveRange", 1)
	base_attack_range = card_data_dict.get("attackRange", 1)
	can_retaliate = card_data_dict.get("canRetaliate", true) # Get from data if specified, else default
	base_attacks_per_turn = maxi(1, int(card_data_dict.get("attacksPerTurn", 1)))
	attacks_remaining = base_attacks_per_turn
	card_type_enum = card_data_dict.get("type", GameConstants.CardType.HERO) # MODIFIED with default
	faction_enum = card_data_dict.get("faction", GameConstants.Faction.NEUTRAL) # MODIFIED with default
	atlas_path_info = card_data_dict.get("atlasPath", "") 
	atlas_region_info = card_data_dict.get("atlasRegion", [])

	is_emperor_card = (card_type_enum == GameConstants.CardType.EMPEROR)
	is_face_down = false
	is_entering_board_face_down = false
	if has_meta("lethal_handled"):
		remove_meta("lethal_handled")
	reset_dynamic_stats_to_base()
	if apply_visuals:
		_update_visuals_from_data()

func reset_dynamic_stats_to_base() -> void:
	current_attack = base_attack
	current_health = base_health
	max_health = base_health
	current_cost = base_cost
	current_move_range = base_move_range
	current_attack_range = base_attack_range
	_update_health_visual(false)
	_update_attack_visual()

func initialize_from_card_data(data: CardData, apply_visuals: bool = true) -> void:
	if data == null:
		return
	card_data = data.clone_for_match()
	initialize_card_from_database(card_data.id, card_data.to_legacy_dict(), apply_visuals)


static func load_cached_client_resource(res_path: String) -> Resource:
	if res_path.is_empty():
		return null
	if not OS.has_feature("server"):
		if not client_preloader_checked:
			client_preloader_checked = true
			if ResourceLoader.exists(CLIENT_ASSET_PRELOADER_PATH):
				cached_client_preloader_script = load(CLIENT_ASSET_PRELOADER_PATH)
		if cached_client_preloader_script != null:
			return cached_client_preloader_script.get_cached_resource(res_path) as Resource
	if cached_client_resources.has(res_path):
		return cached_client_resources[res_path] as Resource
	if not ResourceLoader.exists(res_path):
		cached_client_resources[res_path] = null
		return null
	var loaded_res := load(res_path)
	cached_client_resources[res_path] = loaded_res
	return loaded_res


func get_owner_player_id() -> int:
	return 1 if is_player_card else 2


func get_database_key() -> String:
	return db_key

func get_current_card_data_dict() -> Dictionary:
	# Consolidate has_action_available into more specific checks if it's not used elsewhere
	var general_action_available = has_move_action_available or has_attack_action_available
	return {
		"db_key": db_key, "name": card_name,
		"base_attack": base_attack, "current_attack": current_attack,
		"base_health": base_health, "max_health": max_health, "current_health": current_health,
		"base_cost": base_cost, "current_cost": current_cost,
		"type": card_type_enum, "faction": faction_enum,
		"base_move_range": base_move_range, "current_move_range": current_move_range,
		"base_attack_range": base_attack_range, "current_attack_range": current_attack_range,
		"can_retaliate": can_retaliate,
		"is_emperor": is_emperor_card, "is_player_card": is_player_card,
		"has_action_available": general_action_available, # General status
		"can_move": has_move_action_available,        # Specific status
		"can_attack": has_attack_action_available,    # Specific status
		"can_flip": has_flip_action_available
	}

func set_as_emperor(is_emp: bool = true) -> void:
	is_emperor_card = is_emp

func set_owner_is_player(is_player: bool) -> void:
	is_player_card = is_player

func use_action(action: ActionType, trigger_source: GameConstants.TriggerSource):
	# Effect-triggered MOVE/ATTACK/FLIP actions should not consume the card's own turn budget.
	# ENTER always exhausts a newly placed/summoned unit (e.g., Mirror Familiars, Satan's Demon).
	if trigger_source != GameConstants.TriggerSource.PLAYER_CHOICE and action != ActionType.ENTER:
		if not GameConstantsRef.silent_simulation: print(name, ": Action '{action_name}' triggered by an effect, not consuming player action budget.".format({"action_name": ActionType.keys()[action]}))
		return

	# If we get here, it was a PLAYER_CHOICE. Consume the action budget.
	if not GameConstantsRef.silent_simulation: print(name, ": Consuming action '{action_name}' due to PLAYER_CHOICE.".format({"action_name": ActionType.keys()[action]}))
	performed_action_type = action
	
	match action:
		ActionType.ENTER:
			# Placing a card consumes all its potential actions for that turn.
			has_move_action_available = false
			has_attack_action_available = false
			has_flip_action_available = false
		
		ActionType.MOVE:
			has_move_action_available = false
		
		ActionType.FLIP:
			has_flip_action_available = false

		ActionType.ATTACK:
			# Multi-attack support: decrement remaining attacks; only exhaust all actions when 0 remain.
			attacks_remaining = maxi(0, attacks_remaining - 1)
			if attacks_remaining <= 0:
				has_attack_action_available = false
				has_move_action_available = false
				has_flip_action_available = false

	# After any action, apply the visual cue if all actions are now used up.
	if not OS.has_feature("server"):
		if not has_move_action_available and is_board_lift_active:
			set_board_lift_visual(false)
		if not has_move_action_available and not has_attack_action_available and not has_flip_action_available:
			_apply_action_used_visuals()

func flip_card(face_up: bool, trigger_source: GameConstants.TriggerSource):
	var was_face_down = is_face_down
	var new_is_face_down = not face_up

	if is_face_down == new_is_face_down:
		return

	if not GameConstantsRef.silent_simulation: print(name, ": Flipping card. Triggered by: ", GameConstants.TriggerSource.keys()[trigger_source])
	
	# --- FRESH FLIP LOGIC (The "Attack Refresh" Rule) ---
	if was_face_down and face_up:
		if not has_flipped_up_this_turn:
			if not GameConstantsRef.silent_simulation: print(name, ": Fresh Flip! Granting attack action for the turn.")
			has_flipped_up_this_turn = true
			
			# RULE: If a card is flipped up for the first time this turn, 
			# it gains/resets its Attack Action.
			has_attack_action_available = true
			if attacks_remaining <= 0:
				attacks_remaining = maxi(1, base_attacks_per_turn)
			revealed_to_players.clear()
			
			# Note: We do NOT reset 'has_move_action_available' because 
			# you said "a card can only realistically move once per turn".
	
	# --- Handle Effect Triggers ---
	if was_face_down and face_up: # It was face-down and is being flipped UP
		if not GameConstantsRef.silent_simulation:
			match trigger_source:
				GameConstants.TriggerSource.PLAYER_CHOICE:
					print(name, ": 'On-Faceup' (Battlecry) effects trigger.")
				GameConstants.TriggerSource.COMBAT_REVEAL: 
					print(name, ": Revealed in combat. (No Battlecry)")
				_:
					print(name, ": Flipped by Effect/Rule.")

	# --- Handle Action Consumption ---
	if trigger_source == GameConstants.TriggerSource.PLAYER_CHOICE:
		use_action(ActionType.FLIP, GameConstants.TriggerSource.PLAYER_CHOICE)

	# --- INITIATE STATE CHANGE ---
	is_face_down = new_is_face_down

func reset_action() -> void:
	performed_action_type = ActionType.NONE
	_reset_action_visuals() # Reset greyed-out visual

	# Grant the full action budget first.
	has_move_action_available = true
	has_attack_action_available = true
	has_flip_action_available = true
	has_flipped_up_this_turn = false
	attacks_remaining = maxi(1, base_attacks_per_turn)
	if not GameConstantsRef.silent_simulation: print(name, " actions reset. Move:", has_move_action_available, "Attack:", has_attack_action_available, "Flip:", has_flip_action_available)

	if card_is_in_slot and state_machine and is_instance_valid(state_machine):
		if state_machine.get_current_state() != state_machine.State.ON_BOARD_IDLE:
			state_machine.transition_to(
				state_machine.State.ON_BOARD_IDLE, 
				{ "trigger_source": GameConstants.TriggerSource.GAME_RULE }
			)


func can_perform_action(action_to_check: ActionType) -> bool:
	match action_to_check:
		ActionType.ENTER:
			# ENTER action is typically only valid when placing from hand.
			# Once on board, a card cannot "re-enter" in the same way.
			return card_is_in_slot == null # True if not on board yet
		ActionType.MOVE:
			return has_move_action_available and card_is_in_slot != null
		ActionType.ATTACK:
			# Cannot attack if face-down
			if is_face_down:
				return false
			return has_attack_action_available and card_is_in_slot != null
		ActionType.FLIP:
			return is_face_down and has_flip_action_available and card_is_in_slot != null
		ActionType.SPELL_CAST:
			# Add specific spell logic here when spells are implemented
			return true # Placeholder
	return false # Default for NONE or unhandled

func set_can_retaliate(can_it: bool) -> void:
	can_retaliate = can_it

func has_any_board_action_available() -> bool:
	return (has_move_action_available or has_attack_action_available) and card_is_in_slot != null

func take_damage(amount: int) -> void: # No longer returns a boolean for this approach
	if amount <= 0 or current_health <= 0: return

	var previous_health = current_health
	current_health = max(0, current_health - amount)
	
	if not GameConstantsRef.silent_simulation: print(name, " (", db_key, ") took ", amount, " damage. Health: ", current_health, "/", base_health)
	emit_signal("health_changed", current_health, previous_health, self)
	
	_update_health_visual() 
	
	if current_health <= 0:
		_die() 
	elif state_machine and is_instance_valid(state_machine):
		state_machine.transition_to(state_machine.State.DAMAGED)

func heal(amount: int) -> void:
	var hp_cap: int = maxi(base_health, max_health)
	if amount <= 0 or current_health <= 0 or current_health >= hp_cap: return

	var previous_health = current_health
	current_health = mini(hp_cap, current_health + amount)
	
	if not GameConstantsRef.silent_simulation: print(name, " (", db_key, ") healed ", amount, ". Health: ", current_health, "/", hp_cap)
	emit_signal("health_changed", current_health, previous_health, self)
	_update_health_visual()

func _die() -> void: # This is the base implementation, can be overridden
	if not GameConstantsRef.silent_simulation: print(name, " (", db_key, ") is initiating its death sequence (_die called). Current health: ", current_health)
	if is_instance_valid(board_shadow_rect):
		board_shadow_rect.visible = false

	if state_machine and is_instance_valid(state_machine):
		state_machine.transition_to(state_machine.State.DEATH)

	if not GameConstantsRef.silent_simulation: print(name, " (", db_key, ") has completed its death effects/animations and is emitting 'died' signal.")
	self.emit_signal("died") # Signal that standard death processing by managers can occur

	if not GameConstantsRef.silent_simulation: print(name, " (", db_key, ") is now queueing itself for deletion.")
	queue_free() # Card removes itself from the scene tree



# --- VIRTUAL METHODS - To be overridden in Card.gd/EnemyCard.gd ---

func sync_state_from_data(data: Dictionary):
	# 1. LOAD BASELINE FROM DATABASE (.tres resource first, legacy CARDS fallback)
	var needs_reload: bool = false
	if data.has("db_key"):
		var incoming_key := str(data.db_key)
		needs_reload = (self.db_key != incoming_key) or (self.card_data == null)
		self.db_key = incoming_key
		var database_entry: Dictionary = {}
		if needs_reload:
			var card_resource: CardData = CardCatalog.find_card_template(self.db_key)
			if card_resource != null:
				self.card_data = card_resource.clone_for_match()
		if self.card_data != null:
			database_entry = self.card_data.to_legacy_dict()
		elif CardDatabase.CARDS.has(self.db_key):
			database_entry = CardDatabase.CARDS[self.db_key]
		if not database_entry.is_empty():
			self.card_name = database_entry.get("displayName", self.db_key)
			self.base_attack = database_entry.get("attack", 0)
			self.base_health = database_entry.get("health", 1)
			self.base_cost = database_entry.get("apCost", 0)
			self.base_move_range = database_entry.get("moveRange", 1)
			self.base_attack_range = database_entry.get("attackRange", 1)
			self.base_attacks_per_turn = maxi(1, int(database_entry.get("attacksPerTurn", 1)))
			self.card_type_enum = database_entry.get("type", GameConstants.CardType.HERO)
			self.faction_enum = database_entry.get("faction", GameConstants.Faction.NEUTRAL)
			self.atlas_path_info = database_entry.get("atlasPath", "")
			self.atlas_region_info = database_entry.get("atlasRegion", [])
	
	# 2. OVERRIDE BASE STATS (Permanent Buffs)
	# If server sends these, it means the base value itself has changed
	var was_on_board_face_up: bool = is_instance_valid(card_is_in_slot) and not is_face_down
	var previous_attack_val: int = current_attack
	var previous_health_val: int = current_health
	if data.has("base_attack"): self.base_attack = data.base_attack
	if data.has("base_health"):
		self.base_health = data.base_health
		self.max_health = maxi(self.max_health, self.base_health)
	if data.has("max_health"): self.max_health = maxi(1, int(data["max_health"]))
	if data.has("min_hp_clamp"): set_meta("min_hp_clamp", int(data["min_hp_clamp"]))
	if data.has("base_move_range"): self.base_move_range = data.base_move_range
	if data.has("base_attack_range"): self.base_attack_range = data.base_attack_range
	
	# 3. APPLY CURRENT STATE (Temporary Buffs / Damage)
	if data.has("owner_player_id"):
		var server_owner_id: int = int(data["owner_player_id"])
		var desired_is_player: bool = (server_owner_id == 1)
		if not OS.has_feature("server"):
			var conn_mgr := get_node_or_null("/root/ConnectionManager")
			if conn_mgr != null and "my_player_number" in conn_mgr and int(conn_mgr.my_player_number) > 0:
				desired_is_player = (server_owner_id == int(conn_mgr.my_player_number))
		if self.is_player_card != desired_is_player:
			set_owner_is_player(desired_is_player)
	var face_down_changed: bool = false
	var flipped_to_face_down: bool = false
	if data.has("is_face_down") and self.is_face_down != bool(data.is_face_down):
		flipped_to_face_down = (not self.is_face_down) and bool(data.is_face_down)
		self.is_face_down = bool(data.is_face_down)
		face_down_changed = true
	if flipped_to_face_down:
		reset_dynamic_stats_to_base()
		synced_status_ids.clear()
		synced_artifact_info.clear()
	if data.has("current_attack"): self.current_attack = data.current_attack
	if data.has("current_health"):
		self.current_health = data.current_health
		if self.current_health > self.max_health:
			self.max_health = self.current_health
	if data.has("current_cost"): self.current_cost = data.current_cost
	if data.has("current_move_range"): self.current_move_range = data.current_move_range
	if data.has("current_attack_range"): self.current_attack_range = data.current_attack_range
	if data.has("can_retaliate"): self.can_retaliate = data.can_retaliate
	if data.has("attacks_remaining"): self.attacks_remaining = int(data.attacks_remaining)
	if was_on_board_face_up and not is_face_down and not OS.has_feature("server"):
		if current_health > previous_health_val:
			var is_max_hp_boost: bool = current_health > base_health and previous_health_val >= base_health
			CardVFXController.play_heal_vfx(self, current_health - previous_health_val, is_max_hp_boost)
		if current_attack > previous_attack_val:
			CardVFXController.play_atk_buff_vfx(self, current_attack - previous_attack_val)
		elif current_attack < previous_attack_val:
			CardVFXController.play_atk_debuff_vfx(self, previous_attack_val - current_attack)
	var had_board_action := has_move_action_available or has_attack_action_available or has_flip_action_available
	if data.has("can_move"): self.has_move_action_available = bool(data.can_move)
	if data.has("can_attack"): self.has_attack_action_available = bool(data.can_attack)
	if data.has("can_flip"): self.has_flip_action_available = bool(data.can_flip)
	var has_board_action_now := has_move_action_available or has_attack_action_available or has_flip_action_available
	if not OS.has_feature("server") and is_instance_valid(card_is_in_slot):
		var is_playing_enter_animation := false
		var anim_player := get_node_or_null("AnimationPlayer") as AnimationPlayer
		if anim_player != null and anim_player.is_playing() and anim_player.current_animation == "CardAnimations/place_on_board":
			is_playing_enter_animation = true
		if not is_playing_enter_animation:
			if not had_board_action and has_board_action_now:
				play_action_ready_visual()
			elif had_board_action and not has_board_action_now:
				_apply_action_used_visuals()
	
	## 4. OVERRIDE VISUALS (If specific atlas data provided)
	#if data.has("atlasPath"): self.atlas_path_info = data.atlasPath
	#if data.has("atlasRegion"): self.atlas_region_info = data.atlasRegion
	
	# 5. REFRESH VISUALS (apply synced_artifact_info first so ATK display separates artifact bonus from innate ATK)
	if data.has("artifact") and data["artifact"] is Dictionary:
		synced_artifact_info = data["artifact"]
	_update_visuals_from_data()
	if face_down_changed or needs_reload:
		_update_visual_state()
	if is_instance_valid(card_is_in_slot):
		apply_board_indicator_pose()
		if has_method("apply_owner_bar_color"):
			call("apply_owner_bar_color")
	if data.has("sealed_layers"):
		synced_sealed_layers = int(data["sealed_layers"])
	if data.has("statuses"):
		synced_status_ids.clear()
		for raw_status_id in data["statuses"]:
			synced_status_ids.append(int(raw_status_id))
		if not synced_status_ids.has(int(GameConstants.StatusType.SEALED)):
			synced_sealed_layers = 0
		elif synced_sealed_layers <= 0:
			synced_sealed_layers = 1
		update_status_icon_visuals(synced_status_ids)
	elif flipped_to_face_down:
		synced_sealed_layers = 0
		update_status_icon_visuals(synced_status_ids)
	if data.has("artifact") and data["artifact"] is Dictionary:
		update_artifact_badge_visuals(synced_artifact_info)
	update_trait_badge_visuals()

func _update_visuals_from_data() -> void:
	var card_image_node = get_node_or_null("CardImage")
	if is_instance_valid(card_image_node) and atlas_path_info != "" and atlas_region_info.size() == 4:
		var new_atlas = AtlasTexture.new()
		var atlas_res = load_cached_client_resource(atlas_path_info)
		if atlas_res is AtlasTexture: new_atlas.atlas = atlas_res.atlas
		elif atlas_res is Texture2D: new_atlas.atlas = atlas_res
		else: return
		
		new_atlas.region = Rect2(atlas_region_info[0],
								atlas_region_info[1], 
								atlas_region_info[2], 
								atlas_region_info[3]
								)
		card_image_node.texture = new_atlas
	
	var stats_node = get_node_or_null("CardImage/Stats")
	if is_instance_valid(stats_node):
		match card_type_enum:
			GameConstants.CardType.ARTIFACT, GameConstants.CardType.SPELL:
				stats_node.visible = false
			GameConstants.CardType.PLOY:
				stats_node.visible = false
				# This is only on special cases where Ploys have an HP value tied to them
				# Hence we need the stats node to be visible particularly the HP
				if base_health > 0: 
					stats_node.visible = true
					var atk_img = stats_node.get_node_or_null("AttackImage")
					if atk_img: atk_img.visible = false
				else:
					stats_node.visible = false
			_: 
				# Standard Unit
				stats_node.visible = true
				# Ensure Attack is visible if it was hidden by Ploy logic
				var atk_img = stats_node.get_node_or_null("AttackImage")
				if atk_img: atk_img.visible = true

	# 3. Text Updates
	_update_attack_visual()
	_update_health_visual()

	var ap_cost_node = get_node_or_null("ApCostImage/Cost")
	if ap_cost_node: ap_cost_node.text = str(base_cost)
	
	var type_node = get_node_or_null("TypeImage/Type") 
	if type_node: type_node.text = str(card_type_enum)
	
	_update_health_visual()
	_update_visual_state()
	update_trait_badge_visuals()

func _update_health_visual(force_red: bool = false) -> void:
	var health_label = get_node_or_null("CardImage/Stats/HealthImage/Health")
	if is_instance_valid(health_label):
		health_label.text = str(current_health)
		var effective_max_hp: int = maxi(base_health, max_health)
		if current_health < effective_max_hp or current_health < base_health or force_red:
			health_label.add_theme_color_override("default_color", Color("#f16d87"))
		elif current_health > base_health:
			health_label.add_theme_color_override("default_color", Color("#52ffaa"))
		else:
			if health_label.has_theme_color_override("default_color"):
				health_label.remove_theme_color_override("default_color")

func get_artifact_bonus_attack() -> int:
	if equipped_artifact != null:
		return maxi(0, equipped_artifact.bonus_attack)
	if bool(synced_artifact_info.get("has_artifact", false)):
		return maxi(0, int(synced_artifact_info.get("artifact_attack", 0)))
	return 0


func get_displayed_innate_attack() -> int:
	# Keep the unit's pink ATK badge strictly for innate + unit-buff attack; artifact bonus ATK is displayed separately in its cyan badge.
	return maxi(0, current_attack - get_artifact_bonus_attack())


func _update_attack_visual() -> void:
	var stats_node = get_node_or_null("CardImage/Stats")
	if not is_instance_valid(stats_node): return
	
	var attack_label = stats_node.get_node_or_null("AttackImage/Attack")
	if is_instance_valid(attack_label):
		var displayed_attack: int = get_displayed_innate_attack()
		attack_label.text = str(displayed_attack)
		
		if displayed_attack > base_attack:
			attack_label.add_theme_color_override("default_color", Color(0.22, 1.0, 0.25, 1.0))
		elif displayed_attack < base_attack:
			attack_label.add_theme_color_override("default_color", Color.RED)
		else:
			if attack_label.has_theme_color_override("default_color"):
				attack_label.remove_theme_color_override("default_color")

func apply_board_indicator_pose() -> void:
	if not is_instance_valid(card_is_in_slot):
		return
	var owner_panel := get_node_or_null("CardImage/Stats/Panel") as CanvasItem
	if is_instance_valid(owner_panel):
		owner_panel.visible = not is_face_down
	var type_img := get_node_or_null("TypeImage") as Node2D
	if is_instance_valid(type_img):
		# In Card.tscn, TypeImage and its child Type label are both rotated PI so the icon/text renders upright.
		type_img.rotation = PI
		type_img.skew = 0.0
		type_img.visible = not is_face_down


func _update_visual_state() -> void:
	# Base implementation handles BOARD STATE only
	if not is_instance_valid(card_is_in_slot): return

	var card_image = get_node_or_null("CardImage")
	var card_back = get_node_or_null("CardBackImage")
	var ap_cost = get_node_or_null("ApCostImage")
	var type_img = get_node_or_null("TypeImage")

	if is_face_down:
		if card_image: card_image.visible = false
		if card_back: card_back.visible = true
		if ap_cost: ap_cost.visible = false
		if type_img: type_img.visible = false
	else:
		if card_image: card_image.visible = true
		if card_back: card_back.visible = false
		# By default on board, we hide AP cost but show Type (per your previous fix)
		if ap_cost: ap_cost.visible = false 
		if type_img: type_img.visible = true
		update_trait_badge_visuals()
	apply_board_indicator_pose()

func update_health_display(new_hp: int, is_lethal: bool = false):
	current_health = new_hp
	_update_health_visual(is_lethal)

func _apply_action_used_visuals() -> void:
	if has_meta("action_modulate_tween"):
		var old_tween: Tween = get_meta("action_modulate_tween")
		if is_instance_valid(old_tween) and old_tween.is_valid():
			old_tween.kill()
		remove_meta("action_modulate_tween")
	var card_image = get_node_or_null("CardImage")
	var card_back = get_node_or_null("CardBackImage")
	# Both face-up and face-down (set) board cards gray out immediately when exhausted/placed.
	if is_instance_valid(card_image):
		card_image.self_modulate = Color("656565")
	if is_instance_valid(card_back):
		card_back.self_modulate = Color("656565")


## Smoothly transitions a board card from grayed-out to lit-up when an action refresh
## (such as Charge on entry) activates. Hook fire/aura VFX here when ready.
func play_action_ready_visual() -> void:
	if has_meta("action_modulate_tween"):
		var old_tween: Tween = get_meta("action_modulate_tween")
		if is_instance_valid(old_tween) and old_tween.is_valid():
			old_tween.kill()
		remove_meta("action_modulate_tween")
	var card_image = get_node_or_null("CardImage")
	var card_back = get_node_or_null("CardBackImage")
	if is_inside_tree() and get_tree() != null:
		var ready_tween: Tween = get_tree().create_tween()
		ready_tween.set_parallel(true)
		if is_instance_valid(card_image):
			ready_tween.tween_property(card_image, "self_modulate", Color.WHITE, 0.25)
		if is_instance_valid(card_back):
			ready_tween.tween_property(card_back, "self_modulate", Color.WHITE, 0.25)
		set_meta("action_modulate_tween", ready_tween)
	else:
		if is_instance_valid(card_image):
			card_image.self_modulate = Color.WHITE
		if is_instance_valid(card_back):
			card_back.self_modulate = Color.WHITE

# 4. VISUALS: Placeholder for your particle logic
func _spawn_damage_particle(amount: int):
	print("VFX: ", name, " took ", amount, " damage!")
	# Example:
	# var floats = floating_text_scene.instantiate()
	# floats.text = "-" + str(amount)
	# add_child(floats)

func _reset_action_visuals() -> void:
	if has_meta("action_modulate_tween"):
		var old_tween: Tween = get_meta("action_modulate_tween")
		if is_instance_valid(old_tween) and old_tween.is_valid():
			old_tween.kill()
		remove_meta("action_modulate_tween")
	var card_image = get_node_or_null("CardImage")
	var card_back = get_node_or_null("CardBackImage")
	if is_instance_valid(card_image): # Ensure node exists
		card_image.self_modulate = Color.WHITE
	if is_instance_valid(card_back):
		card_back.self_modulate = Color.WHITE

func setup_for_mulligan_display() -> void:
	if state_machine and state_machine.get_current_state() != state_machine.State.MULLIGAN:
		# print("BaseCard '", name, "': Transitioning to MULLIGAN state via setup_for_mulligan_display.")
		state_machine.transition_to(state_machine.State.MULLIGAN, {"trigger_source": GameConstants.TriggerSource.PLAYER_CHOICE})


func ensure_board_shadow_node() -> ColorRect:
	if OS.has_feature("server"):
		return null
	if is_instance_valid(board_shadow_rect):
		return board_shadow_rect
	var existing_shadow := get_node_or_null("BoardDropShadow") as ColorRect
	if existing_shadow != null:
		board_shadow_rect = existing_shadow
		return board_shadow_rect
	if not ResourceLoader.exists(BOARD_SHADOW_SHADER_PATH):
		return null
	if cached_board_shadow_shader == null:
		cached_board_shadow_shader = load_cached_client_resource(BOARD_SHADOW_SHADER_PATH) as Shader
	var shadow_shader := cached_board_shadow_shader
	if shadow_shader == null:
		return null
	var shadow_material := ShaderMaterial.new()
	shadow_material.shader = shadow_shader
	board_shadow_rect = ColorRect.new()
	board_shadow_rect.name = "BoardDropShadow"
	board_shadow_rect.material = shadow_material
	board_shadow_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_shadow_rect.size = Vector2(246.0, 296.0)
	board_shadow_rect.position = -board_shadow_rect.size * 0.5 + Vector2(0.0, 18.0)
	board_shadow_rect.z_index = -2
	board_shadow_rect.modulate.a = 0.0
	add_child(board_shadow_rect)
	return board_shadow_rect


func set_board_lift_visual(should_lift: bool, immediate: bool = false) -> void:
	if OS.has_feature("server") or not is_inside_tree() or not is_instance_valid(card_is_in_slot):
		return
	if is_board_lift_active == should_lift and not immediate:
		return
	is_board_lift_active = should_lift
	if board_lift_tween != null and board_lift_tween.is_valid():
		board_lift_tween.kill()
		board_lift_tween = null

	var shadow_node: ColorRect = ensure_board_shadow_node() if should_lift else board_shadow_rect
	if is_instance_valid(shadow_node) and should_lift:
		shadow_node.visible = true
	var use_local_space: bool = (get_parent() == card_is_in_slot.get_parent())
	var lift_offset_y: float = 6.5 if should_lift else 0.0
	var target_y: float = (card_is_in_slot.position.y if use_local_space else card_is_in_slot.global_position.y) - lift_offset_y
	var target_shadow_alpha: float = 1.0 if should_lift else 0.0

	if immediate:
		if not is_animating_move:
			if use_local_space:
				position.y = target_y
			else:
				global_position.y = target_y
		if is_instance_valid(shadow_node):
			shadow_node.modulate.a = target_shadow_alpha
		return

	board_lift_tween = create_tween()
	board_lift_tween.set_parallel(true)
	if not is_animating_move:
		board_lift_tween.tween_property(self, "position:y" if use_local_space else "global_position:y", target_y, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if is_instance_valid(shadow_node):
		board_lift_tween.tween_property(shadow_node, "modulate:a", target_shadow_alpha, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func update_trait_badge_visuals() -> void:
	if OS.has_feature("server"):
		return
	var card_image_node := get_node_or_null("CardImage")
	if not is_instance_valid(card_image_node):
		return

	var badge_container := card_image_node.get_node_or_null("BoardTraitBadges") as Node2D
	var active_paths: Array[String] = []
	if card_type_enum == GameConstants.CardType.HERO or card_type_enum == GameConstants.CardType.EMPEROR:
		if current_move_range >= 2 and ResourceLoader.exists(BADGE_MOVE_RANGE_PATH):
			active_paths.append(BADGE_MOVE_RANGE_PATH)
		if current_attack_range >= 2 and ResourceLoader.exists(BADGE_ATTACK_RANGE_PATH):
			active_paths.append(BADGE_ATTACK_RANGE_PATH)
		if base_attacks_per_turn >= 2 and ResourceLoader.exists(BADGE_DOUBLE_ATTACK_PATH):
			active_paths.append(BADGE_DOUBLE_ATTACK_PATH)

	if active_paths.is_empty() or not is_instance_valid(card_is_in_slot):
		if is_instance_valid(badge_container):
			badge_container.visible = false
		return

	if not is_instance_valid(badge_container):
		badge_container = Node2D.new()
		badge_container.name = "BoardTraitBadges"
		badge_container.position = Vector2(-64.0, -88.0)
		badge_container.z_index = 4
		card_image_node.add_child(badge_container)

	badge_container.visible = true
	for child in badge_container.get_children():
		child.queue_free()

	var additive_mat := CanvasItemMaterial.new()
	additive_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for badge_index in range(active_paths.size()):
		var badge_texture := load_cached_client_resource(active_paths[badge_index]) as Texture2D
		if badge_texture == null:
			continue
		var badge_sprite := Sprite2D.new()
		badge_sprite.texture = badge_texture
		badge_sprite.material = additive_mat
		badge_sprite.scale = Vector2(0.16, 0.16)
		badge_sprite.position = Vector2(0.0, float(badge_index) * 52.0)
		badge_container.add_child(badge_sprite)


func update_artifact_badge_visuals(artifact_info: Dictionary) -> void:
	if OS.has_feature("server"):
		return
	var card_image_node := get_node_or_null("CardImage")
	if not is_instance_valid(card_image_node):
		return
	var badge_root := card_image_node.get_node_or_null("BoardArtifactBadges") as Node2D
	var has_artifact: bool = bool(artifact_info.get("has_artifact", false))
	var incoming_turns: int = int(artifact_info.get("artifact_turns", 0))
	var ploy_turns: int = int(artifact_info.get("ploy_turns", 0))
	var show_ploy_timer: bool = card_type_enum == GameConstants.CardType.PLOY and ploy_turns > 0
	var destroyed_by_effect: bool = bool(artifact_info.get("destroyed_by_effect", false))
	var was_artifact := had_synced_artifact
	had_synced_artifact = has_artifact and is_instance_valid(card_is_in_slot) and not is_face_down
	last_synced_artifact_turns = incoming_turns if has_artifact else 0
	if is_instance_valid(card_is_in_slot) and not is_face_down:
		if not was_artifact and has_artifact:
			CardVFXController.play_artifact_equip_vfx(self)
		elif was_artifact and not has_artifact:
			# Natural timer expiration (1 -> 0) simply hides the timer & stat pill;
			# only play the crisp shatter VFX when an artifact is actively destroyed by a card effect!
			if destroyed_by_effect:
				CardVFXController.play_artifact_break_vfx(self)
	if (not has_artifact and not show_ploy_timer) or not is_instance_valid(card_is_in_slot) or is_face_down:
		if is_instance_valid(badge_root):
			badge_root.visible = false
		return

	if not is_instance_valid(badge_root):
		badge_root = Node2D.new()
		badge_root.name = "BoardArtifactBadges"
		badge_root.z_index = 6
		card_image_node.add_child(badge_root)

	badge_root.visible = true
	for child in badge_root.get_children():
		child.queue_free()

	var turns_left: int = incoming_turns if has_artifact else ploy_turns
	var bonus_atk: int = int(artifact_info.get("artifact_attack", 0)) if has_artifact else 0
	var bonus_hp: int = int(artifact_info.get("artifact_health", 0)) if has_artifact else 0
	var badge_font: Font = load_cached_client_resource(ARTIFACT_BADGE_FONT_PATH) as Font

	# 1. Top-left duration pill using real battle_btn_time.png sprite (leaves top-right Type badge uncovered)
	if turns_left > 0:
		var timer_pill := PanelContainer.new()
		timer_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pill_style := StyleBoxFlat.new()
		pill_style.bg_color = Color(0.04, 0.05, 0.09, 0.94)
		pill_style.border_color = Color(0.75, 0.84, 0.98, 0.45)
		pill_style.set_border_width_all(2)
		pill_style.set_corner_radius_all(8)
		pill_style.set_content_margin_all(4)
		pill_style.content_margin_left = 8
		pill_style.content_margin_right = 10
		timer_pill.add_theme_stylebox_override("panel", pill_style)

		var timer_row := HBoxContainer.new()
		timer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		timer_row.add_theme_constant_override("separation", 6)
		timer_row.alignment = BoxContainer.ALIGNMENT_CENTER

		if ResourceLoader.exists(ARTIFACT_TIMER_ICON_PATH):
			var clock_texture := load_cached_client_resource(ARTIFACT_TIMER_ICON_PATH) as Texture2D
			if clock_texture != null:
				var clock_rect := TextureRect.new()
				clock_rect.texture = clock_texture
				clock_rect.custom_minimum_size = Vector2(26.0, 26.0)
				clock_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				clock_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				clock_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
				timer_row.add_child(clock_rect)

		var timer_label := Label.new()
		timer_label.text = str(turns_left)
		if badge_font != null:
			timer_label.add_theme_font_override("font", badge_font)
		timer_label.add_theme_font_size_override("font_size", 30)
		timer_label.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0, 1.0))
		timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		timer_row.add_child(timer_label)

		timer_pill.add_child(timer_row)
		timer_pill.position = Vector2(-102.0, -124.0)
		badge_root.add_child(timer_pill)

	# 2. Small round artifact bonus stat pills layered tightly beside ATK (right of sword) and HP (right of drop)
	if bonus_atk > 0:
		badge_root.add_child(create_artifact_stat_pill(str(bonus_atk), Vector2(-78.0, 94.0), badge_font))
	if bonus_hp > 0:
		badge_root.add_child(create_artifact_stat_pill(str(bonus_hp), Vector2(94.0, 94.0), badge_font))


func create_artifact_stat_pill(value_text: String, pill_position: Vector2, badge_font: Font = null) -> PanelContainer:
	var stat_pill := PanelContainer.new()
	stat_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stat_pill.custom_minimum_size = Vector2(38.0, 38.0)
	var circle_style := StyleBoxFlat.new()
	circle_style.bg_color = Color(0.04, 0.06, 0.10, 0.95)
	circle_style.border_color = Color(0.42, 0.90, 1.0, 0.95)
	circle_style.set_border_width_all(3)
	circle_style.set_corner_radius_all(19)
	stat_pill.add_theme_stylebox_override("panel", circle_style)

	var stat_label := Label.new()
	stat_label.text = value_text
	if badge_font != null:
		stat_label.add_theme_font_override("font", badge_font)
	stat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stat_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stat_label.add_theme_font_size_override("font_size", 26)
	stat_label.add_theme_color_override("font_color", Color(0.55, 0.96, 1.0, 1.0))
	stat_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stat_pill.add_child(stat_label)
	stat_pill.position = pill_position
	return stat_pill


func update_status_icon_visuals(active_status_ids: Array) -> void:
	if OS.has_feature("server"):
		return
	CardVFXController.sync_card_vfx(self, active_status_ids)
	var icon_root := get_node_or_null("BoardStatusIcons") as Node2D
	if not is_instance_valid(card_is_in_slot) or active_status_ids.is_empty():
		if is_instance_valid(icon_root):
			icon_root.visible = false
		return

	if icon_root == null:
		icon_root = Node2D.new()
		icon_root.name = "BoardStatusIcons"
		icon_root.z_index = 4
		add_child(icon_root)

	icon_root.visible = true
	for child in icon_root.get_children():
		child.queue_free()

	var active_paths: Array[String] = []
	var extra_badges: Array[Dictionary] = []
	for raw_status_id in active_status_ids:
		var status_id := int(raw_status_id)
		if STATUS_ICON_PATHS.has(status_id):
			var icon_path: String = str(STATUS_ICON_PATHS[status_id])
			if ResourceLoader.exists(icon_path):
				active_paths.append(icon_path)
		elif status_id == GameConstants.StatusType.SEALED:
			extra_badges.append({"text": "SEAL", "color": Color(0.95, 0.42, 0.42)})
		elif status_id == GameConstants.StatusType.CANNOT_MOVE:
			extra_badges.append({"text": "ROOT", "color": Color(0.95, 0.72, 0.30)})

	if active_paths.is_empty() and extra_badges.is_empty():
		icon_root.visible = false
		return

	var spacing := 44.0
	var start_x := -((active_paths.size() - 1) * spacing * 0.5)
	for icon_index in range(active_paths.size()):
		var icon_texture := load_cached_client_resource(active_paths[icon_index]) as Texture2D
		if icon_texture == null:
			continue
		var icon_sprite := Sprite2D.new()
		icon_sprite.texture = icon_texture
		icon_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_sprite.position = Vector2(start_x + float(icon_index) * spacing, -108.0)
		icon_sprite.scale = Vector2(1.0, 1.0)
		icon_root.add_child(icon_sprite)

	if not extra_badges.is_empty():
		var badge_y := -138.0 if not active_paths.is_empty() else -108.0
		var badge_spacing := 72.0
		var badge_start_x := -((extra_badges.size() - 1) * badge_spacing * 0.5)
		for badge_index in range(extra_badges.size()):
			var badge_info: Dictionary = extra_badges[badge_index]
			var badge_label := Label.new()
			badge_label.text = str(badge_info["text"])
			badge_label.add_theme_font_size_override("font_size", 22)
			badge_label.add_theme_color_override("font_color", badge_info["color"])
			badge_label.position = Vector2(badge_start_x + float(badge_index) * badge_spacing - 30.0, badge_y)
			icon_root.add_child(badge_label)
