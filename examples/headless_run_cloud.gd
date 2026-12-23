extends "res://examples/headless_run_sound.gd"

## A driver's account on the GameSpice site, against the one this server holds.

const DdCloudBank := preload("res://game/dd_cloud_bank.gd")


## What the site holds for [code]p[/code] (2000 earned here, 200 left, a flatbed) against what this server holds.
func _test_cloud_account(bank: DdBank) -> void:
	var sent: Array[Dictionary] = []
	var cloud := DdCloudBank.new(bank, func(_who: Object, account: Dictionary) -> bool:
		sent.append(account)
		return true)
	var seat := RefCounted.new()
	cloud.arrived(&"p", seat, {})
	_check(sent.size() == 1 and int(sent[0]["money"]) == 200, "a driver with no cloud save gets this server's account as their first")
	cloud.arrived(&"p", seat, {"earned": 50, "money": 50, "saved_at": 1 << 40})
	_check(bank.money(&"p") == 200 and int(sent[-1]["earned"]) == 2000, "a cloud account that earned less replaces nothing")
	cloud.arrived(&"p", seat, {"earned": 9000.0, "money": 4000.0, "trucks": ["box_truck", "bulk"], "truck": "bulk", "upgrades": "broken"})
	_check(bank.money(&"p") == 4000 and bank.owns(&"p", &"bulk"), "one that earned more is taken")
	_check(bank.upgrade_level(&"p", &"flatbed", "engine") == 1, "without a field of the wrong shape")
	var before := sent.size()
	var _c := bank.credit(&"p", 10, "test")
	_check(sent.size() == before + 1 and int(sent[-1]["money"]) == 4010, "a change is sent to the site")
	cloud.left(&"p", seat)
	var _d := bank.credit(&"p", 10, "test")
	_check(sent.size() == before + 1, "and not once they have left")
	bank.queue_free()
