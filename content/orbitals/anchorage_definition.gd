extends RefCounted
## Original provisional observations, not a finalized historical canon.
const CONTENT_VERSION: int = 1

static func rooms() -> Array:
	return [
		{"alias": "dock", "label": "Mooring Vestibule", "width_m": 14.0, "height_m": 8.0, "pressure_pa": 99000.0, "temperature_k": 291.0, "tradition": "patched", "description": "Recent tether eyes cross the outlines of much larger, sealed berths. The pressure shelter is a scavenger addition, bolted through older worn sockets.", "tags": ["docking", "safe_entry", "contemporary_retrofit"]},
		{"alias": "vestibule", "label": "Worn Processional Seal", "width_m": 10.0, "height_m": 8.0, "pressure_pa": 62000.0, "temperature_k": 282.0, "tradition": "ribbed", "description": "A pressure seal has been cut into a ceremonial-looking opening. Repeated abrasion continues behind the newer door.", "tags": ["pressure_boundary", "ambiguous_purpose"]},
		{"alias": "workshop", "label": "Borrowed Workshop", "width_m": 18.0, "height_m": 10.0, "pressure_pa": 82000.0, "temperature_k": 288.0, "tradition": "patched", "description": "A comparatively recent workbench occupies a recess shaped for something else. Reused tags follow a coolant pipe through the floor.", "tags": ["salvage", "diagnostics", "construction"]},
		{"alias": "switchroom", "label": "Palimpsest Switchroom", "width_m": 14.0, "height_m": 10.0, "pressure_pa": 76000.0, "temperature_k": 294.0, "tradition": "ribbed", "description": "At least three incompatible connector patterns meet here. An added service bus is wired around a damaged, much older power module.", "tags": ["power", "repair", "retrofitted_infrastructure"]},
		{"alias": "coolant_gallery", "label": "Return Gallery", "width_m": 18.0, "height_m": 10.0, "pressure_pa": 43000.0, "temperature_k": 304.0, "tradition": "ribbed", "description": "Dry mineral fans mark repeated losses from a return pipe. The surviving insulation was applied after the surrounding vault had already fractured.", "tags": ["coolant", "thermal_hazard", "survivor"]},
		{"alias": "archive", "label": "Service Palimpsest", "width_m": 16.0, "height_m": 10.0, "pressure_pa": 16000.0, "temperature_k": 275.0, "tradition": "ceramic", "description": "An operational diagram has been scored over an unreadable earlier one. Its pressure symbols still agree with the physical pipes.", "tags": ["archaeology", "operational_knowledge"]},
		{"alias": "machine_vault", "label": "Unassigned Installation", "width_m": 20.0, "height_m": 12.0, "pressure_pa": 10000.0, "temperature_k": 267.0, "tradition": "ceramic", "description": "A great array of ceramic collars surrounds an empty cradle. A later security unit guards the access sequence, not the installation's original purpose.", "tags": ["unknown_machine", "security", "valuable_salvage"]},
		{"alias": "refuge", "label": "Habitation Recess", "width_m": 16.0, "height_m": 10.0, "pressure_pa": 20000.0, "temperature_k": 276.0, "tradition": "patched", "description": "Sleeping niches were cut into an ancient service wall. An isolated ventilator and intact air reserve make a persistent foothold possible.", "tags": ["habitation", "restoration", "construction"]},
		{"alias": "service_bypass", "label": "Older Service Way", "width_m": 44.0, "height_m": 6.0, "pressure_pa": 48000.0, "temperature_k": 280.0, "tradition": "ceramic", "description": "A narrow route predates the workshop partitions. Discarded modern coolant patches show that someone else found the way through.", "tags": ["alternative_route", "coolant_salvage"]},
		{"alias": "scar", "label": "Open Scar", "width_m": 16.0, "height_m": 8.0, "pressure_pa": 4000.0, "temperature_k": 255.0, "tradition": "ribbed", "description": "A breach exposes overlapping repairs beneath a final impact scar. Its edges have been rounded by a much longer history of loss.", "tags": ["vacuum", "structural_damage", "optional_hazard"]}
	]

static func traditions() -> Array:
	return [
		{"id": "tradition:ribbed", "label": "Accreted ribs", "observation": "Repeated ribs, worn sockets and large sealed interfaces; age and builder unknown.", "palette": ["#24353a", "#5b7775", "#b4a37a"]},
		{"id": "tradition:ceramic", "label": "Ceramic continuities", "observation": "Smooth ceramic bands disappear into older fractures; their original function is unresolved.", "palette": ["#252e42", "#7686a1", "#9acbc4"]},
		{"id": "tradition:patched", "label": "Bolted inheritance", "observation": "Younger patchwork uses mismatched connectors and salvage from several physical traditions.", "palette": ["#3c3230", "#87715a", "#dbad68"]}
	]

static func resources(roles: Dictionary) -> Array:
	return [
		{"id": "anchorage:workshop_salvage", "sector_id": roles.workshop, "label": "Workshop spares", "items": {"fuse": 1, "metal": 4, "sealant": 2}},
		{"id": "anchorage:bypass_salvage", "sector_id": roles.service_bypass, "label": "Abandoned maintenance satchel", "items": {"coolant_patch": 1, "coolant_canister": 1, "metal": 2}},
		{"id": "anchorage:vault_salvage", "sector_id": roles.machine_vault, "label": "Recoverable coupler assembly", "items": {"ancient_coupler": 1, "data_core": 1}, "requires_knowledge": "vault_protocol"},
		{"id": "anchorage:scar_salvage", "sector_id": roles.scar, "label": "Exposed structural stock", "items": {"metal": 3}}
	]

static func discoveries(roles: Dictionary) -> Array:
	return [
		{"id": "anchorage:coolant_observation", "sector_id": roles.workshop, "label": "A return line, not a supply", "observation": "Younger arrows reverse the direction implied by the older manifold. Following the physical pipe identifies the leaking return and the service bus it cools.", "knowledge_id": "coolant_route", "unlocks": ["diagnose_coolant", "coolant_repair"]},
		{"id": "anchorage:service_record", "sector_id": roles.archive, "label": "An inherited access sequence", "observation": "A scratched service sequence describes isolation before energising the vault. It also distinguishes a recognised maintenance visitor from an intruder.", "knowledge_id": "vault_protocol", "unlocks": ["vault_access", "security_maintenance", "ancient_coupler_fabrication"]}
	]

static func inhabitants(roles: Dictionary) -> Array:
	return [
		{"id": "anchorage:survivor", "kind": "survivor", "sector_id": roles.coolant_gallery, "label": "Stranded salvager"},
		{"id": "anchorage:maintenance_robot", "kind": "maintenance_robot", "sector_id": roles.switchroom, "label": "Inherited maintenance unit"},
		{"id": "anchorage:security", "kind": "security", "sector_id": roles.machine_vault, "label": "Obsolete access sentinel"}
	]
