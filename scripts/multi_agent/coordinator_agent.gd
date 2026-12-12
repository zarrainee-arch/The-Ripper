extends RefCounted
class_name CoordinatorAgent

# Memuat script AttackerAgent secara langsung.
const ATTACKER_AGENT_SCRIPT = preload("res://scripts/multi_agent/attacker_agent.gd")

# Memuat script TrackerAgent secara langsung.
const TRACKER_AGENT_SCRIPT = preload("res://scripts/llm/tracker_agent.gd")

signal strategy_requested(game_state: Dictionary)
signal decision_distributed(decision: Dictionary)
signal tracker_instruction_distributed(instruction: Dictionary)
signal agent_report_received(agent_id: String, report: Dictionary)

const STRATEGY_TIMEOUT: float = 15.0

# NPC yang bertugas sebagai Coordinator
var coordinator: CharacterBody2D

# Agent yang dikelola Coordinator.
var attackers: Array = []
# Menyimpan instance TrackerAgent yang dikelola Coordinator.
var trackers: Array = []

# Kondisi dan keputusan permainan
var game_state: Dictionary = {}
var current_decision: Dictionary = {}

# Laporan terbaru dari setiap agent
var latest_reports: Dictionary = {}

# Status komunikasi dengan LLM
var waiting_for_decision: bool = false
var strategy_elapsed: float = 0.0

# Menginisialisasi Coordinator dan seluruh agent.
func setup(assignment: Dictionary, player: CharacterBody2D) -> bool:
	# Memastikan pembagian role berhasil.
	if not assignment.get("success", false):
		push_warning("Coordinator gagal: pembagian role tidak berhasil.")
		return false

	# Memastikan Player valid sebelum membuat TrackerAgent.
	if not is_instance_valid(player):
		push_warning("Coordinator gagal: Player tidak valid.")
		return false

	# Mengambil NPC yang memiliki role Coordinator.
	var assigned_coordinator = assignment.get("coordinator")

	# Memastikan NPC Coordinator valid.
	if not is_instance_valid(assigned_coordinator):
		push_warning("Coordinator NPC tidak valid.")
		return false

	# Memastikan NPC yang dipilih benar-benar memiliki role Coordinator.
	if str(assigned_coordinator.get_meta("agent_role", "")) != "COORDINATOR":
		push_warning("NPC yang dipilih bukan memiliki role COORDINATOR.")
		return false

	# Menyimpan NPC Coordinator.
	coordinator = assigned_coordinator

	# Membersihkan data agent dari inisialisasi sebelumnya.
	attackers.clear()
	trackers.clear()
	latest_reports.clear()
	game_state.clear()
	current_decision.clear()

	# Mengatur ulang status komunikasi dengan LLM.
	waiting_for_decision = false
	strategy_elapsed = 0.0

	# Mengambil daftar NPC Attacker dari hasil pembagian role.
	var assigned_attackers: Array = assignment.get("attackers", [])

	# Membuat AttackerAgent untuk setiap NPC Attacker.
	for enemy in assigned_attackers:
		if not is_instance_valid(enemy):
			continue

		# Membuat instance AttackerAgent.
		var attacker = ATTACKER_AGENT_SCRIPT.new()

		# Menginisialisasi Attacker dengan NPC yang ditugaskan.
		if attacker.setup(enemy):
			attackers.append(attacker)

			# Menghubungkan laporan Attacker ke Coordinator.
			attacker.report_sent.connect(receive_report)

	# Mengambil daftar NPC Tracker dari hasil pembagian role.
	var assigned_trackers: Array = assignment.get("trackers", [])

	# Membuat TrackerAgent untuk setiap NPC Tracker.
	for enemy in assigned_trackers:
		if not is_instance_valid(enemy):
			continue

		# Membuat instance TrackerAgent.
		var tracker = TRACKER_AGENT_SCRIPT.new()

		# Menginisialisasi Tracker dengan NPC dan Player.
		if tracker.setup(enemy, player):
			trackers.append(tracker)

			# Menghubungkan laporan Tracker ke Coordinator.
			tracker.report_sent.connect(receive_report)

	print("")
	print("================================")
	print("     COORDINATOR INITIALIZED")
	print("================================")
	print("Coordinator : ", coordinator.name)
	print("Attackers   : ", attackers.size())
	print("Trackers    : ", trackers.size())
	print("================================")

	# Menandakan bahwa inisialisasi berhasil.
	return true

# Memperbarui seluruh agent yang dikelola Coordinator.
func update(delta: float) -> void:
	# Memastikan Coordinator masih aktif.
	if not is_active():
		return

	# Memperbarui setiap Attacker yang masih aktif.
	for attacker in attackers:
		if is_instance_valid(attacker) and attacker.is_active():
			attacker.update(delta)

	# Memperbarui setiap Tracker yang masih aktif.
	for tracker in trackers:
		if is_instance_valid(tracker) and tracker.is_active():
			tracker.update(delta)

	# Memeriksa batas waktu respons LLM.
	if waiting_for_decision:
		strategy_elapsed += delta

		if strategy_elapsed >= STRATEGY_TIMEOUT:
			waiting_for_decision = false
			strategy_elapsed = 0.0

			push_warning("Coordinator: waktu tunggu respons LLM telah habis.")

