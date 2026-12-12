
extends RefCounted
# Script ini bisa dipakai oleh script lain, tetapi bukan Node yang masuk ke Scene Tree.

class_name PlanningLog
# Memberi nama class supaya script lain bisa mengenali dan membuat objek PlanningLog.

const STATUS_PENDING := "pending"
# Status pending berarti aksi sudah direncanakan, tetapi belum dikerjakan.

const STATUS_SENT := "sent"
# Status sent berarti aksi sudah dikirim ke BattleSystem.

const STATUS_EXECUTED := "executed"
# Status executed berarti aksi berhasil dijalankan.

const STATUS_REJECTED := "rejected"
# Status rejected berarti aksi ditolak atau gagal dijalankan.

const STATUS_SKIPPED := "skipped"
# Status skipped berarti aksi dilewati dan tidak dijalankan.

const EVENT_PLAN := "plan"
# Jenis event untuk mencatat hasil pembuatan rencana NPC.

const EVENT_VALIDATION := "validation"
# Jenis event untuk mencatat hasil pemeriksaan aksi.

const EVENT_EXECUTION := "execution"
# Jenis event untuk mencatat proses dan hasil pelaksanaan aksi.

const EVENT_REPLAN := "replan"
# Jenis event untuk mencatat ketika sistem membuat rencana baru.

const EVENT_FALLBACK := "fallback"
# Jenis event untuk mencatat ketika sistem memakai aksi cadangan.

const EVENT_GOAL := "goal"
# Jenis event untuk mencatat apakah tujuan planning sudah tercapai.

const EVENT_RESULT := "result"
# Jenis event untuk mencatat hasil akhir proses planning.

const EVENT_ERROR := "integration_error"
# Jenis event untuk mencatat kesalahan saat sistem saling terhubung.

# Menyimpan seluruh riwayat aktivitas planning berdasarkan urutan kejadian.
var entries: Array = []
# Array ini menjadi tempat menyimpan semua catatan aktivitas.

var seq_counter: int = 0
# Angka ini dipakai sebagai nomor urut setiap catatan yang dibuat.

# Menghapus seluruh riwayat dan mengatur ulang nomor urut entri.
func clear_log() -> void:
	# Mengosongkan semua catatan yang sudah tersimpan.
	entries.clear()

	# Mengembalikan nomor urut ke angka 0.
	seq_counter = 0

# Membuat entri baru dengan nomor urut dan salinan data agar riwayat tidak berubah dari luar.
func _add_entry(turn: int, event_type: String, data: Dictionary = {}) -> Dictionary:
	# Menambah nomor urut setiap kali ada catatan baru.
	seq_counter += 1

	# Membuat Dictionary untuk menyimpan informasi satu kejadian.
	var entry := {
		# Menyimpan nomor urut catatan.
		"seq_id": seq_counter,
		# Menyimpan nomor giliran atau turn saat kejadian berlangsung.
		"turn": turn,
		# Menyimpan jenis kejadian, misalnya plan atau execution.
		"event_type": event_type,
		# Menyimpan detail kejadian dalam bentuk salinan Dictionary.
		"data": data.duplicate(true)
	}

	# Memasukkan catatan baru ke dalam array entries.
	entries.append(entry)

	# Mengembalikan salinan catatan agar data asli tidak mudah berubah dari luar.
	return entry.duplicate(true)

