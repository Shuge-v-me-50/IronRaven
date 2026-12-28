extends SceneTree
## 无头验证导入资源、交叉淡化、音量、触发限制和满载抢占。

const Soundscape := preload("res://scripts/audio/soundscape.gd")
var failed: Array[String] = []
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failed.append(description)


func _run() -> void:
	var node := Soundscape.new()
	node.music("camp")
	node.set_levels(0, 0)
	root.add_child(node)
	var camp: AudioStreamPlayer = node.get_node("Music_camp")
	var battle: AudioStreamPlayer = node.get_node("Music_battle")
	check(not camp.playing and not battle.playing, "启动静音")
	check(camp.stream.loop and battle.stream.loop, "音乐未设循环")
	check(is_equal_approx(camp.stream.get_length(), 86.4), "营地长度")
	check(is_equal_approx(battle.stream.get_length(), 100.8), "战场长度")
	node.play_sfx("click")
	check(_count(node) == 0, "静音时触发短音效")
	node.set_levels(0.6, 0.8)
	check(camp.playing and not battle.playing, "取消静音后未播放原有场景")
	node._process(1.0)
	check(is_equal_approx(camp.volume_linear, 0.6), "营地目标音量")
	check(not node.is_processing(), "淡入后未停止逐帧处理")
	await create_timer(0.085).timeout
	var position := camp.get_playback_position()
	node.music("camp")
	check(camp.get_playback_position() >= position, "选中同场景时重启")
	await _check_wrap(camp)
	node.music("battle")
	node._process(Soundscape.FADE_SECONDS * 0.5)
	check(camp.playing and battle.playing, "交叉淡化需要双轨")
	check(is_equal_approx(camp.volume_linear, battle.volume_linear), "交叉淡化中点")
	node.music("camp")
	node._process(1.0)
	check(camp.playing and not battle.playing, "过渡途中回切")
	node.set_levels(0, 1)
	check(camp.stream_paused, "音乐静音时暂停")
	node.music("battle")
	node.set_levels(2, 0.5)
	node._process(1.0)
	check(not camp.playing and battle.playing and is_equal_approx(battle.volume_linear, 1),
		"静音中切换场景与音量截断")
	await _check_wrap(battle)
	node.music("off")
	node._process(1.0)
	check(not camp.playing and not battle.playing, "音乐淡出后停播")
	node.play_sfx("invalid")
	check(_count(node) == 0, "未知 ID 应忽略")
	var sources := 0
	for id in Soundscape.CUES:
		for stream in Soundscape.CUES[id]:
			sources += 1
			check(stream.get_length() > 0.02 and stream.get_length() < 3.0, "无效音效 " + id)
		node.play_sfx(id)
		var voice: AudioStreamPlayer = node.get_node("SFX_0")
		check(voice.playing and voice.stream == Soundscape.CUES[id][0], "未播放 " + id)
		check(is_equal_approx(voice.volume_linear, 0.5), "音效音量 " + id)
		node.play_sfx(id)
		check(_count(node) == 1, "重复触发未受限制 " + id)
		node.set_levels(1, 0)
		check(_count(node) == 0, "静音未中断 " + id)
		node.set_levels(1, 0.5)
	check(sources == 22, "短音效总量")
	node._last.clear()
	node.play_sfx("guard")
	var first: AudioStreamPlayer = node.get_node("SFX_0")
	check(first.stream == Soundscape.CUES.shield[0], "守备音效别名")
	node.play_sfx("step")
	var second: AudioStreamPlayer = node.get_node("SFX_1")
	check(second.stream == Soundscape.CUES.step[1], "未交替脚步")
	node.set_levels(1, 0)
	node.set_levels(1, 1)
	node._last.clear()
	for cue in ["win", "step", "turn", "hover", "paint", "sword", "heal", "death", "hit", "close"]:
		node.play_sfx(cue)
	check(_count(node) == Soundscape.MAX_VOICES, "音效并发上限")
	check(first.stream == Soundscape.CUES.win[0] and first.playing, "低优先级抢占胜利提示")
	node.set_levels(0.5, 0.28)
	check(is_equal_approx(first.volume_linear, 0.28), "正在播放的音效音量未更新")
	for message in failed:
		push_error(message)
	print("AUDIO streams=%d checks=%d failures=%d" % [sources + 2, checks, failed.size()])
	node.queue_free()
	# 最后一帧触发了多组并发音效，给混音线程留出释放播放句柄的时间。
	await create_timer(0.16).timeout
	quit(0 if failed.is_empty() else 1)


func _count(node: Soundscape) -> int:
	var result := 0
	for i in Soundscape.MAX_VOICES:
		if node.get_node("SFX_%d" % i).playing:
			result += 1
	return result


func _check_wrap(player: AudioStreamPlayer) -> void:
	var end := player.stream.get_length()
	player.seek(end - 0.085)
	await create_timer(0.25).timeout
	check(player.playing and player.get_playback_position() < 1.0, player.name + " 未能跨越循环点")
