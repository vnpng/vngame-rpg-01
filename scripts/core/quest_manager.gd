class_name QuestManager
extends Node

signal quest_updated
signal victory_triggered
signal autosave_requested
signal toast_requested(text: String, color: Color)

const GameDataScript = preload("res://scripts/core/game_data.gd")

const MAIN_FLAGS: Array[String] = ["terminal_on", "power_installed", "captain_key", "boss_defeated", "central_core_installed"]
const MAIN_INFO: Array[Dictionary] = [
	{"key": "terminal_on", "title": "修复缝补站信号终端", "desc": "回缝补站靠近信号终端按 E。可用 1 个维修包或 20 废料修复。", "landmark": "base_terminal"},
	{"key": "power_installed", "title": "寻找能源组件", "desc": "前往废料旷野的变电站控制箱（地图金色标记）取得能源组件。", "landmark": "power_box"},
	{"key": "captain_key", "title": "夺取医院通行密钥", "desc": "攻入东侧赤锈营地，击败赤锈队长取得密钥。可先清理外围守卫。", "landmark": "captain_pos"},
	{"key": "boss_defeated", "title": "攻入装配医院，击败装配监工", "desc": "携带密钥在东北医院南门按 E 解除屏障；击毁监工躯干暴露芯核或先打断其手臂削弱火力。", "landmark": "hospital_gate"},
	{"key": "central_core_installed", "title": "带回中枢芯核并上传", "desc": "回到缝补站信号终端按 E，将中枢芯核接入缝补站网络。", "landmark": "base_terminal"},
]

var flags: Dictionary = {}
var world_flags: Dictionary = {}
var side: Dictionary = {}
var stats: Dictionary = {}

func _init() -> void:
	reset()

func reset() -> void:
	flags.clear()
	for k in MAIN_FLAGS:
		flags[k] = false
	world_flags = {
		"hospital_open": false,
		"free_clinic_used": false,
		"doctor_discount": false,
		"merchant_discount": false,
		"lingqi_rescued": false,
		"beacons_unlocked": false,
		"victory_achieved": false,
		"power_box_looted": false,
		"beacons_active": {"base": true, "wastes": false, "camp": false, "hospital": false},
	}
	side = {
		"medic_box": {"done": false},
		"rescue_lingqi": {"done": false},
		"camp_bounty": {"done": false, "kills": 0},
	}
	stats = {
		"kills": 0,
		"bandit_kills_total": 0,
		"limbs_replaced": 0,
		"limbs_detached": 0,
		"boss_kills": 0,
	}
	emit_signal("quest_updated")

func main_step_index() -> int:
	for i in range(MAIN_FLAGS.size()):
		if not bool(flags.get(MAIN_FLAGS[i], false)):
			return i
	return MAIN_FLAGS.size()

func main_progress() -> int:
	var c := 0
	for k in MAIN_FLAGS:
		if bool(flags.get(k, false)):
			c += 1
	return c

func is_main_complete() -> bool:
	return main_progress() == MAIN_FLAGS.size()

func current_objective() -> Dictionary:
	var idx := main_step_index()
	if idx >= MAIN_INFO.size():
		return {
			"key": "free_explore",
			"title": "荒原新秩序 · 自由探索",
			"desc": "缝补站信号已覆盖荒原。你可以继续收集原型义体、完成后备队员换装或探索隐藏补给箱。",
			"landmark": "base_terminal",
			"pos": objective_position(),
		}
	var d: Dictionary = MAIN_INFO[idx].duplicate(true)
	d["pos"] = objective_position()
	return d

func objective_position() -> Vector2:
	GameDataScript.ensure_loaded()
	var idx := main_step_index()
	var lm := "base_terminal"
	if idx < MAIN_INFO.size():
		lm = str(MAIN_INFO[idx]["landmark"])
	if lm == "hospital_gate" and bool(world_flags.get("hospital_open", false)):
		lm = "boss_pos"
	var arr: Array = GameDataScript.balance.get("landmarks", {}).get(lm, [1050, 3400])
	return Vector2(float(arr[0]), float(arr[1]))

