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
		"decks_file": "",
		"daemon_dir": "",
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
		elif arg.begins_with("--decks_file="):
			config["decks_file"] = arg.substr(13).strip_edges()
		elif arg.begins_with("--daemon_dir="):
			config["daemon_dir"] = arg.substr(13).strip_edges()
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

	var offline_explorers: Array = bot_presets_script.call("get_offline_explorer_presets")
	for exp_preset in offline_explorers:
		var eid: String = str(exp_preset.get("preset_id", ""))
		if not deck_map.has(eid):
			deck_map[eid] = bot_presets_script.call("build_deck_data_from_dict", exp_preset)
			archetype_map[eid] = str(exp_preset.get("archetype", "control"))

	if mode == "eval_worker_daemon":
		await run_eval_worker_daemon_mode(str(cfg["daemon_dir"]), preset_ids, deck_map, archetype_map, worker_idx, total_workers)
		quit(0)
		return

	var result_payload: Dictionary = {}
	if mode == "tune":
		result_payload = await run_tune_mode(preset_ids, deck_map, archetype_map, pairs_per_matchup, worker_idx, total_workers)
	elif mode == "eval_decks":
		result_payload = await run_eval_decks_mode(str(cfg["decks_file"]), preset_ids, deck_map, archetype_map, pairs_per_matchup, worker_idx, total_workers)
	elif mode == "dump_open_pool":
		result_payload = build_open_pool_catalog_payload(deck_map, archetype_map)
	elif mode == "open_evolve":
		result_payload = await run_open_evolve_mode(str(cfg["decks_file"]), deck_map, archetype_map, pairs_per_matchup, base_seed + worker_idx * 9973)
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


func get_legal_open_pool_cards(emperor_id: String) -> Array[Dictionary]:
	var emperor_res: CardData = DeckValidator.resolve_card(emperor_id)
	if emperor_res == null:
		return []
	var pool: Array[Dictionary] = []
	for card_item in CardCatalog.load_all_cards():
		if card_item == null or card_item.is_token:
			continue
		if card_item.card_type == game_constants_script.CardType.EMPEROR:
			continue
		if card_item.faction != emperor_res.faction and card_item.faction != game_constants_script.Faction.NEUTRAL:
			continue
		var max_copies: int = game_constants_script.get_max_copies_for_card(card_item.card_type, card_item.rarity)
		pool.append({
			"id": card_item.id,
			"max_copies": max_copies,
			"cost": card_item.ap_cost,
			"card_type": int(card_item.card_type),
			"faction": int(card_item.faction),
		})
	return pool


func build_open_pool_catalog_payload(deck_map: Dictionary, archetype_map: Dictionary) -> Dictionary:
	var pools: Dictionary = {}
	for emp_id in DeckValidator.VALID_EMPEROR_IDS:
		pools[emp_id] = get_legal_open_pool_cards(emp_id)
	var decks_out: Dictionary = {}
	for did in deck_map.keys():
		var d: DeckData = deck_map[did]
		if d == null:
			continue
		decks_out[did] = {
			"emperor_id": d.emperor_id,
			"archetype": str(archetype_map.get(did, "control")),
			"curse_queue": d.curse_queue.duplicate(),
			"card_ids": d.card_ids.duplicate(),
		}
	return {
		"mode": "dump_open_pool",
		"total_matches": 0,
		"legal_pools": pools,
		"decks": decks_out,
	}


