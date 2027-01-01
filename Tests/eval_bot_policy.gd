extends SceneTree

## Headless BotAI policy evaluator, A/B baseline benchmark, daemon worker, and replay dumper.
## Uses pure in-memory LocalMatchHost (zero network ports, safe to run alongside live playtest server).
##
## Modes:
##   --mode=ab_vs_baseline     Mirrored P1/P2 games: current BotAI (with optional policy) vs frozen BotAI_Baseline.gd
##   --mode=roundrobin         Mirrored P1/P2 games: current BotAI vs current BotAI across the 7 locked decks
##   --mode=eval_worker_daemon Persistent file-queue worker for PolicyEvolver (C#)

const MAX_TURNS_PER_MATCH: int = 50
const MAX_ACTIONS_PER_TURN: int = 24

const LOCKED_DECK_SPECS: Array[Dictionary] = [
	{"preset_id": "lp_anti_meta_control", "archetype": "meta_control"},
	{"preset_id": "veda_robe_control", "archetype": "fortress"},
	{"preset_id": "lp_meta_control", "archetype": "meta_control"},
	{"preset_id": "lp_frog_anti_set", "archetype": "meta_control"},
	{"preset_id": "veda_control_jarri_elel", "archetype": "fortress"},
	{"preset_id": "veda_control_evo", "archetype": "fortress"},
	{"preset_id": "veda_stall4robe_otk", "archetype": "otk_combo"},
	{"preset_id": "veda_aggro_meta", "archetype": "aggro_meta"},
	{"preset_id": "lp_hyper_aggro", "archetype": "tempo"},
]

const HORIZON_DECK_SPECS: Array[Dictionary] = [
	{"preset_id": "lp_meta_control", "archetype": "meta_control"},
	{"preset_id": "lp_hyper_aggro", "archetype": "tempo"},
	{"preset_id": "veda_robe_control", "archetype": "fortress"},
	{"preset_id": "veda_grendel_tempo", "archetype": "fortress"},
	{"preset_id": "veda_burst_aggro", "archetype": "aggro_meta"},
	{"preset_id": "veda_aggro_meta", "archetype": "aggro_meta"},
	{"preset_id": "onmyodo_charge_shuten", "archetype": "aggro_meta"},
	{"preset_id": "onmyodo_charge_jarri", "archetype": "aggro_meta"},
	{"preset_id": "onmyodo_conservative_aggro", "archetype": "aggro_meta"},
	{"preset_id": "onmyodo_flood_nurarihyon", "archetype": "token_swarm"},
]

var bot_presets_script: GDScript = null
var bot_ai_script: GDScript = null
var baseline_ai_script: GDScript = null
var local_match_host_script: GDScript = null
var game_constants_script: GDScript = null
var policy_profiles_script: GDScript = null

var candidate_accepts_policy_arg: bool = false
var target_difficulty: int = 3


func _init() -> void:
	call_deferred("run_from_args")


func parse_user_args() -> Dictionary:
	var config: Dictionary = {
		"mode": "ab_vs_baseline",
		"pairs": 2,
		"worker": 0,
		"workers": 1,
		"seed": 20261226,
		"out": "",
		"baseline_ai": "",
		"policy_file": "",
		"daemon_dir": "",
		"dump_replays": "",
		"max_replays": 12,
		"deck_set": "locked",
		"difficulty": 3,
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
		elif arg.begins_with("--baseline_ai="):
			config["baseline_ai"] = arg.substr(14).strip_edges()
		elif arg.begins_with("--policy_file="):
			config["policy_file"] = arg.substr(14).strip_edges()
		elif arg.begins_with("--daemon_dir="):
			config["daemon_dir"] = arg.substr(13).strip_edges()
		elif arg.begins_with("--dump_replays="):
			config["dump_replays"] = arg.substr(15).strip_edges()
		elif arg.begins_with("--max_replays="):
			config["max_replays"] = maxi(0, int(arg.substr(14)))
		elif arg.begins_with("--deck_set="):
			config["deck_set"] = arg.substr(11).strip_edges().to_lower()
		elif arg.begins_with("--difficulty="):
			config["difficulty"] = clampi(int(arg.substr(13)), 0, 3)
	return config


func load_json_dict(file_path: String) -> Dictionary:
	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		return {}
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return {}
	var raw_text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw_text)
	if parsed is Dictionary:
		return parsed
	return {}


func detect_policy_arg_support(script_ref: GDScript) -> bool:
	if script_ref == null:
		return false
	for method_info in script_ref.get_script_method_list():
		if str(method_info.get("name", "")) == "_init":
			var args: Array = method_info.get("args", [])
			return args.size() >= 3
	return false


func load_baseline_script(baseline_path: String) -> GDScript:
	if baseline_path.is_empty():
		return null
	var script_obj := load(baseline_path) as GDScript
	if script_obj != null:
		return script_obj
	if FileAccess.file_exists(baseline_path):
		var file := FileAccess.open(baseline_path, FileAccess.READ)
		if file != null:
			var src: String = file.get_as_text()
			file.close()
			var dynamic_script := GDScript.new()
			dynamic_script.source_code = src
			var err: int = dynamic_script.reload()
			if err == OK:
				return dynamic_script
			push_error("Failed to reload baseline AI script from %s (err=%d)" % [baseline_path, err])
	return null


func create_bot_instance(script_ref: GDScript, difficulty: int, archetype: String, policy_overrides: Dictionary, supports_policy: bool) -> RefCounted:
	if supports_policy:
		return script_ref.new(difficulty, archetype, policy_overrides)
	return script_ref.new(difficulty, archetype)


