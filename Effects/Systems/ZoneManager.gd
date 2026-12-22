class_name ZoneManager
extends RefCounted

## Manages per-player Hand, Deck, Graveyard, Banish ("Remove from game"),
## AP economy, and next-spell cost modifiers for EffectManager.
## Pure data/zone logic — safe for headless tests, CardSandbox, and Server.

var effect_manager: Variant = null

# { player_id: Array[CardData] }
var decks: Dictionary = {1: [], 2: []}
var hands: Dictionary = {1: [], 2: []}
var graveyards: Dictionary = {1: [], 2: []}
var banished: Dictionary = {1: [], 2: []}

# { player_id: int }
var player_ap: Dictionary = {1: 0, 2: 0}
var player_max_ap: Dictionary = {1: 0, 2: 0}
var next_spell_cost_delta: Dictionary = {1: 0, 2: 0}
var max_hand_size: int = 10

# Optional external callbacks so CardSandbox or Server can mirror zone changes
# into live HUD / network RPCs without coupling ZoneManager to UI nodes.
var ap_changed_handler: Callable = Callable()
var card_drawn_handler: Callable = Callable()
var unit_removed_handler: Callable = Callable()
var hand_card_cost_changed_handler: Callable = Callable()


func reset_player_zones(player_id: int) -> void:
	decks[player_id] = []
	hands[player_id] = []
	graveyards[player_id] = []
	banished[player_id] = []
	next_spell_cost_delta[player_id] = 0


func reset_all_zones() -> void:
	reset_player_zones(1)
	reset_player_zones(2)


func ensure_player_entry(player_id: int) -> void:
	if not decks.has(player_id):
		reset_player_zones(player_id)
	if not player_ap.has(player_id):
		player_ap[player_id] = 0
	if not player_max_ap.has(player_id):
		player_max_ap[player_id] = 0


func set_deck(player_id: int, cards: Array) -> void:
	ensure_player_entry(player_id)
	var cloned_deck: Array[CardData] = []
	for card_item in cards:
		if card_item is CardData:
			cloned_deck.append((card_item as CardData).clone_for_match())
	decks[player_id] = cloned_deck


func draw_cards(
	player_id: int,
	count: int = 1,
	card_type_filter: int = -1,
	card_id_filter: String = "",
	status_filter: int = -1
) -> Array[CardData]:
	ensure_player_entry(player_id)
	var drawn_list: Array[CardData] = []
	var deck_array: Array = decks[player_id]
	var hand_array: Array = hands[player_id]

	for _step in range(maxi(0, count)):
		var match_index := find_deck_card_index(deck_array, card_type_filter, card_id_filter, status_filter)
		if match_index < 0:
			break
		var drawn_card: CardData = deck_array.pop_at(match_index)
		if hand_array.size() < max_hand_size:
			hand_array.append(drawn_card)
		else:
			graveyards[player_id].append(drawn_card)
		drawn_list.append(drawn_card)
		if card_drawn_handler.is_valid():
			card_drawn_handler.call(player_id, drawn_card)
		fire_card_zone_trigger(drawn_card, player_id, GameConstants.EffectTrigger.ON_DRAWN)
	return drawn_list


func find_deck_card_index(deck_array: Array, card_type_filter: int, card_id_filter: String, status_filter: int = -1) -> int:
	if card_type_filter < 0 and card_id_filter.is_empty() and status_filter < 0:
		return 0 if not deck_array.is_empty() else -1
	for index in range(deck_array.size()):
		var candidate := deck_array[index] as CardData
		if candidate == null:
			continue
		if card_type_filter >= 0 and int(candidate.card_type) != card_type_filter:
			continue
		if not card_id_filter.is_empty() and candidate.id != card_id_filter:
			continue
		if status_filter >= 0 and not candidate.innate_statuses.has(status_filter as GameConstants.StatusType):
			continue
		return index
	return -1