# Mencatat hasil pencarian plan beserta seluruh langkah yang dihasilkan.
func log_plan(turn: int, plan: Dictionary) -> void:
	# Membuat Dictionary khusus untuk menyimpan informasi hasil planning.
	var plan_data := {
		# Menyimpan status hasil planning, atau no_plan jika status tidak ditemukan.
		"status": str(plan.get("status", "no_plan")),
		# Menyimpan metode pencarian yang digunakan, misalnya UCS atau A*.
		"mode": str(plan.get("mode", "")),
		# Menyimpan tujuan yang ingin dicapai oleh planning.
		"goal": str(plan.get("goal", "")),
		# Menyimpan semua langkah yang dihasilkan oleh planner.
		"steps": plan.get("steps", []).duplicate(true),
		# Menyimpan total biaya dari seluruh langkah planning.
		"total_cost": int(plan.get("total_cost", 0)),
		# Menyimpan jumlah node yang sudah diperiksa oleh planner.
		"nodes_expanded": int(plan.get("nodes_expanded", 0)),
		# Menyimpan lama waktu yang dibutuhkan untuk membuat plan.
		"time_ms": float(plan.get("time_ms", 0.0)),
		# Menyimpan alasan jika planning gagal atau memiliki keterangan tertentu.
		"reason": str(plan.get("reason", ""))
	}

	# Menambahkan hasil planning ke dalam riwayat aktivitas.
	_add_entry(turn, EVENT_PLAN, plan_data)

	# Mengulang setiap langkah yang ada di dalam hasil planning.
	for step in plan.get("steps", []):
		# Membuat catatan untuk setiap aksi yang direncanakan.
		_add_entry(turn, EVENT_EXECUTION, {
			# Menyimpan jenis aksi yang akan dilakukan NPC.
			"action": str(step.get("action", "")),
			# Menyimpan identitas NPC yang mendapat tugas.
			"npc": str(step.get("npc", "")),
			# Menyimpan biaya dari aksi tersebut.
			"cost": int(step.get("cost", 0)),
			# Memberi status awal bahwa aksi masih menunggu.
			"status": STATUS_PENDING,
			# Menjelaskan bahwa aksi belum dijalankan karena masih menunggu giliran eksekusi.
			"reason": "waiting_for_execution"
		})

# Mencatat hasil validasi aksi beserta alasan diterima atau ditolaknya aksi.
func log_validation(turn: int, action: Dictionary, is_valid: bool, reason: String) -> void:
	# Menyimpan informasi apakah aksi lolos pemeriksaan atau tidak.
	_add_entry(turn, EVENT_VALIDATION, {
		# Menyimpan jenis aksi yang sedang diperiksa.
		"action": str(action.get("type", "")),
		# Menyimpan NPC yang melakukan aksi tersebut.
		"npc": str(action.get("npc", "")),
		# Menyimpan hasil pemeriksaan dalam bentuk true atau false.
		"valid": is_valid,
		# Menyimpan alasan aksi diterima atau ditolak.
		"reason": reason
	})

# Mencatat bahwa aksi sudah dikirim dari controller ke battle.
func log_sent(turn: int, action: Dictionary) -> void:
	# Menambahkan catatan bahwa aksi sudah dikirim untuk dijalankan.
	_add_entry(turn, EVENT_EXECUTION, {
		# Menyimpan jenis aksi yang dikirim.
		"action": str(action.get("type", "")),
		# Menyimpan NPC yang akan menjalankan aksi.
		"npc": str(action.get("npc", "")),
		# Menyimpan biaya aksi.
		"cost": int(action.get("cost", 0)),
		# Mengubah status aksi menjadi sent.
		"status": STATUS_SENT,
		# Memberi keterangan bahwa aksi sudah dikirim ke BattleSystem.
		"reason": "action_sent_to_battle"
	})

# Mencatat hasil akhir eksekusi aksi berdasarkan respons dari battle.
func log_execution(turn: int, action: Dictionary, status: String, reason: String) -> void:
	# Menyalin status yang diterima dari hasil eksekusi.
	var normalized_status := status

	# Memeriksa apakah status yang diterima berupa error.
	if status == "error":
		# Mengubah status error menjadi rejected agar format status tetap seragam.
		normalized_status = STATUS_REJECTED

	# Memastikan status hanya memakai salah satu dari tiga status akhir yang diperbolehkan.
	if normalized_status != STATUS_EXECUTED and normalized_status != STATUS_REJECTED and normalized_status != STATUS_SKIPPED:
		# Jika status tidak cocok, sistem menganggap aksi dilewati.
		normalized_status = STATUS_SKIPPED

	# Menyimpan hasil akhir eksekusi aksi ke dalam riwayat.
	_add_entry(turn, EVENT_EXECUTION, {
		# Menyimpan jenis aksi yang sudah diproses.
		"action": str(action.get("type", "")),
		# Menyimpan NPC yang melakukan aksi.
		"npc": str(action.get("npc", "")),
		# Menyimpan biaya aksi.
		"cost": int(action.get("cost", 0)),
		# Menyimpan status akhir setelah eksekusi.
		"status": normalized_status,
		# Menyimpan alasan atau keterangan hasil eksekusi.
		"reason": reason
	})

