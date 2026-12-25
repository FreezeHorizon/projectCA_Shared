extends SceneTree

## High-speed silent parallel round-robin tournament & evolutionary deck tuner for ProjectCA.
## Supports sharding matches across multiple headless Godot worker processes for massive throughput.
##
## Examples:
##   Godot_console.exe --headless --path "..." --script res://Shared/Tests/tune_bot_decks.gd -- --mode=roundrobin --pairs=8 --worker=0 --workers=6 --out=rr_w0.json
##   Godot_console.exe --headless --path "..." --script res://Shared/Tests/tune_bot_decks.gd -- --mode=tune --pairs=4 --worker=0 --workers=6 --out=tune_w0.json

var bot_presets_script: GDScript = null
var bot_ai_script: GDScript = null
var local_match_host_script: GDScript = null
var game_constants_script: GDScript = null

const MAX_TURNS_PER_MATCH: int = 50


func _init() -> void:
	call_deferred("run_from_args")


func parse_user_args() -> Dictionary:
	var config: Dictionary = {
		"mode": "roundrobin",
		"pairs": 4,
		"worker": 0,
		"workers": 1,
		"seed": 20261225,
		"out": "",
	}
	for raw_arg in OS.get_cmdline_user_args():
		var arg := str(raw_arg)
		if arg.begins_with("--mode="):
			config["mode"] = arg.substr(7).strip_edges().to_lower()
		elif arg.begins_with("--pairs="):
			config["pairs"] = maxi(1, int(arg.substr(8)))
		elif arg.begins_with("--worker="):
			config["worker"] = maxi(0, int(arg.substr(9)))
		elif arg.begins_with("--workers="):
			config["workers"] = maxi(1, int(arg.substr(10)))
		elif arg.begins_with("--seed="):
			config["seed"] = int(arg.substr(7))
		elif arg.begins_with("--out="):
			config["out"] = arg.substr(6).strip_edges()
	return config


func run_from_args() -> void:
	bot_presets_script = load("res://Shared/Bot/BotPresetDecks.gd") as GDScript
	bot_ai_script = load("res://Shared/Bot/BotAI.gd") as GDScript
	local_match_host_script = load("res://Shared/Bot/LocalMatchHost.gd") as GDScript
	game_constants_script = load("res://Shared/CardManager/GameConstants.gd") as GDScript

	# Enable silent simulation to eliminate thousands of per-check stdout prints.
	game_constants_script.set("silent_simulation", true)

	var cfg := parse_user_args()
	var worker_idx: int = int(cfg["worker"])
	var total_workers: int = int(cfg["workers"])
	var pairs_per_matchup: int = int(cfg["pairs"])
	var base_seed: int = int(cfg["seed"])
	var mode: String = str(cfg["mode"])
	var out_path: String = str(cfg["out"])

	seed(base_seed + worker_idx * 9973)
	var start_ms: int = Time.get_ticks_msec()

	var presets: Array = bot_presets_script.call("get_all_presets")
	var preset_ids: Array[String] = []
	var deck_map: Dictionary = {}
	var archetype_map: Dictionary = {}
	for preset in presets:
		var pid: String = str(preset.get("preset_id", ""))
		preset_ids.append(pid)
		deck_map[pid] = bot_presets_script.call("build_deck_data", pid)
		archetype_map[pid] = str(preset.get("archetype", "control"))

	var result_payload: Dictionary = {}
	if mode == "tune":
		result_payload = await run_tune_mode(preset_ids, deck_map, archetype_map, pairs_per_matchup, worker_idx, total_workers)
	else:
		result_payload = await run_round_robin_mode(preset_ids, deck_map, archetype_map, pairs_per_matchup, worker_idx, total_workers)

	var elapsed_s: float = float(Time.get_ticks_msec() - start_ms) / 1000.0
	result_payload["worker"] = worker_idx
	result_payload["workers"] = total_workers
	result_payload["elapsed_seconds"] = elapsed_s
	var total_matches: int = int(result_payload.get("total_matches", 0))
	result_payload["matches_per_second"] = float(total_matches) / maxf(0.001, elapsed_s)

	if not out_path.is_empty():
		var file := FileAccess.open(out_path, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(result_payload, "\t"))
			file.close()

	print("[WORKER %d/%d] mode=%s matches=%d elapsed=%.2fs (%.2f matches/s)" % [
		worker_idx + 1, total_workers, mode, total_matches, elapsed_s, float(result_payload["matches_per_second"])
	])
	quit(0)


