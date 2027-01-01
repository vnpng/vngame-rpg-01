class_name MedicalService
extends RefCounted

const GameDataScript = preload("res://scripts/core/game_data.gd")

static func assembly_fee(tier: int, engineering: int) -> int:
	return maxi(0, 8 + tier * 5 - maxi(0, engineering - 5) * 3)

static func assemble(body: Variant, inventory: Variant, slot: String, item_uid: String, wallet: Dictionary, near_bench: bool, engineering: int, confirm_core: bool = false) -> Dictionary:
	if not GameDataScript.SLOTS.has(slot):
		return _fail("无效的身体槽位")
	if body.is_dead():
		return _fail("角色已死亡，装配台不能复活或替换死者的部件")
	if not near_bench:
		return _fail("需在装配台 165 像素范围内操作")
	var entry: Dictionary = inventory.find_entry(item_uid)
	if entry.is_empty():
		return _fail("背包中找不到该部件")
	if GameDataScript.item_kind(str(entry["id"])) != "part":
		return _fail("所选物品不是可安装部件")
	var def := GameDataScript.part_def(str(entry["id"]))
	if str(def.get("slot", "")) != slot:
		return _fail("部件槽位不符：这是" + str(GameDataScript.SLOT_NAMES.get(str(def.get("slot", "")), "其他部位")))

	var fee := assembly_fee(int(def.get("tier", 1)), engineering)
	if slot == "core":
		if body.is_destroyed("core"):
			return _fail("当前芯核已停止运作，意识无法迁移")
		if not confirm_core:
			return {
				"ok": false,
				"need_confirm": true,
				"reason": "更换芯核会将意识迁移到新核心，请确认风险后继续",
				"message": "",
				"fee": fee,
			}
	if int(wallet.get("scrap", 0)) < fee:
		return _fail("废料不足：装配需要 %d 废料（当前 %d）" % [fee, int(wallet.get("scrap", 0))], {"fee": fee})

	var had_old: bool = body.has_part(slot)
	var old_snapshot: Dictionary = body.get_part(slot).duplicate(true) if had_old else {}
	var old_hp := float(old_snapshot.get("hp", 0.0))
	var old_id := str(old_snapshot.get("id", ""))
	var old_tier := int(GameDataScript.part_def(old_id).get("tier", 1)) if old_id != "" else 1
	var return_entry: Dictionary = {}
	if had_old and old_hp > 0.0:
		return_entry = GameDataScript.make_item_entry(old_id, 1, old_hp)

	var taken: Dictionary = inventory.take_entry(item_uid)
	if taken.is_empty():
		return _fail("取出部件失败，操作已取消", {"fee": fee})

	wallet["scrap"] = int(wallet.get("scrap", 0)) - fee
	if had_old:
		body.detach_or_clear(slot)
	body.install_part(slot, taken)

	# Verify commit; roll back all state if installation was unexpectedly rejected.
	if not body.has_part(slot) or str(body.get_part(slot).get("id", "")) != str(taken["id"]):
		wallet["scrap"] = int(wallet.get("scrap", 0)) + fee
		inventory.insert_entry(taken)
		body.parts[slot] = old_snapshot.duplicate(true)
		return _fail("安装异常，已回滚全部物品与费用")

	var salvaged := 0
	var returned_old := false
	if had_old:
		if old_hp > 0.0 and not return_entry.is_empty():
			inventory.insert_entry(return_entry)
			returned_old = true
		else:
			salvaged = 3 + old_tier * 3
			wallet["scrap"] = int(wallet.get("scrap", 0)) + salvaged

	var msg := "已安装" + str(def.get("name", "部件")) + "（耐久 %d/%d）" % [int(round(float(taken.get("hp", 0.0)))), int(round(float(taken.get("max_hp", 1.0))))]
	if returned_old:
		msg += "；旧件已按剩余耐久放回背包"
	elif salvaged > 0:
		msg += "；损毁旧件拆解返还 %d 废料" % salvaged
	emit_notice(body)
	return _ok(msg, {"fee": fee, "salvaged_scrap": salvaged, "returned_old": returned_old, "installed_hp": float(taken.get("hp", 0.0))})

