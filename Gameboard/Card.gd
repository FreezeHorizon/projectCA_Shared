class_name Card extends BaseCard # Inherits from BaseCard

signal hovered(card_instance: Card) 
signal hovered_off(card_instance: Card)

#signal card_selected(card_instance: Card) # This card was selected on board


#-----------------------------------------------------------------------------
# LIFECYCLE METHODS
#-----------------------------------------------------------------------------
func _ready() -> void:
	super._ready() # CORRECTED: Call super for _ready (usually works like this or with ())
	if material:
		material = material.duplicate()
	self.is_player_card = true 
	self.scale = Vector2(0.5, 0.5)
	self.position = Vector2(1110.0, 631.0)
	if scale == Vector2.ONE: 
		scale = Vector2(0.5, 0.5) 
	
	var area_2d = get_node_or_null("Area2D")
	if is_instance_valid(area_2d):
		if not area_2d.mouse_entered.is_connected(_on_area_2d_mouse_entered):
			area_2d.mouse_entered.connect(_on_area_2d_mouse_entered)
		if not area_2d.mouse_exited.is_connected(_on_area_2d_mouse_exited):
			area_2d.mouse_exited.connect(_on_area_2d_mouse_exited)
	else:
		printerr("Card '", name, "': Area2D node not found for input signals.")
	add_to_group("PlayerCards")

#func _process(_delta: float) -> void: #for debugging purposes
	#if self.is_emperor_card:
		#print(self.position)
		#print((randi()%2)+1) 
const ALLY_OWNER_BAR_COLOR := Color(0.22, 0.78, 1.0, 1.0)
const ENEMY_OWNER_BAR_COLOR := Color(1.0, 0.16, 0.24, 1.0)
const ALLY_BOARD_OUTLINE_COLOR := Color(0.32, 0.85, 1.0, 0.95)
const ENEMY_BOARD_OUTLINE_COLOR := Color(1.0, 0.20, 0.26, 0.98)


func set_owner_is_player(is_player: bool) -> void:
	super.set_owner_is_player(is_player)
	if is_player:
		if is_in_group("EnemyCards"):
			remove_from_group("EnemyCards")
		if not is_in_group("PlayerCards"):
			add_to_group("PlayerCards")
	else:
		if is_in_group("PlayerCards"):
			remove_from_group("PlayerCards")
		if not is_in_group("EnemyCards"):
			add_to_group("EnemyCards")
	var col_shape := get_node_or_null("Area2D/CollisionShape2D") as CollisionShape2D
	if is_instance_valid(col_shape):
		# Only disable hit collision for enemy cards sitting face-down in EnemyHand;
		# board units (allied or enemy) must always remain raycastable for combat and inspection.
		col_shape.disabled = (not is_player) and (not is_instance_valid(card_is_in_slot))
	apply_owner_bar_color()
	if is_inside_tree():
		_update_visual_state()


func apply_owner_bar_color() -> void:
	var owner_bar := get_node_or_null("CardImage/Stats/Panel") as Panel
	if is_instance_valid(owner_bar):
		var base_style := owner_bar.get_theme_stylebox("panel")
		var bar_style: StyleBoxFlat = base_style.duplicate() as StyleBoxFlat if base_style is StyleBoxFlat else StyleBoxFlat.new()
		bar_style.bg_color = ALLY_OWNER_BAR_COLOR if is_player_card else ENEMY_OWNER_BAR_COLOR
		owner_bar.add_theme_stylebox_override("panel", bar_style)
		owner_bar.visible = is_instance_valid(card_is_in_slot) and not is_face_down
	var outline := get_node_or_null("CardOutline") as Sprite2D
	if is_instance_valid(outline):
		if is_instance_valid(card_is_in_slot):
			outline.self_modulate = ALLY_BOARD_OUTLINE_COLOR if is_player_card else ENEMY_BOARD_OUTLINE_COLOR
			outline.scale = Vector2(1.065, 1.065)
		else:
			outline.self_modulate = Color.WHITE
			outline.scale = Vector2(1.035, 1.035)


#-----------------------------------------------------------------------------
# VISUAL UPDATE IMPLEMENTATIONS (Overrides from BaseCard)
#-----------------------------------------------------------------------------

func _update_visual_state() -> void:
	if not is_instance_valid(card_is_in_slot):
		if is_player_card:
			# --- PLAYER HAND LOGIC (Face Up) ---
			if get_node_or_null("CardImage"): get_node("CardImage").visible = true
			if get_node_or_null("CardBackImage"): get_node("CardBackImage").visible = false
			if get_node_or_null("ApCostImage"): get_node("ApCostImage").visible = true
			if get_node_or_null("TypeImage"): get_node("TypeImage").visible = true
		else:
			# --- ENEMY HAND LOGIC (Face Down) ---
			if get_node_or_null("CardImage"): get_node("CardImage").visible = false
			if get_node_or_null("CardBackImage"): get_node("CardBackImage").visible = true
			if get_node_or_null("ApCostImage"): get_node("ApCostImage").visible = false
			if get_node_or_null("TypeImage"): get_node("TypeImage").visible = false
		return # Exit, don't run board logic

	# --- BOARD LOGIC (Run Base) ---
	super._update_visual_state()
	apply_owner_bar_color()

#-----------------------------------------------------------------------------
# INPUT HANDLERS (Specific to Player Card)
#-----------------------------------------------------------------------------
func _on_area_2d_mouse_entered() -> void:
	if not is_player_card:
		return
	var mulligan_manager = get_node_or_null("../../MulliganManager") # Path might need adjustment from Main
	var in_mulligan_phase = is_instance_valid(mulligan_manager) and mulligan_manager.mull_phase
	
	if not card_is_in_slot and not in_mulligan_phase and state_machine.get_current_state() == state_machine.State.IN_HAND:
		# This hover logic is now primarily handled by PlayerHand.gd
		# This card can emit a signal, but PlayerHand decides the "true" hover.
		# state_machine.transition_to(state_machine.State.HOVERING) # Let PlayerHand manage this transition
		pass
	
	emit_signal("hovered", self)

func _on_area_2d_mouse_exited() -> void:
	if not is_player_card:
		return
	emit_signal("hovered_off", self)
