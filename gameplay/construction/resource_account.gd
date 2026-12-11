extends RefCounted
## Integer item accounting with atomic debit/credit and persistent replay protection.
const VALUES = preload("res://gameplay/habitat/habitat_values.gd")
const CATALOG: Dictionary = {
	"fuse": {"label": "Service fuse", "mass_kg": 0.3},
	"metal": {"label": "Usable alloy", "mass_kg": 0.8},
	"sealant": {"label": "Vacuum seal patch", "mass_kg": 0.15},
	"coolant_patch": {"label": "Coolant pipe sleeve", "mass_kg": 0.45},
	"coolant_canister": {"label": "20 kg coolant canister", "mass_kg": 20.2},
	"ancient_coupler": {"label": "Recovered interface coupler", "mass_kg": 0.5},
	"data_core": {"label": "Operational memory spindle", "mass_kg": 0.2},
	"oxygen_cartridge": {"label": "8 mol oxygen cartridge", "mass_kg": 0.45},
	"battery": {"label": "500 Wh battery", "mass_kg": 2.0},
	"medkit": {"label": "Field dressing", "mass_kg": 0.3},
	"sensor": {"label": "Environmental sensor", "mass_kg": 0.4}
}
var items: Dictionary = {}
var transactions: Dictionary = {}
var ledger: Array = []

func setup(initial: Dictionary) -> Dictionary:
	if not _valid_items(initial):
		return VALUES.receipt(false, "Invalid initial inventory")
	items = initial.duplicate(true)
	transactions.clear()
	ledger.clear()
	ledger.append({"id": "initial", "reason": "expedition provisioning", "debit": {}, "credit": initial.duplicate(true)})
	return VALUES.receipt(true)

func can_pay(cost: Dictionary) -> bool:
	if not _valid_items(cost):
		return false
	for item: String in cost:
		if int(items.get(item, 0)) < int(cost[item]):
			return false
	return true

func preflight(debit: Dictionary, credit: Dictionary, transaction_id: String) -> Dictionary:
	if transaction_id.is_empty() or transaction_id == "initial" or transactions.has(transaction_id):
		return VALUES.receipt(false, "Duplicate or empty transaction")
	# Reserve one JSON-array entry for initial provisioning.
	if transactions.size() >= 9999:
		return VALUES.receipt(false, "Persistent resource transaction capacity reached")
	if not _valid_items(credit) or not can_pay(debit):
		return VALUES.receipt(false, "Insufficient or invalid resources")
	var staged: Dictionary = items.duplicate(true)
	for item: String in debit:
		staged[item] = int(staged.get(item, 0)) - int(debit[item])
	for item: String in credit:
		staged[item] = int(staged.get(item, 0)) + int(credit[item])
	if not _valid_items(staged):
		return VALUES.receipt(false, "Resource capacity exceeded")
	return VALUES.receipt(true, "", {"staged_items": staged})

func transact(debit: Dictionary, credit: Dictionary, transaction_id: String, reason: String) -> Dictionary:
	var planned: Dictionary = preflight(debit, credit, transaction_id)
	if not planned.ok:
		return planned
	var staged: Dictionary = planned.staged_items
	items = staged
	transactions[transaction_id] = true
	ledger.append({"id": transaction_id, "reason": reason, "debit": debit.duplicate(true), "credit": credit.duplicate(true)})
	return VALUES.receipt(true, "", {"transaction_id": transaction_id})

func count(item_id: String) -> int:
	return int(items.get(item_id, 0))

func mass_kg() -> float:
	var mass: float = 0.0
	for item: String in items:
		mass += float(items[item]) * float(CATALOG[item].mass_kg)
	return mass

func snapshot() -> Dictionary:
	return {"schema_version": 1, "items": items.duplicate(true), "transactions": transactions.duplicate(true), "ledger": ledger.duplicate(true)}

func restore(data: Dictionary) -> Dictionary:
	if not VALUES.json_value(data) or data.get("schema_version") != 1:
		return VALUES.receipt(false, "Invalid resource snapshot")
	if not data.get("items") is Dictionary or not _valid_items(data.items):
		return VALUES.receipt(false, "Invalid resource counts")
	if not data.get("transactions") is Dictionary or not data.get("ledger") is Array:
		return VALUES.receipt(false, "Invalid resource journal")
	if data.ledger.is_empty() or not data.ledger[0] is Dictionary or data.ledger[0].get("id") != "initial" or data.ledger[0].get("debit") != {} or data.transactions.has("initial"):
		return VALUES.receipt(false, "Resource journal requires one initial provisioning entry")
	var calculated: Dictionary = {}
	var ids: Dictionary = {}
	for entry: Variant in data.ledger:
		if not entry is Dictionary or not entry.get("id") is String or str(entry.id).is_empty():
			return VALUES.receipt(false, "Invalid journal entry")
		if ids.has(entry.id) or not entry.get("debit") is Dictionary or not entry.get("credit") is Dictionary:
			return VALUES.receipt(false, "Duplicate or incomplete resource journal")
		if not _valid_items(entry.debit) or not _valid_items(entry.credit):
			return VALUES.receipt(false, "Invalid journal amount")
		ids[entry.id] = true
		for item: String in entry.debit:
			calculated[item] = int(calculated.get(item, 0)) - int(entry.debit[item])
			if int(calculated[item]) < 0:
				return VALUES.receipt(false, "Resource journal has a negative intermediate balance")
		for item: String in entry.credit:
			calculated[item] = int(calculated.get(item, 0)) + int(entry.credit[item])
	for item: String in CATALOG:
		if int(calculated.get(item, 0)) != int(data.items.get(item, 0)):
			return VALUES.receipt(false, "Resource journal does not reconcile")
	ids.erase("initial")
	if ids.size() != data.transactions.size():
		return VALUES.receipt(false, "Transaction journal mismatch")
	for id: String in data.transactions:
		if data.transactions[id] != true or not ids.has(id):
			return VALUES.receipt(false, "Invalid transaction replay guard")
	items = data.items.duplicate(true)
	transactions = data.transactions.duplicate(true)
	ledger = data.ledger.duplicate(true)
	return VALUES.receipt(true)

func _valid_items(value: Dictionary) -> bool:
	for item: Variant in value:
		if not item is String or not CATALOG.has(item) or not VALUES.integer_count(value[item]):
			return false
	return true
