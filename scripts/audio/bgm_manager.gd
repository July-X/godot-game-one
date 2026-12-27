extends Node
## 主曲和鼓点共用一个播放时钟。预警和过场影响两轨，交火密度只推拉鼓点。

const FADE_OUT := 0.16
const FADE_IN := 0.34
const DUCK_DB := -6.0
const DUCK_ATTACK := 0.025
const DUCK_RELEASE := 0.32
const PULSE_IN := .42
const PULSE_OUT := 1.35
const QUIET := -80.0

var _title: AudioStreamWAV
var _cruise: AudioStreamSynchronized
var _boss: AudioStreamSynchronized
var _bgm_player: AudioStreamPlayer
var _target_stream: AudioStream
var _pressure := 0.0
var _pulse := 0.0
var _transition: Tween
var _duck: Tween
var _track_gain := 0.0
var _duck_db := 0.0
var _duck_hold := 0.0

func _ready() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.max_polyphony = 1
	add_child(_bgm_player)
	_update_volume()
	_title = _load_loop("res://assets/audio/title-softlead-loop.wav")
	_cruise = _load_combat("cruise")
	_boss = _load_combat("boss")
	SFX.priority_cue.connect(_duck_for)
	set_process(false)

func _load_combat(stage: String) -> AudioStreamSynchronized:
	var score := AudioStreamSynchronized.new()
	score.stream_count = 2
	score.set_sync_stream(0, _load_loop("res://assets/audio/%s-softlead-loop.wav" % stage))
	score.set_sync_stream(1, _load_loop("res://assets/audio/%s-pulse-loop.wav" % stage))
	score.set_sync_stream_volume(1, QUIET)
	return score

func set_pressure(value: float) -> void:
	if _target_stream is AudioStreamSynchronized:
		_pressure = clampf(value, 0, 1)

func _process(delta: float) -> void:
	if _pressure == _pulse:
		return
	_pulse = move_toward(_pulse, _pressure, delta / (PULSE_IN if _pressure > _pulse else PULSE_OUT))
	var score := _bgm_player.stream as AudioStreamSynchronized
	score.set_sync_stream_volume(1, linear_to_db(maxf(_pulse, .0001)))

func _load_loop(path: String) -> AudioStreamWAV:
	# 循环标记只属于战斗音乐播放器，避免修改同一资源的共享状态。
	var stream := ResourceLoader.load(path, "AudioStreamWAV", ResourceLoader.CACHE_MODE_IGNORE) as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	return stream

## 首页与大厅使用同一条声轨，来回切换保留播放位置。
func play_title() -> void:
	_select(_title)

func play_bgm() -> void:
	_select(_cruise)

func play_boss_bgm() -> void:
	_select(_boss)

func _select(stream: AudioStream) -> void:
	if _target_stream == stream:
		return
	_target_stream = stream
	_pressure = 0.0
	if _transition:
		_transition.kill()
	_transition = create_tween().set_ignore_time_scale().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if _bgm_player.playing and _bgm_player.stream != stream:
		_transition.tween_method(_set_track_gain, _track_gain, 0.0, FADE_OUT)
		_transition.tween_callback(_play_stream.bind(stream))
		_transition.tween_method(_set_track_gain, 0.0, 1.0, FADE_IN)
	else:
		if not _bgm_player.playing:
			_play_stream(stream)
		_transition.tween_method(_set_track_gain, _track_gain, 1.0, FADE_IN)

func _play_stream(stream: AudioStream) -> void:
	_bgm_player.stop()
	_pulse = 0.0
	set_process(stream is AudioStreamSynchronized)
	if stream is AudioStreamSynchronized:
		stream.set_sync_stream_volume(1, QUIET)
	_bgm_player.stream = stream
	_bgm_player.play()

func _duck_for(duration: float) -> void:
	if _target_stream == null:
		return
	var remaining := 0.0
	if _duck and _duck.is_running():
		remaining = _duck_hold + DUCK_ATTACK - _duck.get_total_elapsed_time()
		_duck.kill()
	_duck_hold = maxf(duration, remaining)
	_duck = create_tween().set_ignore_time_scale().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_duck.tween_method(_set_duck, _duck_db, DUCK_DB, DUCK_ATTACK)
	_duck.tween_interval(_duck_hold)
	_duck.tween_method(_set_duck, DUCK_DB, 0.0, DUCK_RELEASE)

func _set_track_gain(gain: float) -> void:
	_track_gain = gain
	_update_volume()

func _set_duck(db: float) -> void:
	_duck_db = db
	_update_volume()

func _update_volume() -> void:
	_bgm_player.volume_db = linear_to_db(maxf(_track_gain, 0.0001)) + _duck_db

func stop_bgm() -> void:
	set_process(false)
	_pressure = 0.0
	_pulse = 0.0
	if _transition:
		_transition.kill()
	if _duck:
		_duck.kill()
	_bgm_player.stop()
	_bgm_player.stream = null
	_target_stream = null
	_track_gain = 0.0
	_duck_db = 0.0
	_duck_hold = 0.0
	_update_volume()