func repair_terminal(party_invs: Array, wallet: Dictionary) -> Dictionary:
	if bool(flags["terminal_on"]):
		return _result(false, "信号终端已经在运转", 0)
	var paid_with := "repair_kit"
	if _party_count(party_invs, "repair_kit") > 0:
		_party_consume(party_invs, "repair_kit", 1)
	elif int(wallet.get("scrap", 0)) >= 20:
		wallet["scrap"] = int(wallet["scrap"]) - 20
		paid_with = "scrap"
	else:
		return _result(false, "修复终端需要 1 个维修包或 20 废料", 0)
	flags["terminal_on"] = true
	world_flags["beacons_unlocked"] = true
	(world_flags["beacons_active"] as Dictionary)["base"] = true
	_notify("信号终端重新亮起！已解锁四区域信标快行，阿岚愿意免费加入小队。", Color(0.31, 0.88, 0.78))
	emit_signal("autosave_requested")
	return _result(true, "终端修复完成（消耗 " + ("1 维修包" if paid_with == "repair_kit" else "20 废料") + "）", 80)

func loot_power_box(party_invs: Array) -> Dictionary:
	return power_component_found(party_invs)

func power_component_found(party_invs: Array) -> Dictionary:
	if bool(flags["power_installed"]):
		return _result(false, "能源组件已接入缝补站电网", 0)
	world_flags["power_box_looted"] = true
	if _party_count(party_invs, "energy_cell") <= 0:
		_party_add(party_invs, "energy_cell", 1)
	flags["power_installed"] = true
	_notify("取得能源组件！其备用电容已恢复缝补站远程信标。", Color(0.95, 0.78, 0.30))
	emit_signal("autosave_requested")
	return _result(true, "能源组件回收成功", 120)

func on_enemy_killed(arch: Dictionary, _persistent_id: String, party_invs: Array) -> Dictionary:
	stats["kills"] = int(stats.get("kills", 0)) + 1
	var id := str(arch.get("id", ""))
	if str(arch.get("team", "")) == "bandit":
		stats["bandit_kills_total"] = int(stats.get("bandit_kills_total", 0)) + 1
		side["camp_bounty"]["kills"] = int(side["camp_bounty"].get("kills", 0)) + 1
		emit_signal("quest_updated")
	if id == "captain":
		world_flags["captain_dead"] = true
		if _party_count(party_invs, "hospital_key") <= 0:
			_party_add(party_invs, "hospital_key", 1)
		if not bool(flags["captain_key"]):
			flags["captain_key"] = true
			_notify("赤锈队长倒下！已获得医院通行密钥，任务奖励 180 经验。", Color(0.96, 0.66, 0.30))
			emit_signal("autosave_requested")
			return _result(true, "取得医院通行密钥", 180, {"milestone_hit": true})
		return _result(true, "赤锈队长已被击败", 0, {"milestone_hit": true})
	if id == "boss":
		return on_boss_killed(party_invs)
	return _result(true, "", int(arch.get("xp", 25)))

func on_boss_killed(party_invs: Array) -> Dictionary:
	if _party_count(party_invs, "central_core") <= 0:
		_party_add(party_invs, "central_core", 1)
	if bool(flags["boss_defeated"]):
		return _result(false, "装配监工已被击败", 0, {"milestone_hit": true})
	flags["boss_defeated"] = true
	stats["boss_kills"] = int(stats.get("boss_kills", 0)) + 1
	_notify("装配监工倒下，中枢芯核已回收！回缝补站信号终端完成最后一步。", Color(0.45, 0.94, 0.85))
	emit_signal("autosave_requested")
	return _result(true, "击败装配监工，获得中枢芯核", 600, {"milestone_hit": true})