# Mengumpulkan kondisi permainan
func collect_game_state(player: CharacterBody2D) -> Dictionary:
	if not is_instance_valid(player):
		push_warning("Coordinator gagal: Player tidak valid.")
		return {}

	if not is_active():
		push_warning("Coordinator NPC tidak valid.")
		return {}

	game_state = {
		"player": _get_agent_data(player),
		"coordinator": _get_agent_data(coordinator),
		"attackers": [],
		"trackers": [],
		"reports": latest_reports.duplicate(true)
	}

	# Mengumpulkan kondisi setiap Attacker
	for attacker in attackers:
		if not is_instance_valid(attacker) or not attacker.is_active():
			continue

		var report = attacker.get_report()

		if not report.is_empty():
			game_state["attackers"].append(report)

	# Mengumpulkan kondisi setiap Tracker
	# Mengumpulkan laporan dari setiap TrackerAgent.
	for tracker in trackers:
		if not is_instance_valid(tracker) or not tracker.is_active():
			continue

		# Mengambil laporan terbaru dari Tracker.
		var report = tracker.get_report()

		# Menambahkan laporan ke kondisi permainan.
		if not report.is_empty():
			game_state["trackers"].append(report)

	return game_state

# Meminta strategi berdasarkan kondisi permainan
func request_strategy(player: CharacterBody2D) -> void:
	if not is_active():
		return

	if waiting_for_decision:
		print("Coordinator masih menunggu keputusan LLM.")
		return

	var current_state = collect_game_state(player)

	if current_state.is_empty():
		push_warning("Coordinator gagal mengumpulkan kondisi permainan.")
		return

	waiting_for_decision = true
	strategy_elapsed = 0.0

	print("Coordinator mengirim kondisi permainan ke LLM.")

	# Mengirim kondisi permainan melalui signal
	# Zahra menghubungkan signal ini dengan proses pemanggilan Groq API
	strategy_requested.emit(current_state)

# Menerima keputusan dari LLM
func receive_decision(decision: Dictionary) -> void:
	if not is_active():
		return

	if decision.is_empty():
		waiting_for_decision = false
		strategy_elapsed = 0.0

		push_warning("Coordinator menerima keputusan kosong.")
		return

	# Memeriksa format keputusan sebelum digunakan
	if not _validate_decision(decision):
		waiting_for_decision = false
		strategy_elapsed = 0.0

		push_warning("Format keputusan LLM tidak valid.")
		return

	current_decision = decision.duplicate(true)

	waiting_for_decision = false
	strategy_elapsed = 0.0

	print("")
	print("================================")
	print("     COORDINATOR DECISION")
	print("================================")
	print(current_decision)
	print("================================")

	# Mendistribusikan instruksi berdasarkan keputusan LLM
	distribute_instructions()

# Memeriksa format keputusan LLM
func _validate_decision(decision: Dictionary) -> bool:
	var has_instruction = false

	# Memeriksa instruksi umum Attacker
	if decision.has("attacker_instruction"):
		var instruction = decision["attacker_instruction"]

		if not instruction is Dictionary:
			return false

		if not instruction.is_empty():
			if not _validate_attacker_instruction(instruction):
				return false

			has_instruction = true

	# Memeriksa instruksi individual Attacker
	if decision.has("attacker_instructions"):
		var instructions = decision["attacker_instructions"]

		if not instructions is Dictionary:
			return false

		for agent_id in instructions:
			# Memastikan ID agent berbentuk String dan tidak kosong
			if not agent_id is String or agent_id.is_empty():
				return false

			var instruction = instructions[agent_id]

			if not instruction is Dictionary:
				return false

			if not _validate_attacker_instruction(instruction):
				return false

			has_instruction = true

	# Memeriksa instruksi Tracker
	if decision.has("tracker_instruction"):
		var instruction = decision["tracker_instruction"]

		if not instruction is Dictionary:
			return false

		if not instruction.is_empty():
			has_instruction = true

	# Keputusan harus memiliki minimal satu instruksi
	return has_instruction

# Memeriksa instruksi yang diberikan kepada Attacker
func _validate_attacker_instruction(instruction: Dictionary) -> bool:
	var action = str(instruction.get("action", "")).to_upper()

	match action:
		"ATTACK", "CHASE", "HOLD":
			return true

		"MOVE":
			if not instruction.has("target_position"):
				return false

			var position_data = instruction["target_position"]

			if position_data is Vector2:
				return is_finite(position_data.x) and is_finite(position_data.y)

			if position_data is Dictionary:
				if not position_data.has("x") or not position_data.has("y"):
					return false

				return _is_numeric(position_data["x"]) and _is_numeric(position_data["y"]) and is_finite(float(position_data["x"])) and is_finite(float(position_data["y"]))

			return false

		_:
			return false