static func emit_notice(body: Variant) -> void:
	if body.has_signal("body_event"):
		body.emit_signal("body_event", "assembled", "", "部件装配完成")

static func field_treat(body: Variant, inventory: Variant, engineering: int, preferred_slot: String = "") -> Dictionary:
	if body.is_dead():
		return _fail("角色已死亡，急救无效")
	var bonus := maxf(0.0, float(engineering - 5)) * 0.02

	# Explicit target slot (HUD slot row "治疗" button).
	if preferred_slot != "" and GameDataScript.SLOTS.has(preferred_slot):
		if preferred_slot == "torso" and body.is_downed():
			return _field_emergency_torso(body, inventory)
		if preferred_slot == "core":
			return _fail("芯核无法野外维修，请到医生或装配台进行芯核维护")
		if body.is_empty(preferred_slot) or body.is_destroyed(preferred_slot):
			return _fail("该部位已损毁或缺失，请到装配台原位修复或换件")
		var info: Dictionary = body.slot_info(preferred_slot)
		var hp := float(info["hp"])
		var bleed := float(info["bleed"])
		if hp >= float(info["max_hp"]) - 0.01 and bleed <= 0.0:
			return _fail("该部位状态良好，无需治疗")
		var mat := str(info["material"])
		var res := _consume_resource(inventory, mat)
		if not bool(res["ok"]):
			return _fail(str(res["reason"]))
		if bleed > 0.0 and hp >= float(info["max_hp"]) * 0.95 and mat == "flesh":
			body.get_part(preferred_slot)["bleed"] = maxf(0.0, bleed - 3.0)
			body.emit_signal("part_changed", preferred_slot)
			return _ok("已包扎" + str(GameDataScript.SLOT_NAMES[preferred_slot]) + "并止血")
		var gain := float(info["max_hp"]) * (0.40 + bonus) * float(res["mult"])
		body.heal_part(preferred_slot, gain, false)
		body.get_part(preferred_slot)["bleed"] = maxf(0.0, float(body.get_part(preferred_slot).get("bleed", 0.0)) - 2.0)
		body.emit_signal("part_changed", preferred_slot)
		return _ok("已治疗" + str(GameDataScript.SLOT_NAMES[preferred_slot]), {"used_item": res["item_id"]})

	# 1. Downed emergency seal.
	if body.is_downed():
		return _field_emergency_torso(body, inventory)

	# 2. Bleeding control when gel exists; if no gel, continue to part treatment.
	var total_bleed := float(body.modifiers().get("bleed_total", 0.0))
	if total_bleed >= 1.5 and inventory.count_id("med_gel") > 0:
		inventory.remove_item("med_gel", 1)
		body.reduce_bleeding(4.0)
		return _ok("使用医疗凝胶完成全身止血", {"used_item": "med_gel"})

	# 3. Worst damaged non-core functional part.
	var best_slot := ""
	var best_loss := 0.005
	for s in GameDataScript.SLOTS:
		if s == "core" or body.is_destroyed(s):
			continue
		var inf: Dictionary = body.slot_info(s)
		var loss := 1.0 - float(inf["ratio"])
		if loss > best_loss:
			best_loss = loss
			best_slot = s
	if best_slot == "":
		return _fail("非核心部件状态良好，无需急救")
	var info: Dictionary = body.slot_info(best_slot)
	var res := _consume_resource(inventory, str(info["material"]))
	if not bool(res["ok"]):
		return _fail(str(res["reason"]))
	var gain := float(info["max_hp"]) * (0.40 + bonus) * float(res["mult"])
	body.heal_part(best_slot, gain, false)
	body.get_part(best_slot)["bleed"] = maxf(0.0, float(body.get_part(best_slot).get("bleed", 0.0)) - 2.0)
	body.emit_signal("part_changed", best_slot)
	return _ok("已修复伤势最重的" + str(GameDataScript.SLOT_NAMES[best_slot]), {"used_item": res["item_id"]})