func open_hospital_gate(party_invs: Array) -> Dictionary:
	if bool(world_flags.get("hospital_open", false)):
		return _result(false, "装配医院屏障已处于开启状态", 0)
	if _party_count(party_invs, "hospital_key") <= 0:
		return _result(false, "门禁锁定：需要医院通行密钥（击败赤锈营地的队长获得）", 0)
	world_flags["hospital_open"] = true
	_notify("通行密钥验证通过，装配医院南侧屏障解除！", Color(0.35, 0.88, 0.92))
	emit_signal("autosave_requested")
	return _result(true, "装配医院门禁已开启（密钥未消耗）", 0)

func upload_central_core(party_invs: Array) -> Dictionary:
	if bool(flags["central_core_installed"]):
		return _result(false, "中枢芯核已在线运行", 0)
	for k in ["terminal_on", "power_installed", "captain_key", "boss_defeated"]:
		if not bool(flags[k]):
			return _result(false, "信号网络尚未就绪：还有前置主线里程碑未完成", 0)
	if _party_count(party_invs, "central_core") <= 0:
		return _result(false, "队伍背包中还没有中枢芯核", 0)
	_party_consume(party_invs, "central_core", 1)
	flags["central_core_installed"] = true
	world_flags["victory_achieved"] = true
	_notify("中枢芯核上线——缝补站赢得了荒原上的自由！", Color(0.45, 1.0, 0.82))
	emit_signal("quest_updated")
	emit_signal("victory_triggered")
	emit_signal("autosave_requested")
	return _result(true, "上传成功，荒原迎来新的秩序", 0, {"victory": true})

func deliver_medic_box(party_invs: Array, near_doctor: bool = true) -> Dictionary:
	if is_side_done("medic_box"):
		return _result(false, "手术箱支线已完成", 0)
	if not near_doctor:
		return _result(false, "需回到缝补站医生白芷身旁交付", 0)
	if _party_count(party_invs, "surgical_case") <= 0:
		return _result(false, "尚未在废料旷野东南废弃诊所找到手术箱", 0)
	_party_consume(party_invs, "surgical_case", 1)
	_party_add(party_invs, "med_gel", 3)
	_party_add(party_invs, "repair_kit", 2)
	side["medic_box"]["done"] = true
	world_flags["doctor_discount"] = true
	_notify("白芷医生找回手术箱：获得凝胶×3、维修包×2，诊所治疗长期打折！", Color(0.45, 0.92, 0.72))
	emit_signal("quest_updated")
	return _result(true, "手术箱已归还", 100)

func rescue_lingqi(near_lingqi: bool = true, lingqi_body: Variant = null) -> Dictionary:
	if is_side_done("rescue_lingqi"):
		return _result(false, "零柒已获救", 0)
	if not near_lingqi:
		return _result(false, "需要靠近求救者零柒", 0)
	if lingqi_body != null:
		for s in ["torso", "left_leg"]:
			if lingqi_body.has_part(s):
				var mhp := float(lingqi_body.get_part(s)["max_hp"])
				lingqi_body.heal_part(s, mhp * 0.35, true)
		lingqi_body.reduce_bleeding(99.0)
	side["rescue_lingqi"]["done"] = true
	world_flags["lingqi_rescued"] = true
	_notify("零柒的伤口已包扎！她愿意加入缝补站队伍（可在队伍页换入外出小队）。", Color(0.65, 0.85, 1.0))
	emit_signal("quest_updated")
	return _result(true, "救援零柒成功", 120, {"recruit_available": true})