# Memeriksa apakah nilai merupakan angka
func _is_numeric(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT

# Membagikan instruksi kepada seluruh agent
func distribute_instructions() -> void:
	print("")
	print("================================")
	print("  DISTRIBUTING INSTRUCTIONS")
	print("================================")

	if current_decision.is_empty():
		push_warning("Coordinator: tidak ada keputusan untuk didistribusikan.")
		return

	# Mengambil instruksi umum Attacker
	var general_instruction: Dictionary = current_decision.get("attacker_instruction", {})

	# Mengambil instruksi individual Attacker
	var individual_instructions: Dictionary = current_decision.get("attacker_instructions", {})

	print("Jumlah Attacker: ", attackers.size())
	print("Instruksi umum: ", general_instruction)
	print("Instruksi individual: ", individual_instructions)

	# Membagikan instruksi kepada setiap Attacker
	for attacker in attackers:
		if not is_instance_valid(attacker) or not attacker.is_active():
			continue

		var instruction: Dictionary = {}

		# Instruksi individual memiliki prioritas
		if individual_instructions.has(attacker.agent_id):
			instruction = individual_instructions[attacker.agent_id]

		# Jika tidak ada, gunakan instruksi umum
		elif not general_instruction.is_empty():
			instruction = general_instruction

		if instruction.is_empty():
			print("Tidak ada instruksi untuk: ", attacker.agent_id)
			continue

		print("")
		print("Mengirim instruksi kepada: ", attacker.agent_id)
		print("Instruksi: ", instruction)

		# Meneruskan instruksi kepada Attacker Agent
		attacker.receive_instruction(instruction)

		print("Instruksi berhasil diteruskan ke: ", attacker.agent_id)

	# Meneruskan instruksi kepada Tracker melalui signal
	# Mengambil instruksi untuk seluruh Tracker.
	var tracker_instruction: Dictionary = current_decision.get("tracker_instruction", {})

	# Memastikan instruksi tersedia dan terdapat Tracker aktif.
	if not tracker_instruction.is_empty() and not trackers.is_empty():
		print("")
		print("Mengirim instruksi kepada Tracker: ", tracker_instruction)

		# Meneruskan instruksi kepada setiap TrackerAgent.
		for tracker in trackers:
			if not is_instance_valid(tracker) or not tracker.is_active():
				continue

			# Menjalankan instruksi yang diberikan oleh LLM.
			tracker.receive_instruction(tracker_instruction)

		# Memberitahukan game bahwa instruksi Tracker telah didistribusikan.
		tracker_instruction_distributed.emit(tracker_instruction)

	# Memberitahukan bahwa keputusan telah didistribusikan
	decision_distributed.emit(current_decision)

	print("")
	print("Distribusi instruksi selesai.")
	print("================================")

# Menerima laporan dari Attacker maupun Tracker
func receive_report(agent_id: String, report: Dictionary) -> void:
	if agent_id.is_empty() or report.is_empty():
		return

	# Menyimpan laporan terbaru berdasarkan ID agent
	latest_reports[agent_id] = report.duplicate(true)

	print("Coordinator menerima laporan dari: ", agent_id)

	# Memberitahukan bahwa laporan agent telah diterima
	agent_report_received.emit(agent_id, report)

# Meminta seluruh Attacker dan Tracker mengirim laporan terbaru.
func request_agent_reports() -> void:
	# Meminta laporan dari seluruh Attacker yang aktif.
	for attacker in attackers:
		if is_instance_valid(attacker) and attacker.is_active():
			attacker.request_report()

	# Meminta laporan dari seluruh Tracker yang aktif.
	for tracker in trackers:
		if is_instance_valid(tracker) and tracker.is_active():
			tracker.request_report()

# Menghapus seluruh laporan agent
func clear_reports() -> void:
	latest_reports.clear()

# Mengumpulkan informasi posisi dan status NPC
func _get_agent_data(enemy: CharacterBody2D) -> Dictionary:
	if not is_instance_valid(enemy):
		return {}

	var data: Dictionary = {
		"agent_id": str(enemy.get_meta("agent_id", enemy.name)),
		"agent_role": str(enemy.get_meta("agent_role", "UNKNOWN")),
		"position": {
			"x": enemy.global_position.x,
			"y": enemy.global_position.y
		}
	}

	# Mengambil status pathfinding jika tersedia
	var path_status = enemy.get("path_status")

	if path_status != null:
		data["path_status"] = str(path_status)

	return data

# Memeriksa apakah Coordinator masih aktif
func is_active() -> bool:
	return is_instance_valid(coordinator) and coordinator.is_inside_tree()