static func _field_emergency_torso(body: Variant, inventory: Variant) -> Dictionary:
	var mat := str(body.slot_info("torso").get("material", "flesh"))
	if body.is_empty("torso"):
		mat = "flesh"
	var res := _consume_resource(inventory, mat)
	if not bool(res["ok"]):
		return _fail("倒地急救失败：" + str(res["reason"]))
	var target := float(body.get_part("torso").get("max_hp", 95.0)) * 0.35
	body.heal_part("torso", target, true)
	if body.has_part("torso"):
		body.get_part("torso")["bleed"] = 0.0
		body.emit_signal("part_changed", "torso")
	return _ok("紧急封创完成，已解除倒地", {"used_item": res["item_id"]})

static func bench_repair(body: Variant, inventory: Variant, wallet: Dictionary, slot: String, engineering: int, full: bool = false) -> Dictionary:
	if not GameDataScript.SLOTS.has(slot):
		return _fail("无效槽位")
	if body.is_dead():
		return _fail("角色已死亡，请在缝补站重新招募队员")
	if body.is_empty(slot):
		return _fail("该槽位没有部件，请先安装新部件")
	var info: Dictionary = body.slot_info(slot)
	var target := _repair_target(float(info["hp"]), float(info["max_hp"]), full)
	if float(info["hp"]) >= target - 0.01:
		return _fail("该部位已达到本次修复目标，无需修复")
	var mat := str(info["material"])
	var res := _pay_for_repair(inventory, wallet, mat, int(info["tier"]), engineering)
	if not bool(res["ok"]):
		return res
	body.heal_part(slot, target - float(info["hp"]), true)
	body.get_part(slot)["bleed"] = 0.0
	body.emit_signal("part_changed", slot)
	return _ok("已在装配台修复" + str(GameDataScript.SLOT_NAMES[slot]), {"fee": int(res.get("fee", 0)), "used_item": str(res.get("item_id", ""))})

static func repair_backpack_part(inventory: Variant, wallet: Dictionary, entry_uid: String, engineering: int, full: bool = false) -> Dictionary:
	var entry: Dictionary = inventory.find_entry(entry_uid)
	if entry.is_empty() or GameDataScript.item_kind(str(entry["id"])) != "part":
		return _fail("所选背包条目不是部件")
	var def := GameDataScript.part_def(str(entry["id"]))
	var mhp := maxf(1.0, float(entry.get("max_hp", def.get("max_hp", 50.0))))
	var hp := clampf(float(entry.get("hp", 0.0)), 0.0, mhp)
	var target := _repair_target(hp, mhp, full)
	if hp >= target - 0.01:
		return _fail("该背包部件已达到本次修复目标")
	var res := _pay_for_repair(inventory, wallet, str(def.get("material", "flesh")), int(def.get("tier", 1)), engineering)
	if not bool(res["ok"]):
		return res
	entry["hp"] = target
	for i in range(inventory.entries.size()):
		if str(inventory.entries[i]["uid"]) == entry_uid:
			inventory.entries[i] = entry
			break
	inventory.emit_signal("inventory_changed")
	return _ok("已预修背包中的" + str(def.get("name", "部件")), {"fee": int(res.get("fee", 0)), "used_item": str(res.get("item_id", ""))})