func deliver_camp_bounty(near_merchant: bool, party_invs: Array, wallet: Dictionary) -> Dictionary:
	if is_side_done("camp_bounty"):
		return _result(false, "商路悬赏已交付", 0)
	if not near_merchant:
		return _result(false, "需回到商人老铁身旁交付悬赏", 0)
	var kills := maxi(int(side["camp_bounty"].get("kills", 0)), int(stats.get("bandit_kills_total", 0)))
	if kills < 5:
		return _result(false, "商路清理进度 %d/5：击败赤锈帮成员" % kills, 0)
	side["camp_bounty"]["done"] = true
	world_flags["merchant_discount"] = true
	world_flags["anvil_free"] = true
	wallet["scrap"] = int(wallet.get("scrap", 0)) + 80
	_party_add(party_invs, "part_industrial_left_arm", 1)
	_notify("商路打通！老铁给了 80 废料、工业重甲左臂与长期折扣，铁砧愿意免费入伙。", Color(0.98, 0.80, 0.36))
	emit_signal("quest_updated")
	return _result(true, "商路悬赏完成", 140)

func is_side_done(id: String) -> bool:
	return bool(side.get(id, {}).get("done", false))

func side_progress_text(id: String) -> String:
	match id:
		"medic_box":
			return "已完成" if is_side_done(id) else ("找到手术箱，回诊所交还" if bool(side["medic_box"].get("has_item", false)) else "探索东南废弃诊所冷藏箱")
		"rescue_lingqi":
			return "已救援" if is_side_done(id) else "前往废料旷野西侧求救点救援零柒"
		"camp_bounty":
			if is_side_done(id):
				return "已完成（商人有折扣）"
			var k := maxi(int(side["camp_bounty"].get("kills", 0)), int(stats.get("bandit_kills_total", 0)))
			return "回老铁处交付（%d/5）" % k if k >= 5 else "击败赤锈帮成员 %d/5" % k
	return ""

func serialize() -> Dictionary:
	return {
		"flags": flags.duplicate(true),
		"world_flags": world_flags.duplicate(true),
		"side": side.duplicate(true),
		"stats": stats.duplicate(true),
	}

func deserialize(d: Dictionary) -> void:
	reset()
	var f: Dictionary = d.get("flags", {})
	for k in MAIN_FLAGS:
		flags[k] = bool(f.get(k, false))
	var wf: Dictionary = d.get("world_flags", {})
	for k in world_flags.keys():
		if wf.has(k):
			if k == "beacons_active" and wf[k] is Dictionary:
				for bk in world_flags[k]:
					world_flags[k][bk] = bool(wf[k].get(bk, world_flags[k][bk]))
			else:
				world_flags[k] = wf[k]
	var s: Dictionary = d.get("side", {})
	for key in side.keys():
		if s.get(key) is Dictionary:
			for field in side[key]:
				if s[key].has(field):
					side[key][field] = s[key][field]
	var st: Dictionary = d.get("stats", {})
	for k in stats.keys():
		stats[k] = maxi(0, int(st.get(k, stats[k])))
	emit_signal("quest_updated")

func _set_notify_only(text: String, col: Color) -> void:
	_notify(text, col)

func _notify(text: String, col: Color) -> void:
	emit_signal("toast_requested", text, col)
	emit_signal("quest_updated")

func _party_count(invs: Array, id: String) -> int:
	var total := 0
	for inv in invs:
		if inv != null:
			total += int(inv.count_id(id))
	return total

func _party_consume(invs: Array, id: String, count: int) -> bool:
	if _party_count(invs, id) < count:
		return false
	var left := count
	for inv in invs:
		if inv == null or left <= 0:
			continue
		var have := int(inv.count_id(id))
		if have > 0:
			var take := mini(have, left)
			inv.remove_item(id, take)
			left -= take
	return left == 0

func _party_add(invs: Array, id: String, count: int) -> void:
	for inv in invs:
		if inv != null:
			inv.add_item(id, count)
			return

func _result(ok: bool, message: String, xp: int, extra: Dictionary = {}) -> Dictionary:
	var d := {"ok": ok, "message": message, "reason": message if not ok else "", "xp": xp}
	for k in extra:
		d[k] = extra[k]
	return d
