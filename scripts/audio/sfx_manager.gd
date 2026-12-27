extends Node

signal priority_cue(duration: float)

var _players: Array[AudioStreamPlayer] = []
var _shoot_players: Array[AudioStreamPlayer] = []
# 总预算 24 声部；密集命中只能占用共享池。
const SHARED_VOICES := 11
const SHOOT_VOICES := 8
const BEAM_LOOP_START := 1.0  # effects.py 的第一秒只在点火时播放
var _beam_voice: AudioStreamPlayer
var _hurt_voice: AudioStreamPlayer
var _warning_voice: AudioStreamPlayer
var _break_voice: AudioStreamPlayer
var _elite_voice: AudioStreamPlayer
var _mix_time := 0.0
var _next_play := {}
var _shoot_index: int = 0

# 自动加载脚本会先于新素材的首次导入被解析，等实例创建时再加载音色。
var _stream_shoot: AudioStreamWAV = _effect("shoot")
var _stream_enemy_death: AudioStreamWAV = _effect("enemy_death")
var _stream_elite_death: AudioStreamWAV = _effect("elite_death")
var _stream_shield_hit: AudioStreamWAV = _effect("shield_hit")
var _stream_shield_break: AudioStreamWAV = _effect("shield_break")
var _stream_boss_warning: AudioStreamWAV = _effect("warning")
var _stream_beam_charge: AudioStreamWAV = _effect("beam_charge")
var _stream_beam_fire: AudioStreamWAV = _effect("beam_fire")
var _stream_beam_release: AudioStreamWAV = _effect("beam_release")
var _stream_boss_approach: AudioStreamWAV = _effect("approach")
var _stream_boss_shield_recharge: AudioStreamWAV = _effect("recharge")
var _stream_boss_pulse_lock: AudioStreamWAV = _effect("pulse")
var _stream_boss_pulse_fire: AudioStreamWAV = _effect("boss_pulse_fire")
var _stream_boss_reward: AudioStreamWAV = _effect("reward")
var _stream_transport_approach: AudioStreamWAV = _effect("transport")
var _stream_volley: AudioStreamWAV = _effect("volley")
var _ordinary_shots: Array[AudioStreamWAV] = [_effect("needle"), _effect("shear"), _effect("ring")]
var _claw_shot := _effect("claw")
var _echo_shot := _effect("echo")
var _intercept := _effect("intercept")
var _latch := _effect("latch")
var _relay := _effect("relay")
var _passenger := _effect("passenger")
var _mend := _effect("mend")
var _overdrive := _effect("overdrive")
var _stream_laser: AudioStreamWAV = _effect("laser")
var _stream_player_hurt: AudioStreamWAV = _effect("hurt")
var _stream_ui_confirm: AudioStreamWAV = _effect("confirm")
var _stream_ui_select: AudioStreamWAV = _effect("select")
var _stream_explosion: AudioStreamWAV = _effect("explosion")
var _stream_dash: AudioStreamWAV = _effect("dash")
var _stream_fusion: AudioStreamWAV = _effect("fusion")
var _stream_cannon: AudioStreamWAV = _effect("cannon")
var _stream_mothership: AudioStreamWAV = _effect("mothership")
var _graze_stream: AudioStreamWAV = _effect("graze")
var _hit_streams: Array[AudioStreamWAV] = [
	_effect("hit_0"), _effect("hit_1"),
	_effect("hit_2"), _effect("hit_3"),
]

## 连续命中时逐步升调，中断后回落。
var _combo: int = 0
var _combo_decay_left: float = 0.0
const COMBO_WINDOW: float = 1.2
const COMBO_MAX_PITCH_STEPS: int = 8
const COMBO_PITCH_RATIO: float = 1.0595  ## 每个半音（2^(1/12)）

## 只有本管理器拥有这套音色，与 BGM 一样独立于全局资源缓存。
func _effect(key: String) -> AudioStreamWAV:
	return ResourceLoader.load("res://assets/audio/fx/%s.wav" % key, "AudioStreamWAV",
		ResourceLoader.CACHE_MODE_IGNORE) as AudioStreamWAV

func _ready() -> void:
	_hurt_voice = _new_voice(_stream_player_hurt)
	_warning_voice = _new_voice(_stream_boss_warning)
	_stream_beam_fire.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_stream_beam_fire.loop_begin = roundi(BEAM_LOOP_START * _stream_beam_fire.mix_rate)
	_stream_beam_fire.loop_end = roundi(_stream_beam_fire.get_length() * _stream_beam_fire.mix_rate)
	_beam_voice = _new_voice()
	_break_voice = _new_voice(_stream_shield_break)
	_elite_voice = _new_voice(_stream_elite_death)
	for i in SHARED_VOICES:
		_players.append(_new_voice())
	for i in SHOOT_VOICES:
		_shoot_players.append(_new_voice())

