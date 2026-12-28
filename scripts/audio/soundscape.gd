extends Node
## 铁鸦战记的音乐与音效。场景持有一个实例即可，不改全局总线或任何存档。

const TRACKS := {
	"camp": preload("res://asset/iron/audio/camp.ogg"),
	"battle": preload("res://asset/iron/audio/battle.ogg"),
}
const CUES := {
	"hover": [preload("res://asset/iron/audio/hover.wav")],
	"click": [preload("res://asset/iron/audio/click.wav")],
	"close": [preload("res://asset/iron/audio/close.wav")],
	"equip": [preload("res://asset/iron/audio/equip.wav")],
	"unequip": [preload("res://asset/iron/audio/unequip.wav")],
	"paint": [preload("res://asset/iron/audio/paint.wav")],
	"save": [preload("res://asset/iron/audio/save.wav")],
	"step": [preload("res://asset/iron/audio/step.wav"), preload("res://asset/iron/audio/step_alt.wav")],
	"sword": [preload("res://asset/iron/audio/sword.wav"), preload("res://asset/iron/audio/sword_alt.wav")],
	"hit": [preload("res://asset/iron/audio/hit.wav"), preload("res://asset/iron/audio/hit_alt.wav")],
	"arrow": [preload("res://asset/iron/audio/arrow.wav")],
	"magic": [preload("res://asset/iron/audio/magic.wav")],
	"heal": [preload("res://asset/iron/audio/heal.wav")],
	"shield": [preload("res://asset/iron/audio/shield.wav")],
	"death": [preload("res://asset/iron/audio/death.wav")],
	"combo": [preload("res://asset/iron/audio/combo.wav")],
	"turn": [preload("res://asset/iron/audio/turn.wav")],
	"win": [preload("res://asset/iron/audio/win.wav")],
	"lose": [preload("res://asset/iron/audio/lose.wav")],
}
const GAP_MS := {
	"hover": 76, "click": 32, "paint": 59, "step": 65, "hit": 31, "turn": 93,
	"death": 76, "combo": 76, "win": 650, "lose": 650,
}
const PRIORITY := {
	"hover": 0, "paint": 0, "step": 0, "turn": 0, "combo": 2, "death": 2,
	"save": 2, "win": 3, "lose": 3,
}
const MAX_VOICES := 8
const FADE_SECONDS := 0.90

var _decks := {}
var _mix := {}
var _voices: Array[AudioStreamPlayer] = []
var _last := {}
var _variants := {}
var _random := RandomNumberGenerator.new()
var _scene := "off"
var _music_volume := 0.55
var _sfx_volume := 0.8


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for key in TRACKS:
		var player := AudioStreamPlayer.new()
		player.name = "Music_" + key
		var stream: AudioStreamOggVorbis = TRACKS[key].duplicate()
		stream.loop = true
		player.stream = stream
		player.volume_db = -80
		_decks[key] = player
		_mix[key] = 0.0
		add_child(player)
	for index in MAX_VOICES:
		var player := AudioStreamPlayer.new()
		player.name = "SFX_%d" % index
		_voices.append(player)
		add_child(player)
	_sync_music()


## camp 营地，battle 战斗，off 淡出停播。同场景重复调用不会重头播放。
func music(scene: String) -> void:
	if scene == _scene or (scene != "off" and not TRACKS.has(scene)):
		return
	_scene = scene
	_sync_music()


## 线性音量，0 完全静音。静音保留当前音乐进度，短音效则直接停止。
func set_levels(music_volume: float, sfx_volume: float) -> void:
	_music_volume = clampf(music_volume, 0.0, 1.0)
	_sfx_volume = clampf(sfx_volume, 0.0, 1.0)
	_sync_music()
	for voice in _voices:
		if _sfx_volume == 0.0:
			voice.stop()
		else:
			voice.volume_linear = _sfx_volume


func _sync_music() -> void:
	var transition := false
	for key in _decks:
		var player: AudioStreamPlayer = _decks[key]
		var selected: bool = key == _scene
		if _music_volume == 0.0:
			if selected:
				player.stream_paused = true
			else:
				player.stop()
				_mix[key] = 0.0
			continue
		player.stream_paused = false
		player.volume_linear = _music_volume * sqrt(_mix[key])
		if selected and not player.playing:
			player.play()
		if not selected and _mix[key] == 0.0:
			player.stop()
		transition = transition or _mix[key] != float(selected)
	set_process(transition)


## 双轨等功率交叉淡化。切换途中反向操作时沿现有增益继续，稳定后停止逐帧处理。
func _process(delta: float) -> void:
	var transition := false
	for key in _decks:
		var player: AudioStreamPlayer = _decks[key]
		var target := float(key == _scene)
		_mix[key] = move_toward(_mix[key], target, delta / FADE_SECONDS)
		player.volume_linear = _music_volume * sqrt(_mix[key])
		if _mix[key] == 0.0:
			player.stop()
		transition = transition or _mix[key] != target
	set_process(transition)


## 音效单独限流。相邻脚步、剑击和受击轮换波形，微小音高变化不影响战斗随机数。
func play_sfx(id: String) -> void:
	if id == "guard":
		id = "shield"
	if _sfx_volume == 0.0 or not CUES.has(id):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(id, -1000)) < int(GAP_MS.get(id, 24)):
		return
	var priority: int = PRIORITY.get(id, 1)
	var voice := _voice(priority)
	if voice == null:
		return
	var options: Array = CUES[id]
	var index: int = _variants.get(id, 0)
	_variants[id] = (index + 1) % options.size()
	_last[id] = now
	voice.stop()
	voice.set_meta("priority", priority)
	voice.set_meta("started", now)
	voice.stream = options[index]
	voice.volume_linear = _sfx_volume
	voice.pitch_scale = 1.0
	if options.size() > 1 or id in ["paint", "hover", "click"]:
		voice.pitch_scale = _random.randf_range(0.966, 1.034)
	voice.play()


## 满载时先让出最旧的低优先级声部，避免悬停音截断胜败提示。
func _voice(priority: int) -> AudioStreamPlayer:
	var oldest: AudioStreamPlayer
	for voice in _voices:
		if not voice.playing:
			return voice
		var rank: int = voice.get_meta("priority", 0)
		if rank > priority:
			continue
		if oldest == null or rank < priority or voice.get_meta("started") < oldest.get_meta("started"):
			oldest = voice
			priority = rank
	return oldest