# Mencatat langkah plan lama yang dibatalkan dan alasan pembatalannya.
func log_plan_step_cancelled(turn: int, step: Dictionary, reason: String) -> void:
	# Menyimpan informasi bahwa langkah dari plan lama tidak jadi dijalankan.
	_add_entry(turn, EVENT_EXECUTION, {
		# Mengambil jenis aksi, dengan alternatif type jika action tidak tersedia.
		"action": str(step.get("action", step.get("type", ""))),
		# Menyimpan identitas NPC yang mendapat langkah tersebut.
		"npc": str(step.get("npc", "")),
		# Menyimpan biaya dari langkah yang dibatalkan.
		"cost": int(step.get("cost", 0)),
		# Memberi status skipped karena langkah tidak jadi dijalankan.
		"status": STATUS_SKIPPED,
		# Menyimpan alasan mengapa langkah dibatalkan.
		"reason": reason
	})

# Mencatat kesalahan integrasi dari battle, inference engine, atau proses planning.
func log_integration_error(turn: int, source: String, message: String) -> void:
	# Menambahkan catatan ketika terjadi kesalahan antarbagian sistem.
	_add_entry(turn, EVENT_ERROR, {
		# Menyimpan nama sistem atau bagian yang mengalami masalah.
		"source": source,
		# Menyimpan pesan yang menjelaskan kesalahan tersebut.
		"message": message
	})

# Mencatat proses replan beserta plan baru yang dihasilkan.
func log_replan(turn: int, reason: String, new_plan: Dictionary) -> void:
	# Menyimpan informasi bahwa planner membuat rencana pengganti.
	_add_entry(turn, EVENT_REPLAN, {
		# Menyimpan alasan mengapa sistem perlu membuat rencana baru.
		"reason": reason,
		# Menyimpan status dari rencana baru.
		"status": str(new_plan.get("status", "no_plan")),
		# Menyimpan metode pencarian yang digunakan untuk rencana baru.
		"mode": str(new_plan.get("mode", "")),
		# Menyimpan langkah-langkah dari rencana baru.
		"steps": new_plan.get("steps", []).duplicate(true),
		# Menyimpan total biaya rencana baru.
		"total_cost": int(new_plan.get("total_cost", 0)),
		# Menyimpan jumlah node yang diperiksa saat membuat rencana baru.
		"nodes_expanded": int(new_plan.get("nodes_expanded", 0)),
		# Menyimpan waktu yang dibutuhkan untuk membuat rencana baru.
		"time_ms": float(new_plan.get("time_ms", 0.0)),
		# Menyimpan alasan tambahan dari hasil planner.
		"plan_reason": str(new_plan.get("reason", ""))
	})

	# Mengulang setiap langkah yang ada dalam rencana baru.
	for step in new_plan.get("steps", []):
		# Mencatat setiap langkah baru sebagai aksi yang masih menunggu eksekusi.
		_add_entry(turn, EVENT_EXECUTION, {
			# Menyimpan jenis aksi yang akan dilakukan.
			"action": str(step.get("action", "")),
			# Menyimpan NPC yang akan melakukan aksi.
			"npc": str(step.get("npc", "")),
			# Menyimpan biaya dari aksi tersebut.
			"cost": int(step.get("cost", 0)),
			# Memberi status pending karena aksi belum dijalankan.
			"status": STATUS_PENDING,
			# Menjelaskan bahwa aksi sedang menunggu giliran eksekusi dari plan baru.
			"reason": "waiting_for_replanned_execution"
		})