func _new_voice(stream: AudioStream = null) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.stream = stream
	add_child(voice)
	return voice

func _get_available_player(pool: Array[AudioStreamPlayer]) -> AudioStreamPlayer:
	for player in pool:
		if not player.playing:
			return player
	return null

## 进攻窗口试飞保留独立的双音对照样本。
func _generate_tone(freq: float, duration: float, volume: float = 0.3, sample_rate: int = 44100) -> AudioStreamWAV:
	var num_samples := int(duration * sample_rate)
	var data := PackedByteArray()
	data.resize(num_samples * 2)
	var phase := 0.0
	var phase_step: float = freq / sample_rate
	var decay: float = 1.0
	var decay_step: float = 1.0 / num_samples
	for i in num_samples:
		decay = maxf(decay - decay_step * 1.2, 0.0)
		var sv: float = sin(phase * TAU) * volume * decay
		var si: int = clampi(int(sv * 32767), -32768, 32767)
		data[i * 2] = si & 0xFF
		data[i * 2 + 1] = (si >> 8) & 0xFF
		phase = fmod(phase + phase_step, 1.0)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.stereo = false
	stream.mix_rate = 44100
	stream.data = data
	return stream

func _admit(stream: AudioStream, interval: float) -> bool:
	if _mix_time < float(_next_play.get(stream, 0.0)):
		return false
	_next_play[stream] = _mix_time + interval
	return true

func play_shoot() -> void:
	if _admit(_stream_shoot, 0.035):
		_play_shot(_stream_shoot)

func play_laser() -> void:
	_play_shot(_stream_laser)

func play_fusion() -> void:
	_play_stream(_stream_fusion, _players)

func play_cannon(strength: float) -> void:
	# 与炮口亮度共用已经同步的蓄力值，满能时重心下沉。
	var power := clampf(strength, 0.0, 1.0)
	_play_shot(_stream_cannon, lerpf(1.24, 0.88, power), lerpf(-5.0, 0.0, power))

func play_mothership_death() -> void:
	_play_stream(_stream_mothership, _players)

func _play_shot(stream: AudioStreamWAV, pitch := 1.0, gain_db := 1.5) -> void:
	var p := _shoot_players[_shoot_index % _shoot_players.size()]
	_shoot_index += 1
	p.stop()
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = gain_db
	p.play()

func play_enemy_death() -> void:
	if _admit(_stream_enemy_death, 0.055):
		_play_stream(_stream_enemy_death, _players)

func play_shield_hit() -> void:
	if _admit(_stream_shield_hit, 0.055):
		_play_stream(_stream_shield_hit, _players)

func play_enemy_volley() -> void:
	_play_stream(_stream_volley, _players)

func play_ordinary_shot(kind: int, sentry: bool, follow_up: bool) -> void:
	var clip := _ordinary_shots[kind]
	if sentry:
		clip = _claw_shot if kind == 1 else _echo_shot
	# 一批只响一次。密集阵型同音色合并，给受击、拾取与截击留出空间。
	if _admit(clip, 0.11):
		_play_stream(clip, _players, 1.19 if follow_up else 1.0)

func play_intercept() -> void:
	if _admit(_intercept, 0.14):
		_play_stream(_intercept, _players)

func play_latch() -> void:
	if _admit(_latch, .055):
		_play_stream(_latch, _players)

func play_relay(step: int) -> void:
	_play_stream(_relay, _players, [1.0, 1.1892, 1.4983][clampi(step, 1, 3) - 1])

func play_passenger() -> void:
	_play_stream(_passenger, _players)

func play_supply(overdrive: bool) -> void:
	_play_stream(_overdrive if overdrive else _mend, _players)

func play_shield_break() -> void:
	_break_voice.play()

func play_elite_death() -> void:
	_elite_voice.play()

func play_boss_warning() -> void:
	_play_priority_warning(_stream_boss_warning)

func charge_boss_beam(age: float) -> void:
	if age < _stream_beam_charge.get_length():
		_beam_voice.stream = _stream_beam_charge
		_beam_voice.play(maxf(0.0, age))

func fire_boss_beam(age: float, ignition: bool) -> void:
	_beam_voice.stream = _stream_beam_fire
	if ignition:
		_beam_voice.play()
		priority_cue.emit(0.48)
	else:
		# 快照只恢复持续声。即使还在推进第一秒，也不补播一次爆发。
		var period := _stream_beam_fire.get_length() - BEAM_LOOP_START
		_beam_voice.play(BEAM_LOOP_START + fposmod(age - BEAM_LOOP_START, period))