static func clinic_treatment(bodies: Array, wallet: Dictionary, free_first: bool, discounted: bool, mode: String) -> Dictionary:
	var fee := 0
	if mode == "core":
		fee = 0 if free_first else 30
	else:
		fee = 0 if free_first else (15 if discounted else 25)
	if int(wallet.get("scrap", 0)) < fee:
		return _fail("废料不足，需要 %d 废料" % fee, {"fee": fee})
	var count := 0
	for b in bodies:
		if b == null or b.is_dead():
			continue
		if mode == "core":
			b.heal_part("core", float(b.get_part("core").get("max_hp", 60.0)), false)
		else:
			b.reduce_bleeding(99.0)
			for slot in GameDataScript.SLOTS:
				if slot == "core" or b.is_empty(slot):
					continue
				var mhp := float(b.get_part(slot).get("max_hp", 50.0))
				var cur := float(b.get_part(slot).get("hp", 0.0))
				b.heal_part(slot, maxf(cur, mhp * 0.60) - cur, true)
		count += 1
	if count == 0:
		return _fail("没有可接受治疗的存活队员", {"fee": 0})
	wallet["scrap"] = int(wallet.get("scrap", 0)) - fee
	return _ok("治疗完成（%d 名队员）" % count, {"fee": fee, "treated": count})

static func _repair_target(hp: float, mhp: float, full: bool) -> float:
	if full:
		return mhp
	if hp <= 0.0:
		return mhp * 0.45
	return minf(mhp, maxf(hp, mhp * 0.45) + mhp * 0.30)

static func _pay_for_repair(inventory: Variant, wallet: Dictionary, material: String, tier: int, engineering: int) -> Dictionary:
	var item_id := "repair_kit" if material != "flesh" else "med_gel"
	if inventory.count_id(item_id) > 0:
		inventory.remove_item(item_id, 1)
		return _ok("使用耗材", {"fee": 0, "item_id": item_id})
	if material == "synthetic" and inventory.count_id("med_gel") > 0:
		inventory.remove_item("med_gel", 1)
		return _ok("使用凝胶", {"fee": 0, "item_id": "med_gel"})
	var raw_fee := 10.0 + float(tier) * 7.0
	var discount := clampf(1.0 - maxf(0.0, float(engineering - 5)) * 0.05, 0.5, 1.0)
	var fee := maxi(2, int(round(raw_fee * discount)))
	if int(wallet.get("scrap", 0)) < fee:
		return _fail("缺少%s，且废料不足（需 %d 废料）" % ["医疗凝胶" if item_id == "med_gel" else "维修包", fee], {"fee": fee})
	wallet["scrap"] = int(wallet.get("scrap", 0)) - fee
	return _ok("支付废料代耗材", {"fee": fee, "item_id": ""})

static func _consume_resource(inventory: Variant, material: String) -> Dictionary:
	if material == "flesh":
		if inventory.remove_item("med_gel", 1):
			return {"ok": true, "item_id": "med_gel", "mult": 1.0, "reason": ""}
		return {"ok": false, "reason": "缺少医疗凝胶（商人出售；装配台可付废料修）"}
	if material == "metal":
		if inventory.remove_item("repair_kit", 1):
			return {"ok": true, "item_id": "repair_kit", "mult": 1.0, "reason": ""}
		return {"ok": false, "reason": "缺少维修包（金属义体需维修包）"}
	# synthetic
	if inventory.remove_item("repair_kit", 1):
		return {"ok": true, "item_id": "repair_kit", "mult": 1.0, "reason": ""}
	if inventory.remove_item("med_gel", 1):
		return {"ok": true, "item_id": "med_gel", "mult": 0.85, "reason": ""}
	return {"ok": false, "reason": "缺少维修包或医疗凝胶"}

static func _ok(message: String, extra: Dictionary = {}) -> Dictionary:
	var d := {"ok": true, "reason": "", "need_confirm": false, "fee": 0, "message": message}
	for k in extra:
		d[k] = extra[k]
	return d

static func _fail(reason: String, extra: Dictionary = {}) -> Dictionary:
	var d := {"ok": false, "reason": reason, "need_confirm": false, "fee": 0, "message": reason}
	for k in extra:
		d[k] = extra[k]
	return d