func run_from_args() -> void:
	bot_presets_script = load("res://Shared/Bot/BotPresetDecks.gd") as GDScript
	bot_ai_script = load("res://Shared/Bot/BotAI.gd") as GDScript
	local_match_host_script = load("res://Shared/Bot/LocalMatchHost.gd") as GDScript
	game_constants_script = load("res://Shared/CardManager/GameConstants.gd") as GDScript
	policy_profiles_script = load("res://Shared/Bot/BotPolicyProfiles.gd") as GDScript

	if game_constants_script != null:
		game_constants_script.set("silent_simulation", true)

	candidate_accepts_policy_arg = detect_policy_arg_support(bot_ai_script)

	var cfg := parse_user_args()
	target_difficulty = int(cfg["difficulty"])
	var mode: String = str(cfg["mode"])
	var worker_idx: int = int(cfg["worker"])
	var total_workers: int = int(cfg["workers"])
	var pairs_per_matchup: int = int(cfg["pairs"])
	var base_seed: int = int(cfg["seed"])
	var out_path: String = str(cfg["out"])
	var baseline_path: String = str(cfg["baseline_ai"])
	var policy_overrides: Dictionary = load_json_dict(str(cfg["policy_file"]))
	var replay_dir: String = str(cfg["dump_replays"])
	var max_replays: int = int(cfg["max_replays"])

	if not baseline_path.is_empty():
		baseline_ai_script = load_baseline_script(baseline_path)
		if baseline_ai_script == null:
			push_error("Could not load baseline AI from: " + baseline_path)
			quit(2)
			return
	elif mode == "ab_vs_baseline":
		baseline_ai_script = bot_ai_script

	var deck_map: Dictionary = {}
	var archetype_map: Dictionary = {}
	var preset_ids: Array[String] = []
	if str(cfg["deck_set"]) == "sprint7_30":
		for raw_pid in bot_presets_script.TOP_WINRATE_RANDOM_PRESET_IDS:
			var pid: String = str(raw_pid)
			var meta: Dictionary = bot_presets_script.call("get_preset_by_id", pid)
			preset_ids.append(pid)
			deck_map[pid] = bot_presets_script.call("build_deck_data", pid)
			archetype_map[pid] = str(meta.get("archetype", "control"))
		for raw_exp in bot_presets_script.call("get_offline_explorer_presets"):
			var exp_meta: Dictionary = raw_exp
			var eid: String = str(exp_meta.get("preset_id", ""))
			preset_ids.append(eid)
			deck_map[eid] = bot_presets_script.call("build_offline_explorer_deck_data", eid)
			archetype_map[eid] = str(exp_meta.get("archetype", "control"))
	else:
		var active_specs: Array[Dictionary] = HORIZON_DECK_SPECS if str(cfg["deck_set"]) == "horizon" else LOCKED_DECK_SPECS
		for spec in active_specs:
			var pid: String = str(spec["preset_id"])
			preset_ids.append(pid)
			deck_map[pid] = bot_presets_script.call("build_deck_data", pid)
			archetype_map[pid] = str(spec["archetype"])

	seed(base_seed + worker_idx * 9973)

	if mode == "eval_worker_daemon":
		await run_daemon_mode(str(cfg["daemon_dir"]), preset_ids, deck_map, archetype_map, worker_idx, total_workers)
		quit(0)
		return

	var start_ms: int = Time.get_ticks_msec()
	var payload: Dictionary = {}
	if mode == "onmyodo_validate":
		payload = await run_onmyodo_validate_mode(pairs_per_matchup, policy_overrides, worker_idx, total_workers, replay_dir, max_replays)
	elif mode == "roundrobin":
		payload = await run_roundrobin_mode(preset_ids, deck_map, archetype_map, pairs_per_matchup, policy_overrides, worker_idx, total_workers, replay_dir, max_replays)
	else:
		payload = await run_ab_vs_baseline_mode(preset_ids, deck_map, archetype_map, pairs_per_matchup, policy_overrides, worker_idx, total_workers, replay_dir, max_replays)

	var elapsed_s: float = float(Time.get_ticks_msec() - start_ms) / 1000.0
	payload["worker"] = worker_idx
	payload["workers"] = total_workers
	payload["elapsed_seconds"] = elapsed_s
	var total_matches: int = int(payload.get("total_matches", 0))
	payload["matches_per_second"] = float(total_matches) / maxf(0.001, elapsed_s)

	if not out_path.is_empty():
		var out_file := FileAccess.open(out_path, FileAccess.WRITE)
		if out_file != null:
			out_file.store_string(JSON.stringify(payload, "\t"))
			out_file.close()

	print("[EVAL WORKER %d/%d] mode=%s matches=%d elapsed=%.2fs (%.2f m/s)" % [
		worker_idx + 1, total_workers, mode, total_matches, elapsed_s, float(payload["matches_per_second"])
	])
	quit(0)