# Mencatat penggunaan fallback untuk NPC yang tidak memiliki aksi dari plan utama.
func log_fallback(turn: int, npc_id: String, reason: String, action_type: String = "NORMAL_ATTACK") -> void:
	# Menyimpan informasi ketika NPC harus memakai aksi cadangan.
	_add_entry(turn, EVENT_FALLBACK, {
		# Menyimpan identitas NPC yang menggunakan fallback.
		"npc": npc_id,
		# Menyimpan jenis aksi cadangan yang digunakan.
		"action": action_type,
		# Memberi status khusus bahwa aksi berasal dari fallback.
		"status": "fallback",
		# Menyimpan alasan mengapa fallback digunakan.
		"reason": reason
	})

# Mencatat apakah seluruh NPC hidup berhasil menyelesaikan aksinya.
func log_goal(turn: int, goal_reached: bool, unresolved_npcs: Array) -> void:
	# Menyiapkan status awal yang menganggap tujuan sudah tercapai.
	var result_status := "goal_reached"

	# Memeriksa apakah masih ada NPC hidup yang belum menyelesaikan aksi.
	if not goal_reached:
		# Mengubah status jika tujuan ternyata belum tercapai.
		result_status = "goal_not_reached"

	# Menyimpan hasil pemeriksaan tujuan planning.
	_add_entry(turn, EVENT_GOAL, {
		# Menjelaskan tujuan utama planning.
		"goal": "all_alive_npc_resolved",
		# Menyimpan hasil pemeriksaan tujuan dalam bentuk true atau false.
		"goal_reached": goal_reached,
		# Menyimpan status apakah tujuan berhasil dicapai.
		"status": result_status,
		# Menyimpan daftar NPC yang belum menyelesaikan aksi.
		"unresolved_npcs": unresolved_npcs.duplicate()
	})

	# Mencatat hasil akhir fase planning untuk keperluan evaluasi.
	_add_entry(turn, EVENT_RESULT, {
		# Menyimpan status akhir dari fase planning.
		"status": result_status,
		# Menyimpan daftar NPC yang masih belum menyelesaikan aksi.
		"unresolved_npcs": unresolved_npcs.duplicate()
	})

# Mengambil status terbaru setiap kombinasi aksi dan NPC pada turn tertentu.
func get_latest_action_statuses(turn: int) -> Dictionary:
	# Menyiapkan Dictionary kosong untuk menyimpan status terbaru.
	var latest := {}

	# Memeriksa setiap catatan yang tersimpan di dalam entries.
	for e in entries:
		# Melewati catatan jika turn-nya berbeda atau jenis event-nya bukan execution.
		if int(e["turn"]) != turn or str(e["event_type"]) != EVENT_EXECUTION:
			continue

		# Mengambil detail data dari catatan yang sedang diperiksa.
		var d: Dictionary = e["data"]

		# Mengambil jenis aksi dari data catatan.
		var action_type := str(d.get("action", ""))

		# Memeriksa apakah catatan memiliki informasi jenis aksi.
		if action_type.is_empty():
			# Melewati catatan yang tidak memiliki jenis aksi.
			continue

		# Mengambil identitas NPC yang berkaitan dengan aksi tersebut.
		var npc_id := str(d.get("npc", ""))

		# Menyimpan status terbaru berdasarkan gabungan jenis aksi dan identitas NPC.
		latest["%s|%s" % [action_type, npc_id]] = {
			# Menyimpan jenis aksinya.
			"action": action_type,
			# Menyimpan identitas NPC-nya.
			"npc": npc_id,
			# Menyimpan biaya aksi.
			"cost": int(d.get("cost", 0)),
			# Menyimpan status terakhir aksi tersebut.
			"status": str(d.get("status", "")),
			# Menyimpan alasan atau keterangan status tersebut.
			"reason": str(d.get("reason", "")),
			# Menyimpan nomor urut catatan agar urutannya bisa diketahui.
			"seq_id": int(e["seq_id"])
		}

	# Mengembalikan Dictionary yang berisi status terbaru setiap aksi dan NPC.
	return latest

# Mengambil status terbaru untuk satu aksi dan NPC tertentu.
func get_latest_status(turn: int, action_type: String, npc_id: String) -> String:
	# Mengambil seluruh status aksi terbaru pada turn yang diminta.
	var latest := get_latest_action_statuses(turn)

	# Membuat kunci berdasarkan jenis aksi dan identitas NPC.
	var key := "%s|%s" % [action_type, npc_id]

	# Memeriksa apakah aksi tersebut memiliki catatan.
	if not latest.has(key):
		# Mengembalikan string kosong jika catatan tidak ditemukan.
		return ""

	# Mengembalikan status terbaru dari aksi yang dicari.
	return str(latest[key]["status"])

