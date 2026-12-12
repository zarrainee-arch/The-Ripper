extends RefCounted
class_name AttackerAgent

# Signal untuk mengirimkan laporan kondisi Attacker kepada Coordinator
# Berisi identitas agent dan informasi kondisi NPC yang sedang dikelola
signal report_sent(agent_id: String, report: Dictionary)

# Interval waktu pengiriman laporan secara berkala
# Digunakan agar laporan tidak dikirim setiap frame
const REPORT_INTERVAL: float = 1.0

# Jarak minimum perubahan posisi NPC sebelum laporan dikirim kembali
# Digunakan untuk mendeteksi perubahan posisi yang cukup signifikan
const POSITION_REPORT_DISTANCE: float = 40.0

# NPC yang ditugaskan kepada Attacker Agent
# Referensi ini digunakan untuk meneruskan instruksi dan mengambil kondisi NPC
var npc: CharacterBody2D

# Identitas unik Attacker yang diperoleh dari metadata NPC
var agent_id: String = ""

# Menyimpan instruksi terakhir yang diterima dari Coordinator
var current_instruction: Dictionary = {}

# Menyimpan tindakan yang sedang dijalankan oleh Attacker
# Nilai IDLE menunjukkan bahwa Attacker belum menerima instruksi
var current_action: String = "IDLE"

# Menyimpan jenis target yang menjadi tujuan Attacker
# Dapat berupa PLAYER, POSITION, atau NONE
var current_target_type: String = "NONE"

# Menghitung waktu sejak laporan terakhir dikirim
var report_timer: float = 0.0

# Menyimpan posisi NPC ketika laporan terakhir dikirim
# Digunakan sebagai pembanding untuk mendeteksi perubahan posisi
var last_reported_position: Vector2 = Vector2.ZERO

# Menyimpan status pathfinding NPC pada laporan sebelumnya
# Digunakan untuk mendeteksi perubahan status pergerakan
var last_reported_status: String = ""

# Menyimpan tindakan Attacker pada laporan sebelumnya
# Digunakan untuk mendeteksi perubahan tindakan yang sedang dijalankan
var last_reported_action: String = ""

# Menginisialisasi Attacker Agent dengan NPC yang ditugaskan
func setup(attacker_npc: CharacterBody2D) -> bool:
	# Memeriksa apakah NPC yang diberikan masih valid
	if not is_instance_valid(attacker_npc):
		push_warning("AttackerAgent gagal: NPC tidak valid.")
		return false

	# Memastikan NPC memiliki fungsi untuk menerima instruksi
	# Fungsi tersebut diperlukan untuk meneruskan perintah dari Attacker
	if not attacker_npc.has_method("receive_instruction"):
		push_warning("AttackerAgent gagal: NPC tidak memiliki receive_instruction().")
		return false

	# Mengambil role NPC yang sebelumnya disimpan oleh AgentController
	var assigned_role = str(attacker_npc.get_meta("agent_role", ""))

	# Memastikan NPC yang diberikan memiliki role ATTACKER
	if assigned_role != "ATTACKER":
		push_warning("AttackerAgent gagal: NPC bukan memiliki role ATTACKER.")
		return false

	# Menyimpan referensi NPC yang akan dikelola oleh Attacker
	npc = attacker_npc

	# Mengambil identitas unik Attacker dari metadata NPC
	# Jika metadata tidak tersedia, nama NPC digunakan sebagai alternatif
	agent_id = str(npc.get_meta("agent_id", npc.name))

	# Mengatur kondisi awal Attacker sebelum menerima instruksi
	current_instruction.clear()
	current_action = "IDLE"
	current_target_type = "NONE"

	# Mengatur ulang timer pengiriman laporan
	report_timer = 0.0

	# Menyimpan posisi awal NPC sebagai pembanding laporan berikutnya
	last_reported_position = npc.global_position

	# Mengambil status pathfinding awal NPC
	last_reported_status = _get_path_status()

	# Menyimpan tindakan awal Attacker
	last_reported_action = current_action

	# Menampilkan informasi bahwa Attacker berhasil diinisialisasi
	print("================================")
	print("ATTACKER AGENT INITIALIZED")
	print("Agent ID : ", agent_id)
	print("NPC Name : ", npc.name)
	print("================================")

	return true