func run_round_robin_mode(
	preset_ids: Array[String],
	deck_map: Dictionary,
	archetype_map: Dictionary,
	pairs_per_matchup: int,
	worker_idx: int,
	total_workers: int
) -> Dictionary:
	var deck_stats: Dictionary = {}
	for pid in preset_ids:
		deck_stats[pid] = {"wins": 0, "losses": 0, "draws": 0, "games": 0, "total_turns": 0}
	var matchup_stats: Dictionary = {}

	var work_index: int = 0
	var total_matches: int = 0

	for i in range(preset_ids.size()):
		for j in range(i + 1, preset_ids.size()):
			var id_a: String = preset_ids[i]
			var id_b: String = preset_ids[j]
			var pair_key: String = "%s__vs__%s" % [id_a, id_b]
			for _pair in range(pairs_per_matchup):
				var should_run: bool = (work_index % total_workers) == worker_idx
				work_index += 1
				if not should_run:
					continue

				if not matchup_stats.has(pair_key):
					matchup_stats[pair_key] = {"a": id_a, "b": id_b, "a_wins": 0, "b_wins": 0, "draws": 0}

				var res1: Dictionary = simulate_match(deck_map[id_a], archetype_map[id_a], deck_map[id_b], archetype_map[id_b])
				total_matches += 1
				update_pair_stats(deck_stats, id_a, id_b, res1)
				if int(res1["winner"]) == 1:
					matchup_stats[pair_key]["a_wins"] += 1
				elif int(res1["winner"]) == 2:
					matchup_stats[pair_key]["b_wins"] += 1
				else:
					matchup_stats[pair_key]["draws"] += 1

				var res2: Dictionary = simulate_match(deck_map[id_b], archetype_map[id_b], deck_map[id_a], archetype_map[id_a])
				total_matches += 1
				update_pair_stats(deck_stats, id_b, id_a, res2)
				if int(res2["winner"]) == 1:
					matchup_stats[pair_key]["b_wins"] += 1
				elif int(res2["winner"]) == 2:
					matchup_stats[pair_key]["a_wins"] += 1
				else:
					matchup_stats[pair_key]["draws"] += 1

				await process_frame

	return {
		"mode": "roundrobin",
		"total_matches": total_matches,
		"deck_stats": deck_stats,
		"matchup_stats": matchup_stats,
	}


func get_candidate_mutations() -> Array:
	return [
		{
			"id": "lp_curse_neutral_v1",
			"deck_id": "lp_curse_control",
			"label": "LP Curse: -2x Cursed Mirror, +2x Erge",
			"remove": ["Cursed Mirror", "Cursed Mirror"],
			"add": ["Erge", "Erge"],
		},
		{
			"id": "lp_curse_neutral_v2",
			"deck_id": "lp_curse_control",
			"label": "LP Curse: -2x Evil Murmur, +2x Vodnik",
			"remove": ["Evil Murmur", "Evil Murmur"],
			"add": ["Vodnik", "Vodnik"],
		},
		{
			"id": "lp_curse_neutral_v3",
			"deck_id": "lp_curse_control",
			"label": "LP Curse: -2x Forbidden Fruit, +2x Heros",
			"remove": ["Forbidden Fruit", "Forbidden Fruit"],
			"add": ["Heros", "Heros"],
		},
		{
			"id": "lp_curse_neutral_v4",
			"deck_id": "lp_curse_control",
			"label": "LP Curse: -2x Moloch, +2x Irad",
			"remove": ["Moloch", "Moloch"],
			"add": ["Irad", "Irad"],
		},
		{
			"id": "lp_curse_neutral_v5",
			"deck_id": "lp_curse_control",
			"label": "LP Curse: -2x Cursed Mirror -1x Sion, +2x Erge +1x Nintu",
			"remove": ["Cursed Mirror", "Cursed Mirror", "Sion"],
			"add": ["Erge", "Erge", "Nintu"],
		},
		{
			"id": "lp_demon_neutral_v1",
			"deck_id": "lp_demon_tempo",
			"label": "LP Demon: -1x Bunny Mastema -1x Mulciber, +2x Erge",
			"remove": ["Bunny Mastema", "Mulciber"],
			"add": ["Erge", "Erge"],
		},
		{
			"id": "veda_fury_neutral_v1",
			"deck_id": "veda_injured_fury",
			"label": "Veda Fury: -2x Alaksmi, +2x Erge",
			"remove": ["Alaksmi", "Alaksmi"],
			"add": ["Erge", "Erge"],
		},
		{
			"id": "veda_fortress_neutral_v1",
			"deck_id": "veda_iron_fortress",
			"label": "Veda Fortress: -1x Carvaka -1x Mystical Bell, +2x Nintu",
			"remove": ["Carvaka", "Mystical Bell"],
			"add": ["Nintu", "Nintu"],
		},
	]


