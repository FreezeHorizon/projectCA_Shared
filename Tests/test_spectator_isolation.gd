extends SceneTree

## Headless unit tests for Phase 4 spectator isolation & Bot vs Bot Arena seating.

const SchemaScript := preload("res://Shared/Replay/MatchEventSchema.gd")
const StreamScript := preload("res://Shared/Replay/MatchEventStream.gd")
const ConnectionManagerScript := preload("res://Shared/ConnectionManager.gd")

var passed_count: int = 0
var failed_count: int = 0


func _init() -> void:
	test_spectators_isolated_from_players()
	test_bot_vs_bot_worker_seating()
	test_spectator_view_mode_and_delay_defaults()
	print("SpectatorIsolation test summary: %d passed, %d failed (total %d)" % [
		passed_count,
		failed_count,
		passed_count + failed_count,
	])
	quit(0 if failed_count == 0 else 1)


func assert_true(condition: bool, test_name: String, detail: String = "") -> void:
	if condition:
		passed_count += 1
		print("[PASS] %s" % test_name)
	else:
		failed_count += 1
		print("[FAIL] %s %s" % [test_name, detail])


func test_spectators_isolated_from_players() -> void:
	var cm = ConnectionManagerScript.new()
	cm.players[101] = {"name": "Alice", "is_ready": true, "player_num": 1}
	cm.players[102] = {"name": "Bob", "is_ready": true, "player_num": 2}
	cm.register_spectator(201, "WatcherA", SchemaScript.ViewMode.PUBLIC, SchemaScript.SpectatorDelayMode.DELAYED)
	cm.register_spectator(202, "WatcherB", SchemaScript.ViewMode.PUBLIC, SchemaScript.SpectatorDelayMode.BROADCAST)

	assert_true(cm.get_human_player_count() == 2, "human player count ignores spectators")
	assert_true(cm.players.size() == 2, "players dictionary ignores spectators")
	assert_true(cm.get_spectator_count() == 2, "spectator count tracks 2 watchers")
	assert_true(cm.is_peer_spectator(201) and not cm.is_peer_spectator(101), "is_peer_spectator distinguishes seats")

	cm.unregister_spectator(201)
	assert_true(cm.get_spectator_count() == 1, "unregister_spectator removes only that spectator")
	assert_true(cm.players.size() == 2, "unregistering spectator leaves players untouched")
	cm.free()


func test_bot_vs_bot_worker_seating() -> void:
	var cm = ConnectionManagerScript.new()
	cm.configure_bot_vs_bot_worker(3)
	assert_true(cm.is_bot_vs_bot_worker, "is_bot_vs_bot_worker enabled")
	assert_true(cm.get_human_player_count() == 0, "Bot vs Bot has 0 human players")
	assert_true(cm.get_peer_id_for_player(1) == cm.VIRTUAL_BOT_P1_PEER_ID, "P1 assigned virtual bot peer -1")
	assert_true(cm.get_peer_id_for_player(2) == cm.VIRTUAL_BOT_PEER_ID, "P2 assigned virtual bot peer -2")
	assert_true(cm.get_default_spectator_delay_turns() == 0, "Bot vs Bot defaults to Real-Time (0T delay)")
	cm.free()


func test_spectator_view_mode_and_delay_defaults() -> void:
	var cm = ConnectionManagerScript.new()
	assert_true(cm.get_default_spectator_delay_turns() == 3, "PvP defaults to Delayed (3T delay)")
	cm.register_spectator(301, "Caster", SchemaScript.ViewMode.PUBLIC, 3)
	var changed: bool = cm.set_spectator_view_mode(301, SchemaScript.ViewMode.GOD)
	assert_true(changed, "set_spectator_view_mode succeeds for registered spectator")
	assert_true(int(cm.spectators[301]["view_mode"]) == SchemaScript.ViewMode.GOD, "view_mode updated to GOD")
	assert_true(not cm.set_spectator_view_mode(999, SchemaScript.ViewMode.P1), "unknown peer rejected")
	cm.free()