func run_daemon_mode(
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
			OS.delay_msec(10)
			continue
		var f := FileAccess.open(req_path, FileAccess.READ)
		var txt: String = f.get_as_text().strip_edges() if f != null else ""
		if f != null:
			f.close()
		if txt.is_empty():
			OS.delay_msec(5)
			continue
		DirAccess.remove_absolute(req_path)
		if txt == "QUIT":
			return
		var parsed: Variant = JSON.parse_string(txt)
		if not (parsed is Dictionary):
			continue
		var job: Dictionary = parsed
		var out_path: String = str(job.get("out", ""))
		var done_path: String = str(job.get("done", out_path + ".done"))
		var job_pairs: int = maxi(1, int(job.get("pairs", 1)))
		var job_seed: int = int(job.get("seed", 20261226))
		var candidates_file: String = str(job.get("candidates_file", ""))
		var job_mode: String = str(job.get("mode", "eval_policies"))
		seed(job_seed + worker_idx * 9973)

		var t0: int = Time.get_ticks_msec()
		var payload: Dictionary = {}
		if job_mode == "eval_policies":
			var cand_payload := load_json_dict(candidates_file)
			var candidates: Array = cand_payload.get("candidates", [])
			var baseline_path: String = str(job.get("baseline_ai", ""))
			if not baseline_path.is_empty() and baseline_ai_script == null:
				baseline_ai_script = load_baseline_script(baseline_path)
			if baseline_ai_script == null:
				baseline_ai_script = bot_ai_script
			payload = await run_eval_policies_batch(candidates, preset_ids, deck_map, archetype_map, job_pairs, worker_idx, total_workers)
		else:
			payload = {"total_matches": 0, "error": "Unknown job mode: " + job_mode}

		var elapsed_s: float = float(Time.get_ticks_msec() - t0) / 1000.0
		payload["worker"] = worker_idx
		payload["workers"] = total_workers
		payload["elapsed_seconds"] = elapsed_s
		var wf := FileAccess.open(out_path, FileAccess.WRITE)
		if wf != null:
			wf.store_string(JSON.stringify(payload))
			wf.close()
		var df := FileAccess.open(done_path, FileAccess.WRITE)
		if df != null:
			df.store_string("OK")
			df.close()


func make_empty_stats_bucket() -> Dictionary:
	return {
		"wins": 0,
		"losses": 0,
		"draws": 0,
		"games": 0,
		"total_plies": 0,
		"win_plies": 0,
		"emperor_wins": 0,
		"deckout_wins": 0,
		"emperor_losses": 0,
		"deckout_losses": 0,
		"turn_cap_draws": 0,
		"unspent_ap_sum_t2_10": 0.0,
		"unspent_ap_turns_t2_10": 0,
		"otk_combo_triggers": 0,
		"walked_into_free_death": 0,
		"walked_into_free_death_per_match": 0.0,
		"hero_deaths": 0,
		"unacted_deaths": 0,
		"unacted_deaths_pct": 0.0,
		"move_then_attack_count": 0,
		"emperor_skill_uses": 0,
		"blood_offering_casts": 0,
		"blood_offering_enemy_kills": 0,
		"set_plays": 0,
		"flip_plays": 0,
		"face_damage_dealt": 0,
		"turn_times_ms": [],
		"by_opponent": {},
	}


func merge_match_into_bucket(bucket: Dictionary, opp_id: String, match_res: Dictionary, side: int) -> void:
	var winner: int = int(match_res["winner"])
	var plies: int = int(match_res["turns"])
	var reason: String = str(match_res.get("reason", ""))
	var won: bool = (winner == side)
	var lost: bool = (winner != 0 and winner != side)

	bucket["games"] = int(bucket["games"]) + 1
	bucket["total_plies"] = int(bucket["total_plies"]) + plies
	if won:
		bucket["wins"] = int(bucket["wins"]) + 1
		bucket["win_plies"] = int(bucket["win_plies"]) + plies
		if reason == "deck_out":
			bucket["deckout_wins"] = int(bucket["deckout_wins"]) + 1
		else:
			bucket["emperor_wins"] = int(bucket["emperor_wins"]) + 1
	elif lost:
		bucket["losses"] = int(bucket["losses"]) + 1
		if reason == "deck_out":
			bucket["deckout_losses"] = int(bucket["deckout_losses"]) + 1
		else:
			bucket["emperor_losses"] = int(bucket["emperor_losses"]) + 1
	else:
		bucket["draws"] = int(bucket["draws"]) + 1
		if plies >= MAX_TURNS_PER_MATCH:
			bucket["turn_cap_draws"] = int(bucket["turn_cap_draws"]) + 1

	var diag: Dictionary = match_res["p1_diag"] if side == 1 else match_res["p2_diag"]
	bucket["unspent_ap_sum_t2_10"] = float(bucket["unspent_ap_sum_t2_10"]) + float(diag.get("unspent_ap_sum_t2_10", 0.0))
	bucket["unspent_ap_turns_t2_10"] = int(bucket["unspent_ap_turns_t2_10"]) + int(diag.get("unspent_ap_turns_t2_10", 0))
	bucket["otk_combo_triggers"] = int(bucket["otk_combo_triggers"]) + int(diag.get("otk_combo_triggers", 0))
	bucket["walked_into_free_death"] = int(bucket["walked_into_free_death"]) + int(diag.get("walked_into_free_death", 0))
	bucket["hero_deaths"] = int(bucket["hero_deaths"]) + int(diag.get("hero_deaths", 0))
	bucket["unacted_deaths"] = int(bucket["unacted_deaths"]) + int(diag.get("unacted_deaths", 0))
	var total_games_metric: int = maxi(1, int(bucket["games"]))
	bucket["walked_into_free_death_per_match"] = snappedf(float(bucket["walked_into_free_death"]) / float(total_games_metric), 0.001)
	var total_hero_deaths_metric: int = int(bucket["hero_deaths"])
	bucket["unacted_deaths_pct"] = snappedf(100.0 * float(bucket["unacted_deaths"]) / float(total_hero_deaths_metric), 0.1) if total_hero_deaths_metric > 0 else 0.0
	bucket["move_then_attack_count"] = int(bucket["move_then_attack_count"]) + int(diag.get("move_then_attack_count", 0))
	bucket["emperor_skill_uses"] = int(bucket["emperor_skill_uses"]) + int(diag.get("emperor_skill_uses", 0))
	bucket["blood_offering_casts"] = int(bucket["blood_offering_casts"]) + int(diag.get("blood_offering_casts", 0))
	bucket["blood_offering_enemy_kills"] = int(bucket["blood_offering_enemy_kills"]) + int(diag.get("blood_offering_enemy_kills", 0))
	bucket["set_plays"] = int(bucket["set_plays"]) + int(diag.get("set_plays", 0))
	bucket["flip_plays"] = int(bucket["flip_plays"]) + int(diag.get("flip_plays", 0))
	bucket["face_damage_dealt"] = int(bucket["face_damage_dealt"]) + int(diag.get("face_damage_dealt", 0))
	var diag_times: Array = diag.get("turn_times_ms", [])
	if not diag_times.is_empty():
		(bucket["turn_times_ms"] as Array).append_array(diag_times)

	var by_opp: Dictionary = bucket["by_opponent"]
	if not by_opp.has(opp_id):
		by_opp[opp_id] = {"wins": 0, "losses": 0, "draws": 0, "games": 0, "plies": 0}
	var opp_b: Dictionary = by_opp[opp_id]
	opp_b["games"] = int(opp_b["games"]) + 1
	opp_b["plies"] = int(opp_b["plies"]) + plies
	if won:
		opp_b["wins"] = int(opp_b["wins"]) + 1
	elif lost:
		opp_b["losses"] = int(opp_b["losses"]) + 1
	else:
		opp_b["draws"] = int(opp_b["draws"]) + 1


func run_eval_policies_batch(
	candidates: Array,
	preset_ids: Array[String],
	deck_map: Dictionary,
	archetype_map: Dictionary,
	pairs_per_matchup: int,
	worker_idx: int,
	total_workers: int
) -> Dictionary:
	var results: Dictionary = {}
	var work_index: int = 0
	var total_matches: int = 0

	for raw_cand in candidates:
		if not (raw_cand is Dictionary):
			continue
		var cand: Dictionary = raw_cand
		var cand_id: String = str(cand.get("id", "cand"))
		var target_arch: String = str(cand.get("archetype", ""))
		var policy_overrides: Dictionary = cand.get("policy", {})
		var peer_policy_overrides: Dictionary = cand.get("peer_policy", {})
		var vs_baseline_bucket := make_empty_stats_bucket()
		var vs_peer_bucket := make_empty_stats_bucket()
		var cand_decks: Array[String] = []
		for pid in preset_ids:
			if target_arch.is_empty() or archetype_map[pid] == target_arch:
				cand_decks.append(pid)

		for deck_id in cand_decks:
			for opp_id in preset_ids:
				for _pair in range(pairs_per_matchup):
					var run_now: bool = (work_index % total_workers) == worker_idx
					work_index += 1
					if not run_now:
						continue
					# 1. vs Frozen Baseline (mirrored P1/P2)
					var b1 := simulate_match(deck_map[deck_id], archetype_map[deck_id], true, policy_overrides, deck_map[opp_id], archetype_map[opp_id], false, {}, false)
					merge_match_into_bucket(vs_baseline_bucket, opp_id, b1, 1)
					var b2 := simulate_match(deck_map[opp_id], archetype_map[opp_id], false, {}, deck_map[deck_id], archetype_map[deck_id], true, policy_overrides, false)
					merge_match_into_bucket(vs_baseline_bucket, opp_id, b2, 2)
					total_matches += 2
					# 2. vs Current Peer Policy (mirrored P1/P2, skip mirror of same deck to save compute unless only 1 deck)
					if opp_id != deck_id:
						var p1 := simulate_match(deck_map[deck_id], archetype_map[deck_id], true, policy_overrides, deck_map[opp_id], archetype_map[opp_id], true, peer_policy_overrides, false)
						merge_match_into_bucket(vs_peer_bucket, opp_id, p1, 1)
						var p2 := simulate_match(deck_map[opp_id], archetype_map[opp_id], true, peer_policy_overrides, deck_map[deck_id], archetype_map[deck_id], true, policy_overrides, false)
						merge_match_into_bucket(vs_peer_bucket, opp_id, p2, 2)
						total_matches += 2
					await process_frame

		results[cand_id] = {
			"id": cand_id,
			"archetype": target_arch,
			"vs_baseline": vs_baseline_bucket,
			"vs_peer": vs_peer_bucket,
		}

	return {
		"mode": "eval_policies",
		"total_matches": total_matches,
		"results": results,
	}


func run_ab_vs_baseline_mode(
	preset_ids: Array[String],
	deck_map: Dictionary,
	archetype_map: Dictionary,
	pairs_per_matchup: int,
	policy_overrides: Dictionary,
	worker_idx: int,
	total_workers: int,
	replay_dir: String,
	max_replays: int
) -> Dictionary:
	var overall := make_empty_stats_bucket()
	var by_deck: Dictionary = {}
	var by_archetype: Dictionary = {}
	for pid in preset_ids:
		by_deck[pid] = make_empty_stats_bucket()
		var arch: String = str(archetype_map[pid])
		if not by_archetype.has(arch):
			by_archetype[arch] = make_empty_stats_bucket()

	var replay_candidates: Array[Dictionary] = []
	var work_index: int = 0
	var total_matches: int = 0
	var capture_replays: bool = (not replay_dir.is_empty()) and max_replays > 0

	for deck_id in preset_ids:
		var cand_arch: String = str(archetype_map[deck_id])
		for opp_id in preset_ids:
			for _pair in range(pairs_per_matchup):
				var run_now: bool = (work_index % total_workers) == worker_idx
				work_index += 1
				if not run_now:
					continue

				var r1 := simulate_match(deck_map[deck_id], cand_arch, true, policy_overrides, deck_map[opp_id], archetype_map[opp_id], false, {}, capture_replays)
				merge_match_into_bucket(overall, opp_id, r1, 1)
				merge_match_into_bucket(by_deck[deck_id], opp_id, r1, 1)
				merge_match_into_bucket(by_archetype[cand_arch], opp_id, r1, 1)
				total_matches += 1
				if capture_replays:
					maybe_keep_replay(replay_candidates, r1, deck_id, cand_arch, opp_id, 1, max_replays)

				var r2 := simulate_match(deck_map[opp_id], archetype_map[opp_id], false, {}, deck_map[deck_id], cand_arch, true, policy_overrides, capture_replays)
				merge_match_into_bucket(overall, opp_id, r2, 2)
				merge_match_into_bucket(by_deck[deck_id], opp_id, r2, 2)
				merge_match_into_bucket(by_archetype[cand_arch], opp_id, r2, 2)
				total_matches += 1
				if capture_replays:
					maybe_keep_replay(replay_candidates, r2, deck_id, cand_arch, opp_id, 2, max_replays)

				await process_frame

	if capture_replays and not replay_candidates.is_empty():
		write_replays_to_dir(replay_dir, worker_idx, replay_candidates)

	return {
		"mode": "ab_vs_baseline",
		"total_matches": total_matches,
		"overall": overall,
		"by_deck": by_deck,
		"by_archetype": by_archetype,
	}


func run_roundrobin_mode(
	preset_ids: Array[String],
	deck_map: Dictionary,
	archetype_map: Dictionary,
	pairs_per_matchup: int,
	policy_overrides: Dictionary,
	worker_idx: int,
	total_workers: int,
	replay_dir: String,
	max_replays: int
) -> Dictionary:
	var by_deck: Dictionary = {}
	for pid in preset_ids:
		by_deck[pid] = make_empty_stats_bucket()
	var work_index: int = 0
	var total_matches: int = 0
	var replay_candidates: Array[Dictionary] = []
	var capture_replays: bool = (not replay_dir.is_empty()) and max_replays > 0

	for i in range(preset_ids.size()):
		for j in range(i + 1, preset_ids.size()):
			var id_a: String = preset_ids[i]
			var id_b: String = preset_ids[j]
			for _pair in range(pairs_per_matchup):
				var run_now: bool = (work_index % total_workers) == worker_idx
				work_index += 1
				if not run_now:
					continue

				var r1 := simulate_match(deck_map[id_a], archetype_map[id_a], true, policy_overrides, deck_map[id_b], archetype_map[id_b], true, policy_overrides, capture_replays)
				merge_match_into_bucket(by_deck[id_a], id_b, r1, 1)
				merge_match_into_bucket(by_deck[id_b], id_a, r1, 2)
				total_matches += 1

				var r2 := simulate_match(deck_map[id_b], archetype_map[id_b], true, policy_overrides, deck_map[id_a], archetype_map[id_a], true, policy_overrides, capture_replays)
				merge_match_into_bucket(by_deck[id_b], id_a, r2, 1)
				merge_match_into_bucket(by_deck[id_a], id_b, r2, 2)
				total_matches += 1
				if capture_replays:
					maybe_keep_replay(replay_candidates, r1, id_a, archetype_map[id_a], id_b, 1, max_replays)

				await process_frame

	if capture_replays and not replay_candidates.is_empty():
		write_replays_to_dir(replay_dir, worker_idx, replay_candidates)

	return {
		"mode": "roundrobin",
		"total_matches": total_matches,
		"by_deck": by_deck,
	}


func maybe_keep_replay(
	replay_list: Array[Dictionary],
	match_res: Dictionary,
	cand_deck_id: String,
	cand_arch: String,
	opp_deck_id: String,
	cand_side: int,
	max_replays: int
) -> void:
	var winner: int = int(match_res["winner"])
	var lost: bool = (winner != 0 and winner != cand_side)
	var is_priority_arch: bool = cand_arch in ["meta_control", "fortress", "otk_combo"]
	var priority: int = 1
	if lost and cand_arch == "otk_combo":
		priority = 100
	elif lost and cand_arch in ["aggro_meta", "tempo"]:
		priority = 90
	elif lost and cand_arch in ["meta_control", "fortress"]:
		priority = 85
	elif lost:
		priority = 60
	elif is_priority_arch and int(match_res["turns"]) <= 28:
		priority = 40
	var p1_diag: Dictionary = match_res["p1_diag"] if cand_side == 1 else match_res["p2_diag"]
	priority += mini(15, int(p1_diag.get("walked_into_free_death", 0)) * 5)
	if priority >= 40 and int(p1_diag.get("otk_combo_triggers", 0)) > 0:
		priority += 10

	var entry := {
		"priority": priority,
		"cand_deck": cand_deck_id,
		"cand_arch": cand_arch,
		"opp_deck": opp_deck_id,
		"cand_side": cand_side,
		"result": "WIN" if winner == cand_side else ("DRAW" if winner == 0 else "LOSS"),
		"turns": int(match_res["turns"]),
		"reason": str(match_res.get("reason", "")),
		"log_text": str(match_res.get("replay_text", "")),
	}
	replay_list.append(entry)
	if replay_list.size() > max_replays:
		# Enforce diverse replay coverage across decks/archetypes (never fill all slots with 1 deck!)
		var deck_counts: Dictionary = {}
		for existing in replay_list:
			var dk: String = str(existing["cand_deck"])
			deck_counts[dk] = int(deck_counts.get(dk, 0)) + 1
		replay_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var a_eff: int = int(a["priority"]) - maxi(0, int(deck_counts.get(str(a["cand_deck"]), 1)) - 1) * 18
			var b_eff: int = int(b["priority"]) - maxi(0, int(deck_counts.get(str(b["cand_deck"]), 1)) - 1) * 18
			return a_eff > b_eff
		)
		replay_list.resize(max_replays)


