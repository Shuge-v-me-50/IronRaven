extends RefCounted
## 工坊的无画面试战。每帧至多提交一批，单次复杂寻路也不会占用界面线程。
## 独立对局只由后台任务推进，界面始终读取上一批结算后的快照。

const Encounter := preload("res://scripts/combat/encounter.gd")
const Progress := preload("res://scripts/content/progress.gd")
const ACTION_CAP := 1000
const BATCH_USEC := 5000
const BATCH_STEPS := 12

var status := "running"
var reason := ""
var actions := 0
var clock := 0
var kills := 0
var combos := 0
var survivors := [[], []]
var leaders := []

var _flow := Encounter.new()
var _task := -1
var _cap := ACTION_CAP
var _last_frame := -1
var _last_clock := 0


func _init(map: Dictionary, db, cap := ACTION_CAP) -> void:
	_cap = clampi(cap, 1, ACTION_CAP)
	_flow.start({"map": map, "test": true}, db, Progress.new(db, ""))
	if _flow.error != "":
		status = "error"
		reason = _flow.error
		return
	_flow.set_auto(true)
	_snapshot()


func advance() -> void:
	if status != "running" or _last_frame == Engine.get_process_frames():
		return
	_last_frame = Engine.get_process_frames()
	if collect() and status == "running":
		_task = WorkerThreadPool.add_task(_batch, false, "Workshop battle")


func pending() -> bool:
	return _task != -1


func _batch() -> void:
	var deadline := Time.get_ticks_usec() + BATCH_USEC
	for i in BATCH_STEPS:
		_flow.step(1.0)
		if not _flow.busy:
			_flow.error = "本次行动无法结算，请检查单位和技能设置"
			return
		if not _flow.sim.moved:
			_last_clock = _flow.sim.clock if _flow.sim.result != "" else _flow.stamp
		_flow.settle()
		if _flow.stalemate or _flow.sim.result != "" or _completed() >= _cap:
			return
		if Time.get_ticks_usec() >= deadline:
			return


func _completed() -> int:
	# 战斗未结束时 turn 指向下一次行动。一次行动内的移动、攻击只合计一次。
	return _flow.sim.turn - int(_flow.sim.result == "")


## 正常逐帧检查，不等待后台。仅在整个编辑页退出树时同步回收最后一批。
func collect(wait := false) -> bool:
	if not pending():
		return true
	if not wait and not WorkerThreadPool.is_task_completed(_task):
		return false
	var result := WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_snapshot()
	if result != OK or _flow.error != "":
		status = "error"
		reason = _flow.error if _flow.error != "" else "无法完成推演，请重试"
	elif _flow.sim.result != "":
		status = _flow.sim.result
		reason = _flow.sim.reason
	elif _flow.stalemate:
		status = "stalemate"
		reason = "双方位置与生命持续不变，请检查通路和射程"
	elif actions >= _cap:
		status = "capped"
		reason = "达到推演上限 %d 次行动，尚未决出胜负" % _cap
	return true


func _snapshot() -> void:
	actions = _completed()
	clock = _last_clock
	kills = _flow.kills
	combos = _flow.combo_count
	survivors = [[], []]
	leaders = []
	for unit in _flow.sim.units.values():
		if unit.hp > 0:
			survivors[unit.side].append({"id": unit.id, "hp": unit.hp, "pos": unit.pos})
		if unit.side == 1 and unit.leader:
			leaders.append({"id": unit.id, "hp": unit.hp})
