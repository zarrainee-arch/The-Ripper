extends RefCounted
class_name TrackerAgent

# Mengirim laporan kondisi Tracker kepada Coordinator
signal report_sent(agent_id: String, report: Dictionary)

# Pengaturan pengiriman laporan
const REPORT_INTERVAL: float = 1.0
const POSITION_REPORT_DISTANCE: float = 20.0

# NPC yang dikelola Tracker
var npc: CharacterBody2D
var player: CharacterBody2D

# Identitas Tracker
var agent_id: String = ""

# Instruksi dari Coordinator
var current_instruction: Dictionary = {}
var current_action: String = "IDLE"

# Pengaturan tracking
var report_timer: float = 0.0
var last_target_position: Vector2 = Vector2.ZERO
var last_reported_position: Vector2 = Vector2.ZERO


# Menginisialisasi Tracker dengan NPC dan Player
func setup(tracker_npc: CharacterBody2D, target_player: CharacterBody2D) -> bool:
	if not is_instance_valid(tracker_npc):
		push_warning("TrackerAgent gagal: NPC tidak valid.")
		return false

	if not is_instance_valid(target_player):
		push_warning("TrackerAgent gagal: Player tidak valid.")
		return false

	if not tracker_npc.has_method("receive_instruction"):
		push_warning("TrackerAgent gagal: NPC tidak memiliki receive_instruction().")
		return false

	var assigned_role = str(tracker_npc.get_meta("agent_role", ""))

	if assigned_role != "TRACKER":
		push_warning("TrackerAgent gagal: NPC bukan memiliki role TRACKER.")
		return false

	npc = tracker_npc
	player = target_player

	agent_id = str(npc.get_meta("agent_id", npc.name))

	current_instruction.clear()
	current_action = "IDLE"

	report_timer = 0.0
	last_target_position = player.global_position
	last_reported_position = npc.global_position

	print("================================")
	print("TRACKER AGENT INITIALIZED")
	print("Agent ID : ", agent_id)
	print("NPC Name : ", npc.name)
	print("================================")

	return true


# Menerima instruksi dari Coordinator
func receive_instruction(instruction: Dictionary) -> bool:
	if not is_active():
		return false

	if instruction.is_empty():
		push_warning("Tracker menerima instruksi kosong.")
		return false

	var action = str(instruction.get("action", "")).to_upper()

	match action:
		"TRACK", "FOLLOW", "CHASE":
			current_action = "TRACKING"
			npc.receive_instruction({
				"target_type": "PLAYER"
			})

		"HOLD":
			current_action = "HOLDING"
			npc.receive_instruction({
				"target_type": "HOLD"
			})

		_:
			push_warning("Instruksi Tracker tidak dikenal: " + action)
			return false

	current_instruction = instruction.duplicate(true)
	current_instruction["action"] = action

	report_timer = 0.0
	send_report()

	return true


# Memperbarui kondisi Tracker
func update(delta: float) -> void:
	if not is_active():
		return

	if current_action == "IDLE" or current_action == "HOLDING":
		return

	report_timer += delta

	var current_target_position = player.global_position
	var target_moved = current_target_position.distance_to(
		last_target_position
	) >= POSITION_REPORT_DISTANCE

	if target_moved or report_timer >= REPORT_INTERVAL:
		send_report()


# Menghasilkan laporan posisi Player
func get_report() -> Dictionary:
	if not is_active():
		return {}

	var tracker_position = npc.global_position
	var target_position = player.global_position
	var npc_path_status = str(npc.get("path_status"))

	return {
		"agent_id": agent_id,
		"role": "TRACKER",
		"action": current_action,
		"target_detected": true,
		"path_status": npc_path_status,
		"target_position": {
			"x": target_position.x,
			"y": target_position.y
		},
		"tracker_position": {
			"x": tracker_position.x,
			"y": tracker_position.y
		},
		"distance_to_target": tracker_position.distance_to(
			target_position
		)
	}


# Mengirim laporan kepada Coordinator
func send_report() -> void:
	if not is_active():
		return

	var report = get_report()

	if report.is_empty():
		return

	report_sent.emit(agent_id, report)

	last_target_position = player.global_position
	last_reported_position = npc.global_position
	report_timer = 0.0

	print("Tracker report sent: ", agent_id)
	print(report)


# Meminta laporan terbaru
func request_report() -> void:
	send_report()


# Memeriksa apakah Tracker masih aktif
func is_active() -> bool:
	return (
		is_instance_valid(npc)
		and npc.is_inside_tree()
		and is_instance_valid(player)
		and player.is_inside_tree()
	)