func write_replays_to_dir(replay_dir: String, worker_idx: int, replay_list: Array[Dictionary]) -> void:
	DirAccess.make_dir_recursive_absolute(replay_dir)
	for idx in range(replay_list.size()):
		var entry: Dictionary = replay_list[idx]
		var fname: String = "w%d_r%02d_%s_P%d_%s_vs_%s_%dt_%s.txt" % [
			worker_idx,
			idx + 1,
			str(entry["result"]),
			int(entry["cand_side"]),
			str(entry["cand_deck"]),
			str(entry["opp_deck"]),
			int(entry["turns"]),
			str(entry["reason"]) if not str(entry["reason"]).is_empty() else "emp",
		]
		var full_path: String = replay_dir.path_join(fname)
		var f := FileAccess.open(full_path, FileAccess.WRITE)
		if f != null:
			f.store_string(str(entry["log_text"]))
			f.close()


func get_emperor_hp_safe(host: Node, player_id: int) -> int:
	var cm: Node = host.get("card_manager")
	if cm == null:
		return 0
	for child in cm.get_children():
		if child is BaseCard:
			var card := child as BaseCard
			if card.is_emperor_card and card.get_owner_player_id() == player_id and is_instance_valid(card.card_is_in_slot):
				return card.current_health
	return 0


