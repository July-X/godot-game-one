extends Node

var _passed := 0
var _failed := 0

func _ready() -> void:
	Engine.max_fps = 60
	call_deferred("_run")

func _run() -> void:
	await get_tree().process_frame
	BGM.play_title()
	var player: AudioStreamPlayer = BGM._bgm_player
	_check("title_starts", await _wait_for_full_gain() and player.stream == BGM._title)
	var playback := player.get_stream_playback()
	BGM.play_title()
	_check("lobby_keeps_title_cursor", playback != null and player.get_stream_playback() == playback)
	BGM.play_bgm()
	var settled := await _wait_for_full_gain()
	_check("one_cruise_voice", BGM.get_child_count() == 1 and player.max_polyphony == 1
		and player.playing and player.stream == BGM._cruise and settled,
		"players=%d playing=%s cruise=%s gain=%.3f" % [BGM.get_child_count(), player.playing, player.stream == BGM._cruise, BGM._track_gain])
	playback = player.get_stream_playback()
	BGM.play_bgm()
	_check("duplicate_phase_keeps_cursor", player.get_stream_playback() == playback)
	BGM.set_pressure(1)
	await _wait(.55)
	_check("combat_lifts_drums_in_place", absf(BGM._cruise.get_sync_stream_volume(1)) < .01
		and player.get_stream_playback() == playback and is_zero_approx(BGM._cruise.get_sync_stream_volume(0)))
	BGM.set_pressure(0)
	await _wait(.25)
	_check("eases_out_between_bursts", BGM._pulse > .5 and BGM._pulse < 1)
	await _wait(1.25)
	_check("quiet_keeps_same_clock", BGM._cruise.get_sync_stream_volume(1) <= -79.9
		and player.get_stream_playback() == playback)

	BGM.play_boss_bgm()
	# 固定推进淡出的一部分，避免宿主一帧抖动跨过真正切流的边界。
	BGM._transition.pause()
	BGM._transition.custom_step(BGM.FADE_OUT * 0.5)
	var partial_fade: bool = BGM._track_gain > 0.0 and BGM._track_gain < 1.0
	BGM.play_bgm()
	settled = await _wait_for_full_gain()
	_check("interrupted_switch_recovers_without_restart", partial_fade and player.get_stream_playback() == playback
		and player.stream == BGM._cruise and settled,
		"same_voice=%s gain=%.3f" % [player.get_stream_playback() == playback, BGM._track_gain])
	BGM.play_boss_bgm()
	settled = await _wait_for_full_gain()
	_check("boss_has_its_own_loop", player.stream == BGM._boss and player.playing and settled)
	var lengths := {"title": 40, "cruise": 64, "boss": 40}
	for stage: String in lengths:
		var loop := BGM._title
		if stage != "title":
			var score: AudioStreamSynchronized = BGM.get("_" + stage)
			loop = score.get_sync_stream(0)
			var pulse: AudioStreamWAV = score.get_sync_stream(1)
			_check(stage + "_pulse_in_phase", score.stream_count == 2 and pulse.stereo and pulse.mix_rate == 44100
				and pulse.loop_mode == AudioStreamWAV.LOOP_FORWARD and pulse.loop_begin == 0
				and pulse.loop_end * (8 if stage == "cruise" else 6) == loop.loop_end)
		_check(stage + "_whole_loop", loop.loop_mode == AudioStreamWAV.LOOP_FORWARD and loop.loop_begin == 0
			and loop.loop_end == lengths[stage] * 44100 and loop.mix_rate == 44100 and loop.stereo)

	player.seek(player.stream.get_length() - 0.28)
	await _wait(0.07)
	playback = player.get_stream_playback()
	await _wait(0.46)
	var position := player.get_playback_position()
	_check("engine_loops_without_new_voice", player.playing and player.get_stream_playback() == playback
		and position > 0.0 and position < 0.75, "position=%.3f" % position)

	var warning_gain: float = SFX._warning_voice.volume_db
	var hurt_gain: float = SFX._hurt_voice.volume_db
	BGM.set_pressure(1)
	await _wait(.55)
	SFX.play_boss_warning()
	await _wait(0.09)
	_check("laser_warning_ducks_music", SFX._warning_voice.playing and player.volume_db < -5.8
		and is_zero_approx(BGM._boss.get_sync_stream_volume(1)))
	SFX.play_player_hurt()
	_check("priority_sfx_stays_at_original_gain", SFX._hurt_voice.playing
		and SFX._warning_voice.volume_db == warning_gain and SFX._hurt_voice.volume_db == hurt_gain)
	await _wait(0.27)
	_check("overlap_does_not_end_duck_early", player.volume_db < -5.8)
	await _wait(0.55)
	_check("full_music_level_restored", absf(player.volume_db) < 0.01)
	await _test_beam_audio(player)
	SFX.play_player_hurt()
	await _wait(0.07)
	_check("player_damage_also_ducks_music", player.volume_db < -5.8)
	BGM.play_bgm()
	BGM.stop_bgm()
	await _wait(0.62)
	_check("stop_cancels_both_pending_fades", not player.playing and BGM._target_stream == null and BGM._duck_db == 0.0)
	_test_dash_audio()
	_test_fusion_audio()
	_test_ordinary_audio()
	_test_job_audio()
	await preload("res://tests/audio_drain.gd").finish(get_tree())
	print("[MUSIC] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	get_tree().quit(int(_failed > 0))

func _test_beam_audio(music: AudioStreamPlayer) -> void:
	SFX.fire_boss_beam(0, true)
	var beam: AudioStreamPlayer = SFX._beam_voice
	var first := beam.get_stream_playback()
	for i in 24:
		SFX.play_shoot()
		SFX.play_laser()
		SFX.play_enemy_volley()
	await _wait(.08)
	_check("ignition_survives_busy_mix", first != null and beam.get_stream_playback() == first
		and music.volume_db < -5.8)
	# 跨过循环边界后，播放位置必须绕过第一秒的点火声。
	beam.seek(beam.stream.get_length() - .12)
	var loop_playback := beam.get_stream_playback()
	await _wait(.36)
	var cursor := beam.get_playback_position()
	_check("flame_loops_without_ignition", beam.playing and loop_playback == beam.get_stream_playback()
		and cursor >= 1.0 and cursor < 1.7, str(cursor))
	await _wait(.55)
	SFX.fire_boss_beam(.25, false)
	await _wait(.08)
	_check("restore_without_ignition_or_duck", beam.playing and beam.get_playback_position() >= 1.0
		and absf(music.volume_db) < .01)
	SFX.stop_boss_beam()
	_check("beam_stops_immediately", not beam.playing)

func _test_dash_audio() -> void:
	# 覆盖真实导入设置，防止风尾被裁掉、混成单声道或被误设为循环。
	var dash: AudioStreamWAV = SFX._stream_dash
	_check("dash_is_short_stereo_pass", dash != null and dash.stereo
		and dash.loop_mode == AudioStreamWAV.LOOP_DISABLED and absf(dash.get_length() - .32) < .01)
	SFX.play_dash()
	_check("dash_plays_at_authored_pitch", SFX._players.any(func(voice: AudioStreamPlayer):
		return voice.playing and voice.stream == dash and is_equal_approx(voice.pitch_scale, 1.0)))

func _test_fusion_audio() -> void:
	SFX.play_fusion()
	_check("fusion_has_its_own_cue", SFX._players.any(func(voice: AudioStreamPlayer):
		return voice.playing and voice.stream == SFX._stream_fusion))
	var index: int = SFX._shoot_index % SFX.SHOOT_VOICES
	var light: AudioStreamPlayer = SFX._shoot_players[index]
	SFX.play_cannon(0.35)
	SFX.play_cannon(1.0)
	var full: AudioStreamPlayer = SFX._shoot_players[(index + 1) % SFX.SHOOT_VOICES]
	_check("full_cannon_is_deeper_and_louder", light.stream == SFX._stream_cannon
		and full.stream == light.stream and full.pitch_scale < light.pitch_scale
		and full.volume_db > light.volume_db)
	for i in SFX.SHOOT_VOICES - 1:
		SFX.play_laser()
	_check("reused_voice_resets_pitch_and_gain", light.stream == SFX._stream_laser
		and light.pitch_scale == 1.0 and is_equal_approx(light.volume_db, 1.5))
	SFX.stop_all()
	_check("exit_releases_all_voices", SFX.get_child_count() == 24
		and not SFX.get_children().any(func(voice: AudioStreamPlayer): return voice.playing))

func _test_ordinary_audio() -> void:
	var clips := SFX._ordinary_shots.duplicate()
	clips.append_array([SFX._claw_shot, SFX._echo_shot, SFX._intercept])
	for i in 3:
		for kind in 3:
			SFX.play_ordinary_shot(kind, false, false)
		SFX.play_ordinary_shot(1, true, false)
		SFX.play_ordinary_shot(2, true, false)
		SFX.play_intercept()
	var heard := {}
	var voices := 0
	for voice: AudioStreamPlayer in SFX._players:
		if voice.playing:
			heard[voice.stream] = true
			voices += 1
	_check("six_distinct_short_cues", heard.size() == 6 and clips.all(func(clip: AudioStreamWAV):
		return (clip != null and clip.stereo and clip.loop_mode == AudioStreamWAV.LOOP_DISABLED
			and clip.get_length() > 0.09 and clip.get_length() < 0.35 and heard.has(clip))))
	_check("overlapping_volleys_share_one_voice_per_cue", voices == 6)
	SFX.stop_all()
	SFX.play_ordinary_shot(2, true, true)
	_check("echo_answer_uses_higher_pitch", SFX._players.any(func(voice: AudioStreamPlayer):
		return voice.playing and voice.stream == SFX._echo_shot and is_equal_approx(voice.pitch_scale, 1.19)))
	SFX.stop_all()

func _test_job_audio() -> void:
	SFX.play_latch()
	SFX.play_latch()
	SFX.play_passenger()
	SFX.play_supply(false)
	SFX.play_supply(true)
	for index in range(1, 4):
		SFX.play_relay(index)
	var heard := {}
	var tones := []
	for voice: AudioStreamPlayer in SFX._players:
		if voice.playing:
			heard[voice.stream] = heard.get(voice.stream, 0) + 1
			if voice.stream == SFX._relay:
				tones.append(voice.pitch_scale)
	_check("five_job_cues_and_latch_limit", heard.size() == 5 and heard.get(SFX._latch, 0) == 1
		and heard.keys().all(func(clip: AudioStreamWAV):
			return clip.stereo and clip.loop_mode == AudioStreamWAV.LOOP_DISABLED and clip.get_length() < .56))
	_check("three_rising_gates", tones.size() == 3 and tones[0] < tones[1] and tones[1] < tones[2])
	SFX.stop_all()

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _wait_for_full_gain() -> bool:
	var deadline := Time.get_ticks_msec() + 2000
	while BGM._transition.is_running() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return is_equal_approx(BGM._track_gain, 1.0)

func _check(name: String, ok: bool, detail := "") -> void:
	print("[MUSIC] %s pass=%s %s" % [name, ok, detail])
	_passed += int(ok)
	_failed += int(not ok)