func mutate_deck_from_open_pool(
	base_deck: DeckData,
	legal_pool: Array[Dictionary],
	rng: RandomNumberGenerator,
	swap_count: int
) -> Dictionary:
	if base_deck == null or legal_pool.is_empty():
		return {}
	for _attempt in range(32):
		var mut_deck := DeckData.new()
		mut_deck.deck_id = base_deck.deck_id + "_evo"
		mut_deck.deck_name = base_deck.deck_name
		mut_deck.emperor_id = base_deck.emperor_id
		mut_deck.curse_queue = base_deck.curse_queue.duplicate()
		var cards: Array[String] = base_deck.card_ids.duplicate()
		var removed: Array[String] = []
		var added: Array[String] = []
		var actual_swaps: int = clampi(swap_count, 1, mini(4, cards.size()))
		for _s in range(actual_swaps):
			var rm_idx: int = rng.randi_range(0, cards.size() - 1)
			removed.append(cards[rm_idx])
			cards.remove_at(rm_idx)
		mut_deck.card_ids = cards

		var add_ok: bool = true
		for _s in range(actual_swaps):
			var picked_id: String = ""
			for _pick_try in range(40):
				var entry: Dictionary = legal_pool[rng.randi_range(0, legal_pool.size() - 1)]
				var cand_id: String = str(entry["id"])
				var max_c: int = int(entry["max_copies"])
				if removed.has(cand_id) and actual_swaps == 1:
					continue
				if mut_deck.get_copy_count(cand_id) >= max_c:
					continue
				picked_id = cand_id
				break
			if picked_id.is_empty():
				add_ok = false
				break
			mut_deck.card_ids.append(picked_id)
			added.append(picked_id)
		if not add_ok:
			continue
		var validation: Dictionary = DeckValidator.validate_deck(mut_deck)
		if bool(validation.get("valid", false)):
			return {
				"deck": mut_deck,
				"removed": removed,
				"added": added,
			}
	return {}


func run_open_evolve_mode(
	spec_file: String,
	deck_map: Dictionary,
	archetype_map: Dictionary,
	pairs_per_opponent: int,
	evo_seed: int
) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = evo_seed
	var spec: Dictionary = {}
	if not spec_file.is_empty() and FileAccess.file_exists(spec_file):
		var sf := FileAccess.open(spec_file, FileAccess.READ)
		if sf != null:
			var parsed: Variant = JSON.parse_string(sf.get_as_text())
			sf.close()
			if parsed is Dictionary:
				spec = parsed

	var seed_ids: Array = spec.get("seed_decks", ["lp_meta_control", "veda_burst_aggro", "onmyodo_conservative_aggro"])
	var gauntlet_ids: Array = spec.get("opponents", [
		"onmyodo_flood_nurarihyon",
		"veda_grendel_tempo",
		"lp_hyper_aggro",
		"exp_lp_freeze_turbo_control",
		"exp_veda_panta_aggro_bell",
		"exp_onmyodo_spirit_tempo",
	])
	var generations: int = maxi(1, int(spec.get("generations", 3)))
	var children_per_gen: int = maxi(1, int(spec.get("children_per_gen", 4)))
	var total_matches: int = 0
	var evolution_report: Dictionary = {}
	var rising_cards: Dictionary = {}
	var falling_cards: Dictionary = {}

	for raw_seed_id in seed_ids:
		var seed_id: String = str(raw_seed_id)
		if not deck_map.has(seed_id):
			continue
		var champion_deck: DeckData = deck_map[seed_id]
		var champion_arch: String = str(archetype_map.get(seed_id, "control"))
		var legal_pool: Array[Dictionary] = get_legal_open_pool_cards(champion_deck.emperor_id)
		var base_eval: Dictionary = evaluate_single_deck_against_gauntlet(champion_deck, champion_arch, gauntlet_ids, deck_map, archetype_map, pairs_per_opponent)
		total_matches += int(base_eval["games"])
		var champion_wr: float = float(base_eval["wr"])
		var history: Array[Dictionary] = [{
			"generation": 0,
			"wr": champion_wr,
			"wins": int(base_eval["wins"]),
			"games": int(base_eval["games"]),
			"removed": [],
			"added": [],
		}]

		for gen in range(1, generations + 1):
			var best_child_deck: DeckData = null
			var best_child_wr: float = champion_wr
			var best_child_meta: Dictionary = {}
			for _c in range(children_per_gen):
				var swap_cnt: int = rng.randi_range(1, 2)
				var mut: Dictionary = mutate_deck_from_open_pool(champion_deck, legal_pool, rng, swap_cnt)
				if mut.is_empty():
					continue
				var child_deck: DeckData = mut["deck"]
				var child_eval: Dictionary = evaluate_single_deck_against_gauntlet(child_deck, champion_arch, gauntlet_ids, deck_map, archetype_map, pairs_per_opponent)
				total_matches += int(child_eval["games"])
				var child_wr: float = float(child_eval["wr"])
				if child_wr > best_child_wr:
					best_child_wr = child_wr
					best_child_deck = child_deck
					best_child_meta = {
						"generation": gen,
						"wr": child_wr,
						"wins": int(child_eval["wins"]),
						"games": int(child_eval["games"]),
						"removed": mut["removed"],
						"added": mut["added"],
					}
			if best_child_deck != null:
				champion_deck = best_child_deck
				champion_wr = best_child_wr
				history.append(best_child_meta)
				for cid_add in best_child_meta["added"]:
					rising_cards[str(cid_add)] = int(rising_cards.get(str(cid_add), 0)) + 1
				for cid_rm in best_child_meta["removed"]:
					falling_cards[str(cid_rm)] = int(falling_cards.get(str(cid_rm), 0)) + 1
			await process_frame

		evolution_report[seed_id] = {
			"baseline_wr": float(base_eval["wr"]),
			"final_wr": champion_wr,
			"final_card_ids": champion_deck.card_ids.duplicate(),
			"history": history,
		}

	return {
		"mode": "open_evolve",
		"total_matches": total_matches,
		"evolution_report": evolution_report,
		"rising_cards": rising_cards,
		"falling_cards": falling_cards,
	}