func format_board_snapshot(host: Node) -> String:
	var gb: Node = host.get("game_board")
	if gb == null:
		return ""
	var board_slots: Array = gb.get("board_slots")
	var rows: int = board_slots[0].size() if board_slots.size() > 0 else 4
	var cols: int = board_slots.size()
	var lines: Array[String] = []
	for r in range(rows):
		var cells: Array[String] = []
		for c in range(cols):
			var slot_node: Node2D = board_slots[c][r]
			var sname: String = str(slot_node.data.slot_name) if slot_node.data != null else "?"
			if slot_node.is_occupied and is_instance_valid(slot_node.card_in_slot):
				var u := slot_node.card_in_slot as BaseCard
				var tag: String = "P%d %s %d/%d" % [u.get_owner_player_id(), u.get_database_key(), u.current_attack, u.current_health]
				if u.is_emperor_card:
					tag += "[EMP]"
				if u.is_face_down:
					tag += "[SET]"
				var snap: Dictionary = host.effect_manager.get_artifact_sync_snapshot(u)
				var art_name: String = str(snap.get("artifact_name", ""))
				if not art_name.is_empty():
					tag += "[ART:%s %d/%d]" % [art_name, int(snap.get("artifact_attack", 0)), int(snap.get("artifact_health", 0))]
				var status_names: Array[String] = []
				var ss: StatusSystem = host.effect_manager.status_system
				if ss.has_status(u, GameConstants.StatusType.TAUNT): status_names.append("TAUNT")
				if ss.has_status(u, GameConstants.StatusType.SACRED_SHIELD): status_names.append("SHIELD")
				if ss.has_status(u, GameConstants.StatusType.PARALYZED): status_names.append("PAR")
				if ss.has_status(u, GameConstants.StatusType.SLUMBER): status_names.append("SLP")
				if ss.has_status(u, GameConstants.StatusType.BLINDNESS): status_names.append("BLD")
				if ss.has_status(u, GameConstants.StatusType.GROUNDED): status_names.append("GRD")
				if not status_names.is_empty():
					tag += "[%s]" % ",".join(status_names)
				cells.append("%s:%s" % [sname, tag])
			else:
				cells.append("%s:." % sname)
		lines.append("  " + " | ".join(cells))
	return "\n".join(lines)


func format_hand_list(player_obj: Player) -> String:
	var items: Array[String] = []
	for c in player_obj.hand_cards:
		if is_instance_valid(c):
			items.append("%s(%d)" % [c.get_database_key(), c.current_cost])
	return ", ".join(items)


func get_slot_danger_for_unit(host: Node, unit: BaseCard, slot_node: Node2D, enemy_id: int) -> int:
	if not is_instance_valid(unit) or not is_instance_valid(slot_node) or slot_node.data == null:
		return 0
	var ss: StatusSystem = host.effect_manager.status_system
	var total_dmg: int = 0
	var target_pos: Vector2i = slot_node.data.grid_position
	var cm: Node = host.get("card_manager")
	for child in cm.get_children():
		if not (child is BaseCard):
			continue
		var enemy := child as BaseCard
		if enemy.get_owner_player_id() != enemy_id or not is_instance_valid(enemy.card_is_in_slot) or enemy.card_is_in_slot.data == null:
			continue
		if enemy.is_face_down:
			continue
		if ss.has_status(enemy, GameConstants.StatusType.PARALYZED) or ss.has_status(enemy, GameConstants.StatusType.SLUMBER):
			continue
		if enemy.current_attack <= 0:
			continue
		var e_pos: Vector2i = enemy.card_is_in_slot.data.grid_position
		var dist: int = absi(e_pos.x - target_pos.x) + absi(e_pos.y - target_pos.y)
		var reach: int = enemy.current_attack_range + (0 if ss.has_status(enemy, GameConstants.StatusType.GROUNDED) else enemy.current_move_range)
		if dist <= reach:
			total_dmg += enemy.current_attack
	return total_dmg


func make_empty_diag() -> Dictionary:
	return {
		"unspent_ap_sum_t2_10": 0.0,
		"unspent_ap_turns_t2_10": 0,
		"otk_combo_triggers": 0,
		"walked_into_free_death": 0,
		"hero_deaths": 0,
		"unacted_deaths": 0,
		"move_then_attack_count": 0,
		"emperor_skill_uses": 0,
		"blood_offering_casts": 0,
		"blood_offering_enemy_kills": 0,
		"set_plays": 0,
		"flip_plays": 0,
		"face_damage_dealt": 0,
		"turn_times_ms": [],
	}