func add_card_to_hand(player_id: int, card_id_or_data: Variant, count: int = 1, cost_delta: int = 0) -> Array[CardData]:
	ensure_player_entry(player_id)
	var added_cards: Array[CardData] = []
	var is_pool_request := (card_id_or_data is String) and CardCatalog.is_random_pool_key(str(card_id_or_data))
	var fixed_template: CardData = null
	if not is_pool_request:
		fixed_template = card_id_or_data if card_id_or_data is CardData else CardCatalog.find_card_template(str(card_id_or_data))
		if fixed_template == null:
			return added_cards
	var hand_array: Array = hands[player_id]
	for _step in range(maxi(1, count)):
		var template: CardData = CardCatalog.pick_random_card_for_pool(str(card_id_or_data)) if is_pool_request else fixed_template
		if template == null:
			break
		var instance_data := template.clone_for_match()
		if cost_delta != 0:
			instance_data.ap_cost = maxi(0, instance_data.ap_cost + cost_delta)
		if hand_array.size() < max_hand_size:
			hand_array.append(instance_data)
			added_cards.append(instance_data)
	return added_cards


func add_card_to_deck(player_id: int, card_id_or_data: Variant, count: int = 1) -> Array[CardData]:
	ensure_player_entry(player_id)
	var added_cards: Array[CardData] = []
	var is_pool_request := (card_id_or_data is String) and CardCatalog.is_random_pool_key(str(card_id_or_data))
	var fixed_template: CardData = null
	if not is_pool_request:
		fixed_template = card_id_or_data if card_id_or_data is CardData else CardCatalog.find_card_template(str(card_id_or_data))
		if fixed_template == null:
			return added_cards
	var deck_array: Array = decks[player_id]
	for _step in range(maxi(1, count)):
		var template: CardData = CardCatalog.pick_random_card_for_pool(str(card_id_or_data)) if is_pool_request else fixed_template
		if template == null:
			break
		var instance_data := template.clone_for_match()
		deck_array.append(instance_data)
		added_cards.append(instance_data)
	return added_cards


func discard_cards(player_id: int, count: int = 1, card_id_filter: String = "") -> Array[CardData]:
	ensure_player_entry(player_id)
	var discarded: Array[CardData] = []
	var hand_array: Array = hands[player_id]
	var grave_array: Array = graveyards[player_id]
	for _step in range(maxi(0, count)):
		if hand_array.is_empty():
			break
		var remove_index := -1
		if card_id_filter.is_empty():
			remove_index = hand_array.size() - 1
		else:
			for index in range(hand_array.size()):
				if (hand_array[index] as CardData).id == card_id_filter:
					remove_index = index
					break
		if remove_index < 0:
			break
		var card_data: CardData = hand_array.pop_at(remove_index)
		grave_array.append(card_data)
		discarded.append(card_data)
	return discarded


func return_unit_to_hand(unit: BaseCard, _parent_context: EffectContext = null) -> bool:
	if not is_instance_valid(unit) or unit.is_emperor_card:
		return false
	var owner_id := unit.get_owner_player_id()
	ensure_player_entry(owner_id)

	if effect_manager != null and unit.card_data != null:
		effect_manager.trigger_card_effects(unit, GameConstants.EffectTrigger.ON_RETURN_TO_HAND)

	var bounce_template: CardData = unit.card_data.clone_for_match() if unit.card_data != null else null
	remove_unit_from_board_without_death(unit)
	if bounce_template != null and (hands[owner_id] as Array).size() < max_hand_size:
		(hands[owner_id] as Array).append(bounce_template)
	if unit_removed_handler.is_valid():
		unit_removed_handler.call(unit, "RETURN_TO_HAND")
	return true


func banish_unit(unit: BaseCard, _parent_context: EffectContext = null) -> bool:
	if not is_instance_valid(unit) or unit.is_emperor_card:
		return false
	var owner_id := unit.get_owner_player_id()
	ensure_player_entry(owner_id)

	if effect_manager != null and unit.card_data != null:
		effect_manager.trigger_card_effects(unit, GameConstants.EffectTrigger.ON_BANISHED)

	var banish_template: CardData = unit.card_data.clone_for_match() if unit.card_data != null else null
	remove_unit_from_board_without_death(unit)
	if banish_template != null:
		(banished[owner_id] as Array).append(banish_template)
	if unit_removed_handler.is_valid():
		unit_removed_handler.call(unit, "BANISHED")
	return true


func recall_from_banish(player_id: int, card_id_filter: String = "") -> CardData:
	ensure_player_entry(player_id)
	var banish_array: Array = banished[player_id]
	if banish_array.is_empty():
		return null
	var target_index := 0
	if not card_id_filter.is_empty():
		target_index = -1
		for index in range(banish_array.size()):
			if (banish_array[index] as CardData).id == card_id_filter:
				target_index = index
				break
	if target_index < 0:
		return null
	var recalled_card: CardData = banish_array.pop_at(target_index)
	if (hands[player_id] as Array).size() < max_hand_size:
		(hands[player_id] as Array).append(recalled_card)
	return recalled_card