func release_boss_beam() -> void:
	_beam_voice.stream = _stream_beam_release
	_beam_voice.play()

func stop_boss_beam() -> void:
	_beam_voice.stop()
	if _warning_voice.stream == _stream_boss_warning:
		_warning_voice.stop()

func play_boss_approach() -> void:
	_play_priority_warning(_stream_boss_approach)

func play_boss_shield_recharge() -> void:
	_play_stream(_stream_boss_shield_recharge, _players)

func play_boss_pulse_lock() -> void:
	_play_stream(_stream_boss_pulse_lock, _players)

func play_boss_pulse_fire() -> void:
	# 定向脉冲和持续激光互斥，短炮也能避开普通命中声部的限额。
	_beam_voice.stream = _stream_boss_pulse_fire
	_beam_voice.play()

func play_first_boss_reward() -> void:
	_play_stream(_stream_boss_reward, _players)

func play_transport_approach() -> void:
	_play_stream(_stream_transport_approach, _players)

func stop_first_boss_reward() -> void:
	for voice in _players:
		if voice.playing and voice.stream == _stream_boss_reward:
			voice.stop()

func stop_boss_pulse_lock() -> void:
	for voice in _players:
		if voice.playing and voice.stream == _stream_boss_pulse_lock:
			voice.stop()

func stop_first_boss_cues(include_break := false) -> void:
	stop_boss_pulse_lock()
	for voice in _players:
		if voice.playing and voice.stream == _stream_boss_shield_recharge:
			voice.stop()
	if include_break:
		_break_voice.stop()

## 声部属于全局节点。离场时清掉残响和限频状态，避免下一局沿用上局的声音。
func stop_all() -> void:
	for voice: AudioStreamPlayer in get_children():
		voice.stop()
	_next_play.clear()
	reset_combo()

func _play_priority_warning(stream: AudioStreamWAV) -> void:
	_warning_voice.stream = stream
	_warning_voice.play()
	priority_cue.emit(stream.get_length())

func play_player_hurt() -> void:
	_hurt_voice.play()
	priority_cue.emit(_stream_player_hurt.get_length())

func play_ui_confirm() -> void:
	_play_stream(_stream_ui_confirm, _players)

func play_ui_select() -> void:
	_play_stream(_stream_ui_select, _players)

func play_explosion() -> void:
	_play_stream(_stream_explosion, _players)


func play_dash() -> void:
	_play_stream(_stream_dash, _players)


## 随层数升调，保留与主炮不同的音区。
func play_graze_tick(stacks: int) -> void:
	if _graze_stream == null:
		return
	var pitch: float = pow(COMBO_PITCH_RATIO, float(clampi(stacks, 0, 16)))
	_play_stream(_graze_stream, _players, pitch)


## 命中确认音。intensity 0~1 决定档位，并按连击数整体升调。
##
## 连击升调是性价比最高的一行反馈：玩家不需要看数字，只听音高就能感觉到
## "连着呢"。窗口 1.2 秒，断了就从头再来。
func play_hit_confirm(intensity: float = 0.2) -> void:
	if _hit_streams.is_empty() or not _admit(_hit_streams[0], 0.055):
		return
	_combo = _combo + 1 if _combo_decay_left > 0.0 else 1
	_combo_decay_left = COMBO_WINDOW
	var idx: int = clampi(int(round(intensity * float(_hit_streams.size() - 1))), 0,
		_hit_streams.size() - 1)
	var stream: AudioStreamWAV = _hit_streams[idx]
	var pitch: float = pow(COMBO_PITCH_RATIO,
		float(mini(_combo - 1, COMBO_MAX_PITCH_STEPS)))
	_play_stream(stream, _players, pitch)


## 带音高倍率播放，pitch > 1 升调。
func _play_stream(stream: AudioStreamWAV, pool: Array[AudioStreamPlayer],
		pitch: float = 1.0) -> void:
	if pool.is_empty() or stream == null:
		return
	var p := _get_available_player(pool)
	if p == null:
		return
	p.stream = stream
	p.pitch_scale = pitch
	p.play()


func _process(delta: float) -> void:
	_mix_time += delta
	if _combo_decay_left > 0.0:
		_combo_decay_left -= delta
		if _combo_decay_left <= 0.0:
			_combo = 0


## 重置连击（玩家受击 / 死亡时调用，避免"挨打了还在爽"的错觉）
func reset_combo() -> void:
	_combo = 0
	_combo_decay_left = 0.0