func simulate_match(
	p1_deck: DeckData,
	p1_arch: String,
	p1_is_cand: bool,
	p1_policy: Dictionary,
	p2_deck: DeckData,
	p2_arch: String,
	p2_is_cand: bool,
	p2_policy: Dictionary,
	record_replay: bool
) -> Dictionary:
	var host: Node = local_match_host_script.new()
	root.add_child(host)
	var p1_script: GDScript = bot_ai_script if p1_is_cand else baseline_ai_script
	var p2_script: GDScript = bot_ai_script if p2_is_cand else baseline_ai_script
	var p1_diff_dict: Variant = p1_script.get("Difficulty")
	var p2_diff_dict: Variant = p2_script.get("Difficulty")
	var p1_diff: int = target_difficulty if (p1_diff_dict is Dictionary and p1_diff_dict.has("EXPERT")) else 1
	var p2_diff: int = target_difficulty if (p2_diff_dict is Dictionary and p2_diff_dict.has("EXPERT")) else 1
	var p1_ai: RefCounted = create_bot_instance(
		p1_script,
		p1_diff,
		p1_arch,
		p1_policy,
		candidate_accepts_policy_arg if p1_is_cand else false
	)
	if p1_ai.has_method("configure_from_deck_data") and p1_deck != null:
		p1_ai.call("configure_from_deck_data", p1_deck, p1_policy, p1_arch)
	var p2_ai: RefCounted = create_bot_instance(
		p2_script,
		p2_diff,
		p2_arch,
		p2_policy,
		candidate_accepts_policy_arg if p2_is_cand else false
	)
	if p2_ai.has_method("configure_from_deck_data") and p2_deck != null:
		p2_ai.call("configure_from_deck_data", p2_deck, p2_policy, p2_arch)

	host.call("configure_match", p1_deck, "lp_meta_control", bot_ai_script.Difficulty.EXPERT, true, p2_deck)
	host.call("start_new_match")

	var p1: Player = host.call("get_player_by_id", 1)
	var p2: Player = host.call("get_player_by_id", 2)
	host.call("execute_mulligan_resolution", 1, p1_ai.call("choose_mulligan_returns", p1.mulligan_cards))
	host.call("execute_mulligan_resolution", 2, p2_ai.call("choose_mulligan_returns", p2.mulligan_cards))

	var p1_diag := make_empty_diag()
	var p2_diag := make_empty_diag()
	var replay_lines: Array[String] = []
	if record_replay:
		replay_lines.append("MATCH: P1=%s (%s, %s) vs P2=%s (%s, %s)" % [
			p1_deck.deck_id, p1_arch, "CAND" if p1_is_cand else "BASE",
			p2_deck.deck_id, p2_arch, "CAND" if p2_is_cand else "BASE",
		])

	var turns_played: int = 0
	var risky_moves_pending: Dictionary = {1: [], 2: []}
	var hero_alive_pending: Dictionary = {1: [], 2: []}
	var unacted_heroes_pending: Dictionary = {1: {}, 2: {}}

	while int(host.get("current_game_phase")) != 4 and turns_played < MAX_TURNS_PER_MATCH:
		var active_id: int = int(host.get("current_player_id"))
		var enemy_id: int = 2 if active_id == 1 else 1
		var active_ai: RefCounted = p1_ai if active_id == 1 else p2_ai
		var active_player: Player = p1 if active_id == 1 else p2
		var enemy_player: Player = p2 if active_id == 1 else p1
		var active_diag: Dictionary = p1_diag if active_id == 1 else p2_diag
		var round_num: int = int(turns_played >> 1) + 1
		var enemy_emp_hp_before: int = get_emperor_hp_safe(host, enemy_id)

		if record_replay:
			replay_lines.append("\n--- Turn %d (Round %d) | Active: P%d (%s) | P1_HP=%d P2_HP=%d | AP=%d/%d | Deck=%d vs %d ---" % [
				turns_played + 1, round_num, active_id, "CAND" if ((active_id == 1 and p1_is_cand) or (active_id == 2 and p2_is_cand)) else "BASE",
				get_emperor_hp_safe(host, 1), get_emperor_hp_safe(host, 2),
				active_player.current_ap, active_player.max_ap,
				active_player.deck_cards.size(), enemy_player.deck_cards.size(),
			])
			replay_lines.append("  Hand P%d: [%s]" % [active_id, format_hand_list(active_player)])
			replay_lines.append(format_board_snapshot(host))

		var moved_units_this_turn: Dictionary = {}
		var moved_risky_this_turn: Dictionary = {}
		var action_count: int = 0
		var turn_decision_usec: int = 0
		var cm: Node = host.get("card_manager")
		while action_count < MAX_ACTIONS_PER_TURN:
			if int(host.get("current_game_phase")) == 4 or int(host.get("current_player_id")) != active_id:
				break
			var t_decide_start: int = Time.get_ticks_usec()
			var chosen: Dictionary = active_ai.call("choose_next_action", host, active_id)
			turn_decision_usec += (Time.get_ticks_usec() - t_decide_start)
			var a_type: String = str(chosen.get("type", "end_turn"))
			if a_type == "end_turn":
				break

			var top_alts_text: String = ""
			if record_replay and active_ai.get("last_decision_candidates") is Array:
				var alts: Array = active_ai.get("last_decision_candidates")
				var alt_parts: Array[String] = []
				for alt_idx in range(1, mini(4, alts.size())):
					var a_dict: Dictionary = alts[alt_idx]
					alt_parts.append("%s(%.1f)" % [str(a_dict.get("reason", a_dict.get("type", "?"))), float(a_dict.get("score", 0.0))])
				if not alt_parts.is_empty():
					top_alts_text = " | alts: " + ", ".join(alt_parts)

			if a_type == "move":
				var m_unit := cm.get_node_or_null(str(chosen.get("card_name", ""))) as BaseCard
				var dest_slot: Node2D = host.game_board.get_slot_by_name(StringName(str(chosen.get("slot_name", ""))))
				if is_instance_valid(m_unit) and is_instance_valid(dest_slot) and is_instance_valid(m_unit.card_is_in_slot):
					moved_units_this_turn[str(m_unit.name)] = true
					var src_danger_dmg: int = get_slot_danger_for_unit(host, m_unit, m_unit.card_is_in_slot, enemy_id)
					var danger_dmg: int = get_slot_danger_for_unit(host, m_unit, dest_slot, enemy_id)
					var ss_m: StatusSystem = host.effect_manager.status_system
					var is_guarding_taunt: bool = ss_m.has_status(m_unit, GameConstants.StatusType.TAUNT) and get_emperor_hp_safe(host, active_id) <= 10
					if not m_unit.is_emperor_card and not m_unit.is_face_down and not is_guarding_taunt and src_danger_dmg < m_unit.current_health and danger_dmg >= m_unit.current_health:
						moved_risky_this_turn[str(m_unit.name)] = true
			elif a_type == "attack":
				var atk_name: String = str(chosen.get("attacker_name", ""))
				if moved_units_this_turn.has(atk_name):
					active_diag["move_then_attack_count"] = int(active_diag["move_then_attack_count"]) + 1
				if moved_risky_this_turn.has(atk_name):
					moved_risky_this_turn.erase(atk_name)
			elif a_type == "emperor_skill":
				active_diag["emperor_skill_uses"] = int(active_diag["emperor_skill_uses"]) + 1
			elif a_type == "flip":
				active_diag["flip_plays"] = int(active_diag["flip_plays"]) + 1
			elif a_type == "play_card":
				var c_key: String = str(chosen.get("card_key", ""))
				if bool(chosen.get("is_face_down", false)):
					active_diag["set_plays"] = int(active_diag["set_plays"]) + 1
				if c_key == "Daitya":
					var t_names: Array = chosen.get("target_card_names", [])
					if not t_names.is_empty():
						var tgt := cm.get_node_or_null(str(t_names[0])) as BaseCard
						if is_instance_valid(tgt) and tgt.get_owner_player_id() == active_id and tgt.get_database_key() == "Alaksmi":
							active_diag["otk_combo_triggers"] = int(active_diag["otk_combo_triggers"]) + 1
			elif a_type == "cast_spell":
				if str(chosen.get("card_key", "")) == "Blood Offering":
					active_diag["blood_offering_casts"] = int(active_diag["blood_offering_casts"]) + 1
					active_diag["blood_offering_enemy_kills"] = int(active_diag["blood_offering_enemy_kills"]) + int(chosen.get("meta_enemy_kills", 0))

			var ok: bool = bool(host.call("execute_bot_action", active_id, chosen))
			if record_replay:
				replay_lines.append("  > [%.1f] %s%s%s" % [
					float(chosen.get("score", 0.0)),
					str(chosen.get("reason", a_type)),
					" [FAIL]" if not ok else "",
					top_alts_text,
				])
			action_count += 1
			if not ok:
				break

		# Track risky moves for the enemy's upcoming turn check
		var pending_list: Array = []
		for u_name in moved_risky_this_turn.keys():
			pending_list.append(str(u_name))
		risky_moves_pending[active_id] = pending_list

		# Check if any of the opponent's risky moved units died during this turn
		var enemy_risky: Array = risky_moves_pending[enemy_id]
		if not enemy_risky.is_empty():
			var enemy_diag: Dictionary = p1_diag if enemy_id == 1 else p2_diag
			for r_name in enemy_risky:
				var r_node := cm.get_node_or_null(str(r_name)) as BaseCard
				if not is_instance_valid(r_node) or not is_instance_valid(r_node.card_is_in_slot) or r_node.current_health <= 0:
					enemy_diag["walked_into_free_death"] = int(enemy_diag["walked_into_free_death"]) + 1
			risky_moves_pending[enemy_id] = []

		# Standardize unacted_deaths%: check opponent heroes that died during this turn
		var enemy_heroes_prev: Array = hero_alive_pending[enemy_id]
		if not enemy_heroes_prev.is_empty():
			var enemy_diag_u: Dictionary = p1_diag if enemy_id == 1 else p2_diag
			var enemy_unacted_map: Dictionary = unacted_heroes_pending[enemy_id]
			for h_name in enemy_heroes_prev:
				var h_node := cm.get_node_or_null(str(h_name)) as BaseCard
				if not is_instance_valid(h_node) or not is_instance_valid(h_node.card_is_in_slot) or h_node.current_health <= 0:
					enemy_diag_u["hero_deaths"] = int(enemy_diag_u["hero_deaths"]) + 1
					if enemy_unacted_map.has(str(h_name)):
						enemy_diag_u["unacted_deaths"] = int(enemy_diag_u["unacted_deaths"]) + 1
			hero_alive_pending[enemy_id] = []
			unacted_heroes_pending[enemy_id] = {}

		# Snapshot active player's surviving face-up heroes at end of turn for next-turn death tracking
		var active_hero_names: Array = []
		var active_unacted_map: Dictionary = {}
		var ss_end: StatusSystem = host.effect_manager.status_system
		for slot_end in host.game_board.board_slots:
			if not is_instance_valid(slot_end) or not slot_end.is_occupied:
				continue
			var card_end: BaseCard = slot_end.card_in_slot
			if not is_instance_valid(card_end) or card_end.get_owner_player_id() != active_id:
				continue
			if card_end.is_emperor_card or card_end.card_type_enum != GameConstants.CardType.HERO or card_end.is_face_down:
				continue
			var end_name: String = str(card_end.name)
			active_hero_names.append(end_name)
			if card_end.can_perform_action(BaseCard.ActionType.ATTACK) and ss_end.can_unit_attack(card_end):
				active_unacted_map[end_name] = true
		hero_alive_pending[active_id] = active_hero_names
		unacted_heroes_pending[active_id] = active_unacted_map

		var enemy_emp_hp_after: int = get_emperor_hp_safe(host, enemy_id)
		if enemy_emp_hp_after < enemy_emp_hp_before:
			active_diag["face_damage_dealt"] = int(active_diag["face_damage_dealt"]) + (enemy_emp_hp_before - enemy_emp_hp_after)

		if round_num >= 2 and round_num <= 10:
			active_diag["unspent_ap_sum_t2_10"] = float(active_diag["unspent_ap_sum_t2_10"]) + float(active_player.current_ap)
			active_diag["unspent_ap_turns_t2_10"] = int(active_diag["unspent_ap_turns_t2_10"]) + 1
		(active_diag["turn_times_ms"] as Array).append(snappedf(float(turn_decision_usec) / 1000.0, 0.01))

		if record_replay:
			replay_lines.append("  END P%d turn (unspent AP=%d/%d)" % [active_id, active_player.current_ap, active_player.max_ap])

		if int(host.get("current_game_phase")) != 4 and int(host.get("current_player_id")) == active_id:
			host.call("execute_end_turn", active_id)
		turns_played += 1

	var winner: int = int(host.get("winner_player_id"))
	if winner < 0:
		winner = 0
	var reason: String = str(host.get("game_over_reason"))
	if record_replay:
		replay_lines.append("\nRESULT: winner=P%d turns=%d reason=%s P1_HP=%d P2_HP=%d" % [
			winner, turns_played, reason if not reason.is_empty() else "emperor",
			get_emperor_hp_safe(host, 1), get_emperor_hp_safe(host, 2),
		])
	host.free()

	return {
		"winner": winner,
		"turns": turns_played,
		"reason": reason,
		"p1_diag": p1_diag,
		"p2_diag": p2_diag,
		"replay_text": "\n".join(replay_lines) if record_replay else "",
	}