# Memeriksa apakah masih ada aksi berstatus pending pada turn tertentu.
func has_pending_actions(turn: int) -> bool:
	# Mengulang semua status aksi terbaru pada turn tersebut.
	for item in get_latest_action_statuses(turn).values():
		# Memeriksa apakah ada aksi yang masih menunggu untuk dijalankan.
		if item["status"] == STATUS_PENDING:
			# Mengembalikan true jika masih ada aksi pending.
			return true

	# Mengembalikan false jika tidak ada aksi pending yang ditemukan.
	return false

# Mengambil catatan skipped tingkat NPC yang tidak terikat pada aksi tertentu.
func get_npc_level_skips(turn: int) -> Array:
	# Menyiapkan array kosong untuk menampung catatan NPC yang dilewati.
	var result: Array = []

	# Memeriksa setiap catatan yang tersimpan.
	for e in entries:
		# Melewati catatan jika turn berbeda atau jenis event bukan execution.
		if int(e["turn"]) != turn or str(e["event_type"]) != EVENT_EXECUTION:
			continue

		# Mengambil detail data dari catatan.
		var d: Dictionary = e["data"]

		# Memeriksa apakah catatan tidak terikat pada aksi tertentu dan statusnya skipped.
		if str(d.get("action", "")).is_empty() and str(d.get("status", "")) == STATUS_SKIPPED:
			# Memasukkan informasi NPC yang dilewati ke dalam array hasil.
			result.append({
				# Menyimpan identitas NPC yang dilewati.
				"npc": str(d.get("npc", "")),
				# Menyimpan alasan NPC tersebut dilewati.
				"reason": str(d.get("reason", "")),
				# Menyimpan nomor urut catatannya.
				"seq_id": int(e["seq_id"])
			})

	# Mengembalikan daftar NPC yang dilewati.
	return result

# Mengembalikan seluruh riwayat dengan salinan data.
func get_all_entries() -> Array:
	# Mengembalikan semua catatan dalam bentuk salinan agar data asli tetap aman.
	return entries.duplicate(true)

# Mengambil seluruh entri yang berasal dari turn tertentu.
func get_entries_by_turn(turn: int) -> Array:
	# Menyiapkan array kosong untuk menampung catatan dari turn yang dicari.
	var result: Array = []

	# Memeriksa setiap catatan yang tersimpan.
	for entry in entries:
		# Memeriksa apakah nomor turn catatan sama dengan turn yang diminta.
		if int(entry.get("turn", -1)) == turn:
			# Menambahkan salinan catatan yang cocok ke dalam array hasil.
			result.append(entry.duplicate(true))

	# Mengembalikan semua catatan dari turn tersebut.
	return result

# Mengambil seluruh entri dari turn yang paling baru dicatat.
func get_latest_turn_entries() -> Array:
	# Memeriksa apakah belum ada catatan sama sekali.
	if entries.is_empty():
		# Mengembalikan array kosong jika belum ada riwayat.
		return []

	# Mengambil nomor turn dari catatan paling akhir.
	var latest_turn: int = int(entries[entries.size() - 1]["turn"])

	# Mengambil semua catatan yang berasal dari turn terbaru.
	return get_entries_by_turn(latest_turn)

# Mengambil nomor turn terakhir yang tercatat.
func get_latest_turn() -> int:
	# Memeriksa apakah belum ada catatan.
	if entries.is_empty():
		# Mengembalikan -1 sebagai tanda bahwa belum ada turn yang tercatat.
		return -1

	# Mengembalikan nomor turn dari catatan terakhir.
	return int(entries[entries.size() - 1]["turn"])

# Mengembalikan jumlah seluruh entri dalam planning log.
func get_entry_count() -> int:
	# Mengembalikan jumlah catatan yang tersimpan di dalam entries.
	return entries.size()