func evaluate_single_deck_against_gauntlet(
	cand_deck: DeckData,
	cand_arch: String,
	gauntlet_ids: Array,
	deck_map: Dictionary,
	archetype_map: Dictionary,
	pairs_per_opponent: int
) -> Dictionary:
	var wins: int = 0
	var losses: int = 0
	var draws: int = 0
	var games: int = 0
	for raw_opp in gauntlet_ids:
		var opp_id: String = str(raw_opp)
		if not deck_map.has(opp_id):
			continue
		for _p in range(pairs_per_opponent):
			var r1: Dictionary = simulate_match(cand_deck, cand_arch, deck_map[opp_id], archetype_map[opp_id])
			games += 1
			if int(r1["winner"]) == 1:
				wins += 1
			elif int(r1["winner"]) == 2:
				losses += 1
			else:
				draws += 1
			var r2: Dictionary = simulate_match(deck_map[opp_id], archetype_map[opp_id], cand_deck, cand_arch)
			games += 1
			if int(r2["winner"]) == 2:
				wins += 1
			elif int(r2["winner"]) == 1:
				losses += 1
			else:
				draws += 1
	var wr: float = (float(wins) + 0.5 * float(draws)) / maxf(1.0, float(games))
	return {"wins": wins, "losses": losses, "draws": draws, "games": games, "wr": wr}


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