func run_onmyodo_validate_mode(
	pairs_per_matchup: int,
	policy_overrides: Dictionary,
	worker_idx: int = 0,
	total_workers: int = 1,
	replay_dir: String = "",
	max_replays: int = 12
) -> Dictionary:
	var tier_specs: Array[Dictionary] = [
		{
			"tier": "easy",
			"onmyodo_ids": ["onmyodo_starter"],
			"opponent_ids": ["lp_starter", "veda_starter"],
		},
		{
			"tier": "normal",
			"onmyodo_ids": ["onmyodo_normal_aggro", "onmyodo_token_swarm", "onmyodo_soul_control"],
			"opponent_ids": [
				"lp_normal_aggro", "lp_normal", "lp_normal_control",
				"veda_normal_aggro", "veda_normal", "veda_normal_control",
			],
		},
		{
			"tier": "int_exp",
			"onmyodo_ids": [
				"onmyodo_full_aggro", "onmyodo_conservative_aggro", "onmyodo_charge_jarri",
				"onmyodo_flood_nurarihyon", "onmyodo_yokotsu_midrange", "onmyodo_soul_control",
			],
			"opponent_ids": [
				"lp_meta_control", "lp_frontline_tempo", "lp_hyper_aggro",
				"veda_aggro_meta", "veda_grendel_tempo", "veda_robe_control",
			],
		},
	]

	var preset_deck_cache: Dictionary = {}
	var preset_arch_cache: Dictionary = {}
	var total_matches: int = 0
	var work_index: int = 0
	var capture_replays: bool = (not replay_dir.is_empty()) and max_replays > 0
	var replay_candidates: Array[Dictionary] = []
	var tier_summaries: Dictionary = {}
	var summary_rows: Array[Dictionary] = []

	for tier_spec in tier_specs:
		var tier_name: String = str(tier_spec["tier"])
		var tier_wins: int = 0
		var tier_losses: int = 0
		var tier_draws: int = 0
		var tier_win_turns: int = 0
		var tier_total_turns: int = 0
		var tier_free_deaths: int = 0
		var tier_hero_deaths: int = 0
		var tier_unacted_deaths: int = 0

		for raw_onm_id in tier_spec["onmyodo_ids"]:
			var onm_id: String = str(raw_onm_id)
			if not preset_deck_cache.has(onm_id):
				var onm_meta: Dictionary = bot_presets_script.call("get_preset_by_id", onm_id)
				preset_deck_cache[onm_id] = bot_presets_script.call("build_deck_data", onm_id)
				preset_arch_cache[onm_id] = str(onm_meta.get("archetype", "control"))
			var onm_deck: DeckData = preset_deck_cache[onm_id]
			var onm_arch: String = str(preset_arch_cache[onm_id])

			var wins: int = 0
			var losses: int = 0
			var draws: int = 0
			var win_turns: int = 0
			var total_turns: int = 0
			var total_emp_skills: int = 0
			var total_free_deaths: int = 0
			var total_hero_deaths: int = 0
			var total_unacted_deaths: int = 0
			var by_opponent: Dictionary = {}

			for raw_opp_id in tier_spec["opponent_ids"]:
				var opp_id: String = str(raw_opp_id)
				if not preset_deck_cache.has(opp_id):
					var opp_meta: Dictionary = bot_presets_script.call("get_preset_by_id", opp_id)
					preset_deck_cache[opp_id] = bot_presets_script.call("build_deck_data", opp_id)
					preset_arch_cache[opp_id] = str(opp_meta.get("archetype", "control"))
				var opp_deck: DeckData = preset_deck_cache[opp_id]
				var opp_arch: String = str(preset_arch_cache[opp_id])

				var opp_w: int = 0
				var opp_l: int = 0
				var opp_d: int = 0
				var opp_win_turns: int = 0

				for _p in range(pairs_per_matchup):
					var run_now: bool = (work_index % total_workers) == worker_idx
					work_index += 1
					if not run_now:
						continue

					var m1: Dictionary = simulate_match(onm_deck, onm_arch, true, policy_overrides, opp_deck, opp_arch, true, policy_overrides, capture_replays)
					total_matches += 1
					var t1: int = int(m1["turns"])
					total_turns += t1
					total_emp_skills += int((m1["p1_diag"] as Dictionary).get("emperor_skill_uses", 0))
					total_free_deaths += int((m1["p1_diag"] as Dictionary).get("walked_into_free_death", 0))
					total_hero_deaths += int((m1["p1_diag"] as Dictionary).get("hero_deaths", 0))
					total_unacted_deaths += int((m1["p1_diag"] as Dictionary).get("unacted_deaths", 0))
					if int(m1["winner"]) == 1:
						wins += 1
						opp_w += 1
						win_turns += t1
						opp_win_turns += t1
					elif int(m1["winner"]) == 2:
						losses += 1
						opp_l += 1
					else:
						draws += 1
						opp_d += 1
					if capture_replays:
						maybe_keep_replay(replay_candidates, m1, onm_id, onm_arch, opp_id, 1, max_replays)

					var m2: Dictionary = simulate_match(opp_deck, opp_arch, true, policy_overrides, onm_deck, onm_arch, true, policy_overrides, capture_replays)
					total_matches += 1
					var t2: int = int(m2["turns"])
					total_turns += t2
					total_emp_skills += int((m2["p2_diag"] as Dictionary).get("emperor_skill_uses", 0))
					total_free_deaths += int((m2["p2_diag"] as Dictionary).get("walked_into_free_death", 0))
					total_hero_deaths += int((m2["p2_diag"] as Dictionary).get("hero_deaths", 0))
					total_unacted_deaths += int((m2["p2_diag"] as Dictionary).get("unacted_deaths", 0))
					if int(m2["winner"]) == 2:
						wins += 1
						opp_w += 1
						win_turns += t2
						opp_win_turns += t2
					elif int(m2["winner"]) == 1:
						losses += 1
						opp_l += 1
					else:
						draws += 1
						opp_d += 1
					if capture_replays:
						maybe_keep_replay(replay_candidates, m2, onm_id, onm_arch, opp_id, 2, max_replays)

					await process_frame

				by_opponent[opp_id] = {
					"wins": opp_w,
					"losses": opp_l,
					"draws": opp_d,
					"win_turns": opp_win_turns,
				}

			var games: int = wins + losses + draws
			var avg_turns: float = float(total_turns) / float(maxi(1, games))
			var avg_lethal_turn: float = (float(win_turns) / float(wins)) if wins > 0 else 0.0
			var avg_skills: float = float(total_emp_skills) / float(maxi(1, games))
			var wr_pct: float = (100.0 * (float(wins) + 0.5 * float(draws)) / float(maxi(1, games)))

			tier_wins += wins
			tier_losses += losses
			tier_draws += draws
			tier_win_turns += win_turns
			tier_total_turns += total_turns
			tier_free_deaths += total_free_deaths
			tier_hero_deaths += total_hero_deaths
			tier_unacted_deaths += total_unacted_deaths
			var fd_per_match: float = float(total_free_deaths) / float(maxi(1, games))
			var unacted_pct: float = (100.0 * float(total_unacted_deaths) / float(total_hero_deaths)) if total_hero_deaths > 0 else 0.0

			var opp_parts: Array[String] = []
			for raw_opp_id in tier_spec["opponent_ids"]:
				var oid: String = str(raw_opp_id)
				var ob: Dictionary = by_opponent.get(oid, {})
				opp_parts.append("%s:%d-%d-%d" % [oid, int(ob.get("wins", 0)), int(ob.get("losses", 0)), int(ob.get("draws", 0))])

			if total_workers == 1:
				print("[ONMYODO VALIDATE][%s] %s (%s): W=%d L=%d D=%d (%.1f%%) | avg_lethal=%.1f | avg_turns=%.1f | avg_emp_skills=%.1f | free_deaths=%.3f/m (%d) | unacted_deaths=%.1f%% (%d/%d)" % [
					tier_name.to_upper(), onm_id, onm_arch, wins, losses, draws, wr_pct, avg_lethal_turn, avg_turns, avg_skills, fd_per_match, total_free_deaths, unacted_pct, total_unacted_deaths, total_hero_deaths
				])
				print("    vs: %s" % ", ".join(opp_parts))

			summary_rows.append({
				"tier": tier_name,
				"preset_id": onm_id,
				"archetype": onm_arch,
				"wins": wins,
				"losses": losses,
				"draws": draws,
				"win_turns": win_turns,
				"total_turns": total_turns,
				"total_emp_skills": total_emp_skills,
				"avg_lethal_turn": snappedf(avg_lethal_turn, 0.1),
				"avg_turns": snappedf(avg_turns, 0.1),
				"avg_emp_skills": snappedf(avg_skills, 0.1),
				"free_deaths": total_free_deaths,
				"walked_into_free_death": total_free_deaths,
				"walked_into_free_death_per_match": snappedf(fd_per_match, 0.001),
				"hero_deaths": total_hero_deaths,
				"unacted_deaths": total_unacted_deaths,
				"unacted_deaths_pct": snappedf(unacted_pct, 0.1),
				"by_opponent": by_opponent,
			})

		var tier_games: int = tier_wins + tier_losses + tier_draws
		var tier_wr: float = 100.0 * (float(tier_wins) + 0.5 * float(tier_draws)) / float(maxi(1, tier_games))
		var tier_avg_lethal: float = (float(tier_win_turns) / float(tier_wins)) if tier_wins > 0 else 0.0
		var tier_fd_per_match: float = float(tier_free_deaths) / float(maxi(1, tier_games))
		var tier_unacted_pct: float = (100.0 * float(tier_unacted_deaths) / float(tier_hero_deaths)) if tier_hero_deaths > 0 else 0.0
		tier_summaries[tier_name] = {
			"wins": tier_wins,
			"losses": tier_losses,
			"draws": tier_draws,
			"win_turns": tier_win_turns,
			"total_turns": tier_total_turns,
			"avg_lethal_turn": snappedf(tier_avg_lethal, 0.1),
			"wr_pct": snappedf(tier_wr, 0.1),
			"free_deaths": tier_free_deaths,
			"walked_into_free_death": tier_free_deaths,
			"walked_into_free_death_per_match": snappedf(tier_fd_per_match, 0.001),
			"hero_deaths": tier_hero_deaths,
			"unacted_deaths": tier_unacted_deaths,
			"unacted_deaths_pct": snappedf(tier_unacted_pct, 0.1),
		}
		if total_workers == 1:
			print("[ONMYODO TIER TOTAL][%s]: W=%d L=%d D=%d (%.1f%%) | avg_lethal=%.1f | free_deaths=%.3f/m (%d) | unacted_deaths=%.1f%% (%d/%d)" % [
				tier_name.to_upper(), tier_wins, tier_losses, tier_draws, tier_wr, tier_avg_lethal, tier_fd_per_match, tier_free_deaths, tier_unacted_pct, tier_unacted_deaths, tier_hero_deaths
			])

	if capture_replays and not replay_candidates.is_empty():
		write_replays_to_dir(replay_dir, worker_idx, replay_candidates)

	return {
		"total_matches": total_matches,
		"tier_summaries": tier_summaries,
		"onmyodo_summary": summary_rows,
	}