# Menerima dan menjalankan instruksi dari Coordinator
func receive_instruction(instruction: Dictionary) -> bool:
	# Memastikan Attacker masih memiliki NPC yang valid
	if not is_active():
		push_warning("AttackerAgent tidak aktif: " + agent_id)
		return false

	# Memastikan instruksi yang diterima tidak kosong
	if instruction.is_empty():
		push_warning("AttackerAgent menerima instruksi kosong: " + agent_id)
		return false

	# Mengambil jenis tindakan yang diberikan oleh Coordinator
	# Mengubah action menjadi huruf kapital agar konsisten
	var action = str(instruction.get("action", "")).to_upper()

	# Menampilkan informasi instruksi yang diterima untuk debugging
	print("")
	print("Attacker menerima instruksi: ", agent_id)
	print("Action: ", action)

	# Memvalidasi instruksi sebelum diteruskan kepada NPC
	if not _validate_instruction(instruction):
		push_warning("Instruksi tidak valid untuk Attacker: " + agent_id)
		return false

	# Menyiapkan Dictionary untuk menyesuaikan format instruksi NPC
	var npc_instruction: Dictionary = {}

	# Menerjemahkan action dari Coordinator menjadi instruksi NPC
	match action:
		# ATTACK dan CHASE mengarahkan NPC untuk mengejar Player
		"ATTACK", "CHASE":
			current_action = "ATTACKING"
			current_target_type = "PLAYER"

			# Menentukan Player sebagai target pergerakan NPC
			npc_instruction = {
				"target_type": "PLAYER"
			}

		# MOVE mengarahkan NPC menuju posisi tertentu
		"MOVE":
			var destination = instruction["target_position"]

			# Mengubah koordinat Dictionary menjadi Vector2
			# Agar posisi dapat diteruskan dalam format yang digunakan NPC
			if destination is Dictionary:
				destination = Vector2(float(destination["x"]), float(destination["y"]))

			current_action = "MOVING"
			current_target_type = "POSITION"

			# Menentukan posisi tujuan yang harus dicapai NPC
			npc_instruction = {
				"target_type": "POSITION",
				"target_position": destination
			}

		# HOLD menginstruksikan NPC untuk menghentikan pergerakannya
		"HOLD":
			current_action = "HOLDING"
			current_target_type = "NONE"

			# Menentukan bahwa NPC tidak memiliki target pergerakan
			npc_instruction = {
				"target_type": "HOLD"
			}

		# Menangani action yang tidak dikenali
		_:
			push_warning("Action tidak dikenali: " + action)
			return false

	# Memastikan NPC masih memiliki fungsi untuk menerima instruksi
	if not npc.has_method("receive_instruction"):
		push_warning("NPC tidak memiliki receive_instruction(): " + agent_id)
		return false

	# Meneruskan instruksi yang sudah disesuaikan kepada NPC
	# Pergerakan dan pathfinding tetap ditangani oleh script NPC
	npc.receive_instruction(npc_instruction)

	# Menyimpan instruksi asli dari Coordinator sebagai instruksi aktif
	current_instruction = instruction.duplicate(true)
	current_instruction["action"] = action

	# Menampilkan informasi penerusan instruksi untuk debugging
	print("Instruksi diteruskan kepada NPC: ", agent_id)
	print("NPC Instruction: ", npc_instruction)
	print("Current Action: ", current_action)

	# Mengatur ulang timer agar laporan kondisi terbaru segera dikirim
	report_timer = 0.0

	# Mengirim laporan setelah Attacker menerima instruksi
	send_report()

	return true

# Memvalidasi instruksi sebelum dijalankan
func _validate_instruction(instruction: Dictionary) -> bool:
	# Mengambil jenis tindakan yang terdapat dalam instruksi
	var action = str(instruction.get("action", "")).to_upper()

	# Memeriksa apakah action termasuk tindakan yang didukung
	match action:
		# ATTACK, CHASE, dan HOLD tidak membutuhkan koordinat tujuan
		"ATTACK", "CHASE", "HOLD":
			return true

		# MOVE membutuhkan koordinat sebagai posisi tujuan NPC
		"MOVE":
			# Memastikan instruksi memiliki target_position
			if not instruction.has("target_position"):
				return false

			var destination = instruction["target_position"]

			# Memeriksa koordinat apabila diberikan dalam bentuk Vector2
			if destination is Vector2:
				return is_finite(destination.x) and is_finite(destination.y)

			# Memeriksa koordinat apabila diberikan dalam bentuk Dictionary
			if destination is Dictionary:
				# Memastikan Dictionary memiliki koordinat x dan y
				if not destination.has("x") or not destination.has("y"):
					return false

				var x = destination["x"]
				var y = destination["y"]

				# Memastikan kedua koordinat memiliki tipe data numerik
				if not _is_numeric(x) or not _is_numeric(y):
					return false

				# Memastikan nilai koordinat merupakan angka yang valid
				return is_finite(float(x)) and is_finite(float(y))

			# Menolak format posisi yang tidak didukung
			return false

		# Menolak action yang tidak terdaftar
		_:
			return false

# Memeriksa apakah nilai merupakan angka
func _is_numeric(value: Variant) -> bool:
	# Memastikan nilai memiliki tipe data Integer atau Float
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT

# Memperbarui kondisi Attacker
# Dipanggil secara berkala oleh Coordinator
func update(delta: float) -> void:
	# Memastikan NPC yang dikelola masih aktif
	if not is_active():
		return

	# Tidak perlu mengirim laporan jika Attacker belum menerima instruksi
	if current_action == "IDLE":
		return

	# Menambahkan waktu yang telah berlalu ke timer laporan
	report_timer += delta

	# Mengambil posisi terbaru NPC
	var current_position = npc.global_position

	# Mengambil status pathfinding terbaru NPC
	var current_status = _get_path_status()

	# Memeriksa apakah posisi NPC berubah melebihi batas yang ditentukan
	var position_changed = current_position.distance_to(last_reported_position) >= POSITION_REPORT_DISTANCE

	# Memeriksa perubahan status pathfinding atau tindakan Attacker
	var status_changed = current_status != last_reported_status or current_action != last_reported_action

	# Mengirim laporan apabila terdapat perubahan kondisi
	# Atau interval pengiriman laporan telah tercapai
	if position_changed or status_changed or report_timer >= REPORT_INTERVAL:
		send_report()

# Menghasilkan laporan kondisi Attacker
func get_report() -> Dictionary:
	# Memastikan NPC masih valid sebelum mengambil informasi
	if not is_active():
		return {}

	# Mengambil posisi terbaru NPC
	var current_position = npc.global_position

	# Mengambil posisi target apabila tersedia
	var target_position = _get_target_position()

	# Menyusun informasi kondisi Attacker dalam bentuk Dictionary
	var report: Dictionary = {
		"agent_id": agent_id,
		"role": "ATTACKER",
		"action": current_action,
		"target_type": current_target_type,
		"position": {
			"x": current_position.x,
			"y": current_position.y
		},
		"path_status": _get_path_status(),
		"is_holding": current_action == "HOLDING"
	}

	# Menambahkan informasi target apabila NPC memiliki posisi tujuan
	if target_position != null:
		var destination: Vector2 = target_position

		# Menyimpan koordinat target dalam laporan
		report["target_position"] = {
			"x": destination.x,
			"y": destination.y
		}

		# Menghitung jarak NPC terhadap target yang dituju
		report["distance_to_target"] = current_position.distance_to(destination)

	return report

# Mengambil posisi target NPC
func _get_target_position() -> Variant:
	# Memastikan NPC masih aktif sebelum mengambil posisi target
	if not is_active():
		return null

	# Memastikan NPC memiliki fungsi untuk memperoleh posisi target
	if not npc.has_method("get_current_target_position"):
		return null

	# Mengambil posisi target melalui fungsi milik NPC
	var position = npc.get_current_target_position()

	# Memastikan posisi yang diperoleh memiliki tipe Vector2
	if position is Vector2:
		return position

	# Mengembalikan null apabila posisi target tidak tersedia
	return null

# Mengambil status pathfinding NPC
func _get_path_status() -> String:
	# Mengembalikan status INACTIVE apabila NPC sudah tidak valid
	if not is_active():
		return "INACTIVE"

	# Mengambil nilai path_status dari NPC
	var status = npc.get("path_status")

	# Mengembalikan UNKNOWN apabila NPC tidak memiliki properti tersebut
	if status == null:
		return "UNKNOWN"

	# Mengubah status menjadi String agar dapat disimpan dalam laporan
	return str(status)

# Mengirim laporan kepada Coordinator
func send_report() -> void:
	# Memastikan NPC masih valid sebelum mengirimkan laporan
	if not is_active():
		return

	# Menghasilkan laporan terbaru berdasarkan kondisi Attacker
	var report = get_report()

	# Memastikan laporan memiliki informasi sebelum dikirim
	if report.is_empty():
		return

	# Mengirimkan laporan melalui signal report_sent
	# Coordinator menerima laporan melalui koneksi signal ini
	report_sent.emit(agent_id, report)

	# Memperbarui posisi terakhir yang telah dilaporkan
	last_reported_position = npc.global_position

	# Memperbarui status pathfinding terakhir yang telah dilaporkan
	last_reported_status = _get_path_status()

	# Memperbarui tindakan terakhir yang telah dilaporkan
	last_reported_action = current_action

	# Mengatur ulang timer setelah laporan dikirim
	report_timer = 0.0

# Meminta Attacker mengirim laporan terbaru
func request_report() -> void:
	# Mengirim laporan secara langsung ketika diminta Coordinator
	send_report()

# Menghentikan pergerakan Attacker
func stop() -> void:
	# Mengirim instruksi HOLD melalui mekanisme penerimaan instruksi
	receive_instruction({
		"action": "HOLD"
	})

# Melanjutkan pengejaran Player
func resume() -> void:
	# Mengirim instruksi CHASE agar NPC kembali mengejar Player
	receive_instruction({
		"action": "CHASE"
	})

# Memeriksa apakah Attacker masih aktif
func is_active() -> bool:
	# Attacker dianggap aktif apabila NPC yang dikelola masih valid
	return is_instance_valid(npc)