func run_eval_decks_mode(
	decks_file: String,
	preset_ids: Array[String],
	deck_map: Dictionary,
	archetype_map: Dictionary,
	pairs_per_opponent: int,
	worker_idx: int,
	total_workers: int
) -> Dictionary:
	var results: Dictionary = {}
	if decks_file.is_empty() or not FileAccess.file_exists(decks_file):
		printerr("[EVAL_DECKS] Missing decks_file: %s" % decks_file)
		return {"mode": "eval_decks", "total_matches": 0, "candidate_results": results, "error": "missing decks_file"}

	var file := FileAccess.open(decks_file, FileAccess.READ)
	if file == null:
		return {"mode": "eval_decks", "total_matches": 0, "candidate_results": results, "error": "failed to open decks_file"}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return {"mode": "eval_decks", "total_matches": 0, "candidate_results": results, "error": "invalid json"}

	var spec: Dictionary = parsed as Dictionary
	var candidates: Array = spec.get("candidates", [])
	var default_opponents: Array = spec.get("opponents", ["lp_meta_control", "veda_stall4robe_otk", "lp_curse_control", "veda_iron_fortress"])

	# Merge built-in presets with optional custom_opponents from co-evolution JSON.
	var eval_deck_map: Dictionary = deck_map.duplicate()
	var eval_archetype_map: Dictionary = archetype_map.duplicate()
	var custom_opps: Dictionary = spec.get("custom_opponents", {})
	for opp_key in custom_opps.keys():
		var raw_opp_spec: Variant = custom_opps[opp_key]
		if not (raw_opp_spec is Dictionary):
			continue
		var opp_spec: Dictionary = raw_opp_spec as Dictionary
		var opp_deck := build_deck_from_spec(str(opp_key), opp_spec)
		var opp_val: Dictionary = DeckValidator.validate_deck(opp_deck)
		if bool(opp_val.get("valid", false)):
			eval_deck_map[str(opp_key)] = opp_deck
			eval_archetype_map[str(opp_key)] = str(opp_spec.get("archetype", "control"))
		else:
			printerr("[EVAL_DECKS] Invalid custom opponent '%s': %s" % [str(opp_key), str(opp_val.get("errors", []))])

	var work_index: int = 0
	var total_matches: int = 0

	for raw_cand in candidates:
		if not (raw_cand is Dictionary):
			continue
		var cand: Dictionary = raw_cand as Dictionary
		var cand_id: String = str(cand.get("id", ""))
		var cand_arch: String = str(cand.get("archetype", "aggro_meta"))
		var cand_deck := build_deck_from_spec(cand_id, cand)
		var cand_opponents: Array = cand.get("opponents", default_opponents)

		var validation: Dictionary = DeckValidator.validate_deck(cand_deck)
		if not bool(validation.get("valid", false)):
			results[cand_id] = {"invalid": true, "errors": validation.get("errors", [])}
			continue

		for raw_opp in cand_opponents:
			var opp_id: String = str(raw_opp)
			if not eval_deck_map.has(opp_id):
				continue
			for _pair in range(pairs_per_opponent):
				var should_run: bool = (work_index % total_workers) == worker_idx
				work_index += 1
				if not should_run:
					continue

				if not results.has(cand_id):
					results[cand_id] = {
						"wins": 0,
						"losses": 0,
						"draws": 0,
						"games": 0,
						"total_plies": 0,
						"win_plies": 0,
						"loss_plies": 0,
						"reasons": {"emperor": 0, "deck_out": 0, "turn_cap": 0},
						"round_buckets": {"r1_8": 0, "r9_10": 0, "r11_12": 0, "r13_15": 0, "r16_plus": 0},
						"by_opponent": {},
						"own_card_stats": {},
						"opp_card_stats": {},
						"opening_play_stats": {},
						"tactical_telemetry": {
							"crystal_games": 0,
							"crystal_r1": 0,
							"crystal_r2_3": 0,
							"crystal_r4_plus": 0,
							"crystal_unused": 0,
							"bo_casts": 0,
							"bo_enemy_kills": 0,
							"bo_ally_kills": 0,
							"bo_multi_kills": 0,
						},
					}

				var res1: Dictionary = simulate_match(cand_deck, cand_arch, eval_deck_map[opp_id], eval_archetype_map[opp_id])
				record_eval_match(results[cand_id], opp_id, res1, true)
				total_matches += 1

				var res2: Dictionary = simulate_match(eval_deck_map[opp_id], eval_archetype_map[opp_id], cand_deck, cand_arch)
				record_eval_match(results[cand_id], opp_id, res2, false)
				total_matches += 1

	return {
		"mode": "eval_decks",
		"total_matches": total_matches,
		"candidate_results": results,
	}


func run_eval_worker_daemon_mode(
	daemon_dir: String,
	preset_ids: Array[String],
	deck_map: Dictionary,
	archetype_map: Dictionary,
	worker_idx: int,
	total_workers: int
) -> void:
	var req_path: String = daemon_dir.path_join("worker_%d.req" % worker_idx)
	var ready_path: String = daemon_dir.path_join("worker_%d.ready" % worker_idx)
	var rf := FileAccess.open(ready_path, FileAccess.WRITE)
	if rf != null:
		rf.store_string("READY")
		rf.close()

	while true:
		if not FileAccess.file_exists(req_path):
			OS.delay_msec(8)
			continue
		var f := FileAccess.open(req_path, FileAccess.READ)
		var txt: String = f.get_as_text().strip_edges() if f != null else ""
		if f != null:
			f.close()
		if txt.is_empty():
			OS.delay_msec(4)
			continue
		DirAccess.remove_absolute(req_path)
		if txt == "QUIT":
			return
		var parsed: Variant = JSON.parse_string(txt)
		if not (parsed is Dictionary):
			continue
		var job: Dictionary = parsed
		var decks_file: String = str(job.get("decks_file", ""))
		var out_path: String = str(job.get("out", ""))
		var done_path: String = str(job.get("done", out_path + ".done"))
		var job_pairs: int = maxi(1, int(job.get("pairs", 1)))
		var job_seed: int = int(job.get("seed", 20261225))
		seed(job_seed + worker_idx * 9973)

		var t0: int = Time.get_ticks_msec()
		var payload: Dictionary = await run_eval_decks_mode(decks_file, preset_ids, deck_map, archetype_map, job_pairs, worker_idx, total_workers)
		var elapsed_s: float = float(Time.get_ticks_msec() - t0) / 1000.0
		payload["worker"] = worker_idx
		payload["workers"] = total_workers
		payload["elapsed_seconds"] = elapsed_s
		payload["matches_per_second"] = float(int(payload.get("total_matches", 0))) / maxf(0.001, elapsed_s)

		var wf := FileAccess.open(out_path, FileAccess.WRITE)
		if wf != null:
			wf.store_string(JSON.stringify(payload))
			wf.close()
		var df := FileAccess.open(done_path, FileAccess.WRITE)
		if df != null:
			df.store_string("OK")
			df.close()


