class_name CardVFXController
extends RefCounted

## Standalone, server-safe runtime VFX controller for BaseCard, CombatUtil, and CardSandbox.
## Zero dependencies on Scenes/VFX/ authoring tools; all asset paths are guarded with ResourceLoader.exists()
## so headless Dedicated Server builds stay 100% clean.

const CARD_LOCAL_SIZE := Vector2(207.0, 252.0)

const SHADER_ORPHIDON_AURA := "res://Assets/Shaders/Effects/orphidon_rock_aura.gdshader"
const SHADER_GENERIC_AURA := "res://Assets/Shaders/Effects/generic_aura_pulse.gdshader"
const SHADER_MOVE_SPEED_INNER := "res://Assets/Shaders/Effects/move_speed_inner_flow.gdshader"
const SHADER_STATUS_IMMUNE := "res://Assets/Shaders/Effects/status_immune_aura.gdshader"
const SHADER_NO_COUNTER := "res://Assets/Shaders/Effects/no_counterattack_aura.gdshader"
const SHADER_CURSE_HEX := "res://Assets/Shaders/Effects/curse_apply_hex.gdshader"
const SHADER_INDRAJIT_IMMORTAL := "res://Assets/Shaders/Effects/indrajit_immortal_aura.gdshader"
const SHADER_DOUBLE_ATTACK := "res://Assets/Shaders/Effects/double_attack_aura.gdshader"
const SHADER_DODGE_WIND := "res://Assets/Shaders/Effects/dodge_wind_aura.gdshader"
const SHADER_AP_COST_UP := "res://Assets/Shaders/Effects/ap_cost_up_arrows.gdshader"
const SHADER_BLINDNESS_SMOKE := "res://Assets/Shaders/Effects/blindness_shadow_veil.gdshader"
const SHADER_GROUNDED_WISPS := "res://Assets/Shaders/Effects/grounded_impact_ring.gdshader"
const SHADER_PARALYSIS := "res://Assets/Shaders/Effects/paralysis_static_aura.gdshader"
const SHADER_SLEEP_MOON := "res://Assets/Shaders/Effects/sleep_slumber_tint.gdshader"
const SHADER_STEALTH_MIST := "res://Assets/Shaders/Effects/stealth_invisible_tint.gdshader"
const SHADER_EMPEROR_FLARE := "res://Assets/Shaders/Effects/emperor_skill_flare.gdshader"
const SHADER_SPRITESHEET_BURST := "res://Assets/Shaders/Effects/spritesheet_blend_burst.gdshader"
const SHADER_MOVE_DASH := "res://Assets/Shaders/Effects/move_dash_streak.gdshader"
const SHADER_ARTIFACT_BREAK := "res://Assets/Shaders/Effects/artifact_break_shards.gdshader"
const SHADER_CURSE_BLACK_ORB := "res://Assets/Shaders/Effects/curse_black_orb.gdshader"
const SHADER_CURSE_DARK_AURA := "res://Assets/Shaders/Effects/curse_dark_aura.gdshader"
const SHADER_SEALED_DIAMOND := "res://Assets/Shaders/Effects/sealed_diamond_layers.gdshader"
const SHADER_BATTLECRY := "res://Assets/Shaders/Card/battlecry_trigger.gdshader"
const SHADER_AOE_WAVE := "res://Assets/Shaders/Spells/aoe_wave_burst.gdshader"
const SHADER_BEFANA_GASH := "res://Assets/Shaders/Effects/befana_crimson_gash.gdshader"
const SHADER_MASTEMA_ROSE := "res://Assets/Shaders/Effects/mastema_golden_rose.gdshader"
const SHADER_TRANSFORM_VORTEX := "res://Assets/Shaders/Effects/card_transform_vortex.gdshader"
const SHADER_ERESHKIGAL_HOURGLASS := "res://Assets/Shaders/Effects/ereshkigal_hourglass_time.gdshader"
const SHADER_HOURGLASS_SAND := "res://Assets/Shaders/Effects/hourglass_inner_sand.gdshader"
const SHADER_CURSED_MIRROR := "res://Assets/Shaders/Spells/cursed_mirror_summon.gdshader"
const SHADER_SOUL_FREEZE := "res://Assets/Shaders/Spells/soul_freeze_blizzard.gdshader"
const SHADER_BLOOD_OFFERING := "res://Assets/Shaders/Spells/blood_offering_eclipse.gdshader"
const TEX_BEFANA_KNIFE := "res://Assets/VFX/Battlecries/befana_knife.png"
const TEX_BEFANA_SPLIT := "res://Assets/VFX/Battlecries/befana_split_cut.png"
const TEX_BEFANA_SHARDS := "res://Assets/VFX/Battlecries/befana_break_shards.png"
const TEX_CHONCHON_BODY := "res://Assets/VFX/Battlecries/chonchon_syringe_body.png"
const TEX_CHONCHON_BLOOD := "res://Assets/VFX/Battlecries/chonchon_syringe_blood.png"
const TEX_CHONCHON_PLUNGER := "res://Assets/VFX/Battlecries/chonchon_syringe_plunger.png"
const TEX_CHONCHON_TICKS := "res://Assets/VFX/Battlecries/chonchon_syringe_ticks.png"
const TEX_SABINA_BOMB := "res://Assets/VFX/Battlecries/sabina_bomb.png"
const TEX_SABINA_BOMB_GLOW := "res://Assets/VFX/Battlecries/sabina_bomb_glow.png"
const TEX_SABINA_SCRAP := "res://Assets/VFX/Battlecries/sabina_scrap_2x2.png"
const TEX_SABINA_FEATHER := "res://Assets/VFX/Battlecries/sabina_feather.png"
const TEX_TAWISKALA_BOARD := "res://Assets/VFX/Battlecries/tawiskala_wood_board.png"
const TEX_TAWISKALA_AXE := "res://Assets/VFX/Battlecries/tawiskala_axe.png"
const TEX_ERESHKIGAL_HOURGLASS := "res://Assets/VFX/Battlecries/ereshkigal_hourglass.png"
const TEX_SF_BURST_3X3 := "res://Assets/VFX/Spells/SoulFreeze/soul_freeze_burst_3x3.png"
const TEX_SF_FLAKES_A := "res://Assets/VFX/Spells/SoulFreeze/soul_freeze_snowflakes_a.png"
const TEX_SF_FLAKES_B := "res://Assets/VFX/Spells/SoulFreeze/soul_freeze_snowflakes_b.png"
const TEX_SF_FROST_OVERLAY := "res://Assets/VFX/Spells/SoulFreeze/soul_freeze_frost_overlay.png"
const TEX_SF_CARD_FRAME := "res://Assets/VFX/Spells/SoulFreeze/soul_freeze_card_frame.png"
const TEX_SF_ICE_BLOCK := "res://Assets/VFX/Spells/SoulFreeze/soul_freeze_ice_block.png"
const TEX_SF_SHARDS_2X2 := "res://Assets/VFX/Spells/SoulFreeze/soul_freeze_shards_2x2.png"
const MASTER_AUDIO_PRESET_PATH := "res://Assets/Animations/MasterAudioPresets.json"
const PROJECT_SFX_DIR := "res://Assets/Audio/SFX"
const ORPHIDON_GUITAR_WAV := "res://Assets/Audio/SFX/orphidon_guitar_chord.wav"

static var runtime_audio_enabled: bool = true
static var cached_audio_presets: Dictionary = {}
static var audio_presets_loaded: bool = false
static var cached_audio_streams: Dictionary = {}
static var cached_shaders: Dictionary = {}
static var cached_textures: Dictionary = {}
static var cached_fonts: Dictionary = {}

const SHADER_HIT_SLASH := "res://Assets/Shaders/Spells/attack_slash_arc.gdshader"
const SHADER_HIT_CRACK := "res://Assets/Shaders/Spells/attack_hit_crack.gdshader"
const SHADER_HIT_ZAP := "res://Assets/Shaders/Spells/attack_directional_zap.gdshader"

const SHADER_DEATH_SPARK := "res://Assets/Shaders/Card/death_spark_poof.gdshader"
const SHADER_DEATH_SHATTER := "res://Assets/Shaders/Card/death_shatter_collapse.gdshader"
const SHADER_DEATH_EMBER := "res://Assets/Shaders/Card/death_ember_dissolve.gdshader"
const SHADER_DEATH_FLAMES := "res://Assets/Shaders/Card/death_fire_flames.gdshader"
const SHADER_DEATH_VOID := "res://Assets/Shaders/Card/death_void_vortex.gdshader"
const SHADER_DEATH_FRY := "res://Assets/Shaders/Card/death_short_circuit_fry.gdshader"
const SHADER_DEATH_ASH := "res://Assets/Shaders/Card/death_ash_pile.gdshader"

const TEX_GROUNDED_FULL := "res://Assets/VFX/Statuses/grounded_stake_full.png"
const TEX_GROUNDED_SMEAR := "res://Assets/VFX/Statuses/grounded_stake_smear.png"
const TEX_GROUNDED_EMBEDDED := "res://Assets/VFX/Statuses/grounded_stake_embedded.png"
const TEX_BLINDNESS_EYE := "res://Assets/VFX/Statuses/blindness_eye.png"
const TEX_SLEEP_Z := "res://Assets/VFX/Statuses/sleep_z.png"
const TEX_SHIELD_CREST := "res://Assets/VFX/Statuses/sacred_shield_crest.png"
const TEX_SHIELD_BASE := "res://Assets/VFX/Statuses/sacred_shield_base.png"
const TEX_TAUNT_CORNERS := "res://Assets/VFX/Statuses/taunt_corners.png"
const TEX_TAUNT_FRAME := "res://Assets/VFX/Statuses/taunt_frame.png"
const TEX_ARTIFACT_BREAK := "res://Assets/VFX/Impacts/artifact_break_2x2.png"
const TEX_EQUIP_GATHER := "res://Assets/VFX/Impacts/equip_gather_4x1.png"
const TEX_CROSSBOW_BLUE := "res://Assets/VFX/Projectiles/crossbow_blue.png"
const TEX_CROSSBOW_PINK := "res://Assets/VFX/Projectiles/crossbow_pink.png"
const TEX_CROSSBOW_BOLT := "res://Assets/VFX/Projectiles/crossbow_bolt.png"
const TEX_EXPL_PURPLE := "res://Assets/VFX/Impacts/explosion_purple_2x3.png"
const TEX_EXPL_AMBER := "res://Assets/VFX/Impacts/explosion_amber_2x3.png"
const TEX_BURST_IMPACT := "res://Assets/VFX/Impacts/generic_attack_burst_2x2.png"
const TEX_PING_RED := "res://Assets/VFX/Impacts/ping_red_2x2.png"
const TEX_PING_PURPLE := "res://Assets/VFX/Impacts/ping_purple_2x2.png"
const TEX_PING_ORANGE := "res://Assets/VFX/Impacts/ping_orange_2x2.png"
const TEX_PING_GOLD := "res://Assets/VFX/Impacts/ping_gold_2x2.png"
const TEX_PING_DARK_PURPLE := "res://Assets/VFX/Impacts/ping_dark_purple_4x1.png"
const TEX_BATTLECRY_AMBER := "res://Assets/VFX/Impacts/battlecry_ring_amber_2x3.png"
const TEX_BATTLECRY_BLUE := "res://Assets/VFX/Impacts/battlecry_ring_blue_2x3.png"
const TEX_BATTLECRY_PURPLE := "res://Assets/VFX/Impacts/battlecry_ring_purple_2x3.png"
const TEX_CURSE_HEX_SEAL := "res://Assets/VFX/Statuses/curse_hex_seal.png"
const TEX_CURSE_DARK_BURST := "res://Assets/VFX/Statuses/curse_dark_burst.png"
const FONT_CA_REGULAR := "res://Assets/Fonts/Ca_font-Regular.ttf"


static func is_visual_runtime() -> bool:
	return not OS.has_feature("server") and DisplayServer.get_name() != "headless"


static func load_shader_safe(path: String) -> Shader:
	if path.is_empty():
		return null
	if cached_shaders.has(path):
		return cached_shaders[path] as Shader
	if not ResourceLoader.exists(path):
		return null
	var loaded_shader := load(path) as Shader
	if loaded_shader != null:
		cached_shaders[path] = loaded_shader
	return loaded_shader