func summon_from_deck(player_id: int, card_id_filter: String = "", card_type_filter: int = -1) -> BaseCard:
	ensure_player_entry(player_id)
	var deck_array: Array = decks[player_id]
	var match_index := find_deck_card_index(deck_array, card_type_filter, card_id_filter)
	if match_index < 0 or effect_manager == null or not effect_manager.summon_handler.is_valid():
		return null
	var empty_slot: Variant = find_first_empty_slot()
	if empty_slot == null:
		return null
	var summoned_data: CardData = deck_array.pop_at(match_index)
	var spawned_unit: BaseCard = effect_manager.summon_handler.call(summoned_data, empty_slot, player_id)
	if is_instance_valid(spawned_unit):
		effect_manager.resolve_card_entry_or_flip(spawned_unit, true, GameConstants.TriggerSource.EFFECT_ALLY)
	return spawned_unit


func gain_ap(player_id: int, amount: int, cap: int = 10) -> int:
	ensure_player_entry(player_id)
	player_ap[player_id] = clampi(int(player_ap[player_id]) + amount, 0, cap)
	if ap_changed_handler.is_valid():
		ap_changed_handler.call(player_id, int(player_ap[player_id]))
	return int(player_ap[player_id])


func reduce_next_spell_cost(player_id: int, amount: int) -> void:
	ensure_player_entry(player_id)
	next_spell_cost_delta[player_id] = int(next_spell_cost_delta[player_id]) - maxi(0, amount)


func reduce_random_hand_card_cost(player_id: int, amount: int) -> CardData:
	ensure_player_entry(player_id)
	var hand_array: Array = hands[player_id]
	if hand_array.is_empty():
		if hand_card_cost_changed_handler.is_valid():
			hand_card_cost_changed_handler.call(player_id, null, -maxi(0, amount))
		return null
	var eligible: Array[CardData] = []
	for card_item in hand_array:
		if card_item is CardData and (card_item as CardData).ap_cost > 0:
			eligible.append(card_item as CardData)
	var pool: Array = eligible if not eligible.is_empty() else hand_array
	var chosen_card := pool[randi() % pool.size()] as CardData
	if chosen_card == null:
		return null
	chosen_card.ap_cost = maxi(0, chosen_card.ap_cost - maxi(0, amount))
	if hand_card_cost_changed_handler.is_valid():
		hand_card_cost_changed_handler.call(player_id, chosen_card, -maxi(0, amount))
	return chosen_card


func get_effective_spell_cost(player_id: int, card_data: CardData) -> int:
	if card_data == null:
		return 0
	ensure_player_entry(player_id)
	if card_data.card_type != GameConstants.CardType.SPELL:
		return card_data.ap_cost
	return maxi(0, card_data.ap_cost + int(next_spell_cost_delta[player_id]))


func consume_next_spell_cost_delta(player_id: int) -> void:
	ensure_player_entry(player_id)
	next_spell_cost_delta[player_id] = 0


func remove_unit_from_board_without_death(unit: BaseCard) -> void:
	if is_instance_valid(unit.card_is_in_slot):
		unit.card_is_in_slot.is_occupied = false
		unit.card_is_in_slot.card_in_slot = null
		unit.card_is_in_slot = null
	unit.current_health = 0
	if effect_manager != null:
		effect_manager.unregister_unit(unit)


func find_first_empty_slot() -> Variant:
	if effect_manager == null or effect_manager.game_board == null:
		return null
	var board_slots: Array = effect_manager.game_board.board_slots
	for column in board_slots:
		for slot in column:
			if slot != null and not slot.is_occupied:
				return slot
	return null


func fire_card_zone_trigger(card_data: CardData, owner_player_id: int, trigger: GameConstants.EffectTrigger) -> void:
	if effect_manager == null or card_data == null:
		return
	for card_effect in card_data.effects:
		if card_effect == null or card_effect.trigger != trigger:
			continue
		var effect_context: EffectContext = effect_manager.build_context(null, trigger)
		effect_context.owner_player_id = owner_player_id
		effect_manager.execute_single_effect(card_effect, effect_context)