func build_deck_from_spec(deck_id: String, spec: Dictionary) -> DeckData:
	var built_deck := DeckData.new()
	built_deck.deck_id = deck_id
	built_deck.deck_name = deck_id
	built_deck.emperor_id = str(spec.get("emperor_id", "VedaEmperor1"))
	var typed_queue: Array[int] = []
	for q_val in spec.get("curse_queue", []):
		typed_queue.append(int(q_val))
	built_deck.curse_queue = DeckData.sanitize_curse_queue(typed_queue)
	var typed_cards: Array[String] = []
	for c_val in spec.get("card_ids", []):
		typed_cards.append(str(c_val))
	built_deck.card_ids = typed_cards
	return built_deck


func classify_round_bucket(rounds_played: int) -> String:
	if rounds_played <= 8:
		return "r1_8"
	if rounds_played <= 10:
		return "r9_10"
	if rounds_played <= 12:
		return "r11_12"
	if rounds_played <= 15:
		return "r13_15"
	return "r16_plus"


func classify_end_reason(winner: int, plies: int, raw_reason: String) -> String:
	if raw_reason == "deck_out":
		return "deck_out"
	if winner == 0 and plies >= MAX_TURNS_PER_MATCH:
		return "turn_cap"
	return "emperor"


func record_eval_match(bucket: Dictionary, opp_id: String, match_result: Dictionary, candidate_is_p1: bool) -> void:
	var winner: int = int(match_result["winner"])
	var plies: int = int(match_result["turns"])
	var rounds_played: int = int(ceili(float(plies) / 2.0))
	var raw_reason: String = str(match_result.get("reason", ""))
	var end_reason: String = classify_end_reason(winner, plies, raw_reason)
	var round_bucket: String = classify_round_bucket(rounds_played)
	var cand_won: bool = (winner == 1 and candidate_is_p1) or (winner == 2 and not candidate_is_p1)
	var cand_lost: bool = (winner == 2 and candidate_is_p1) or (winner == 1 and not candidate_is_p1)

	bucket["games"] = int(bucket["games"]) + 1
	bucket["total_plies"] = int(bucket["total_plies"]) + plies
	if cand_won:
		bucket["wins"] = int(bucket["wins"]) + 1
		bucket["win_plies"] = int(bucket["win_plies"]) + plies
	elif cand_lost:
		bucket["losses"] = int(bucket["losses"]) + 1
		bucket["loss_plies"] = int(bucket["loss_plies"]) + plies
	else:
		bucket["draws"] = int(bucket["draws"]) + 1

	var reasons_map: Dictionary = bucket["reasons"]
	reasons_map[end_reason] = int(reasons_map.get(end_reason, 0)) + 1

	var round_map: Dictionary = bucket["round_buckets"]
	round_map[round_bucket] = int(round_map.get(round_bucket, 0)) + 1

	var by_opp: Dictionary = bucket["by_opponent"]
	if not by_opp.has(opp_id):
		by_opp[opp_id] = {
			"wins": 0,
			"losses": 0,
			"draws": 0,
			"games": 0,
			"plies": 0,
			"reasons": {"emperor": 0, "deck_out": 0, "turn_cap": 0},
			"round_buckets": {"r1_8": 0, "r9_10": 0, "r11_12": 0, "r13_15": 0, "r16_plus": 0},
		}
	var opp_entry: Dictionary = by_opp[opp_id]
	opp_entry["games"] = int(opp_entry["games"]) + 1
	opp_entry["plies"] = int(opp_entry["plies"]) + plies
	if cand_won:
		opp_entry["wins"] = int(opp_entry["wins"]) + 1
	elif cand_lost:
		opp_entry["losses"] = int(opp_entry["losses"]) + 1
	else:
		opp_entry["draws"] = int(opp_entry["draws"]) + 1
	var opp_reasons: Dictionary = opp_entry["reasons"]
	opp_reasons[end_reason] = int(opp_reasons.get(end_reason, 0)) + 1
	var opp_rounds: Dictionary = opp_entry["round_buckets"]
	opp_rounds[round_bucket] = int(opp_rounds.get(round_bucket, 0)) + 1

	var own_cards: Array = match_result["p1_cards"] if candidate_is_p1 else match_result["p2_cards"]
	var opp_cards: Array = match_result["p2_cards"] if candidate_is_p1 else match_result["p1_cards"]

	var own_stats: Dictionary = bucket["own_card_stats"]
	for raw_cid in own_cards:
		var cid: String = str(raw_cid)
		if not own_stats.has(cid):
			own_stats[cid] = {"games": 0, "wins": 0, "plies": 0}
		own_stats[cid]["games"] = int(own_stats[cid]["games"]) + 1
		own_stats[cid]["plies"] = int(own_stats[cid]["plies"]) + plies
		if cand_won:
			own_stats[cid]["wins"] = int(own_stats[cid]["wins"]) + 1

	var opp_stats: Dictionary = bucket["opp_card_stats"]
	for raw_cid in opp_cards:
		var cid: String = str(raw_cid)
		if not opp_stats.has(cid):
			opp_stats[cid] = {"games": 0, "opp_wins": 0, "plies": 0}
		opp_stats[cid]["games"] = int(opp_stats[cid]["games"]) + 1
		opp_stats[cid]["plies"] = int(opp_stats[cid]["plies"]) + plies
		if cand_lost:
			opp_stats[cid]["opp_wins"] = int(opp_stats[cid]["opp_wins"]) + 1

	var own_openings: Array = match_result.get("p1_openings", []) if candidate_is_p1 else match_result.get("p2_openings", [])
	var open_stats: Dictionary = bucket["opening_play_stats"]
	for raw_op in own_openings:
		var op_key: String = str(raw_op)
		if not open_stats.has(op_key):
			open_stats[op_key] = {"games": 0, "wins": 0}
		open_stats[op_key]["games"] = int(open_stats[op_key]["games"]) + 1
		if cand_won:
			open_stats[op_key]["wins"] = int(open_stats[op_key]["wins"]) + 1

	var own_tactical: Dictionary = match_result.get("p1_tactical", {}) if candidate_is_p1 else match_result.get("p2_tactical", {})
	if not bucket.has("tactical_telemetry"):
		bucket["tactical_telemetry"] = {
			"crystal_games": 0,
			"crystal_r1": 0,
			"crystal_r2_3": 0,
			"crystal_r4_plus": 0,
			"crystal_unused": 0,
			"bo_casts": 0,
			"bo_enemy_kills": 0,
			"bo_ally_kills": 0,
			"bo_multi_kills": 0,
		}
	var tact_bucket: Dictionary = bucket["tactical_telemetry"]
	for t_key in tact_bucket.keys():
		tact_bucket[t_key] = int(tact_bucket[t_key]) + int(own_tactical.get(t_key, 0))