static func load_texture_safe(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if cached_textures.has(path):
		return cached_textures[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var loaded_texture := load(path) as Texture2D
	if loaded_texture != null:
		cached_textures[path] = loaded_texture
	return loaded_texture


static func load_font_safe(path: String) -> Font:
	if path.is_empty():
		return null
	if cached_fonts.has(path):
		return cached_fonts[path] as Font
	if not ResourceLoader.exists(path):
		return null
	var loaded_font := load(path) as Font
	if loaded_font != null:
		cached_fonts[path] = loaded_font
	return loaded_font


static func load_audio_safe(path: String) -> AudioStream:
	if path.is_empty():
		return null
	if cached_audio_streams.has(path):
		return cached_audio_streams[path] as AudioStream
	if not ResourceLoader.exists(path):
		return null
	var loaded_stream := load(path) as AudioStream
	if loaded_stream != null:
		cached_audio_streams[path] = loaded_stream
	return loaded_stream


static func reload_audio_presets() -> void:
	audio_presets_loaded = true
	cached_audio_presets.clear()
	if not FileAccess.file_exists(MASTER_AUDIO_PRESET_PATH):
		return
	var f := FileAccess.open(MASTER_AUDIO_PRESET_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		cached_audio_presets = parsed


static func play_sfx_preset(host_node: Node, preset_id: String, force_play: bool = false) -> void:
	if not is_visual_runtime() or not is_instance_valid(host_node):
		return
	if not runtime_audio_enabled and not force_play:
		return
	if not audio_presets_loaded:
		reload_audio_presets()
	if not cached_audio_presets.has(preset_id):
		return
	var cfg: Dictionary = cached_audio_presets[preset_id]
	var fname := str(cfg.get("file", ""))
	if fname.is_empty():
		return
	var sfx_path := PROJECT_SFX_DIR.path_join(fname)
	var stream := load_audio_safe(sfx_path)
	if stream == null:
		return
	var clip_len := stream.get_length()
	var s_sec := clampf(float(cfg.get("start", 0.0)), 0.0, clip_len)
	var e_sec := float(cfg.get("end", 0.0))
	if e_sec <= s_sec + 0.02 or e_sec > clip_len:
		e_sec = clip_len
	var pitch := maxf(0.1, float(cfg.get("pitch", 1.0)))
	var target_db := float(cfg.get("volume_db", -8.0))
	var fade_in := maxf(0.0, float(cfg.get("fade_in", 0.0))) / pitch
	var fade_in_off := maxf(0.0, float(cfg.get("fade_in_offset", 0.0))) / pitch
	var fade_out := maxf(0.0, float(cfg.get("fade_out", 0.0))) / pitch
	var fade_out_off := maxf(0.0, float(cfg.get("fade_out_offset", 0.0))) / pitch
	var wall_dur := maxf(0.05, (e_sec - s_sec) / pitch)

	var parent_tree := host_node.get_tree()
	if parent_tree == null or parent_tree.root == null:
		return
	var player := AudioStreamPlayer.new()
	player.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	player.stream = stream
	player.pitch_scale = pitch
	player.volume_db = -48.0 if fade_in > 0.005 else target_db
	parent_tree.root.add_child(player)
	player.finished.connect(player.queue_free)
	player.play(s_sec)

	if fade_in > 0.005 or fade_out > 0.005:
		var ftw := player.create_tween()
		if fade_in > 0.005:
			ftw.tween_property(player, "volume_db", target_db, fade_in).set_delay(fade_in_off).set_ease(Tween.EASE_OUT)
		if fade_out > 0.005:
			var out_start := maxf(0.0, wall_dur - fade_out_off - fade_out)
			ftw.parallel().tween_property(player, "volume_db", -48.0, fade_out).set_delay(out_start).set_ease(Tween.EASE_IN)

	var player_ref: WeakRef = weakref(player)
	parent_tree.create_timer(wall_dur).timeout.connect(func() -> void:
		var live_player := player_ref.get_ref() as AudioStreamPlayer
		if is_instance_valid(live_player):
			if live_player.playing:
				live_player.stop()
			live_player.queue_free()
	)


## Plays Orphidon's signature electric guitar chord at -15 dB on placement!
static func play_orphidon_guitar_sfx(host_node: Node) -> void:
	if not is_visual_runtime() or not is_instance_valid(host_node):
		return
	var stream := load_audio_safe(ORPHIDON_GUITAR_WAV)
	if stream == null or host_node.get_tree() == null:
		return
	var player := AudioStreamPlayer.new()
	player.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	player.stream = stream
	player.volume_db = -15.0
	host_node.get_tree().root.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


static func create_centered_fitted_sprite(tex: Texture2D, target_size: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = tex
	var img := tex.get_image()
	if img != null:
		var used := img.get_used_rect()
		if used.size.x > 0 and used.size.y > 0:
			var full_center := Vector2(tex.get_width(), tex.get_height()) * 0.5
			var used_center := Vector2(used.position) + Vector2(used.size) * 0.5
			sprite.offset = full_center - used_center
			sprite.scale = Vector2(target_size.x / float(used.size.x), target_size.y / float(used.size.y))
			return sprite
	sprite.scale = Vector2(target_size.x / float(tex.get_width()), target_size.y / float(tex.get_height()))
	return sprite


static func ensure_vfx_layer(card: BaseCard, layer_name: String, behind_card: bool) -> Node2D:
	var existing := card.get_node_or_null(layer_name) as Node2D
	if is_instance_valid(existing):
		return existing
	var layer := Node2D.new()
	layer.name = layer_name
	# Keep behind_card at z_index = 0 and child index 0 so it renders BEHIND CardImage
	# while staying strictly IN FRONT OF the game board / preview stage background!
	layer.z_index = 0 if behind_card else 12
	card.add_child(layer)
	if behind_card:
		card.move_child(layer, 0)
	return layer


static func clear_all_card_vfx(card: BaseCard) -> void:
	if not is_instance_valid(card):
		return
	for layer_name in ["CardVFXBehind", "CardVFXOver"]:
		var layer := card.get_node_or_null(layer_name)
		if is_instance_valid(layer):
			layer.queue_free()
	var card_img := card.get_node_or_null("CardImage")
	if is_instance_valid(card_img):
		for inner_name in ["MoveSpeedInnerFlow", "DoubleAttackInnerFlow", "StatusImmuneInnerFlow"]:
			var inner_node := card_img.get_node_or_null(inner_name)
			if is_instance_valid(inner_node):
				inner_node.queue_free()
	card.modulate = Color.WHITE


static func refresh_card_vfx(card: BaseCard) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		return
	var cached_statuses: Variant = card.get_meta("vfx_last_status_ids", [])
	sync_card_vfx(card, cached_statuses if cached_statuses is Array else [])


## Synchronizes ALL active status, keyword, and aura overlays on a board card.
## Multiple statuses overlay cleanly without clobbering each other!
static func sync_card_vfx(card: BaseCard, active_status_ids: Array) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		return
	card.set_meta("vfx_last_status_ids", active_status_ids.duplicate())
	var use_low_vfx: bool = is_low_vfx_enabled()
	var on_board_face_up: bool = is_instance_valid(card.card_is_in_slot) and not card.is_face_down

	# Hand AP cost-increase rising chevrons (works even in hand!).
	sync_ap_cost_up_overlay(card)

	if not on_board_face_up:
		var is_sealed_set_card: bool = is_instance_valid(card.card_is_in_slot) and active_status_ids.has(GameConstants.StatusType.SEALED)
		if is_sealed_set_card:
			var set_behind := ensure_vfx_layer(card, "CardVFXBehind", true)
			var set_over := ensure_vfx_layer(card, "CardVFXOver", false)
			sync_sdf_aura_layer(set_behind, "SealedAura", not use_low_vfx, SHADER_GENERIC_AURA, Color(0.95, 0.36, 0.42, 1.0), Vector2(44.0, 44.0))
			sync_sealed_diamond_layer(card, set_over, true)
			return
		clear_all_card_vfx(card)
		return

	var behind := ensure_vfx_layer(card, "CardVFXBehind", true)
	var over := ensure_vfx_layer(card, "CardVFXOver", false)

	var has_blind := active_status_ids.has(GameConstants.StatusType.BLINDNESS)
	var has_grounded := active_status_ids.has(GameConstants.StatusType.GROUNDED)
	var has_paralyzed := active_status_ids.has(GameConstants.StatusType.PARALYZED)
	var has_slumber := active_status_ids.has(GameConstants.StatusType.SLUMBER)
	var has_taunt := active_status_ids.has(GameConstants.StatusType.TAUNT)
	var has_shield := active_status_ids.has(GameConstants.StatusType.SACRED_SHIELD)
	var has_invis := active_status_ids.has(GameConstants.StatusType.INVISIBILITY)
	var has_sealed := active_status_ids.has(GameConstants.StatusType.SEALED)
	var has_no_counter := active_status_ids.has(GameConstants.StatusType.IGNORE_RETALIATION)
	var has_dodge := active_status_ids.has(GameConstants.StatusType.DAMAGE_IMMUNITY)
	var has_indrajit := int(card.get_meta("min_hp_clamp", 0)) >= 1 or bool(card.get_meta("vfx_preview_indrajit", false))
	var has_double_attack := card.base_attacks_per_turn >= 2
	var has_zu_aura := (
		card.db_key == "Zu"
		or (active_status_ids.has(GameConstants.StatusType.IGNORE_SACRED_SHIELD) and active_status_ids.has(GameConstants.StatusType.IGNORE_INVISIBILITY))
	)
	var has_status_immune := (
		active_status_ids.has(GameConstants.StatusType.NEGATIVE_EFFECT_IMMUNE)
		or active_status_ids.has(GameConstants.StatusType.CURSE_IMMUNE)
		or card.db_key == "Zi"
	) and not has_zu_aura
	var has_move_speed := card.current_move_range >= 2
	var is_orphidon := card.db_key == "Orphidon"

	# 1. Combined uniform card modulate (avoids rectangular seam cutting across overhanging stats!).
	var target_mod := Color.WHITE
	if has_blind:
		target_mod = Color(0.66, 0.62, 0.72, 1.0)
	elif has_slumber:
		target_mod = Color(0.76, 0.80, 0.96, 1.0)
	if has_invis:
		target_mod.a = 0.68
	if card.modulate != target_mod:
		var mod_tw := card.create_tween()
		mod_tw.tween_property(card, "modulate", target_mod, 0.32).set_ease(Tween.EASE_OUT)

	# 2. Behind-card Auras & Taunt
	sync_taunt_layer(behind, has_taunt)
	sync_sdf_aura_layer(behind, "OrphidonAura", is_orphidon, SHADER_ORPHIDON_AURA, Color.WHITE, Vector2(44.0, 44.0))
	sync_sdf_aura_layer(behind, "StatusImmuneAura", has_status_immune, SHADER_STATUS_IMMUNE, Color(0.28, 0.74, 0.96, 1.0), Vector2(44.0, 44.0))
	sync_inner_card_flow(card, "StatusImmuneInnerFlow", has_status_immune, Color(0.45, 0.88, 1.0, 1.0), 1.4, 0.30)
	sync_sdf_aura_layer(behind, "NoCounterAura", has_no_counter, SHADER_NO_COUNTER, Color(1.0, 0.64, 0.78, 1.0), Vector2(44.0, 44.0))
	# Zu's golden aura protrudes visibly OUTSIDE the card with RAZOR-SHARP corners!
	sync_sdf_aura_layer(behind, "ZuIgnoreAura", has_zu_aura, SHADER_NO_COUNTER, Color(1.0, 0.84, 0.52, 1.0), Vector2(64.0, 64.0), Vector2(36.0, 36.0), 0.0)
	sync_sdf_aura_layer(behind, "IndrajitImmortalAura", has_indrajit, SHADER_INDRAJIT_IMMORTAL, Color.WHITE, Vector2(46.0, 46.0))
	sync_sdf_aura_layer(behind, "DoubleAttackAura", has_double_attack, SHADER_DOUBLE_ATTACK, Color.WHITE, Vector2(44.0, 44.0))
	sync_inner_card_flow(card, "DoubleAttackInnerFlow", has_double_attack, Color(1.0, 0.78, 0.24, 1.0), 2.2, 0.44)
	sync_sdf_aura_layer(behind, "DodgeWindAura", has_dodge, SHADER_DODGE_WIND, Color.WHITE, Vector2(44.0, 44.0))
	sync_sdf_aura_layer(behind, "SealedAura", has_sealed, SHADER_GENERIC_AURA, Color(0.95, 0.36, 0.42, 1.0), Vector2(44.0, 44.0))
	sync_sealed_diamond_layer(card, over, has_sealed)
	sync_move_speed_layers(card, behind, has_move_speed)

	# 3. Over-card Status VFX (with 1-to-1 Curse Hex intro when a new LP Curse lands!)
	var curse_types: Array[int] = [
		GameConstants.StatusType.BLINDNESS,
		GameConstants.StatusType.GROUNDED,
		GameConstants.StatusType.PARALYZED,
		GameConstants.StatusType.SLUMBER,
	]
	var prev_curses: Array = card.get_meta("vfx_known_curses", [])
	var newly_applied_curses: Array[int] = []
	var current_curses: Array[int] = []
	for ct in curse_types:
		if active_status_ids.has(ct):
			current_curses.append(ct)
			if not prev_curses.has(ct):
				newly_applied_curses.append(ct)
	card.set_meta("vfx_known_curses", current_curses)

	var play_hex_intro: bool = (not newly_applied_curses.is_empty()) and (not bool(card.get_meta("vfx_skip_curse_intro", false)))
	if play_hex_intro:
		# Clear any removed curses immediately, then unveil newly applied curse(s) out of the 1:1 occult hex burst!
		if not has_blind: sync_blindness_layer(over, false)
		if not has_grounded: sync_grounded_layer(card, over, false)
		if not has_paralyzed: sync_paralysis_layer(over, false)
		if not has_slumber: sync_sleeping_layer(over, false)
		play_curse_application_vfx(card, func() -> void:
			if not is_instance_valid(card) or not is_instance_valid(over):
				return
			if newly_applied_curses.has(GameConstants.StatusType.GROUNDED): play_sfx_preset(card, "status_grounded")
			elif newly_applied_curses.has(GameConstants.StatusType.BLINDNESS): play_sfx_preset(card, "status_blindness")
			elif newly_applied_curses.has(GameConstants.StatusType.PARALYZED): play_sfx_preset(card, "status_paralysis")
			elif newly_applied_curses.has(GameConstants.StatusType.SLUMBER): play_sfx_preset(card, "status_sleeping")
			sync_blindness_layer(over, has_blind)
			sync_grounded_layer(card, over, has_grounded)
			sync_paralysis_layer(over, has_paralyzed)
			sync_sleeping_layer(over, has_slumber)
		)
	else:
		sync_blindness_layer(over, has_blind)
		sync_grounded_layer(card, over, has_grounded)
		sync_paralysis_layer(over, has_paralyzed)
		sync_sleeping_layer(over, has_slumber)

	sync_sacred_shield_layer(over, has_shield)
	sync_stealth_mist_layer(over, has_invis)


static func sync_ap_cost_up_overlay(card: BaseCard) -> void:
	var ap_node := card.get_node_or_null("ApCostImage") as Node2D
	if not is_instance_valid(ap_node):
		return
	var is_debuffed: bool = ap_node.visible and card.current_cost > card.base_cost
	var existing := ap_node.get_node_or_null("ApCostUpOverlay")
	if not is_debuffed:
		if is_instance_valid(existing):
			existing.queue_free()
		return
	if is_instance_valid(existing):
		return
	var shader := load_shader_safe(SHADER_AP_COST_UP)
	if shader == null:
		return
	var arrows := ColorRect.new()
	arrows.name = "ApCostUpOverlay"
	arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrows.z_index = 14
	arrows.size = Vector2(92.0, 82.0)
	arrows.position = Vector2(-46.0, -108.0)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("speed", 0.36)
	mat.set_shader_parameter("intensity", 1.28)
	arrows.material = mat
	ap_node.add_child(arrows)


static func is_low_vfx_enabled() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var graphics_node := tree.root.get_node_or_null("GraphicsSettings")
		if graphics_node != null and graphics_node.has_method("is_low_vfx_enabled"):
			return bool(graphics_node.call("is_low_vfx_enabled"))
	return false


static func sync_sdf_aura_layer(behind: Node2D, node_name: String, active: bool, shader_path: String, color: Color, pad: Vector2, outer_expand: Vector2 = Vector2.ZERO, corner_radius_override: float = -1.0) -> void:
	var effective_active: bool = active and not is_low_vfx_enabled()
	var existing := behind.get_node_or_null(node_name)
	if not effective_active:
		if is_instance_valid(existing):
			existing.queue_free()
		return
	if is_instance_valid(existing):
		return
	var shader := load_shader_safe(shader_path)
	if shader == null:
		return
	var rect := ColorRect.new()
	rect.name = node_name
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = CARD_LOCAL_SIZE + pad * 2.0
	rect.position = -rect.size * 0.5
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("card_uv_half", ((CARD_LOCAL_SIZE + outer_expand) * 0.5) / rect.size)
	if shader_path == SHADER_GENERIC_AURA:
		mat.set_shader_parameter("aura_color", color)
	elif shader_path == SHADER_NO_COUNTER:
		mat.set_shader_parameter("rose_color", color)
		if corner_radius_override >= 0.0:
			mat.set_shader_parameter("corner_radius", corner_radius_override)
	mat.set_shader_parameter("intensity", 1.22)
	rect.material = mat
	behind.add_child(rect)


static func sync_sealed_diamond_layer(card: BaseCard, over: Node2D, has_sealed: bool) -> void:
	if not is_instance_valid(card) or not is_instance_valid(over):
		return
	var prev_layers: int = int(card.get_meta("vfx_sealed_layers", 0))
	var target_layers: int = maxi(1, int(card.synced_sealed_layers)) if has_sealed else 0
	card.set_meta("vfx_sealed_layers", target_layers)
	var existing := over.get_node_or_null("SealedDiamondOverlay") as ColorRect
	if target_layers <= 0:
		if is_instance_valid(existing):
			var mat := existing.material as ShaderMaterial
			if prev_layers > 0 and mat != null:
				mat.set_shader_parameter("layer_count", 0.0)
				mat.set_shader_parameter("crack_flash", 1.0)
				var tw := existing.create_tween()
				tw.tween_method(func(v: float) -> void:
					mat.set_shader_parameter("crack_flash", v)
				, 1.0, 0.0, 0.36).set_ease(Tween.EASE_OUT)
				tw.tween_callback(existing.queue_free)
			else:
				existing.queue_free()
		return
	if not is_instance_valid(existing):
		var shader := load_shader_safe(SHADER_SEALED_DIAMOND)
		if shader == null:
			return
		existing = ColorRect.new()
		existing.name = "SealedDiamondOverlay"
		existing.mouse_filter = Control.MOUSE_FILTER_IGNORE
		existing.z_index = 25
		existing.size = CARD_LOCAL_SIZE
		existing.position = -CARD_LOCAL_SIZE * 0.5
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("layer_count", float(target_layers))
		mat.set_shader_parameter("crack_flash", 0.0)
		existing.material = mat
		over.add_child(existing)
	else:
		var mat := existing.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("layer_count", float(target_layers))
	if prev_layers > target_layers and is_instance_valid(existing) and existing.material is ShaderMaterial:
		var crack_tw := existing.create_tween()
		crack_tw.tween_method(func(v: float) -> void:
			if is_instance_valid(existing) and existing.material is ShaderMaterial:
				(existing.material as ShaderMaterial).set_shader_parameter("crack_flash", v)
		, 1.0, 0.0, 0.42).set_ease(Tween.EASE_OUT)


static func sync_inner_card_flow(card: BaseCard, node_name: String, active: bool, color: Color, flow_speed: float, flow_intensity: float) -> void:
	var card_img := card.get_node_or_null("CardImage")
	if not is_instance_valid(card_img):
		return
	var effective_active: bool = active and not is_low_vfx_enabled()
	var existing := card_img.get_node_or_null(node_name)
	if not effective_active:
		if is_instance_valid(existing):
			existing.queue_free()
		return
	if is_instance_valid(existing):
		return
	var shader := load_shader_safe(SHADER_MOVE_SPEED_INNER)
	if shader == null:
		return
	var inner := ColorRect.new()
	inner.name = node_name
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.size = CARD_LOCAL_SIZE
	inner.position = -CARD_LOCAL_SIZE * 0.5
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("aura_color", color)
	mat.set_shader_parameter("speed", flow_speed)
	mat.set_shader_parameter("intensity", flow_intensity)
	inner.material = mat
	card_img.add_child(inner)
	card_img.move_child(inner, 0)


static func sync_move_speed_layers(card: BaseCard, behind: Node2D, active: bool) -> void:
	sync_sdf_aura_layer(behind, "MoveSpeedBorder", active, SHADER_GENERIC_AURA, Color(0.24, 0.56, 1.0, 1.0), Vector2(40.0, 40.0))
	sync_inner_card_flow(card, "MoveSpeedInnerFlow", active, Color(0.26, 0.62, 1.0, 1.0), 2.4, 0.50)


static func sync_taunt_layer(behind: Node2D, active: bool) -> void:
	var existing := behind.get_node_or_null("TauntOfficialRoot")
	if not active:
		if is_instance_valid(existing):
			existing.queue_free()
		return
	if is_instance_valid(existing):
		return
	var tex_frame := load_texture_safe(TEX_TAUNT_FRAME)
	var tex_corners := load_texture_safe(TEX_TAUNT_CORNERS)
	if tex_frame == null or tex_corners == null:
		return
	var taunt_root := Node2D.new()
	taunt_root.name = "TauntOfficialRoot"
	behind.add_child(taunt_root)

	var frame := create_centered_fitted_sprite(tex_frame, CARD_LOCAL_SIZE + Vector2(28.0, 28.0))
	frame.position = Vector2(0.0, 4.0)
	taunt_root.add_child(frame)

	var corners := create_centered_fitted_sprite(tex_corners, CARD_LOCAL_SIZE + Vector2(68.0, 76.0))
	corners.position = Vector2(0.0, 4.0)
	taunt_root.add_child(corners)
	taunt_root.move_child(corners, 1)

	var tw := taunt_root.create_tween().set_loops()
	tw.tween_property(taunt_root, "scale", Vector2(1.10, 1.10), 0.82).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(taunt_root, "scale", Vector2(0.97, 0.97), 0.82).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


static func sync_blindness_layer(over: Node2D, active: bool) -> void:
	var use_low_vfx: bool = is_low_vfx_enabled()
	var existing := over.get_node_or_null("BlindnessRoot")
	if not active:
		if is_instance_valid(existing):
			existing.queue_free()
		return
	if is_instance_valid(existing):
		var existing_smoke := existing.get_node_or_null("BlindnessSmokeRect") as CanvasItem
		if is_instance_valid(existing_smoke):
			existing_smoke.visible = not use_low_vfx
		return
	var shader := load_shader_safe(SHADER_BLINDNESS_SMOKE)
	var eye_tex := load_texture_safe(TEX_BLINDNESS_EYE)
	if eye_tex == null:
		return
	var root := Node2D.new()
	root.name = "BlindnessRoot"
	over.add_child(root)

	var smoke: ColorRect = null
	var mat: ShaderMaterial = null
	if not use_low_vfx and shader != null:
		smoke = ColorRect.new()
		smoke.name = "BlindnessSmokeRect"
		smoke.mouse_filter = Control.MOUSE_FILTER_IGNORE
		smoke.size = CARD_LOCAL_SIZE + Vector2(92.0, 92.0)
		smoke.position = -smoke.size * 0.5
		mat = ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("veil_alpha", 0.0)
		smoke.material = mat
		root.add_child(smoke)

	var eye := Sprite2D.new()
	eye.texture = eye_tex
	eye.position = Vector2(0.0, -8.0)
	eye.scale = Vector2(0.46, 0.02)
	eye.modulate.a = 0.0
	root.add_child(eye)

	var tw := root.create_tween()
	if is_instance_valid(smoke) and mat != null:
		tw.tween_method(func(v: float) -> void:
			if is_instance_valid(smoke):
				mat.set_shader_parameter("veil_alpha", v)
		, 0.0, 0.94, 0.48)
	tw.parallel().tween_property(eye, "modulate:a", 0.98, 0.24).set_delay(0.14)
	tw.parallel().tween_property(eye, "scale", Vector2(0.46, 0.46), 0.30).set_delay(0.14).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


static func sync_grounded_layer(card: BaseCard, over: Node2D, active: bool) -> void:
	var use_low_vfx: bool = is_low_vfx_enabled()
	var existing := over.get_node_or_null("GroundedStakeRoot")
	if not active:
		if is_instance_valid(existing):
			existing.queue_free()
		return
	if is_instance_valid(existing):
		var existing_wisps := existing.get_node_or_null("GroundedWispsRect") as CanvasItem
		if is_instance_valid(existing_wisps):
			existing_wisps.visible = not use_low_vfx
		return
	var tex_full := load_texture_safe(TEX_GROUNDED_FULL)
	var tex_smear := load_texture_safe(TEX_GROUNDED_SMEAR)
	var tex_emb := load_texture_safe(TEX_GROUNDED_EMBEDDED)
	var wisps_shader := load_shader_safe(SHADER_GROUNDED_WISPS)
	if tex_full == null or tex_emb == null:
		return

	var stake_root := Node2D.new()
	stake_root.name = "GroundedStakeRoot"
	over.add_child(stake_root)

	var stake := Sprite2D.new()
	stake.texture = tex_full
	stake.scale = Vector2(0.52, 0.52)
	stake.position = Vector2(0.0, -CARD_LOCAL_SIZE.y * 0.5 - float(tex_full.get_height()) * 0.52 * 0.42)
	stake.modulate.a = 0.0
	stake_root.add_child(stake)

	var tw := stake_root.create_tween()
	tw.tween_property(stake, "modulate:a", 1.0, 0.14)
	tw.parallel().tween_property(stake, "position:y", stake.position.y + 16.0, 0.16).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.10)
	var stake_ref: WeakRef = weakref(stake)
	var stake_root_ref: WeakRef = weakref(stake_root)
	var card_ref: WeakRef = weakref(card)
	var over_ref: WeakRef = weakref(over)
	tw.tween_callback(func() -> void:
		var live_stake := stake_ref.get_ref() as Sprite2D
		if is_instance_valid(live_stake) and tex_smear != null:
			live_stake.texture = tex_smear
			live_stake.scale = Vector2(0.56, 0.64)
	)
	tw.tween_property(stake, "position:y", -44.0, 0.08).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		var live_stake := stake_ref.get_ref() as Sprite2D
		if is_instance_valid(live_stake):
			live_stake.texture = tex_emb
			live_stake.scale = Vector2(0.56, 0.56)
			live_stake.position = Vector2(0.0, -38.0)
		var live_root := stake_root_ref.get_ref() as Node2D
		if is_instance_valid(live_root) and wisps_shader != null and not is_low_vfx_enabled():
			var wisps := ColorRect.new()
			wisps.name = "GroundedWispsRect"
			wisps.mouse_filter = Control.MOUSE_FILTER_IGNORE
			wisps.size = Vector2(290.0, 200.0)
			wisps.position = Vector2(-145.0, -112.0)
			var gmat := ShaderMaterial.new()
			gmat.shader = wisps_shader
			gmat.set_shader_parameter("intensity", 1.18)
			wisps.material = gmat
			live_root.add_child(wisps)
			live_root.move_child(wisps, 0)
		var live_card := card_ref.get_ref() as BaseCard
		var live_over := over_ref.get_ref() as Node2D
		if is_instance_valid(live_card) and is_instance_valid(live_over):
			play_spritesheet_burst_on_node(live_over, TEX_EXPL_PURPLE, 2, 3, false, Color(1, 1, 1, 0.85), Vector2(250, 250), 0.34, 0.0)
	)


static func sync_paralysis_layer(over: Node2D, active: bool) -> void:
	var existing := over.get_node_or_null("ParalysisAura")
	if not active:
		if is_instance_valid(existing):
			existing.queue_free()
		return
	if is_instance_valid(existing):
		return
	var shader := load_shader_safe(SHADER_PARALYSIS)
	if shader == null:
		return
	var pad := Vector2(48.0, 48.0)
	var rect := ColorRect.new()
	rect.name = "ParalysisAura"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = CARD_LOCAL_SIZE + pad * 2.0
	rect.position = -rect.size * 0.5
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("card_uv_half", ((CARD_LOCAL_SIZE + Vector2(8.0, 8.0)) * 0.5) / rect.size)
	mat.set_shader_parameter("intensity", 0.0)
	rect.material = mat
	over.add_child(rect)
	var tw := rect.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(rect):
			mat.set_shader_parameter("intensity", v)
	, 0.0, 1.15, 0.48).set_ease(Tween.EASE_OUT)


static func sync_sleeping_layer(over: Node2D, active: bool) -> void:
	var existing := over.get_node_or_null("SleepingRoot")
	if not active:
		if is_instance_valid(existing):
			existing.queue_free()
		return
	if is_instance_valid(existing):
		return
	var moon_shader := load_shader_safe(SHADER_SLEEP_MOON)
	var z_tex := load_texture_safe(TEX_SLEEP_Z)
	if moon_shader == null:
		return
	var root := Node2D.new()
	root.name = "SleepingRoot"
	over.add_child(root)

	var moon := ColorRect.new()
	moon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	moon.size = Vector2(76.0, 76.0)
	moon.position = Vector2(-CARD_LOCAL_SIZE.x * 0.5 + 4.0, -CARD_LOCAL_SIZE.y * 0.5 + 4.0)
	moon.pivot_offset = moon.size * 0.5
	moon.scale = Vector2(0.35, 0.35)
	moon.modulate.a = 0.0
	var mat := ShaderMaterial.new()
	mat.shader = moon_shader
	mat.set_shader_parameter("intensity", 1.05)
	moon.material = mat
	root.add_child(moon)

	var tw := root.create_tween()
	tw.tween_interval(0.38)
	tw.tween_property(moon, "modulate:a", 1.0, 0.24)
	tw.parallel().tween_property(moon, "scale", Vector2.ONE, 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	if z_tex != null:
		var z_timer := Timer.new()
		z_timer.wait_time = 0.78
		z_timer.one_shot = false
		z_timer.timeout.connect(func() -> void:
			if not is_instance_valid(root):
				return
			var z_sp := Sprite2D.new()
			z_sp.texture = z_tex
			z_sp.position = Vector2(36.0, -90.0)
			z_sp.scale = Vector2(0.28, 0.28)
			z_sp.modulate = Color(0.92, 0.90, 1.0, 0.0)
			root.add_child(z_sp)
			var ztw := z_sp.create_tween()
			ztw.tween_property(z_sp, "modulate:a", 0.95, 0.25)
			ztw.parallel().tween_property(z_sp, "position", Vector2(96.0, -172.0), 1.65).set_ease(Tween.EASE_OUT)
			ztw.parallel().tween_property(z_sp, "scale", Vector2(0.72, 0.72), 1.65).set_ease(Tween.EASE_OUT)
			ztw.parallel().tween_property(z_sp, "modulate:a", 0.0, 0.55).set_delay(1.10)
			ztw.tween_callback(z_sp.queue_free)
		)
		root.add_child(z_timer)
		var z_timer_ref: WeakRef = weakref(z_timer)
		tw.tween_callback(func() -> void:
			var live_timer := z_timer_ref.get_ref() as Timer
			if is_instance_valid(live_timer):
				live_timer.start()
		)


static func sync_sacred_shield_layer(over: Node2D, active: bool) -> void:
	var existing := over.get_node_or_null("SacredShieldRoot")
	if not active:
		if is_instance_valid(existing):
			existing.queue_free()
		return
	if is_instance_valid(existing):
		return
	var tex_base := load_texture_safe(TEX_SHIELD_BASE)
	var tex_crest := load_texture_safe(TEX_SHIELD_CREST)
	if tex_base == null or tex_crest == null:
		return
	var shield_root := Node2D.new()
	shield_root.name = "SacredShieldRoot"
	shield_root.scale = Vector2(0.35, 0.35)
	shield_root.modulate.a = 0.0
	over.add_child(shield_root)

	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	# Keep base shield on NORMAL alpha blending tinted warm amber-bronze so it darkens the backdrop
	# and lets the additive golden cross crest read crisply without blowing out to white!
	var base := create_centered_fitted_sprite(tex_base, CARD_LOCAL_SIZE * Vector2(1.26, 1.24))
	base.modulate = Color(0.52, 0.36, 0.16, 0.58)
	shield_root.add_child(base)

	var crest := create_centered_fitted_sprite(tex_crest, CARD_LOCAL_SIZE * Vector2(1.20, 1.18))
	crest.material = add_mat
	crest.modulate = Color(1.0, 0.88, 0.48, 0.80)
	shield_root.add_child(crest)

	var pop_tw := shield_root.create_tween()
	pop_tw.tween_property(shield_root, "modulate:a", 1.0, 0.16)
	pop_tw.parallel().tween_property(shield_root, "scale", Vector2(1.08, 1.08), 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	pop_tw.tween_property(shield_root, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_IN_OUT)
	var shield_root_ref: WeakRef = weakref(shield_root)
	var crest_ref: WeakRef = weakref(crest)
	pop_tw.tween_callback(func() -> void:
		var live_root := shield_root_ref.get_ref() as Node2D
		var live_crest := crest_ref.get_ref() as Sprite2D
		if not is_instance_valid(live_root) or not is_instance_valid(live_crest):
			return
		var b_tw := live_root.create_tween().set_loops()
		b_tw.tween_property(live_crest, "modulate:a", 0.90, 0.95).set_trans(Tween.TRANS_SINE)
		b_tw.parallel().tween_property(live_root, "scale", Vector2(1.03, 1.03), 0.95).set_trans(Tween.TRANS_SINE)
		b_tw.tween_property(live_crest, "modulate:a", 0.68, 0.95).set_trans(Tween.TRANS_SINE)
		b_tw.parallel().tween_property(live_root, "scale", Vector2(0.99, 0.99), 0.95).set_trans(Tween.TRANS_SINE)
	)


static func sync_stealth_mist_layer(over: Node2D, active: bool) -> void:
	var effective_active: bool = active and not is_low_vfx_enabled()
	var existing := over.get_node_or_null("StealthMistOverlay")
	if not effective_active:
		if is_instance_valid(existing):
			existing.queue_free()
		return
	if is_instance_valid(existing):
		return
	var shader := load_shader_safe(SHADER_STEALTH_MIST)
	if shader == null:
		return
	var mist := ColorRect.new()
	mist.name = "StealthMistOverlay"
	mist.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mist.size = CARD_LOCAL_SIZE + Vector2(46.0, 46.0)
	mist.position = -mist.size * 0.5
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("intensity", 0.0)
	mist.material = mat
	over.add_child(mist)
	var tw := mist.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(mist):
			mat.set_shader_parameter("intensity", v)
	, 0.0, 1.05, 0.48).set_ease(Tween.EASE_OUT)


# --- One-Shot Combat, Utility & Death VFX ---

static func play_spritesheet_burst_on_node(parent_node: Node2D, tex_path: String, cols: int, rows: int, black_as_alpha: bool, tint: Color, sz: Vector2, duration: float, dir_angle: float, reverse_playback: bool = false) -> void:
	if not is_visual_runtime() or not is_instance_valid(parent_node):
		return
	var shader := load_shader_safe(SHADER_SPRITESHEET_BURST)
	var tex := load_texture_safe(tex_path)
	if shader == null or tex == null:
		return
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = sz
	rect.position = -sz * 0.5
	rect.z_index = 25
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("sheet_texture", tex)
	mat.set_shader_parameter("cols", cols)
	mat.set_shader_parameter("rows", rows)
	mat.set_shader_parameter("reverse_playback", reverse_playback)
	mat.set_shader_parameter("black_as_alpha", black_as_alpha)
	mat.set_shader_parameter("tint_color", tint)
	mat.set_shader_parameter("direction_angle", dir_angle)
	mat.set_shader_parameter("progress", 0.0)
	rect.material = mat
	parent_node.add_child(rect)
	var tw := rect.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(rect):
			mat.set_shader_parameter("progress", v)
	, 0.0, 1.0, duration)
	tw.tween_callback(rect.queue_free)


static func play_artifact_equip_vfx(card: BaseCard) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		return
	# Single clean inverted golden gather (zero overlapping double flares!)
	play_sfx_preset(card, "util_equip_art")
	play_spritesheet_burst_on_node(card, TEX_EQUIP_GATHER, 4, 1, false, Color(1.0, 0.96, 0.78, 1.0), Vector2(310.0, 310.0), 0.42, 0.0, true)


static func has_battlecry_trigger(card_data: CardData) -> bool:
	if card_data == null:
		return false
	for effect_res in card_data.effects:
		if effect_res != null and (
			effect_res.trigger == GameConstants.EffectTrigger.ON_ENTER
			or effect_res.trigger == GameConstants.EffectTrigger.ON_FACE_UP_ENTRY
		):
			return true
	return false


static func has_deathrattle_trigger(card_data: CardData) -> bool:
	if card_data == null:
		return false
	for effect_res in card_data.effects:
		if effect_res != null and effect_res.trigger == GameConstants.EffectTrigger.ON_DEATH:
			return true
	return false


static func is_aoe_or_board_battlecry(card_data: CardData) -> bool:
	if card_data == null:
		return false
	var script_lower := card_data.card_script.to_lower()
	var desc_lower := card_data.description.to_lower()
	for keyword in [
		"all_enemies", "all_allies", "all_units", "all_enemy", "all_ally",
		"adjacent", "summon(", "both emperors", "all face-up", "all set",
		"all heroes", "all enemy", "all allied", "all units",
	]:
		if script_lower.contains(keyword) or desc_lower.contains(keyword):
			return true
	return false


static func get_faction_battlecry_variant(faction_enum: int) -> int:
	match faction_enum:
		GameConstants.Faction.VEDA:
			return 2
		GameConstants.Faction.LP:
			return 3
		_:
			return 1


static func get_faction_wave_colors(faction_enum: int) -> Array[Color]:
	match faction_enum:
		GameConstants.Faction.VEDA:
			return [Color(1.0, 0.94, 0.72, 1.0), Color(1.0, 0.56, 0.14, 1.0)]
		GameConstants.Faction.LP:
			return [Color(0.95, 0.72, 1.0, 1.0), Color(0.58, 0.18, 0.92, 1.0)]
		_:
			return [Color(0.84, 0.96, 1.0, 1.0), Color(0.24, 0.74, 1.0, 1.0)]


static func play_aoe_wave_burst(card: BaseCard, wave_size: Vector2, inner_color: Color, wave_color: Color, duration: float = 0.44) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		return
	var shader := load_shader_safe(SHADER_AOE_WAVE)
	if shader == null:
		return
	var wave_rect := ColorRect.new()
	wave_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wave_rect.size = wave_size
	wave_rect.position = -wave_size * 0.5
	wave_rect.z_index = 25
	var wave_material := ShaderMaterial.new()
	wave_material.shader = shader
	wave_material.set_shader_parameter("inner_color", inner_color)
	wave_material.set_shader_parameter("wave_color", wave_color)
	wave_material.set_shader_parameter("progress", 0.0)
	wave_rect.material = wave_material
	card.add_child(wave_rect)
	var wave_tween := wave_rect.create_tween()
	wave_tween.tween_method(func(progress_value: float) -> void:
		if is_instance_valid(wave_rect):
			wave_material.set_shader_parameter("progress", progress_value)
	, 0.0, 1.0, duration)
	wave_tween.tween_callback(wave_rect.queue_free)


static func play_ssr_entrance_vfx(card: BaseCard) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		return
	var colors := get_faction_wave_colors(card.faction_enum)
	play_aoe_wave_burst(card, Vector2(420.0, 420.0), Color(1.0, 0.97, 0.82, 1.0), colors[1], 0.52)
	if not card.has_meta("dying"):
		var rest_scale := card.scale
		card.modulate = Color(1.45, 1.38, 1.15, 1.0)
		var pulse_tween := card.create_tween()
		pulse_tween.set_parallel(true)
		pulse_tween.tween_property(card, "scale", rest_scale * 1.09, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		pulse_tween.tween_property(card, "modulate", Color.WHITE, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		pulse_tween.chain().tween_property(card, "scale", rest_scale, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Smart Battlecry cue: picks the faction-matched official ring, adds a crisp card pop/flash,
## layers an expanding AoE shockwave for board-wide/summon Battlecries, and boosts SSR entrances.
static func play_battlecry_for_card(card: BaseCard) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		return
	var variant_idx := get_faction_battlecry_variant(card.faction_enum)
	play_battlecry_vfx(card, variant_idx)
	var colors := get_faction_wave_colors(card.faction_enum)
	var is_ssr := card.card_data != null and card.card_data.rarity == GameConstants.Rarity.SSR
	if is_ssr:
		play_ssr_entrance_vfx(card)
	elif is_aoe_or_board_battlecry(card.card_data):
		play_aoe_wave_burst(card, Vector2(360.0, 360.0), colors[0], colors[1], 0.44)
	if not is_ssr and not card.has_meta("dying"):
		var rest_scale := card.scale
		card.modulate = Color(1.32, 1.32, 1.38, 1.0)
		var pop_tween := card.create_tween()
		pop_tween.set_parallel(true)
		pop_tween.tween_property(card, "scale", rest_scale * 1.06, 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		pop_tween.tween_property(card, "modulate", Color.WHITE, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		pop_tween.chain().tween_property(card, "scale", rest_scale, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Battlecry variations:
## 0=Wave Battlecry (original shader), 1=Official Blue Ring (2x3), 2=Official Amber Ring (2x3), 3=Official Purple Ring (2x3).
static func play_battlecry_vfx(card: BaseCard, variant_idx: int = 0) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		return
	play_sfx_preset(card, "util_battlecry")
	match variant_idx:
		1:
			play_spritesheet_burst_on_node(card, TEX_BATTLECRY_BLUE, 2, 3, false, Color.WHITE, Vector2(330.0, 330.0), 0.46, 0.0)
			return
		2:
			play_spritesheet_burst_on_node(card, TEX_BATTLECRY_AMBER, 2, 3, false, Color.WHITE, Vector2(330.0, 330.0), 0.46, 0.0)
			return
		3:
			play_spritesheet_burst_on_node(card, TEX_BATTLECRY_PURPLE, 2, 3, false, Color.WHITE, Vector2(330.0, 330.0), 0.46, 0.0)
			return
	var shader := load_shader_safe(SHADER_BATTLECRY)
	if shader == null:
		return
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = Vector2(310.0, 310.0)
	rect.position = -rect.size * 0.5
	rect.z_index = 26
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("wave_color", Color(0.32, 0.86, 1.0, 1.0))
	mat.set_shader_parameter("core_color", Color(0.88, 0.98, 1.0, 1.0))
	mat.set_shader_parameter("progress", 0.0)
	rect.material = mat
	card.add_child(rect)
	var tw := rect.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(rect):
			mat.set_shader_parameter("progress", v)
	, 0.0, 1.0, 0.54)
	tw.tween_callback(rect.queue_free)


## Spawns the Deathrattle purple ring on a parent container at world_pos (AFTER card destruction,
## so it NEVER gets caught by a dying card's use_parent_material!).
static func play_deathrattle_vfx_at(parent_node: Node, world_pos: Vector2) -> void:
	if not is_visual_runtime() or not is_instance_valid(parent_node):
		return
	play_sfx_preset(parent_node, "util_deathrattle")
	var shader := load_shader_safe(SHADER_AOE_WAVE)
	if shader == null:
		return
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = Vector2(280.0, 280.0)
	rect.z_index = 26
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("inner_color", Color(0.95, 0.45, 1.0, 1.0))
	mat.set_shader_parameter("wave_color", Color(0.55, 0.12, 0.85, 1.0))
	mat.set_shader_parameter("progress", 0.0)
	rect.material = mat
	parent_node.add_child(rect)
	rect.global_position = world_pos - rect.size * 0.5
	var tw := rect.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(rect):
			mat.set_shader_parameter("progress", v)
	, 0.0, 1.0, 0.52)
	tw.tween_callback(rect.queue_free)


static func play_deathrattle_vfx(card: BaseCard) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		return
	var host: Node = card.get_parent() if is_instance_valid(card.get_parent()) else card
	play_deathrattle_vfx_at(host, card.global_position)


## Plays the official palette-matched Ping Damage burst (5 official atlases):
## 0=Red, 1=Purple, 2=Orange, 3=Gold, 4=Dark Purple (4x1). Auto-selects by faction when palette_idx == -1.
static func play_ping_damage_vfx(target_card: BaseCard, palette_idx: int = -1) -> void:
	if not is_visual_runtime() or not is_instance_valid(target_card):
		return
	var chosen := palette_idx
	if chosen < 0:
		match target_card.faction_enum:
			GameConstants.Faction.LP:
				chosen = 4
			GameConstants.Faction.VEDA:
				chosen = 3
			_:
				chosen = 0
	var sfx_ids := ["util_ping_red", "util_ping_purple", "util_ping_orange", "util_ping_gold", "util_ping_dark_purple"]
	play_sfx_preset(target_card, sfx_ids[clampi(chosen, 0, sfx_ids.size() - 1)])
	match chosen:
		0:
			play_spritesheet_burst_on_node(target_card, TEX_PING_RED, 2, 2, false, Color.WHITE, Vector2(280.0, 280.0), 0.34, 0.0)
		1:
			play_spritesheet_burst_on_node(target_card, TEX_PING_PURPLE, 2, 2, false, Color.WHITE, Vector2(280.0, 280.0), 0.34, 0.0)
		2:
			play_spritesheet_burst_on_node(target_card, TEX_PING_ORANGE, 2, 2, false, Color.WHITE, Vector2(280.0, 280.0), 0.34, 0.0)
		3:
			play_spritesheet_burst_on_node(target_card, TEX_PING_GOLD, 2, 2, false, Color.WHITE, Vector2(280.0, 280.0), 0.34, 0.0)
		_:
			play_spritesheet_burst_on_node(target_card, TEX_PING_DARK_PURPLE, 4, 1, false, Color.WHITE, Vector2(290.0, 290.0), 0.36, 0.0)


## Official Curse Application Flow (50% larger hex, swirling dark aura, 5 solid black pentagon orbs sequentially -> converge -> dark burst -> longer glowing lighter hex -> fade):
static func play_curse_application_vfx(card: BaseCard, on_complete: Callable = Callable()) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		if on_complete.is_valid():
			on_complete.call()
		return
	var hex_tex := load_texture_safe(TEX_CURSE_HEX_SEAL)
	var burst_tex := load_texture_safe(TEX_CURSE_DARK_BURST)
	var orb_shader := load_shader_safe(SHADER_CURSE_BLACK_ORB)
	var aura_shader := load_shader_safe(SHADER_CURSE_DARK_AURA)
	if hex_tex == null or burst_tex == null:
		if on_complete.is_valid():
			on_complete.call()
		return

	play_sfx_preset(card, "curse_apply_base")

	var root := Node2D.new()
	root.name = "CurseApplicationFlow"
	root.z_index = 28
	card.add_child(root)

	# 0. Swirling dark-violet occult aura pulsing behind the hex (matches recording!)
	var aura_rect: ColorRect = null
	var aura_mat: ShaderMaterial = null
	if aura_shader != null:
		aura_rect = ColorRect.new()
		aura_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		aura_rect.size = Vector2(390.0, 390.0)
		aura_rect.position = -aura_rect.size * 0.5
		aura_mat = ShaderMaterial.new()
		aura_mat.shader = aura_shader
		aura_mat.set_shader_parameter("intensity", 0.0)
		aura_rect.material = aura_mat
		root.add_child(aura_rect)

	# 1. 50% LARGER dark spinning hexagram seal (appears FIRST!)
	var dark_hex := Sprite2D.new()
	dark_hex.texture = hex_tex
	var hex_fit := 360.0 / float(maxi(1, hex_tex.get_width()))
	dark_hex.scale = Vector2(hex_fit * 0.72, hex_fit * 0.72)
	dark_hex.modulate = Color(0.46, 0.16, 0.68, 0.0)
	root.add_child(dark_hex)

	# 2. Five SOLID (not hollow!) black orbs at each vertex of a pentagon around the hex
	var orb_count := 5
	var orb_radius := 162.0
	var orbs: Array[ColorRect] = []
	var orb_mats: Array[ShaderMaterial] = []
	var orb_positions: Array[Vector2] = []
	for i in range(orb_count):
		var ang := -PI * 0.5 + (float(i) / float(orb_count)) * TAU
		var pos := Vector2(cos(ang), sin(ang)) * orb_radius
		orb_positions.append(pos)
		var orb := ColorRect.new()
		orb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		orb.size = Vector2(54.0, 54.0)
		orb.position = pos - orb.size * 0.5
		var omat := ShaderMaterial.new()
		if orb_shader != null:
			omat.shader = orb_shader
			omat.set_shader_parameter("alpha_mult", 0.0)
			orb.material = omat
		else:
			orb.color = Color(0.03, 0.01, 0.05, 0.0)
		root.add_child(orb)
		orbs.append(orb)
		orb_mats.append(omat)

	# 3. Black spiky dark explosion
	var dark_burst := Sprite2D.new()
	dark_burst.texture = burst_tex
	var burst_fit := 340.0 / float(maxi(1, burst_tex.get_width()))
	dark_burst.scale = Vector2(burst_fit * 0.15, burst_fit * 0.15)
	dark_burst.modulate = Color(0.58, 0.28, 0.88, 0.0)
	root.add_child(dark_burst)

	# 4. Lighter glowing additive hex (appears AFTER explosion and lasts longer!)
	var light_hex := Sprite2D.new()
	light_hex.texture = hex_tex
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	light_hex.material = add_mat
	light_hex.scale = Vector2(hex_fit * 0.94, hex_fit * 0.94)
	light_hex.modulate = Color(1.0, 0.88, 1.0, 0.0)
	root.add_child(light_hex)

	var tw := root.create_tween()
	# Phase A (0.00 -> 0.95s): Hex + dark purple aura appear FIRST, then 5 solid black pentagon orbs spawn SEQUENTIALLY!
	tw.tween_method(func(v: float) -> void:
		if not is_instance_valid(root):
			return
		if aura_mat != null:
			aura_mat.set_shader_parameter("intensity", clampf(v * 2.8, 0.0, 1.05))
		dark_hex.modulate.a = clampf(v * 4.0, 0.0, 0.94)
		dark_hex.scale = Vector2.ONE * (hex_fit * lerpf(0.76, 0.96, clampf(v * 2.6, 0.0, 1.0)))
		dark_hex.rotation = v * 1.6
		for i in range(orb_count):
			var appear_start := 0.16 + float(i) * 0.15
			var local_a := clampf((v - appear_start) / 0.14, 0.0, 1.0)
			orb_mats[i].set_shader_parameter("alpha_mult", local_a)
	, 0.0, 1.0, 0.95)
	# Phase B (0.95 -> 1.35s): All 5 black orbs SIMULTANEOUSLY dive inward and converge at center!
	tw.tween_method(func(v: float) -> void:
		if not is_instance_valid(root):
			return
		dark_hex.rotation = 1.6 + v * 1.2
		var ease_in := pow(v, 1.8)
		for i in range(orb_count):
			var cur_pos := orb_positions[i].lerp(Vector2.ZERO, ease_in)
			orbs[i].position = cur_pos - orbs[i].size * 0.5
			orb_mats[i].set_shader_parameter("alpha_mult", 1.0 - smoothstep(0.84, 1.0, v))
	, 0.0, 1.0, 0.40)
	# Phase C (0.68 -> 0.98s): Dark spiky explosion detonates at convergence!
	tw.tween_method(func(v: float) -> void:
		if not is_instance_valid(root):
			return
		dark_hex.modulate.a = (1.0 - v) * 0.90
		dark_hex.rotation = 2.5 + v * 0.7
		dark_burst.scale = Vector2.ONE * (burst_fit * lerpf(0.24, 1.18, pow(v, 0.58)))
		dark_burst.rotation = v * 1.0
		dark_burst.modulate.a = smoothstep(0.0, 0.14, v) * (1.0 - smoothstep(0.55, 1.0, v))
	, 0.0, 1.0, 0.30)
	# Phase D (0.98 -> 1.56s): Lighter glowing hex appears AFTER explosion & lasts longer before fading away cleanly!
	tw.tween_method(func(v: float) -> void:
		if not is_instance_valid(root):
			return
		light_hex.scale = Vector2.ONE * (hex_fit * lerpf(0.95, 1.12, v))
		light_hex.rotation = -v * 1.1
		light_hex.modulate.a = smoothstep(0.0, 0.16, v) * (1.0 - smoothstep(0.52, 1.0, v)) * 0.96
		if aura_mat != null:
			aura_mat.set_shader_parameter("intensity", (1.0 - smoothstep(0.30, 1.0, v)) * 1.05)
	, 0.0, 1.0, 0.58)
	var root_ref: WeakRef = weakref(root)
	tw.tween_callback(func() -> void:
		var live_root := root_ref.get_ref() as Node
		if is_instance_valid(live_root):
			live_root.queue_free()
		if on_complete.is_valid():
			on_complete.call()
	)


## Dynamic Ranged Crossbow + Bolt Projectile (for units with attack range >= 2).
## Aims crossbow_blue (ally) / crossbow_pink (enemy) toward target angle, draws back, and fires crossbow_bolt dynamically!
static func play_ranged_crossbow_vfx(host_node: Node, attacker: BaseCard, defender: BaseCard, on_impact: Callable = Callable()) -> void:
	if not is_visual_runtime() or not is_instance_valid(host_node) or not is_instance_valid(attacker) or not is_instance_valid(defender):
		if on_impact.is_valid():
			on_impact.call()
		return
	var bow_path := TEX_CROSSBOW_BLUE if attacker.is_player_card else TEX_CROSSBOW_PINK
	var bow_tex := load_texture_safe(bow_path)
	var bolt_tex := load_texture_safe(TEX_CROSSBOW_BOLT)
	if bow_tex == null or bolt_tex == null:
		if on_impact.is_valid():
			on_impact.call()
		return

	var parent_layer: Node = attacker.get_parent() if is_instance_valid(attacker.get_parent()) else host_node
	var start_pos: Vector2 = attacker.card_is_in_slot.global_position if is_instance_valid(attacker.card_is_in_slot) else attacker.global_position
	var end_pos: Vector2 = defender.card_is_in_slot.global_position if is_instance_valid(defender.card_is_in_slot) else defender.global_position
	var delta := end_pos - start_pos
	var dist := maxf(delta.length(), 1.0)
	var attack_dir := delta / dist
	var angle := attack_dir.angle()

	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	# 1. Animated aiming crossbow (native limbs point UP -Y, so rotation = angle + PI/2)
	play_sfx_preset(attacker, "hit_crossbow_ally" if attacker.is_player_card else "hit_crossbow_enemy")
	var bow := Sprite2D.new()
	bow.texture = bow_tex
	bow.material = add_mat
	bow.rotation = angle + PI * 0.5
	bow.scale = Vector2(0.25, 0.25)
	bow.modulate.a = 0.0
	bow.z_index = 42
	parent_layer.add_child(bow)
	bow.global_position = start_pos + attack_dir * 16.0

	var bow_tw := bow.create_tween()
	bow_tw.tween_property(bow, "modulate:a", 1.0, 0.10)
	bow_tw.parallel().tween_property(bow, "scale", Vector2(1.38, 1.38), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Draw back tension!
	bow_tw.tween_property(bow, "global_position", start_pos - attack_dir * 14.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	bow_tw.parallel().tween_property(bow, "scale", Vector2(1.50, 1.12), 0.14).set_trans(Tween.TRANS_CUBIC)
	await bow_tw.finished
	if not is_instance_valid(bow):
		if on_impact.is_valid():
			on_impact.call()
		return

	# Snap bow forward on release and fade out cleanly
	var release_tw := bow.create_tween()
	release_tw.tween_property(bow, "global_position", start_pos + attack_dir * 28.0, 0.07).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	release_tw.parallel().tween_property(bow, "scale", Vector2(1.15, 1.44), 0.07)
	release_tw.tween_property(bow, "modulate:a", 0.0, 0.24)
	release_tw.tween_callback(bow.queue_free)

	# 2. Streaking energy bolt (native arrowhead points LEFT -X, so rotation = angle + PI)
	var bolt := Sprite2D.new()
	bolt.texture = bolt_tex
	bolt.material = add_mat
	bolt.rotation = angle + PI
	bolt.scale = Vector2(1.05, 0.68)
	bolt.modulate = Color(0.75, 0.96, 1.0, 1.0) if attacker.is_player_card else Color(1.0, 0.62, 0.92, 1.0)
	bolt.z_index = 44
	parent_layer.add_child(bolt)
	bolt.global_position = start_pos + attack_dir * 26.0

	var flight_time := clampf(dist / 1050.0, 0.18, 0.30)
	var bolt_tw := bolt.create_tween()
	bolt_tw.tween_property(bolt, "global_position", end_pos - attack_dir * 10.0, flight_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	bolt_tw.parallel().tween_property(bolt, "scale", Vector2(1.28, 0.56), flight_time)
	await bolt_tw.finished
	if is_instance_valid(bolt):
		bolt.queue_free()

	# 3. Impact flash + directional pierce slash + defender shake + HP callback!
	if is_instance_valid(defender):
		play_directional_hit_vfx(defender, attack_dir, 3) # Crisp directional pierce flash along bolt vector
		play_spritesheet_burst_on_node(defender, TEX_BURST_IMPACT, 2, 2, true, Color(0.78, 0.96, 1.0, 1.0) if attacker.is_player_card else Color(1.0, 0.70, 0.92, 1.0), Vector2(270.0, 270.0), 0.26, angle)
	if on_impact.is_valid():
		on_impact.call()


## Rising glowing + crosses + bold +N popup for Heals (green) and Max-HP Boosts like Ereshkigal (cyan-blue).
static func play_heal_vfx(card: BaseCard, amount: int, is_max_hp_boost: bool = false) -> void:
	if not is_visual_runtime() or not is_instance_valid(card) or amount <= 0:
		return
	play_sfx_preset(card, "util_heal_cyan" if is_max_hp_boost else "util_heal_green")
	var accent := Color(0.45, 0.95, 1.0, 1.0) if is_max_hp_boost else Color(0.32, 1.0, 0.66, 1.0)
	var glow_col := Color(0.55, 0.98, 1.0, 0.42) if is_max_hp_boost else Color(0.34, 1.0, 0.58, 0.38)
	var ca_font := load_font_safe(FONT_CA_REGULAR)

	# 1. Soft radiant card glow flash
	var wash := ColorRect.new()
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wash.color = glow_col
	wash.size = CARD_LOCAL_SIZE + Vector2(18.0, 18.0)
	wash.position = -wash.size * 0.5
	wash.z_index = 22
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	wash.material = add_mat
	card.add_child(wash)
	var wtw := wash.create_tween()
	wtw.tween_property(wash, "modulate:a", 0.0, 0.62).set_ease(Tween.EASE_OUT)
	wtw.tween_callback(wash.queue_free)

	# 2. Three staggered rising luminous "+" crosses (matching official Ereshkigal/Heal screenshot!)
	var cross_offsets: Array[Vector2] = [Vector2(-74.0, 14.0), Vector2(6.0, -96.0), Vector2(78.0, -34.0)]
	var cross_sizes: Array[float] = [36.0, 46.0, 38.0]
	for i in range(cross_offsets.size()):
		var cross := Node2D.new()
		cross.position = cross_offsets[i]
		cross.z_index = 26
		cross.modulate.a = 0.0
		var half_arm: float = cross_sizes[i]
		var half_thick: float = half_arm * 0.26
		# Soft cross-shaped additive glow halo (matches the + silhouette with zero square box!)
		var ghbar := ColorRect.new()
		ghbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ghbar.color = Color(accent.r, accent.g, accent.b, 0.48)
		ghbar.size = Vector2((half_arm + 8.0) * 2.0, (half_thick + 7.0) * 2.0)
		ghbar.position = Vector2(-(half_arm + 8.0), -(half_thick + 7.0))
		ghbar.material = add_mat
		var gvbar := ColorRect.new()
		gvbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gvbar.color = Color(accent.r, accent.g, accent.b, 0.48)
		gvbar.size = Vector2((half_thick + 7.0) * 2.0, (half_arm + 8.0) * 2.0)
		gvbar.position = Vector2(-(half_thick + 7.0), -(half_arm + 8.0))
		gvbar.material = add_mat
		var hbar := ColorRect.new()
		hbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbar.color = Color(0.96, 1.0, 1.0, 1.0)
		hbar.size = Vector2(half_arm * 2.0, half_thick * 2.0)
		hbar.position = Vector2(-half_arm, -half_thick)
		var vbar := ColorRect.new()
		vbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbar.color = Color(0.96, 1.0, 1.0, 1.0)
		vbar.size = Vector2(half_thick * 2.0, half_arm * 2.0)
		vbar.position = Vector2(-half_thick, -half_arm)
		cross.add_child(ghbar)
		cross.add_child(gvbar)
		cross.add_child(hbar)
		cross.add_child(vbar)
		card.add_child(cross)

		var ctw := cross.create_tween()
		var delay: float = float(i) * 0.07
		ctw.tween_interval(delay)
		ctw.tween_property(cross, "modulate:a", 1.0, 0.14)
		ctw.parallel().tween_property(cross, "position:y", cross.position.y - 68.0, 0.68).set_ease(Tween.EASE_OUT)
		ctw.parallel().tween_property(cross, "modulate:a", 0.0, 0.28).set_delay(0.40)
		ctw.tween_callback(cross.queue_free)

	# 3. Bold "+N" popup over bottom-right HP badge
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = "+%d" % amount
	if ca_font != null:
		lbl.add_theme_font_override("font", ca_font)
	lbl.add_theme_font_size_override("font_size", 62)
	lbl.add_theme_color_override("font_color", accent)
	lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.12, 0.14, 0.96))
	lbl.add_theme_constant_override("outline_size", 10)
	lbl.position = Vector2(10.0, 48.0)
	lbl.scale = Vector2(1.38, 1.38)
	lbl.z_index = 28
	card.add_child(lbl)

	var ltw := lbl.create_tween()
	ltw.set_parallel(true)
	ltw.tween_property(lbl, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ltw.tween_property(lbl, "position:y", lbl.position.y - 34.0, 0.78).set_ease(Tween.EASE_OUT)
	ltw.tween_property(lbl, "modulate:a", 0.0, 0.30).set_delay(0.48)
	ltw.chain().tween_callback(lbl.queue_free)


## Bold golden "+N" overlay popping directly over the ATK sword when attack is boosted.
static func play_atk_buff_vfx(card: BaseCard, increase_amount: int) -> void:
	if not is_visual_runtime() or not is_instance_valid(card) or increase_amount <= 0:
		return
	var ca_font := load_font_safe(FONT_CA_REGULAR)
	var buff_label := Label.new()
	buff_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buff_label.text = "+%d" % increase_amount
	if ca_font != null:
		buff_label.add_theme_font_override("font", ca_font)
	buff_label.add_theme_font_size_override("font_size", 68)
	buff_label.add_theme_color_override("font_color", Color("#ffd24a"))
	buff_label.add_theme_color_override("font_outline_color", Color(0.14, 0.06, 0.0, 0.96))
	buff_label.add_theme_constant_override("outline_size", 11)
	buff_label.position = Vector2(-128.0, 42.0)
	buff_label.scale = Vector2(1.42, 1.42)
	buff_label.z_index = 28
	card.add_child(buff_label)

	var label_tween := buff_label.create_tween()
	label_tween.set_parallel(true)
	label_tween.tween_property(buff_label, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	label_tween.tween_property(buff_label, "position:y", buff_label.position.y - 34.0, 0.78).set_ease(Tween.EASE_OUT)
	label_tween.tween_property(buff_label, "modulate:a", 0.0, 0.30).set_delay(0.48)
	label_tween.chain().tween_callback(buff_label.queue_free)

	if not card.has_meta("dying"):
		card.modulate = Color(1.38, 1.24, 0.92, 1.0)
		var glow_tween := card.create_tween()
		glow_tween.tween_property(card, "modulate", Color.WHITE, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Bold coral-red "-N" overlay popping directly over the ATK sword when attack is reduced.
static func play_atk_debuff_vfx(card: BaseCard, decrease_amount: int) -> void:
	if not is_visual_runtime() or not is_instance_valid(card) or decrease_amount <= 0:
		return
	play_sfx_preset(card, "util_atk_debuff")
	var ca_font := load_font_safe(FONT_CA_REGULAR)
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = "-%d" % decrease_amount
	if ca_font != null:
		lbl.add_theme_font_override("font", ca_font)
	lbl.add_theme_font_size_override("font_size", 68)
	lbl.add_theme_color_override("font_color", Color("#ff4c5b"))
	lbl.add_theme_color_override("font_outline_color", Color(0.10, 0.02, 0.04, 0.96))
	lbl.add_theme_constant_override("outline_size", 11)
	lbl.position = Vector2(-128.0, 42.0)
	lbl.scale = Vector2(1.42, 1.42)
	lbl.z_index = 28
	card.add_child(lbl)

	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "position:y", lbl.position.y - 26.0, 0.76).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.30).set_delay(0.46)
	tw.chain().tween_callback(lbl.queue_free)


static func play_artifact_break_vfx(card: BaseCard) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		return
	play_sfx_preset(card, "util_break_art")
	var shader := load_shader_safe(SHADER_ARTIFACT_BREAK)
	if shader == null:
		return
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = Vector2(300.0, 300.0)
	rect.position = -rect.size * 0.5
	rect.z_index = 26
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("progress", 0.0)
	rect.material = mat
	card.add_child(rect)
	var tw := rect.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(rect):
			mat.set_shader_parameter("progress", v)
	, 0.0, 1.0, 0.46)
	tw.tween_callback(rect.queue_free)


static func play_emperor_flare_vfx(parent_node: Node2D, world_pos: Vector2, is_lp: bool) -> void:
	if not is_visual_runtime() or not is_instance_valid(parent_node):
		return
	if runtime_audio_enabled:
		var audio_mgr := parent_node.get_node_or_null("/root/AudioManager")
		if audio_mgr != null and audio_mgr.has_method("play_sfx"):
			audio_mgr.play_sfx("emperor_skill")
		else:
			play_sfx_preset(parent_node, "util_flare_lp" if is_lp else "util_flare_veda")
	var shader := load_shader_safe(SHADER_EMPEROR_FLARE)
	if shader == null:
		return
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = Vector2(220.0, 220.0)
	rect.global_position = world_pos - rect.size * 0.5
	rect.z_index = 45
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("reverse_implode", false)
	mat.set_shader_parameter("progress", 0.0)
	if is_lp:
		mat.set_shader_parameter("core_color", Color(1.0, 0.97, 1.0, 1.0))
		mat.set_shader_parameter("flare_color", Color(0.95, 0.34, 1.0, 1.0))
		mat.set_shader_parameter("outer_color", Color(0.50, 0.10, 0.86, 1.0))
	else:
		mat.set_shader_parameter("core_color", Color(1.0, 0.99, 0.90, 1.0))
		mat.set_shader_parameter("flare_color", Color(1.0, 0.80, 0.22, 1.0))
		mat.set_shader_parameter("outer_color", Color(0.95, 0.44, 0.06, 1.0))
	rect.material = mat
	parent_node.add_child(rect)
	var tw := rect.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(rect):
			mat.set_shader_parameter("progress", v)
	, 0.0, 1.0, 0.54).set_ease(Tween.EASE_OUT)
	tw.tween_callback(rect.queue_free)


static func play_directional_hit_vfx(defender: BaseCard, attack_dir: Vector2, style_idx: int = -1) -> void:
	if not is_visual_runtime() or not is_instance_valid(defender):
		return
	var dir := attack_dir.normalized() if attack_dir.length() > 0.01 else Vector2.RIGHT
	const DEFAULT_MELEE_HIT_STYLES: Array[int] = [0, 1, 4] # Slash, Heavy Slam (Generic), Claw
	var chosen: int = style_idx if style_idx >= 0 else DEFAULT_MELEE_HIT_STYLES[absi(defender.name.hash() + Time.get_ticks_msec()) % DEFAULT_MELEE_HIT_STYLES.size()]
	var hit_sfx := ["hit_slash", "hit_slam", "hit_zap", "hit_pierce", "hit_claw"]
	play_sfx_preset(defender, hit_sfx[clampi(chosen, 0, hit_sfx.size() - 1)])
	var shader_path := SHADER_HIT_SLASH
	var params: Dictionary = {}
	var sz := Vector2(400.0, 400.0)
	var dur := 0.50

	match chosen:
		0: # Slash Arc + Injury
			params = {"style_mode": 0, "direction_angle": dir.angle(), "core_color": Color(1, 1, 1, 1), "edge_color": Color(0.42, 0.90, 1.0, 1), "injury_color": Color(0.92, 0.14, 0.18, 1)}
			dur = 0.52
		1: # Heavy Slam Edge Cracks
			shader_path = SHADER_HIT_CRACK
			params = {"impact_origin": -dir * 0.49, "core_color": Color(1, 0.96, 0.85, 1), "crack_color": Color(1.0, 0.62, 0.22, 1)}
			sz = CARD_LOCAL_SIZE * 1.06
			dur = 0.58
		2: # Bouncing Directional Lightning Zap
			shader_path = SHADER_HIT_ZAP
			params = {"impact_dir": dir, "bolt_color": Color(0.35, 0.88, 1.0, 1), "core_color": Color(1, 1, 1, 1), "arc_seed": 7.0}
			sz = CARD_LOCAL_SIZE * 1.02
			dur = 0.52
		3: # Pierce Thrust
			params = {"style_mode": 1, "direction_angle": dir.angle(), "core_color": Color(1, 1, 0.96, 1), "edge_color": Color(1.0, 0.82, 0.30, 1)}
			dur = 0.34
		_: # Dark Claw + Bleeding Injury
			params = {"style_mode": 2, "direction_angle": dir.angle(), "core_color": Color(1.0, 0.72, 0.86, 1), "edge_color": Color(0.76, 0.14, 0.58, 1), "injury_color": Color(0.88, 0.10, 0.18, 1)}
			dur = 0.58

	var shader := load_shader_safe(shader_path)
	if shader == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = shader
	for k in params.keys():
		mat.set_shader_parameter(k, params[k])
	mat.set_shader_parameter("progress", 0.0)
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = sz
	rect.position = -sz * 0.5
	rect.z_index = 26
	rect.material = mat
	defender.add_child(rect)
	var tw := rect.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(rect):
			mat.set_shader_parameter("progress", v)
	, 0.0, 1.0, dur).set_ease(Tween.EASE_OUT)
	tw.tween_callback(rect.queue_free)


static func play_move2_dash_vfx(card: BaseCard, move_dir: Vector2) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		return
	play_sfx_preset(card, "util_move2_dash")
	var shader := load_shader_safe(SHADER_MOVE_DASH)
	if shader == null:
		return
	var dir := move_dir.normalized() if move_dir.length() > 0.01 else Vector2.RIGHT
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = Vector2(360.0, 240.0)
	rect.position = -rect.size * 0.5
	rect.z_index = 22
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("direction_angle", dir.angle())
	mat.set_shader_parameter("progress", 0.0)
	rect.material = mat
	card.add_child(rect)
	var tw := rect.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(rect):
			mat.set_shader_parameter("progress", v)
	, 0.0, 1.0, 0.28)
	tw.tween_callback(rect.queue_free)


static func apply_parent_material_recursive(node: Node, enabled: bool) -> void:
	for child in node.get_children():
		if child is CanvasItem and child.name != "BoardDropShadow":
			(child as CanvasItem).use_parent_material = enabled
		apply_parent_material_recursive(child, enabled)


## Plays one of the 5 finalized Death VFX styles cleanly (VFX only, audio deferred until crops saved).
static func create_default_burn_noise() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 42
	noise.frequency = 0.055
	noise.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.noise = noise
	return tex


static func play_death_vfx(card: BaseCard, style_idx: int = -1, hit_origin: Vector2 = Vector2.ZERO) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		return
	clear_all_card_vfx(card)
	# All units use the generic death style (0 = Supernova) by default unless a specific style_idx is requested
	var chosen := style_idx if style_idx >= 0 else 0
	var death_sfx := ["death_supernova", "death_burning", "death_void", "death_fry", "death_crack"]
	play_sfx_preset(card, death_sfx[clampi(chosen, 0, death_sfx.size() - 1)])
	var shadow := card.get_node_or_null("BoardDropShadow") as CanvasItem
	if is_instance_valid(shadow):
		shadow.visible = false
	var rest_pos := card.position
	var rest_scale := card.scale

	match chosen:
		0: # 1C Supernova (charge jitter + white flash + cyan spark burst overlay!)
			var spark_shader := load_shader_safe(SHADER_DEATH_SPARK)
			var tw := card.create_tween()
			# Tight charge-up tremor before supernova pop
			for i in range(6):
				var side := 5.0 if (i % 2 == 0) else -5.0
				tw.tween_property(card, "position", rest_pos + Vector2(side, -2.0), 0.04)
				tw.parallel().tween_property(card, "modulate", Color(1.5, 1.9, 2.2, 1.0) if (i % 2 == 0) else Color(0.85, 1.25, 1.5, 1.0), 0.04)
			tw.tween_property(card, "position", rest_pos, 0.03)
			tw.parallel().tween_property(card, "scale", rest_scale * 1.10, 0.06).set_ease(Tween.EASE_OUT)
			var card_ref: WeakRef = weakref(card)
			tw.tween_callback(func() -> void:
				var live_card := card_ref.get_ref() as BaseCard
				if not is_instance_valid(live_card):
					return
				# Spawn crisp cyan supernova spark burst OVER card center (never replace card material!)
				if spark_shader != null and is_instance_valid(live_card.get_parent()):
					var srect := ColorRect.new()
					srect.mouse_filter = Control.MOUSE_FILTER_IGNORE
					srect.size = Vector2(380.0, 380.0)
					srect.z_index = live_card.z_index + 10
					var smat := ShaderMaterial.new()
					smat.shader = spark_shader
					smat.set_shader_parameter("core_color", Color(1.0, 1.0, 1.0, 1.0))
					smat.set_shader_parameter("spark_color", Color(0.32, 0.88, 1.0, 1.0))
					smat.set_shader_parameter("ray_count", 14.0)
					smat.set_shader_parameter("progress", 0.0)
					srect.material = smat
					live_card.get_parent().add_child(srect)
					srect.global_position = live_card.global_position - srect.size * 0.5
					var stw := srect.create_tween()
					stw.tween_method(func(v: float) -> void:
						smat.set_shader_parameter("progress", v)
					, 0.0, 1.0, 0.62)
					stw.tween_callback(srect.queue_free)
			)
			tw.tween_property(card, "scale", rest_scale * 0.06, 0.16).set_ease(Tween.EASE_IN)
			tw.parallel().tween_property(card, "modulate:a", 0.0, 0.16).set_ease(Tween.EASE_IN)
			tw.tween_interval(0.45)
			await tw.finished
		1: # 2B Burning Death (ignite gently first, then translucent flames + noise-driven ember dissolve!)
			var ember_shader := load_shader_safe(SHADER_DEATH_EMBER)
			var flame_shader := load_shader_safe(SHADER_DEATH_FLAMES)
			if ember_shader == null:
				return
			var mat := ShaderMaterial.new()
			mat.shader = ember_shader
			mat.set_shader_parameter("noise_texture", create_default_burn_noise())
			mat.set_shader_parameter("burn_size", 0.10)
			mat.set_shader_parameter("burn_color", Color(1.0, 0.40, 0.08, 1.0))
			mat.set_shader_parameter("inner_edge_color", Color(1.4, 1.15, 0.42, 1.0))
			mat.set_shader_parameter("progress", 0.0)
			card.material = mat
			apply_parent_material_recursive(card, true)
			var card_h_world := CARD_LOCAL_SIZE.y * rest_scale.y
			var card_w_world := CARD_LOCAL_SIZE.x * rest_scale.x
			if flame_shader != null and is_instance_valid(card.get_parent()):
				var frect := ColorRect.new()
				frect.mouse_filter = Control.MOUSE_FILTER_IGNORE
				frect.size = Vector2(card_w_world * 1.48, card_h_world * 1.38)
				frect.z_index = card.z_index + 8
				var fmat := ShaderMaterial.new()
				fmat.shader = flame_shader
				fmat.set_shader_parameter("progress", 0.0)
				frect.material = fmat
				card.get_parent().add_child(frect)
				# Cup naturally around both sides and slightly under BOTH bottom corners of the card!
				frect.global_position = Vector2(
					card.global_position.x - frect.size.x * 0.5,
					card.global_position.y + card_h_world * 0.5 - frect.size.y + 26.0
				)
				var ftw := frect.create_tween()
				ftw.tween_method(func(v: float) -> void:
					if is_instance_valid(frect):
						fmat.set_shader_parameter("progress", v)
				, 0.0, 1.0, 1.08)
				ftw.tween_callback(frect.queue_free)
			var tw := card.create_tween()
			# Ignite first (0.0 -> 0.24), THEN burn the card away!
			tw.tween_interval(0.22)
			tw.tween_method(func(v: float) -> void:
				if is_instance_valid(card):
					mat.set_shader_parameter("progress", v)
			, 0.0, 1.0, 0.84)
			await tw.finished
		2: # 3C Void Spiral (compact vortex behind card pulling it in a slow inward spiral as it closes!)
			var void_shader := load_shader_safe(SHADER_DEATH_VOID)
			var vortex_center := card.global_position
			if void_shader != null and is_instance_valid(card.get_parent()):
				var vrect := ColorRect.new()
				vrect.mouse_filter = Control.MOUSE_FILTER_IGNORE
				vrect.size = Vector2(246.0, 246.0)
				vrect.z_index = card.z_index
				var vmat := ShaderMaterial.new()
				vmat.shader = void_shader
				vmat.set_shader_parameter("progress", 0.0)
				vrect.material = vmat
				card.get_parent().add_child(vrect)
				card.get_parent().move_child(vrect, 0)
				vrect.global_position = vortex_center - vrect.size * 0.5
				var vtw := vrect.create_tween()
				vtw.tween_method(func(v: float) -> void:
					if is_instance_valid(vrect):
						vmat.set_shader_parameter("progress", v)
				, 0.0, 1.0, 1.32)
				vtw.tween_callback(vrect.queue_free)
			var tw := card.create_tween()
			tw.tween_method(func(v: float) -> void:
				if not is_instance_valid(card):
					return
				# Spiral inward around the closing vortex center as scale shrinks!
				var pull_t := pow(v, 1.35)
				var orbit_radius := sin(v * PI) * 44.0 * (1.0 - pull_t * 0.65)
				var orbit_angle := v * TAU * 1.45
				card.global_position = vortex_center + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius
				card.rotation = v * TAU * 1.65
				var s := maxf(0.02, 1.0 - pull_t)
				card.scale = rest_scale * s
				card.modulate.a = 1.0 - smoothstep(0.55, 1.0, v)
			, 0.0, 1.0, 1.24)
			await tw.finished
		3: # 4C Short-Circuit Fry -> Ash Pile (char FIRST, crumble top-to-bottom, ash piles flush at card bottom!)
			var fry_shader := load_shader_safe(SHADER_DEATH_FRY)
			var ash_shader := load_shader_safe(SHADER_DEATH_ASH)
			if fry_shader == null:
				return
			var mat := ShaderMaterial.new()
			mat.shader = fry_shader
			mat.set_shader_parameter("progress", 0.0)
			mat.set_shader_parameter("fry_amount", 0.0)
			card.material = mat
			apply_parent_material_recursive(card, true)
			var card_h_world := CARD_LOCAL_SIZE.y * rest_scale.y
			var card_w_world := CARD_LOCAL_SIZE.x * rest_scale.x
			if ash_shader != null and is_instance_valid(card.get_parent()):
				var arect := ColorRect.new()
				arect.mouse_filter = Control.MOUSE_FILTER_IGNORE
				arect.size = Vector2(card_w_world * 1.0, 62.0)
				arect.z_index = card.z_index + 4
				var amat := ShaderMaterial.new()
				amat.shader = ash_shader
				amat.set_shader_parameter("progress", 0.0)
				arect.material = amat
				card.get_parent().add_child(arect)
				# Pin ash mound dead-flush with the bottom edge of the card!
				arect.global_position = Vector2(
					card.global_position.x - arect.size.x * 0.5,
					card.global_position.y + card_h_world * 0.5 - arect.size.y
				)
				var atw := arect.create_tween()
				atw.tween_method(func(v: float) -> void:
					if is_instance_valid(arect):
						amat.set_shader_parameter("progress", v)
				, 0.0, 1.0, 1.24)
				atw.tween_callback(arect.queue_free)
			var tw := card.create_tween()
			tw.tween_method(func(v: float) -> void:
				if is_instance_valid(card):
					mat.set_shader_parameter("progress", v)
					# Wait until v >= 0.42 (charred!) before crumbling top-to-bottom into dust
					mat.set_shader_parameter("fry_amount", smoothstep(0.40, 0.92, v))
			, 0.0, 1.0, 1.18)
			await tw.finished
		_: # 5A Directional Crack Shatter
			var shatter_shader := load_shader_safe(SHADER_DEATH_SHATTER)
			if shatter_shader == null:
				return
			var mat := ShaderMaterial.new()
			mat.shader = shatter_shader
			mat.set_shader_parameter("crack_origin", hit_origin)
			mat.set_shader_parameter("crack_intensity", 0.0)
			mat.set_shader_parameter("progress", 0.0)
			card.material = mat
			apply_parent_material_recursive(card, true)
			var tw := card.create_tween()
			tw.tween_property(card, "position", rest_pos + Vector2(6.0, -3.0), 0.04)
			tw.tween_property(card, "position", rest_pos + Vector2(-6.0, 3.0), 0.04)
			tw.tween_property(card, "position", rest_pos, 0.04)
			tw.parallel().tween_method(func(v: float) -> void:
				if is_instance_valid(card):
					mat.set_shader_parameter("crack_intensity", v)
			, 0.0, 1.0, 0.36)
			tw.tween_method(func(v: float) -> void:
				if is_instance_valid(card):
					mat.set_shader_parameter("progress", v)
			, 0.0, 1.0, 0.56)
			await tw.finished


## Crisp golden-crimson ward shockwave burst on a defender that repels an attack mid-swing
## (e.g. Kala, Pani pre-combat on_attacked, or Danava REFLECT_DAMAGE).
static func play_repel_shockwave_vfx(defender: BaseCard, repel_direction: Vector2) -> void:
	if not is_visual_runtime() or not is_instance_valid(defender):
		return
	play_sfx_preset(defender, "hit_slam")
	var shader := load_shader_safe(SHADER_AOE_WAVE)
	if shader != null:
		var shockwave_rect := ColorRect.new()
		shockwave_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shockwave_rect.size = Vector2(300.0, 300.0)
		shockwave_rect.position = -shockwave_rect.size * 0.5
		shockwave_rect.z_index = 27
		var shockwave_material := ShaderMaterial.new()
		shockwave_material.shader = shader
		shockwave_material.set_shader_parameter("inner_color", Color(1.0, 0.94, 0.72, 1.0))
		shockwave_material.set_shader_parameter("wave_color", Color(1.0, 0.34, 0.22, 1.0))
		shockwave_material.set_shader_parameter("progress", 0.0)
		shockwave_rect.material = shockwave_material
		defender.add_child(shockwave_rect)
		var wave_tween := shockwave_rect.create_tween()
		wave_tween.tween_method(func(progress_value: float) -> void:
			if is_instance_valid(shockwave_rect):
				shockwave_material.set_shader_parameter("progress", progress_value)
		, 0.0, 1.0, 0.38)
		wave_tween.tween_callback(shockwave_rect.queue_free)

	play_spritesheet_burst_on_node(
		defender,
		TEX_BURST_IMPACT,
		2,
		2,
		true,
		Color(1.0, 0.78, 0.38, 1.0),
		Vector2(260.0, 260.0),
		0.26,
		repel_direction.angle()
	)

	if not defender.has_meta("dying"):
		defender.modulate = Color(1.9, 1.75, 1.3, 1.0)
		var pulse_tween := defender.create_tween()
		pulse_tween.tween_property(defender, "modulate", Color.WHITE, 0.20).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Befana's signature knife execute sequence (used ONLY when Befana destroys a revealed target <= 5 AP;
## high-cost backfire skips this and uses standard Supernova self-destruct).
## Both the knife blade and the diagonal crimson gash orient naturally away from Befana's side.
static func play_befana_knife_slash_vfx(target_card: BaseCard, befana_world_pos: Vector2) -> void:
	if not is_visual_runtime() or not is_instance_valid(target_card):
		return
	var host_parent := target_card.get_parent()
	if not is_instance_valid(host_parent):
		return

	var target_pos: Vector2 = target_card.global_position
	var befana_is_left: bool = befana_world_pos.x <= target_pos.x
	# Knife handle sits on Befana's side; the diagonal chop cuts across from the opposite upper corner:
	# - Befana on RIGHT (cut_sign = +1): handle top-right, blade down-left, cut '\' (top-left -> bottom-right)
	# - Befana on LEFT  (cut_sign = -1): handle top-left, blade down-right, cut '/' (top-right -> bottom-left)
	var cut_sign: float = -1.0 if befana_is_left else 1.0

	# 1. High-glare 4-point pink-white blade glint star at the cut entry corner (0.20s)
	var flare_shader := load_shader_safe(SHADER_EMPEROR_FLARE)
	if flare_shader != null:
		var glint_rect := ColorRect.new()
		glint_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glint_rect.size = Vector2(180.0, 180.0)
		glint_rect.z_index = 29
		var glint_mat := ShaderMaterial.new()
		glint_mat.shader = flare_shader
		glint_mat.set_shader_parameter("core_color", Color(1.0, 1.0, 1.0, 1.0))
		glint_mat.set_shader_parameter("flare_color", Color(1.0, 0.56, 0.74, 1.0))
		glint_mat.set_shader_parameter("outer_color", Color(0.92, 0.16, 0.36, 1.0))
		glint_mat.set_shader_parameter("progress", 0.0)
		glint_rect.material = glint_mat
		host_parent.add_child(glint_rect)
		glint_rect.global_position = target_pos + Vector2(-46.0 * cut_sign, -56.0) - glint_rect.size * 0.5
		var glint_tween := glint_rect.create_tween()
		glint_tween.tween_method(func(val: float) -> void:
			if is_instance_valid(glint_rect):
				glint_mat.set_shader_parameter("progress", val)
		, 0.0, 1.0, 0.28)
		glint_tween.tween_callback(glint_rect.queue_free)

	await host_parent.get_tree().create_timer(0.16).timeout
	if not is_instance_valid(host_parent):
		return

	# 2. Bloody knife materializes & poises with handle on Befana's side, ready to chop along the diagonal
	var knife_tex := load_texture_safe(TEX_BEFANA_KNIFE)
	var knife_sprite: Sprite2D = null
	var poise_pos: Vector2 = target_pos + Vector2(-10.0 * cut_sign, -62.0)
	var end_pos: Vector2 = target_pos + Vector2(102.0 * cut_sign, 76.0)
	var poise_rot: float = -0.34 * cut_sign
	var end_rot: float = 0.44 * cut_sign

	if knife_tex != null:
		knife_sprite = Sprite2D.new()
		knife_sprite.texture = knife_tex
		# Default PNG has handle on RIGHT, blade pointing LEFT; flip_h = true puts handle on LEFT when Befana is on left.
		knife_sprite.flip_h = befana_is_left
		knife_sprite.scale = Vector2(0.62, 0.62)
		knife_sprite.z_index = 31
		knife_sprite.modulate = Color(1.0, 1.0, 1.0, 0.0)
		knife_sprite.rotation = poise_rot
		host_parent.add_child(knife_sprite)
		knife_sprite.global_position = poise_pos - Vector2(10.0 * cut_sign, 10.0)

		var poise_tween := knife_sprite.create_tween()
		poise_tween.set_parallel(true)
		poise_tween.tween_property(knife_sprite, "global_position", poise_pos, 0.09).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		poise_tween.tween_property(knife_sprite, "modulate:a", 1.0, 0.08)

	await host_parent.get_tree().create_timer(0.20).timeout
	if not is_instance_valid(host_parent):
		return

	# 3. Rapid diagonal knife swing + blazing white-crimson slash -> jagged black-crimson gash
	play_sfx_preset(host_parent, "hit_slash")
	if is_instance_valid(knife_sprite):
		var slash_tween := knife_sprite.create_tween()
		slash_tween.set_parallel(true)
		slash_tween.tween_property(knife_sprite, "global_position", end_pos, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		slash_tween.tween_property(knife_sprite, "rotation", end_rot, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		slash_tween.tween_property(knife_sprite, "modulate:a", 0.0, 0.10).set_delay(0.11)
		slash_tween.chain().tween_callback(knife_sprite.queue_free)

	var gash_shader := load_shader_safe(SHADER_BEFANA_GASH)
	if gash_shader != null:
		var gash_rect := ColorRect.new()
		gash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gash_rect.size = Vector2(360.0, 360.0)
		gash_rect.z_index = 30
		var gash_mat := ShaderMaterial.new()
		gash_mat.shader = gash_shader
		gash_mat.set_shader_parameter("slash_angle", (PI * 0.25) * cut_sign)
		gash_mat.set_shader_parameter("progress", 0.0)
		gash_rect.material = gash_mat
		host_parent.add_child(gash_rect)
		gash_rect.global_position = target_pos - gash_rect.size * 0.5
		var gash_tween := gash_rect.create_tween()
		gash_tween.tween_method(func(val: float) -> void:
			if is_instance_valid(gash_rect):
				gash_mat.set_shader_parameter("progress", val)
		, 0.0, 1.0, 0.50)
		gash_tween.tween_callback(gash_rect.queue_free)

	# 4. Official diagonal split-cut overlay (aligned to Befana's cut direction!)
	var split_tex := load_texture_safe(TEX_BEFANA_SPLIT)
	if split_tex != null:
		var split_mat := CanvasItemMaterial.new()
		split_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		var split_sprite := Sprite2D.new()
		split_sprite.texture = split_tex
		split_sprite.material = split_mat
		# Default PNG diagonal cut runs '/' (matching Befana on LEFT); flip_h = true makes it '\' (Befana on RIGHT)!
		split_sprite.flip_h = not befana_is_left
		split_sprite.z_index = 29
		split_sprite.scale = Vector2(0.82, 1.02)
		split_sprite.modulate = Color(1.0, 0.92, 0.94, 0.0)
		host_parent.add_child(split_sprite)
		split_sprite.global_position = target_pos
		var split_tw := split_sprite.create_tween()
		split_tw.tween_property(split_sprite, "modulate:a", 0.95, 0.08).set_delay(0.06)
		split_tw.parallel().tween_property(split_sprite, "scale", Vector2(1.08, 1.32), 0.34).set_delay(0.06).set_ease(Tween.EASE_OUT)
		split_tw.tween_property(split_sprite, "modulate:a", 0.0, 0.22)
		split_tw.tween_callback(split_sprite.queue_free)

	# Quick crimson impact flash & shudder on the victim card right as the blade cuts through
	if is_instance_valid(target_card) and not target_card.has_meta("dying"):
		var rest_pos: Vector2 = target_card.position
		target_card.modulate = Color(1.85, 0.88, 0.92, 1.0)
		var hit_tw := target_card.create_tween()
		hit_tw.tween_property(target_card, "position", rest_pos + Vector2(6.0 * cut_sign, 4.0), 0.04)
		hit_tw.tween_property(target_card, "position", rest_pos - Vector2(5.0 * cut_sign, 3.0), 0.04)
		hit_tw.tween_property(target_card, "position", rest_pos, 0.05)
		hit_tw.parallel().tween_property(target_card, "modulate", Color.WHITE, 0.16)

	# Let the jagged black-crimson gash + split overlay linger for a beat
	await host_parent.get_tree().create_timer(0.32).timeout
	if not is_instance_valid(host_parent):
		return

	# 5. Official 2x2 broken card shards flying outward right into the Supernova pop!
	var shards_tex := load_texture_safe(TEX_BEFANA_SHARDS)
	if shards_tex != null:
		var shard_mat := CanvasItemMaterial.new()
		shard_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		var cell_w: float = float(shards_tex.get_width()) * 0.5
		var cell_h: float = float(shards_tex.get_height()) * 0.5
		var shard_specs: Array[Dictionary] = [
			{"region": Rect2(0.0, 0.0, cell_w, cell_h), "offset": Vector2(-24.0, -28.0), "vel": Vector2(-88.0, -76.0), "rot": -2.4},
			{"region": Rect2(cell_w, 0.0, cell_w, cell_h), "offset": Vector2(24.0, -30.0), "vel": Vector2(84.0, -96.0), "rot": 2.9},
			{"region": Rect2(0.0, cell_h, cell_w, cell_h), "offset": Vector2(-26.0, 26.0), "vel": Vector2(-78.0, 68.0), "rot": -2.0},
			{"region": Rect2(cell_w, cell_h, cell_w, cell_h), "offset": Vector2(26.0, 28.0), "vel": Vector2(96.0, 74.0), "rot": 2.2},
		]
		for spec in shard_specs:
			var shard := Sprite2D.new()
			shard.texture = shards_tex
			shard.region_enabled = true
			shard.region_rect = spec["region"]
			shard.material = shard_mat
			shard.z_index = 30
			shard.scale = Vector2(0.95, 0.95)
			shard.modulate = Color(1.0, 0.96, 0.98, 0.95)
			host_parent.add_child(shard)
			var start_p: Vector2 = target_pos + (spec["offset"] as Vector2)
			var end_p: Vector2 = start_p + (spec["vel"] as Vector2) + Vector2(0.0, 28.0)
			shard.global_position = start_p
			var stw := shard.create_tween()
			stw.set_parallel(true)
			stw.tween_property(shard, "global_position", end_p, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			stw.tween_property(shard, "rotation", float(spec["rot"]), 0.48).set_ease(Tween.EASE_OUT)
			stw.tween_property(shard, "scale", Vector2(0.55, 0.55), 0.48)
			stw.tween_property(shard, "modulate:a", 0.0, 0.28).set_delay(0.20)
			stw.chain().tween_callback(shard.queue_free)

	await host_parent.get_tree().create_timer(0.06).timeout


## Reusable Board -> Deck card-arc fly animation (used by Tawiskala, Sabina, and future shuffle-to-deck cards).
static func play_board_to_deck_fly_vfx(
	parent_node: Node,
	origin_pos: Vector2,
	deck_pos: Vector2,
	tint_color: Color = Color(1.0, 0.92, 0.55, 1.0),
	card_texture: Texture2D = null,
	card_world_size: Vector2 = Vector2(88.0, 108.0)
) -> void:
	if not is_visual_runtime() or not is_instance_valid(parent_node):
		return
	var ghost_holder := Node2D.new()
	ghost_holder.z_index = 32
	parent_node.add_child(ghost_holder)
	ghost_holder.global_position = origin_pos

	var resolved_tex: Texture2D = card_texture
	if resolved_tex == null:
		var card_back_sheet := load_texture_safe("res://Assets/CardBackAtlas.png")
		if card_back_sheet != null:
			var back_atlas := AtlasTexture.new()
			back_atlas.atlas = card_back_sheet
			back_atlas.region = Rect2(2.0, 2.0, 223.0, 276.0)
			resolved_tex = back_atlas

	if resolved_tex != null:
		var card_spr := Sprite2D.new()
		card_spr.texture = resolved_tex
		var tex_sz: Vector2 = resolved_tex.get_size()
		if tex_sz.x > 0.0 and tex_sz.y > 0.0:
			card_spr.scale = Vector2(card_world_size.x / tex_sz.x, card_world_size.y / tex_sz.y)
		card_spr.modulate = Color(1.08, 1.04, 1.0, 0.96)
		ghost_holder.add_child(card_spr)
	else:
		var card_rect := ColorRect.new()
		card_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_rect.size = card_world_size
		card_rect.position = -card_rect.size * 0.5
		card_rect.color = Color(0.18, 0.14, 0.28, 0.92)
		ghost_holder.add_child(card_rect)

	var rim_rect := ColorRect.new()
	rim_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rim_rect.size = card_world_size + Vector2(6.0, 6.0)
	rim_rect.position = -rim_rect.size * 0.5
	rim_rect.color = Color(tint_color.r, tint_color.g, tint_color.b, 0.72)
	rim_rect.z_index = -1
	ghost_holder.add_child(rim_rect)

	var arc_height: float = -76.0
	var tw := ghost_holder.create_tween()
	tw.tween_method(func(progress_val: float) -> void:
		if not is_instance_valid(ghost_holder):
			return
		var eased: float = progress_val * progress_val * (3.0 - 2.0 * progress_val)
		var pos: Vector2 = origin_pos.lerp(deck_pos, eased)
		pos.y += sin(eased * PI) * arc_height
		ghost_holder.global_position = pos
		ghost_holder.scale = Vector2.ONE * lerpf(1.0, 0.36, eased)
		ghost_holder.rotation = eased * 0.34
		ghost_holder.modulate.a = 1.0 - clampf((eased - 0.74) / 0.26, 0.0, 1.0)
	, 0.0, 1.0, 0.52)
	tw.tween_callback(ghost_holder.queue_free)


## Card Transform VFX: swirling cyan-violet arcane vortex (Frog/Clone) or ominous dark-crimson abyssal vortex (Demon).
static func play_transform_vfx(card: BaseCard, is_demon: bool = false) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		return
	var host_parent := card.get_parent()
	if not is_instance_valid(host_parent):
		return
	var vortex_shader := load_shader_safe(SHADER_TRANSFORM_VORTEX)
	if vortex_shader == null:
		return

	play_sfx_preset(host_parent, "util_ping_dark_purple" if is_demon else "util_battlecry")
	var vrect := ColorRect.new()
	vrect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vrect.size = Vector2(210.0, 210.0)
	vrect.z_index = 31
	var vmat := ShaderMaterial.new()
	vmat.shader = vortex_shader
	vmat.set_shader_parameter("progress", 0.0)
	vmat.set_shader_parameter("is_demon", 1.0 if is_demon else 0.0)
	vrect.material = vmat
	host_parent.add_child(vrect)
	vrect.global_position = card.global_position - vrect.size * 0.5

	var tw := vrect.create_tween()
	tw.tween_method(func(val: float) -> void:
		if is_instance_valid(vrect):
			vmat.set_shader_parameter("progress", val)
	, 0.0, 1.0, 0.78 if is_demon else 0.64)
	tw.tween_callback(vrect.queue_free)

	if not card.has_meta("dying"):
		var rest_scale: Vector2 = card.scale
		card.scale = rest_scale * 1.18
		card.modulate = Color(1.55, 0.48, 0.65, 1.0) if is_demon else Color(0.85, 1.45, 1.65, 1.0)
		var ctw := card.create_tween()
		ctw.set_parallel(true)
		ctw.tween_property(card, "scale", rest_scale, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ctw.tween_property(card, "modulate", Color.WHITE, 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Light-purple cleanse sparkle burst (same rising '+' style as Heal, without any HP stat number).
static func play_cleanse_vfx(card: BaseCard) -> void:
	if not is_visual_runtime() or not is_instance_valid(card):
		return
	var ca_font := load_font_safe(FONT_CA_REGULAR)
	var bright_lavender := Color(0.95, 0.80, 1.0, 1.0)
	var deep_purple_outline := Color(0.26, 0.04, 0.44, 1.0)
	var sparkle_specs: Array[Dictionary] = [
		{"pos": Vector2(-58.0, 26.0), "size": 52, "delay": 0.00},
		{"pos": Vector2(-24.0, -24.0), "size": 62, "delay": 0.05},
		{"pos": Vector2(0.0, 6.0), "size": 74, "delay": 0.02},
		{"pos": Vector2(30.0, -28.0), "size": 58, "delay": 0.08},
		{"pos": Vector2(56.0, 20.0), "size": 50, "delay": 0.11},
	]
	for spec in sparkle_specs:
		var plus_lbl := Label.new()
		plus_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plus_lbl.text = "+"
		if ca_font != null:
			plus_lbl.add_theme_font_override("font", ca_font)
		plus_lbl.add_theme_font_size_override("font_size", int(spec["size"]))
		plus_lbl.add_theme_color_override("font_color", bright_lavender)
		plus_lbl.add_theme_color_override("font_outline_color", deep_purple_outline)
		plus_lbl.add_theme_constant_override("outline_size", 11)
		plus_lbl.position = spec["pos"] as Vector2
		plus_lbl.scale = Vector2(1.28, 1.28)
		plus_lbl.z_index = 30
		card.add_child(plus_lbl)
		var delay_s: float = float(spec["delay"])
		var ptw := plus_lbl.create_tween()
		ptw.set_parallel(true)
		ptw.tween_property(plus_lbl, "scale", Vector2.ONE, 0.18).set_delay(delay_s).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ptw.tween_property(plus_lbl, "position:y", plus_lbl.position.y - 68.0, 0.92).set_delay(delay_s).set_ease(Tween.EASE_OUT)
		ptw.tween_property(plus_lbl, "modulate:a", 0.0, 0.34).set_delay(0.58 + delay_s)
		ptw.chain().tween_callback(plus_lbl.queue_free)

	if not card.has_meta("dying"):
		card.modulate = Color(1.38, 1.12, 1.62, 1.0)
		var glow_tw := card.create_tween()
		glow_tw.tween_property(card, "modulate", Color.WHITE, 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Chonchon's signature syringe blood-extraction VFX (~2.5s total so the full extraction reads cleanly).
## Layer order: Plunger (bottom) -> Syringe Body -> Red Blood clipped over barrel -> Measurement Ticks (top).
static func play_chonchon_syringe_vfx(target_card: BaseCard) -> void:
	if not is_visual_runtime() or not is_instance_valid(target_card):
		return
	var host_parent := target_card.get_parent()
	if not is_instance_valid(host_parent):
		return
	var body_tex := load_texture_safe(TEX_CHONCHON_BODY)
	var blood_tex := load_texture_safe(TEX_CHONCHON_BLOOD)
	var plunger_tex := load_texture_safe(TEX_CHONCHON_PLUNGER)
	var ticks_tex := load_texture_safe(TEX_CHONCHON_TICKS)
	if body_tex == null:
		return

	var target_pos: Vector2 = target_card.global_position
	var root := Node2D.new()
	root.z_index = 31
	root.rotation = -0.42
	root.scale = Vector2(0.36, 0.36)
	root.modulate.a = 0.0
	host_parent.add_child(root)
	var entry_pos: Vector2 = target_pos + Vector2(18.0, -4.0)
	var start_pos: Vector2 = entry_pos + Vector2(cos(-0.42), sin(-0.42)) * 38.0
	root.global_position = start_pos

	var plunger_sprite := Sprite2D.new()
	if plunger_tex != null:
		plunger_sprite.texture = plunger_tex
		plunger_sprite.scale = Vector2(0.62, 0.48)
		plunger_sprite.position = Vector2(138.0, 0.0)
		root.add_child(plunger_sprite)

	var body_sprite := Sprite2D.new()
	body_sprite.texture = body_tex
	body_sprite.scale = Vector2(0.74, 0.74)
	body_sprite.position = Vector2(82.0, 0.0)
	root.add_child(body_sprite)

	var blood_clip := Control.new()
	blood_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blood_clip.clip_contents = true
	blood_clip.position = Vector2(62.0, -16.0)
	blood_clip.size = Vector2(0.0, 32.0)
	root.add_child(blood_clip)
	if blood_tex != null:
		var blood_rect := TextureRect.new()
		blood_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blood_rect.texture = blood_tex
		blood_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		blood_rect.stretch_mode = TextureRect.STRETCH_SCALE
		blood_rect.position = Vector2(0.0, 4.0)
		blood_rect.size = Vector2(92.0, 24.0)
		blood_clip.add_child(blood_rect)

	if ticks_tex != null:
		var ticks_sprite := Sprite2D.new()
		ticks_sprite.texture = ticks_tex
		ticks_sprite.scale = Vector2(0.60, 0.56)
		ticks_sprite.position = Vector2(110.0, 0.0)
		root.add_child(ticks_sprite)

	var tw := root.create_tween()
	# 1. Slide in angled and insert into the target card (0.42s)
	tw.set_parallel(true)
	tw.tween_property(root, "global_position", entry_pos, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "modulate:a", 1.0, 0.24)
	var target_card_ref: WeakRef = weakref(target_card)
	tw.chain().tween_callback(func() -> void:
		var live_target := target_card_ref.get_ref() as BaseCard
		if is_instance_valid(live_target) and not live_target.is_queued_for_deletion() and not live_target.has_meta("dying"):
			live_target.modulate = Color(1.45, 0.82, 0.90, 1.0)
			var ftw := live_target.create_tween()
			ftw.tween_property(live_target, "modulate", Color.WHITE, 0.30)
	)
	tw.chain().tween_interval(0.15)
	# 2. Slowly pull plunger all the way back while crimson blood fills 100% of the barrel (1.35s)
	tw.chain().set_parallel(true)
	tw.tween_property(plunger_sprite, "position:x", 204.0, 1.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(blood_clip, "size:x", 92.0, 1.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# 3. Hold full barrel briefly, then withdraw syringe cleanly (0.18s + 0.42s -> ~2.52s total)
	tw.chain().tween_interval(0.18)
	tw.chain().set_parallel(true)
	tw.tween_property(root, "global_position", start_pos, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(root, "modulate:a", 0.0, 0.32).set_delay(0.10)
	tw.chain().tween_callback(root.queue_free)


## Sabina's Battlecry: lobs spinning dynamite bombs at both Emperors that flash red and explode!
static func play_sabina_bomb_battlecry_vfx(caster_card: BaseCard, emperor_cards: Array) -> void:
	if not is_visual_runtime() or not is_instance_valid(caster_card) or emperor_cards.is_empty():
		return
	var host_parent := caster_card.get_parent()
	if not is_instance_valid(host_parent):
		return
	var bomb_tex := load_texture_safe(TEX_SABINA_BOMB)
	var glow_tex := load_texture_safe(TEX_SABINA_BOMB_GLOW)
	if bomb_tex == null:
		return

	var origin_pos: Vector2 = caster_card.global_position
	for emp_entry in emperor_cards:
		var emp_card := emp_entry as BaseCard
		if not is_instance_valid(emp_card):
			continue
		var dest_pos: Vector2 = emp_card.global_position
		var bomb := Sprite2D.new()
		bomb.texture = bomb_tex
		bomb.scale = Vector2(0.18, 0.18)
		bomb.z_index = 31
		host_parent.add_child(bomb)
		bomb.global_position = origin_pos

		var btw := bomb.create_tween()
		btw.tween_method(func(progress_val: float) -> void:
			if not is_instance_valid(bomb):
				return
			var p_pos: Vector2 = origin_pos.lerp(dest_pos, progress_val)
			p_pos.y -= sin(progress_val * PI) * 84.0
			bomb.global_position = p_pos
			bomb.rotation = progress_val * TAU * 1.6
			var sc: float = 0.18 + sin(progress_val * PI) * 0.06
			bomb.scale = Vector2(sc, sc)
			if glow_tex != null and progress_val > 0.62:
				bomb.texture = glow_tex if (int(progress_val * 20.0) % 2 == 0) else bomb_tex
		, 0.0, 1.0, 0.56)
		var bomb_ref: WeakRef = weakref(bomb)
		var emp_card_ref: WeakRef = weakref(emp_card)
		btw.tween_callback(func() -> void:
			var live_bomb := bomb_ref.get_ref() as Sprite2D
			if is_instance_valid(live_bomb):
				live_bomb.queue_free()
			var live_emp := emp_card_ref.get_ref() as BaseCard
			if is_instance_valid(live_emp) and not live_emp.is_queued_for_deletion():
				play_sfx_preset(live_emp, "util_ping_orange")
				play_spritesheet_burst_on_node(live_emp, TEX_EXPL_AMBER, 2, 3, false, Color.WHITE, Vector2(300.0, 300.0), 0.42, 0.0)
				if not live_emp.has_meta("dying"):
					live_emp.modulate = Color(1.75, 1.15, 0.85, 1.0)
					var ftw := live_emp.create_tween()
					ftw.tween_property(live_emp, "modulate", Color.WHITE, 0.22)
		)


## Sabina's Deathrattle: bursts 2x2 scrap pieces + drifting feathers and zips copies into both decks!
static func play_sabina_deathrattle_vfx_at(parent_node: Node, world_pos: Vector2, deck_world_positions: Array) -> void:
	if not is_visual_runtime() or not is_instance_valid(parent_node):
		return
	play_deathrattle_vfx_at(parent_node, world_pos)

	var scrap_tex := load_texture_safe(TEX_SABINA_SCRAP)
	if scrap_tex != null:
		var cw: float = float(scrap_tex.get_width()) * 0.5
		var ch: float = float(scrap_tex.get_height()) * 0.5
		var scrap_specs: Array[Dictionary] = [
			{"region": Rect2(0.0, 0.0, cw, ch), "vel": Vector2(-128.0, -92.0), "rot": -5.0},
			{"region": Rect2(cw, 0.0, cw, ch), "vel": Vector2(122.0, -108.0), "rot": 4.6},
			{"region": Rect2(0.0, ch, cw, ch), "vel": Vector2(-108.0, 74.0), "rot": -4.2},
			{"region": Rect2(cw, ch, cw, ch), "vel": Vector2(132.0, 82.0), "rot": 5.4},
		]
		for spec in scrap_specs:
			var piece := Sprite2D.new()
			piece.texture = scrap_tex
			piece.region_enabled = true
			piece.region_rect = spec["region"]
			piece.scale = Vector2(0.28, 0.28)
			piece.z_index = 30
			parent_node.add_child(piece)
			piece.global_position = world_pos
			var end_p: Vector2 = world_pos + (spec["vel"] as Vector2) + Vector2(0.0, 56.0)
			var stw := piece.create_tween()
			stw.set_parallel(true)
			stw.tween_property(piece, "global_position", end_p, 0.72).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			stw.tween_property(piece, "rotation", float(spec["rot"]), 0.72)
			stw.tween_property(piece, "modulate:a", 0.0, 0.34).set_delay(0.38)
			stw.chain().tween_callback(piece.queue_free)

	var feather_tex := load_texture_safe(TEX_SABINA_FEATHER)
	if feather_tex != null:
		var feather_specs: Array[Dictionary] = [
			{"offset": Vector2(-18.0, -10.0), "vel": Vector2(-78.0, -68.0), "sc": 0.22, "phase": 0.0},
			{"offset": Vector2(22.0, -16.0), "vel": Vector2(86.0, -58.0), "sc": 0.26, "phase": 2.1},
			{"offset": Vector2(4.0, 14.0), "vel": Vector2(36.0, 44.0), "sc": 0.20, "phase": 4.0},
		]
		for fspec in feather_specs:
			var feather := Sprite2D.new()
			feather.texture = feather_tex
			var fsc: float = float(fspec["sc"])
			feather.scale = Vector2(fsc, fsc)
			feather.z_index = 30
			parent_node.add_child(feather)
			var start_fp: Vector2 = world_pos + (fspec["offset"] as Vector2)
			var vel_fp: Vector2 = fspec["vel"] as Vector2
			var fphase: float = float(fspec["phase"])
			feather.global_position = start_fp
			var ftw := feather.create_tween()
			ftw.tween_method(func(val: float) -> void:
				if not is_instance_valid(feather):
					return
				var eased: float = 1.0 - pow(1.0 - val, 3.0)
				feather.global_position = start_fp + vel_fp * eased + Vector2(sin(val * 7.0 + fphase) * 20.0, val * 22.0)
				feather.rotation = sin(val * 6.0 + fphase) * 0.45
				feather.modulate.a = 1.0 - clampf((val - 0.55) / 0.45, 0.0, 1.0)
			, 0.0, 1.0, 0.96)
			ftw.tween_callback(feather.queue_free)

	var sabina_tex: Texture2D = null
	var sabina_res := CardCatalog.find_card_template("Sabina")
	if sabina_res != null and not sabina_res.atlas_path.is_empty():
		var atlas_res := load_texture_safe(sabina_res.atlas_path)
		if atlas_res is AtlasTexture:
			var sabina_atlas := (atlas_res as AtlasTexture).duplicate() as AtlasTexture
			sabina_atlas.region = Rect2(sabina_res.atlas_region)
			sabina_tex = sabina_atlas
		elif atlas_res is Texture2D:
			var sabina_atlas := AtlasTexture.new()
			sabina_atlas.atlas = atlas_res as Texture2D
			sabina_atlas.region = Rect2(sabina_res.atlas_region)
			sabina_tex = sabina_atlas
	var sabina_size := Vector2(103.5, 126.0)
	for deck_pos_entry in deck_world_positions:
		if deck_pos_entry is Vector2:
			play_board_to_deck_fly_vfx(parent_node, world_pos, deck_pos_entry, Color(0.96, 0.52, 0.78, 1.0), sabina_tex, sabina_size)


## Tawiskala's Battlecry: overlays a card-sized wood board on the target hero, chops twice dead-center
## with the wide sharp front edge of the axe, and arcs a carved 1:1 copy into the player's deck pile!
static func play_tawiskala_carve_vfx(target_card: BaseCard, deck_world_pos: Vector2) -> void:
	if not is_visual_runtime() or not is_instance_valid(target_card):
		return
	var host_parent := target_card.get_parent()
	if not is_instance_valid(host_parent):
		return
	var board_tex := load_texture_safe(TEX_TAWISKALA_BOARD)
	var axe_tex := load_texture_safe(TEX_TAWISKALA_AXE)
	var target_pos: Vector2 = target_card.global_position
	var card_img := target_card.get_node_or_null("CardImage") as Sprite2D
	var copy_tex: Texture2D = card_img.texture if card_img != null else null
	# Match exact card dimensions (CardImage is ~207x252 in card-local space), NOT the larger card slot
	var card_world_size: Vector2 = Vector2(207.0, 252.0) * target_card.global_scale

	var board_sprite: Sprite2D = null
	if board_tex != null:
		board_sprite = Sprite2D.new()
		board_sprite.texture = board_tex
		var b_sz: Vector2 = board_tex.get_size()
		if b_sz.x > 0.0 and b_sz.y > 0.0:
			board_sprite.scale = Vector2(card_world_size.x / b_sz.x, card_world_size.y / b_sz.y)
		board_sprite.z_index = 29
		board_sprite.modulate.a = 0.0
		host_parent.add_child(board_sprite)
		board_sprite.global_position = target_pos
		var btw := board_sprite.create_tween()
		btw.tween_property(board_sprite, "modulate:a", 0.94, 0.16)

	# 2 crisp chops right into the center of the board:
	# Axe is 2x smaller (0.15), rotated so the wide sharp front blade edge faces straight down into the board center
	# while the handle extends to the lower-right.
	if axe_tex != null:
		var axe_pivot := Node2D.new()
		axe_pivot.z_index = 31
		host_parent.add_child(axe_pivot)
		var axe_sprite := Sprite2D.new()
		axe_sprite.texture = axe_tex
		axe_sprite.scale = Vector2(0.15, 0.15)
		axe_sprite.rotation = 0.78
		axe_sprite.position = Vector2(-42.0, -10.0)
		axe_pivot.add_child(axe_sprite)

		for chop_idx in range(2):
			if not is_instance_valid(axe_pivot) or not is_instance_valid(host_parent):
				break
			axe_pivot.global_position = target_pos + Vector2(44.0, 8.0)
			axe_pivot.rotation = -0.08
			var ctw := axe_pivot.create_tween()
			# Cock handle back (raise blade up), then chop wide sharp blade straight down into board center!
			ctw.tween_property(axe_pivot, "rotation", 0.48, 0.10).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			ctw.tween_property(axe_pivot, "rotation", -0.18, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			var host_parent_ref: WeakRef = weakref(host_parent)
			var board_sprite_ref: WeakRef = weakref(board_sprite)
			ctw.tween_callback(func() -> void:
				var live_host := host_parent_ref.get_ref() as Node
				if is_instance_valid(live_host):
					play_sfx_preset(live_host, "hit_slam")
				var live_board := board_sprite_ref.get_ref() as Sprite2D
				if is_instance_valid(live_board):
					var rest_bp: Vector2 = live_board.global_position
					var stw := live_board.create_tween()
					stw.tween_property(live_board, "global_position", rest_bp + Vector2(-4.0, 3.0), 0.03)
					stw.tween_property(live_board, "global_position", rest_bp + Vector2(3.0, -2.0), 0.03)
					stw.tween_property(live_board, "global_position", rest_bp, 0.04)
			)
			ctw.tween_property(axe_pivot, "rotation", 0.06, 0.11).set_ease(Tween.EASE_OUT)
			await ctw.finished
		if is_instance_valid(axe_pivot):
			axe_pivot.queue_free()

	if is_instance_valid(board_sprite):
		var ftw := board_sprite.create_tween()
		ftw.tween_property(board_sprite, "modulate:a", 0.0, 0.18)
		ftw.tween_callback(board_sprite.queue_free)

	if is_instance_valid(host_parent) and deck_world_pos != Vector2.ZERO:
		play_board_to_deck_fly_vfx(host_parent, target_pos, deck_world_pos, Color(1.0, 0.88, 0.36, 1.0), copy_tex, card_world_size)


## Mastema's Battlecry execute: radiant golden rose blooms over the <=2 ATK target before Void Spiral death!
static func play_mastema_golden_rose_vfx(target_card: BaseCard) -> void:
	if not is_visual_runtime() or not is_instance_valid(target_card):
		return
	var host_parent := target_card.get_parent()
	if not is_instance_valid(host_parent):
		return
	var rose_shader := load_shader_safe(SHADER_MASTEMA_ROSE)
	if rose_shader == null:
		return

	play_sfx_preset(host_parent, "util_ping_gold")
	var rose_rect := ColorRect.new()
	rose_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rose_rect.size = Vector2(280.0, 280.0)
	rose_rect.z_index = 31
	var rose_mat := ShaderMaterial.new()
	rose_mat.shader = rose_shader
	rose_mat.set_shader_parameter("progress", 0.0)
	rose_rect.material = rose_mat
	host_parent.add_child(rose_rect)
	rose_rect.global_position = target_card.global_position - rose_rect.size * 0.5

	var rtw := rose_rect.create_tween()
	rtw.tween_method(func(val: float) -> void:
		if is_instance_valid(rose_rect):
			rose_mat.set_shader_parameter("progress", val)
	, 0.0, 1.0, 0.72)
	rtw.tween_callback(rose_rect.queue_free)

	if not target_card.has_meta("dying"):
		target_card.modulate = Color(1.65, 1.48, 0.95, 1.0)
		var ftw := target_card.create_tween()
		ftw.tween_property(target_card, "modulate", Color.WHITE, 0.42)

	await host_parent.get_tree().create_timer(0.56).timeout


## Cursed Mirror spell: crimson-black shadow tendrils condense into 4 dark orbs on orthogonal tiles,
## then detonate in synchronized cyan cross-bursts as Mirror Familiars appear!
static func play_cursed_mirror_summon_vfx(host_parent: Node, neighbor_positions: Array) -> void:
	if not is_visual_runtime() or not is_instance_valid(host_parent) or neighbor_positions.is_empty():
		return
	var mirror_shader := load_shader_safe(SHADER_CURSED_MIRROR)
	if mirror_shader == null:
		return

	play_sfx_preset(host_parent, "util_ping_dark_purple")
	for pos_entry in neighbor_positions:
		if not (pos_entry is Vector2):
			continue
		var tile_rect := ColorRect.new()
		tile_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile_rect.size = Vector2(260.0, 260.0)
		tile_rect.z_index = 30
		var tile_mat := ShaderMaterial.new()
		tile_mat.shader = mirror_shader
		tile_mat.set_shader_parameter("progress", 0.0)
		tile_rect.material = tile_mat
		host_parent.add_child(tile_rect)
		tile_rect.global_position = (pos_entry as Vector2) - tile_rect.size * 0.5
		var mtw := tile_rect.create_tween()
		mtw.tween_method(func(val: float) -> void:
			if is_instance_valid(tile_rect):
				tile_mat.set_shader_parameter("progress", val)
		, 0.0, 1.0, 0.95)
		mtw.tween_callback(tile_rect.queue_free)

	await host_parent.get_tree().create_timer(0.54).timeout


## Soul Freeze spell (Hybrid):
## Keeps the original full-board blizzard shader & duration (1.15s) + layers the official per-hero ice encasement & 2x2 ice-shard shatter!
static func play_soul_freeze_vfx(host_parent: Node, board_rect: Rect2, hero_positions: Array = []) -> void:
	if not is_visual_runtime() or not is_instance_valid(host_parent):
		return

	var use_low_vfx: bool = is_low_vfx_enabled()
	play_sfx_preset(host_parent, "util_battlecry")

	# 1. Full-board blizzard shader (Normal) or lightweight icy translucent flash (Low VFX)
	if use_low_vfx:
		var simple_rect := ColorRect.new()
		simple_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		simple_rect.size = board_rect.size
		simple_rect.z_index = 32
		simple_rect.color = Color(0.55, 0.85, 1.0, 0.0)
		host_parent.add_child(simple_rect)
		simple_rect.global_position = board_rect.position
		var stw := simple_rect.create_tween()
		stw.tween_property(simple_rect, "color:a", 0.24, 0.22).set_ease(Tween.EASE_OUT)
		stw.tween_interval(0.55)
		stw.tween_property(simple_rect, "color:a", 0.0, 0.34).set_ease(Tween.EASE_IN)
		stw.tween_callback(simple_rect.queue_free)
	else:
		var freeze_shader := load_shader_safe(SHADER_SOUL_FREEZE)
		if freeze_shader != null:
			var pad := Vector2(120.0, 120.0)
			var rect := ColorRect.new()
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rect.size = board_rect.size + pad * 2.0
			rect.z_index = 32
			var mat := ShaderMaterial.new()
			mat.shader = freeze_shader
			mat.set_shader_parameter("progress", 0.0)
			rect.material = mat
			host_parent.add_child(rect)
			rect.global_position = board_rect.position - pad
			var tw := rect.create_tween()
			tw.tween_method(func(val: float) -> void:
				if is_instance_valid(rect):
					mat.set_shader_parameter("progress", val)
			, 0.0, 1.0, 1.15)
			tw.tween_callback(rect.queue_free)

	# 2. Official per-hero ice encasement (frost frame + crystal ice block) -> 2x2 blue ice shard shatter!
	var frame_tex := load_texture_safe(TEX_SF_CARD_FRAME)
	var block_tex := load_texture_safe(TEX_SF_ICE_BLOCK)
	var shards_tex := load_texture_safe(TEX_SF_SHARDS_2X2)

	await host_parent.get_tree().create_timer(0.18).timeout
	if not is_instance_valid(host_parent):
		return

	var ice_nodes: Array[Node2D] = []
	for hpos_entry in hero_positions:
		if not (hpos_entry is Vector2):
			continue
		var hpos: Vector2 = hpos_entry as Vector2
		var holder := Node2D.new()
		holder.z_index = 34
		host_parent.add_child(holder)
		holder.global_position = hpos
		holder.scale = Vector2(1.22, 1.22)
		holder.modulate.a = 0.0
		if frame_tex != null:
			var f_spr := Sprite2D.new()
			f_spr.texture = frame_tex
			f_spr.scale = Vector2(0.46, 0.54)
			holder.add_child(f_spr)
		if block_tex != null:
			var b_spr := Sprite2D.new()
			b_spr.texture = block_tex
			b_spr.scale = Vector2(0.42, 0.48)
			b_spr.modulate = Color(0.88, 0.96, 1.0, 0.78)
			holder.add_child(b_spr)
		var itw := holder.create_tween()
		itw.set_parallel(true)
		itw.tween_property(holder, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		itw.tween_property(holder, "modulate:a", 1.0, 0.14)
		ice_nodes.append(holder)

	await host_parent.get_tree().create_timer(0.46).timeout
	if not is_instance_valid(host_parent):
		return

	if not ice_nodes.is_empty():
		play_sfx_preset(host_parent, "hit_slash")
	for holder in ice_nodes:
		if not is_instance_valid(holder):
			continue
		var shatter_pos: Vector2 = holder.global_position
		holder.queue_free()
		if shards_tex != null:
			var sw: float = shards_tex.get_size().x * 0.5
			var sh: float = shards_tex.get_size().y * 0.5
			var dirs: Array[Vector2] = [
				Vector2(-68.0, -54.0),
				Vector2(72.0, -48.0),
				Vector2(-62.0, 56.0),
				Vector2(66.0, 62.0),
			]
			var shard_count: int = 2 if use_low_vfx else 4
			for si in range(shard_count):
				var sat := AtlasTexture.new()
				sat.atlas = shards_tex
				sat.region = Rect2(float(si % 2) * sw, float(si / 2) * sh, sw, sh)
				var sh_spr := Sprite2D.new()
				sh_spr.texture = sat
				sh_spr.scale = Vector2(0.16, 0.16)
				sh_spr.z_index = 35
				host_parent.add_child(sh_spr)
				sh_spr.global_position = shatter_pos
				var vel: Vector2 = dirs[si]
				var rot_t: float = (-1.0 if si % 2 == 0 else 1.0) * randf_range(1.4, 2.8)
				var shtw := sh_spr.create_tween()
				shtw.tween_method(func(val: float) -> void:
					if not is_instance_valid(sh_spr):
						return
					var e: float = 1.0 - pow(1.0 - val, 2.6)
					sh_spr.global_position = shatter_pos + vel * e + Vector2(0.0, val * val * 44.0)
					sh_spr.rotation = rot_t * val
					sh_spr.modulate.a = 1.0 - clampf((val - 0.52) / 0.48, 0.0, 1.0)
				, 0.0, 1.0, 0.46)
				shtw.tween_callback(sh_spr.queue_free)

	await host_parent.get_tree().create_timer(0.24).timeout


## Blood Offering spell: ominous top gather -> VIOLENT fast torrent crash + board shake -> 1.86s full-board blood flood
## + blood-crimson hit flares on face-up uncursed Heroes!
static func play_blood_offering_vfx(host_parent: Node, board_rect: Rect2, hero_positions: Array = []) -> void:
	if not is_visual_runtime() or not is_instance_valid(host_parent):
		return
	var use_low_vfx: bool = is_low_vfx_enabled()
	var blood_shader := null if use_low_vfx else load_shader_safe(SHADER_BLOOD_OFFERING)
	if not use_low_vfx and blood_shader == null:
		return

	play_sfx_preset(host_parent, "util_ping_red")
	var pad := Vector2(0.0, 0.0) if use_low_vfx else Vector2(130.0, 130.0)
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = board_rect.size + pad * 2.0
	rect.z_index = 32
	var base_rect_pos: Vector2 = board_rect.position - pad
	if use_low_vfx:
		rect.color = Color(0.68, 0.05, 0.04, 0.0)
		host_parent.add_child(rect)
		rect.global_position = base_rect_pos
		var low_tw := rect.create_tween()
		low_tw.tween_property(rect, "color:a", 0.36, 0.27).set_ease(Tween.EASE_IN)
		low_tw.tween_interval(1.10)
		low_tw.tween_property(rect, "color:a", 0.0, 0.45).set_ease(Tween.EASE_OUT)
		low_tw.tween_callback(rect.queue_free)
	else:
		var mat := ShaderMaterial.new()
		mat.shader = blood_shader
		mat.set_shader_parameter("progress", 0.0)
		rect.material = mat
		host_parent.add_child(rect)
		rect.global_position = base_rect_pos

		var tw := rect.create_tween()
		tw.tween_method(func(val: float) -> void:
			if is_instance_valid(rect):
				mat.set_shader_parameter("progress", val)
		, 0.0, 1.0, 1.86)
		tw.tween_callback(rect.queue_free)

	# Violent slam impact right at ~0.27s (progress ~0.145): heavy slam SFX + punchy board shake + blood-crimson hero flares!
	await host_parent.get_tree().create_timer(0.27).timeout
	if not is_instance_valid(host_parent):
		return
	play_sfx_preset(host_parent, "hit_slam")
	if is_instance_valid(rect):
		var shake_tw := rect.create_tween()
		shake_tw.tween_property(rect, "global_position", base_rect_pos + Vector2(-11.0, 13.0), 0.04)
		shake_tw.tween_property(rect, "global_position", base_rect_pos + Vector2(10.0, -10.0), 0.04)
		shake_tw.tween_property(rect, "global_position", base_rect_pos + Vector2(-7.0, 7.0), 0.04)
		shake_tw.tween_property(rect, "global_position", base_rect_pos, 0.05)

	var flare_shader := load_shader_safe(SHADER_EMPEROR_FLARE)
	if flare_shader != null:
		for hpos_entry in hero_positions:
			if not (hpos_entry is Vector2):
				continue
			var burst := ColorRect.new()
			burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
			burst.size = Vector2(196.0, 196.0)
			burst.z_index = 33
			var bmat := ShaderMaterial.new()
			bmat.shader = flare_shader
			bmat.set_shader_parameter("core_color", Color(1.0, 0.38, 0.32, 1.0))
			bmat.set_shader_parameter("flare_color", Color(0.92, 0.06, 0.08, 1.0))
			bmat.set_shader_parameter("outer_color", Color(0.42, 0.01, 0.03, 1.0))
			bmat.set_shader_parameter("progress", 0.0)
			burst.material = bmat
			host_parent.add_child(burst)
			burst.global_position = (hpos_entry as Vector2) - burst.size * 0.5
			var btw := burst.create_tween()
			btw.tween_method(func(val: float) -> void:
				if is_instance_valid(burst):
					bmat.set_shader_parameter("progress", val)
			, 0.0, 1.0, 0.48)
			btw.tween_callback(burst.queue_free)

	# Let the blood torrent flood the board deeply before triggering unit deaths mid-deluge
	await host_parent.get_tree().create_timer(0.95).timeout


## Ereshkigal's signature SSR Hourglass Battlecry:
## Converging golden rays -> golden twilight clock dial -> official hourglass spins upside-down
## -> luminous white-gold sand pours out -> blinding golden-white flash sweeps across the board!
static func play_ereshkigal_hourglass_vfx(host_parent: Node, board_rect: Rect2) -> void:
	if not is_visual_runtime() or not is_instance_valid(host_parent):
		return
	var use_low_vfx: bool = is_low_vfx_enabled()
	var time_shader := null if use_low_vfx else load_shader_safe(SHADER_ERESHKIGAL_HOURGLASS)
	var hg_tex := load_texture_safe(TEX_ERESHKIGAL_HOURGLASS)
	if time_shader == null and hg_tex == null:
		return

	play_sfx_preset(host_parent, "util_battlecry")
	var total_dur: float = 2.25
	var pad := Vector2(110.0, 110.0)
	var board_center: Vector2 = board_rect.get_center()

	# 1. Golden sunset sky, clockwork dial, pouring sand & flash (Normal) or lightweight golden veil (Low VFX)
	if use_low_vfx:
		var simple_rect := ColorRect.new()
		simple_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		simple_rect.size = board_rect.size
		simple_rect.z_index = 34
		simple_rect.color = Color(0.88, 0.66, 0.30, 0.0)
		host_parent.add_child(simple_rect)
		simple_rect.global_position = board_rect.position
		var low_tw := simple_rect.create_tween()
		low_tw.tween_property(simple_rect, "color:a", 0.30, 0.35).set_ease(Tween.EASE_OUT)
		low_tw.tween_interval(1.30)
		low_tw.tween_property(simple_rect, "color:a", 0.0, 0.55).set_ease(Tween.EASE_IN)
		low_tw.tween_callback(simple_rect.queue_free)
	elif time_shader != null:
		var rect := ColorRect.new()
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.size = board_rect.size + pad * 2.0
		rect.z_index = 34
		var mat := ShaderMaterial.new()
		mat.shader = time_shader
		mat.set_shader_parameter("progress", 0.0)
		rect.material = mat
		host_parent.add_child(rect)
		rect.global_position = board_rect.position - pad
		var tw := rect.create_tween()
		tw.tween_method(func(val: float) -> void:
			if is_instance_valid(rect):
				mat.set_shader_parameter("progress", val)
		, 0.0, 1.0, total_dur)
		tw.tween_callback(rect.queue_free)

	# 2. Official Hourglass sprite + shimmering inner golden sand:
	# Pops in upright -> tilts COUNTER-CLOCKWISE (-2.18 rad / -125 deg, mouth down-left) -> stays visible while pouring sand -> fades in climax!
	if hg_tex != null:
		var hg_root := Node2D.new()
		hg_root.z_index = 35
		hg_root.rotation = 0.0
		hg_root.modulate = Color(1.15, 1.08, 0.92, 0.0)
		host_parent.add_child(hg_root)
		hg_root.global_position = board_center + Vector2(0.0, -board_rect.size.y * 0.04)

		var target_h: float = clampf(board_rect.size.y * 0.36, 120.0, 220.0)
		var base_sc: float = target_h / maxf(hg_tex.get_size().y, 1.0)
		hg_root.scale = Vector2(base_sc * 0.55, base_sc * 0.55)

		# Inner glowing golden sand layer (behind the glass highlights)
		var sand_shader := load_shader_safe(SHADER_HOURGLASS_SAND)
		if sand_shader != null:
			var sand_rect := ColorRect.new()
			sand_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var hg_sz: Vector2 = hg_tex.get_size()
			sand_rect.size = hg_sz
			sand_rect.position = -hg_sz * 0.5
			sand_rect.z_index = -1
			var smat := ShaderMaterial.new()
			smat.shader = sand_shader
			smat.set_shader_parameter("drain", 0.0)
			sand_rect.material = smat
			hg_root.add_child(sand_rect)
			var stw := sand_rect.create_tween()
			stw.tween_interval(0.44)
			stw.tween_method(func(val: float) -> void:
				if is_instance_valid(sand_rect):
					smat.set_shader_parameter("drain", val)
			, 0.0, 1.0, 1.26)

		var hg_spr := Sprite2D.new()
		hg_spr.texture = hg_tex
		hg_root.add_child(hg_spr)

		var htw := hg_root.create_tween()
		# Pop in upright during golden flash (0.14s -> 0.42s)
		htw.tween_interval(0.14)
		htw.tween_property(hg_root, "modulate:a", 1.0, 0.22).set_ease(Tween.EASE_OUT)
		htw.parallel().tween_property(hg_root, "scale", Vector2(base_sc, base_sc), 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		# Tilt COUNTER-CLOCKWISE to -2.18 rad (-125 deg) so open mouth points down-left into the pouring sand river!
		htw.tween_property(hg_root, "rotation", -2.18, 0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		# Stay clearly visible while the golden sand river pours out (1.00s -> 1.74s)
		htw.tween_interval(0.74)
		# Fade cleanly right as the blinding white-gold flash peaks (1.74s -> 2.12s)
		htw.tween_property(hg_root, "modulate:a", 0.0, 0.38).set_ease(Tween.EASE_IN)
		htw.parallel().tween_property(hg_root, "scale", Vector2(base_sc * 1.16, base_sc * 1.16), 0.38).set_ease(Tween.EASE_OUT)
		htw.tween_callback(hg_root.queue_free)

	# 3. Spiraling golden bokeh orbs orbiting the hourglass
	var orb_shader := load_shader_safe(SHADER_EMPEROR_FLARE)
	if orb_shader != null:
		var orb_count: int = 3 if use_low_vfx else 7
		for oi in range(orb_count):
			var orb := ColorRect.new()
			orb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var osz: float = randf_range(36.0, 68.0)
			orb.size = Vector2(osz, osz)
			orb.z_index = 35
			var omat := ShaderMaterial.new()
			omat.shader = orb_shader
			omat.set_shader_parameter("core_color", Color(1.0, 0.99, 0.92, 1.0))
			omat.set_shader_parameter("flare_color", Color(1.0, 0.86, 0.44, 1.0))
			omat.set_shader_parameter("outer_color", Color(0.95, 0.62, 0.18, 1.0))
			omat.set_shader_parameter("progress", 0.35)
			orb.material = omat
			host_parent.add_child(orb)
			var base_ang: float = float(oi) * (TAU / float(orb_count))
			var rad_start: float = randf_range(55.0, 125.0)
			var rad_end: float = rad_start + randf_range(40.0, 95.0)
			var otw := orb.create_tween()
			otw.tween_method(func(val: float) -> void:
				if not is_instance_valid(orb):
					return
				var a: float = base_ang + val * 2.8
				var r_cur: float = lerpf(rad_start, rad_end, val)
				var pos: Vector2 = board_center + Vector2(cos(a), sin(a)) * r_cur
				orb.global_position = pos - orb.size * 0.5
				var vis: float = smoothstep(0.12, 0.32, val) * (1.0 - smoothstep(0.72, 0.96, val))
				orb.modulate.a = vis * 0.92
			, 0.0, 1.0, total_dur * 0.92)
			otw.tween_callback(orb.queue_free)