func run_tune_mode(
	preset_ids: Array[String],
	deck_map: Dictionary,
	archetype_map: Dictionary,
	pairs_per_opponent: int,
	worker_idx: int,
	total_workers: int
) -> Dictionary:
	var candidates := get_candidate_mutations()
	var results: Dictionary = {}
	var work_index: int = 0
	var total_matches: int = 0

	for cand in candidates:
		var cand_id: String = str(cand["id"])
		var target_id: String = str(cand["deck_id"])
		var base_deck: DeckData = deck_map[target_id]
		var mutated_deck: DeckData = clone_and_swap_deck(base_deck, cand["remove"], cand["add"])
		if mutated_deck == null:
			results[cand_id] = {"label": str(cand["label"]), "invalid": true}
			continue

		for opp_id in preset_ids:
			if opp_id == target_id:
				continue
			for _pair in range(pairs_per_opponent):
				var should_run: bool = (work_index % total_workers) == worker_idx
				work_index += 1
				if not should_run:
					continue

				if not results.has(cand_id):
					results[cand_id] = {
						"deck_id": target_id,
						"label": str(cand["label"]),
						"base_wins": 0,
						"base_games": 0,
						"mut_wins": 0,
						"mut_games": 0,
						"base_draws": 0,
						"mut_draws": 0,
					}

				var b1: Dictionary = simulate_match(base_deck, archetype_map[target_id], deck_map[opp_id], archetype_map[opp_id])
				var b2: Dictionary = simulate_match(deck_map[opp_id], archetype_map[opp_id], base_deck, archetype_map[target_id])
				results[cand_id]["base_games"] += 2
				if int(b1["winner"]) == 1: results[cand_id]["base_wins"] += 1
				elif int(b1["winner"]) == 0: results[cand_id]["base_draws"] += 1
				if int(b2["winner"]) == 2: results[cand_id]["base_wins"] += 1
				elif int(b2["winner"]) == 0: results[cand_id]["base_draws"] += 1

				var m1: Dictionary = simulate_match(mutated_deck, archetype_map[target_id], deck_map[opp_id], archetype_map[opp_id])
				var m2: Dictionary = simulate_match(deck_map[opp_id], archetype_map[opp_id], mutated_deck, archetype_map[target_id])
				results[cand_id]["mut_games"] += 2
				if int(m1["winner"]) == 1: results[cand_id]["mut_wins"] += 1
				elif int(m1["winner"]) == 0: results[cand_id]["mut_draws"] += 1
				if int(m2["winner"]) == 2: results[cand_id]["mut_wins"] += 1
				elif int(m2["winner"]) == 0: results[cand_id]["mut_draws"] += 1

				total_matches += 4
				await process_frame

	return {
		"mode": "tune",
		"total_matches": total_matches,
		"candidate_results": results,
	}


func clone_and_swap_deck(original: DeckData, remove_ids: Array, add_ids: Array) -> DeckData:
	var deck := DeckData.new()
	deck.deck_id = original.deck_id + "_mut"
	deck.deck_name = original.deck_name
	deck.emperor_id = original.emperor_id
	deck.curse_queue = original.curse_queue.duplicate()
	var cards: Array[String] = original.card_ids.duplicate()
	for r_id in remove_ids:
		var idx: int = cards.find(str(r_id))
		if idx < 0:
			return null
		cards.remove_at(idx)
	for a_id in add_ids:
		cards.append(str(a_id))
	deck.card_ids = cards
	var validation: Dictionary = DeckValidator.validate_deck(deck)
	if not bool(validation.get("valid", false)):
		return null
	return deck


func update_pair_stats(stats: Dictionary, p1_id: String, p2_id: String, result: Dictionary) -> void:
	var winner: int = int(result["winner"])
	var turns: int = int(result["turns"])
	stats[p1_id]["games"] += 1
	stats[p2_id]["games"] += 1
	stats[p1_id]["total_turns"] += turns
	stats[p2_id]["total_turns"] += turns
	if winner == 1:
		stats[p1_id]["wins"] += 1
		stats[p2_id]["losses"] += 1
	elif winner == 2:
		stats[p2_id]["wins"] += 1
		stats[p1_id]["losses"] += 1
	else:
		stats[p1_id]["draws"] += 1
		stats[p2_id]["draws"] += 1


func simulate_match(p1_deck: DeckData, p1_archetype: String, p2_deck: DeckData, p2_archetype: String) -> Dictionary:
	var host: Node = local_match_host_script.new()
	root.add_child(host)
	var p1_ai: RefCounted = bot_ai_script.new(1, p1_archetype)
	var p2_ai: RefCounted = bot_ai_script.new(1, p2_archetype)
	host.call("configure_match", p1_deck, "lp_curse_control", 1, true, p2_deck)
	host.call("start_new_match")
	host.call("resolve_bot_mulligan", 1, p1_ai)
	host.call("resolve_bot_mulligan", 2, p2_ai)

	var turns_played: int = 0
	var total_actions: int = 0
	while int(host.get("current_game_phase")) != 4 and turns_played < MAX_TURNS_PER_MATCH:
		var active_id: int = int(host.get("current_player_id"))
		var active_ai: RefCounted = p1_ai if active_id == 1 else p2_ai
		var actions: Array = host.call("run_bot_turn_sync", active_id, active_ai)
		total_actions += actions.size()
		turns_played += 1

	var winner: int = int(host.get("winner_player_id"))
	if winner < 0:
		winner = 0
	var reason: String = str(host.get("game_over_reason"))
	host.queue_free()
	return {"winner": winner, "turns": turns_played, "actions": total_actions, "reason": reason}