func simulate_match(p1_deck: DeckData, p1_archetype: String, p2_deck: DeckData, p2_archetype: String) -> Dictionary:
	var host: Node = local_match_host_script.new()
	root.add_child(host)
	var p1_ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, p1_archetype)
	var p2_ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, p2_archetype)
	host.call("configure_match", p1_deck, "lp_curse_control", 1, true, p2_deck)
	host.call("start_new_match")
	host.call("resolve_bot_mulligan", 1, p1_ai)
	host.call("resolve_bot_mulligan", 2, p2_ai)

	var first_active_id: int = int(host.get("current_player_id"))
	var second_player_id: int = 2 if first_active_id == 1 else 1
	var p1_tactical: Dictionary = {
		"crystal_games": 1 if second_player_id == 1 else 0,
		"crystal_r1": 0,
		"crystal_r2_3": 0,
		"crystal_r4_plus": 0,
		"crystal_unused": 0,
		"bo_casts": 0,
		"bo_enemy_kills": 0,
		"bo_ally_kills": 0,
		"bo_multi_kills": 0,
	}
	var p2_tactical: Dictionary = {
		"crystal_games": 1 if second_player_id == 2 else 0,
		"crystal_r1": 0,
		"crystal_r2_3": 0,
		"crystal_r4_plus": 0,
		"crystal_unused": 0,
		"bo_casts": 0,
		"bo_enemy_kills": 0,
		"bo_ally_kills": 0,
		"bo_multi_kills": 0,
	}
	var p1_used_crystal: bool = false
	var p2_used_crystal: bool = false

	var turns_played: int = 0
	var total_actions: int = 0
	var p1_cards: Dictionary = {}
	var p2_cards: Dictionary = {}
	var p1_openings: Dictionary = {}
	var p2_openings: Dictionary = {}
	while int(host.get("current_game_phase")) != 4 and turns_played < MAX_TURNS_PER_MATCH:
		var active_id: int = int(host.get("current_player_id"))
		var active_ai: RefCounted = p1_ai if active_id == 1 else p2_ai
		var actions: Array = host.call("run_bot_turn_sync", active_id, active_ai)
		total_actions += actions.size()
		var target_card_set: Dictionary = p1_cards if active_id == 1 else p2_cards
		var target_open_set: Dictionary = p1_openings if active_id == 1 else p2_openings
		var target_tactical: Dictionary = p1_tactical if active_id == 1 else p2_tactical
		var round_num: int = int(turns_played >> 1) + 1
		for action_entry in actions:
			var a_type: String = str(action_entry.get("type", ""))
			if a_type == "play_card" or a_type == "cast_spell":
				var c_key: String = str(action_entry.get("card_key", ""))
				if not c_key.is_empty():
					target_card_set[c_key] = true
					if round_num <= 5 and c_key != "VedaEmperor1" and c_key != "Emperor of Lost Paradise":
						target_open_set["R%d:%s" % [round_num, c_key]] = true
					if c_key == "Belief Crystal" or c_key == "BeliefCrystal":
						if active_id == 1:
							p1_used_crystal = true
						else:
							p2_used_crystal = true
						if round_num <= 1:
							target_tactical["crystal_r1"] = int(target_tactical["crystal_r1"]) + 1
						elif round_num <= 3:
							target_tactical["crystal_r2_3"] = int(target_tactical["crystal_r2_3"]) + 1
						else:
							target_tactical["crystal_r4_plus"] = int(target_tactical["crystal_r4_plus"]) + 1
					elif c_key == "Blood Offering":
						target_tactical["bo_casts"] = int(target_tactical["bo_casts"]) + 1
						var e_kills: int = int(action_entry.get("meta_enemy_kills", 0))
						var a_kills: int = int(action_entry.get("meta_ally_kills", 0))
						target_tactical["bo_enemy_kills"] = int(target_tactical["bo_enemy_kills"]) + e_kills
						target_tactical["bo_ally_kills"] = int(target_tactical["bo_ally_kills"]) + a_kills
						if e_kills >= 2:
							target_tactical["bo_multi_kills"] = int(target_tactical["bo_multi_kills"]) + 1
		turns_played += 1

	if second_player_id == 1 and not p1_used_crystal:
		p1_tactical["crystal_unused"] = 1
	elif second_player_id == 2 and not p2_used_crystal:
		p2_tactical["crystal_unused"] = 1

	var winner: int = int(host.get("winner_player_id"))
	if winner < 0:
		winner = 0
	var reason: String = str(host.get("game_over_reason"))
	host.free()
	return {
		"winner": winner,
		"turns": turns_played,
		"rounds": int(ceili(float(turns_played) / 2.0)),
		"actions": total_actions,
		"reason": reason,
		"p1_cards": p1_cards.keys(),
		"p2_cards": p2_cards.keys(),
		"p1_openings": p1_openings.keys(),
		"p2_openings": p2_openings.keys(),
		"p1_tactical": p1_tactical,
		"p2_tactical": p2_tactical,
	}
