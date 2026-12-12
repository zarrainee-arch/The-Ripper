
class_name InferenceEngine # Class utama untuk menjalankan inference
extends RefCounted # Class ini tidak perlu menjadi node Godot

const DECISION_NONE := "NONE" # Tidak ada aksi yang bisa dipilih
const DECISION_NORMAL := "NORMAL_ATTACK" # Aksi serangan normal
const DECISION_COORDINATED := "COORDINATED_ATTACK" # Aksi serangan koordinasi
const DECISION_WAIT := "WAIT" # Aksi menunggu

var knowledge_base: KnowledgeBase # Tempat mengambil aturan
var inference_log: InferenceLog # Tempat menyimpan hasil inference
var inference_counter: int = 0 # Menghitung jumlah proses inference


func _init(kb: KnowledgeBase = null, log: InferenceLog = null) -> void: # Menyiapkan komponen inference
	knowledge_base = kb if kb != null else KnowledgeBase.new() # Gunakan KB yang diberikan atau buat baru
	inference_log = log if log != null else InferenceLog.new() # Gunakan log yang diberikan atau buat baru


func infer(
	facts: Array[Dictionary], # Fakta kondisi battle saat ini
	subject: String, # NPC yang sedang diperiksa
	turn: int, # Nomor ronde saat ini
	wait_supported: bool = false # Cek apakah battle mendukung WAIT
) -> Dictionary:
	inference_counter += 1 # Tambah nomor proses inference

	var working_facts := facts.duplicate(true) # Salin fakta agar data asli tidak berubah
	var rules_checked: Array[Dictionary] = [] # Menyimpan semua aturan yang diperiksa
	var matched_rules: Array[String] = [] # Menyimpan aturan yang cocok
	var inferred_facts: Array[Dictionary] = [] # Menyimpan fakta hasil inference

	var npc_alive := _has_fact(working_facts, "alive", subject) # Cek apakah NPC masih hidup
	var has_turn := _has_fact(working_facts, "has_turn", subject, turn) # Cek apakah NPC punya giliran
	var target_alive := _has_fact(working_facts, "target_alive", "player") # Cek apakah Player masih hidup
	var acted := _has_fact(working_facts, "acted", subject, turn) # Cek apakah NPC sudah bertindak
	var role := _get_role(working_facts, subject) # Ambil role NPC
	var leader_id := _find_leader(working_facts) # Cari NPC yang menjadi Leader
	var leader_alive := not leader_id.is_empty() and _has_fact(working_facts, "alive", leader_id) # Cek apakah Leader hidup
	var leader_attacked := not leader_id.is_empty() and _has_fact(working_facts, "ally_attacked", leader_id, turn) # Cek apakah Leader sudah menyerang
	var coordination_used := _has_fact(working_facts, "coordination_used", subject, turn) # Cek apakah koordinasi sudah digunakan
	var coordinated := _has_fact(working_facts, "coordinated_attack", subject, turn) # Cek apakah fakta coordinated attack tersedia
	var wait_advised := _has_fact(working_facts, "wait_advised", subject, turn) # Cek apakah NPC disarankan menunggu

	var can_act := npc_alive and has_turn and target_alive and not acted # Syarat dasar NPC boleh bertindak
	_record_rule(rules_checked, matched_rules, "R0", can_act, "Requires alive, has_turn, target_alive and not acted.", {"subject": subject}) # Catat hasil R0

	_record_rule(rules_checked, matched_rules, "R6", not npc_alive, "NPC is dead.", {"subject": subject}) # Catat hasil R6

	if role == "LEADER" and npc_alive and has_turn and target_alive and not acted: # Periksa apakah subject adalah Leader yang bisa bertindak
		_record_rule(rules_checked, matched_rules, "R1", true, "Leader is eligible to act; attack confirmation must come from battle.", {"subject": subject}) # R1 cocok
	else: # Jika syarat Leader tidak terpenuhi
		_record_rule(rules_checked, matched_rules, "R1", false, "Subject is not an eligible living Leader.", {"subject": subject}) # R1 tidak cocok

	var is_follower := role == "FOLLOWER" # Cek apakah NPC adalah Follower
	var can_coordinate := is_follower and can_act and leader_alive and leader_attacked and not coordination_used # Cek syarat dasar koordinasi
	_record_rule(rules_checked, matched_rules, "R2", can_coordinate, "Requires living Leader attack, living Follower, unused coordination and action slot.", {"subject": subject, "leader": leader_id}) # Catat hasil R2

	var is_low_hp := _is_low_hp(working_facts, subject) # Cek apakah HP NPC di bawah 25 persen
	var should_wait := wait_supported and is_follower and can_act and is_low_hp # Cek apakah NPC perlu menunggu
	_record_rule(rules_checked, matched_rules, "R9", should_wait, "WAIT is advised for low-HP Follower only when supported.", {"subject": subject}) # Catat hasil R9

	if coordination_used: # Jika NPC sudah menggunakan koordinasi
		_record_rule(rules_checked, matched_rules, "R4", true, "Coordination already used this turn.", {"subject": subject}) # R4 cocok
	else: # Jika NPC belum menggunakan koordinasi
		_record_rule(rules_checked, matched_rules, "R4", false, "Coordination has not been used.", {"subject": subject}) # R4 tidak cocok

	var no_leader_attack := not leader_alive or not leader_attacked # Cek apakah Leader mati atau belum menyerang
	_record_rule(rules_checked, matched_rules, "R5", no_leader_attack, "Leader is dead or has not attacked.", {"leader": leader_id}) # Catat hasil R5

	var coordination_authorized := can_coordinate and not wait_advised and not should_wait # Koordinasi hanya boleh jika R2 terpenuhi dan WAIT tidak aktif
	_record_rule( # Catat hasil evaluasi R3
		rules_checked, # Daftar aturan yang diperiksa
		matched_rules, # Daftar aturan yang cocok
		"R3", # ID aturan koordinasi
		coordination_authorized, # Hasil akhir izin koordinasi
		"R2 and R3: coordinated attack is authorized." if coordination_authorized else "Coordination conditions are not satisfied or WAIT is active.", # Alasan hasil R3
		{"subject": subject} # NPC yang sedang diperiksa
	) # Selesai mencatat R3

	var normal_allowed := can_act and not coordination_authorized and not coordination_used and not wait_advised and not should_wait # Fallback hanya berlaku jika koordinasi dan WAIT tidak aktif
	_record_rule( # Catat hasil evaluasi R7
		rules_checked, # Daftar aturan yang diperiksa
		matched_rules, # Daftar aturan yang cocok
		"R7", # ID aturan fallback
		normal_allowed, # Hasil akhir izin serangan normal
		"Normal attack fallback requires no applicable coordination, no WAIT and a valid remaining action slot with a living target." if normal_allowed else "Fallback is blocked because coordination, WAIT or action eligibility conditions prevent normal attack.", # Alasan hasil R7
		{"subject": subject} # NPC yang sedang diperiksa
	) # Selesai mencatat R7

	var decision := DECISION_NONE # Aksi awal belum ditentukan
	var reason := "No valid action could be inferred." # Alasan awal jika tidak ada aksi
	var fallback_used := false # Penanda apakah fallback digunakan

	if not npc_alive: # Periksa apakah NPC mati
		reason = "R6: dead NPC cannot act." # NPC mati tidak boleh bertindak
	elif not can_act: # Periksa apakah syarat dasar bertindak gagal
		reason = "R0: NPC is not eligible to act." # NPC belum memenuhi syarat bertindak
	elif coordination_used: # Periksa apakah koordinasi sudah digunakan
		reason = "R4: coordination already used this turn." # Koordinasi kedua ditolak
	elif wait_advised or should_wait: # Periksa apakah NPC harus menunggu
		decision = DECISION_WAIT # Pilih aksi WAIT
		reason = "R9: low-HP Follower is advised to wait." # Catat alasan WAIT
	elif coordination_authorized: # Periksa apakah R3 mengizinkan koordinasi
		decision = DECISION_COORDINATED # Pilih coordinated attack
		reason = "R2 and R3: coordinated attack is authorized." # Catat alasan koordinasi
	elif normal_allowed: # Periksa apakah R7 mengizinkan fallback
		decision = DECISION_NORMAL # Pilih normal attack
		reason = "R7: normal attack fallback." # Catat alasan fallback
		fallback_used = true # Tandai bahwa fallback digunakan

	if not matched_rules.has("R8"): # Cek apakah R8 sudah tercatat
		_record_rule( # Catat R8 jika belum ada
			rules_checked, # Daftar aturan yang diperiksa
			matched_rules, # Daftar aturan yang cocok
			"R8", # ID aturan promosi Leader
			false, # Promosi tidak diproses di sini
			"Promotion is a phase transition and must be handled at round refresh.", # Alasan R8 tidak cocok
			{} # Tidak ada binding tambahan
		) # Selesai mencatat R8

	var result := { # Siapkan hasil inference
		"inference_id": inference_counter, # Nomor proses inference
		"turn": turn, # Ronde saat ini
		"subject": subject, # NPC yang diperiksa
		"facts_in": facts.duplicate(true), # Fakta yang digunakan
		"rules_checked": rules_checked, # Semua aturan yang diperiksa
		"matched_rules": matched_rules, # Aturan yang cocok
		"inferred_facts": inferred_facts, # Fakta baru hasil inference
		"decision": decision, # Aksi yang dipilih
		"reason": reason, # Alasan pemilihan aksi
		"fallback_used": fallback_used # Status penggunaan fallback
	} # Selesai membuat hasil inference

	inference_log.log_inference(result) # Simpan hasil ke log
	return result # Kembalikan hasil inference


func _record_rule(
	checked: Array[Dictionary], # Daftar hasil pemeriksaan aturan
	matched: Array[String], # Daftar ID aturan yang cocok
	rule_id: String, # ID aturan yang sedang diperiksa
	did_match: bool, # Status kecocokan aturan
	reason: String, # Alasan aturan cocok atau tidak
	bindings: Dictionary # Data NPC yang terkait aturan
) -> void:
	var rule := knowledge_base.get_rule(rule_id) # Ambil aturan dari Knowledge Base
	var description := str(rule.get("description", "")) # Ambil deskripsi aturan

	checked.append({ # Tambahkan hasil pemeriksaan ke daftar
		"rule_id": rule_id, # Simpan ID aturan
		"matched": did_match, # Simpan status kecocokan
		"why": reason, # Simpan alasan pemeriksaan
		"description": description, # Simpan deskripsi aturan
		"bindings": bindings.duplicate(true) # Salin data binding
	}) # Selesai menambahkan hasil

	if did_match: # Jika aturan cocok
		matched.append(rule_id) # Simpan ID aturan yang cocok


func _has_fact(
	facts: Array[Dictionary], # Daftar fakta yang diperiksa
	predicate: String, # Jenis fakta yang dicari
	subject: String, # NPC atau objek yang dicari
	turn: int = -1 # Ronde yang dicari, -1 berarti semua ronde
) -> bool:
	for fact in facts: # Periksa semua fakta satu per satu
		if str(fact.get("predicate", "")) != predicate: # Lewati jika jenis fakta berbeda
			continue # Lanjut ke fakta berikutnya
		if str(fact.get("subject", "")) != subject: # Lewati jika subject berbeda
			continue # Lanjut ke fakta berikutnya
		if turn >= 0 and int(fact.get("turn", -1)) != turn: # Lewati jika ronde berbeda
			continue # Lanjut ke fakta berikutnya
		return true # Fakta ditemukan
	return false # Fakta tidak ditemukan


func _get_role(facts: Array[Dictionary], subject: String) -> String: # Ambil role NPC
	for fact in facts: # Periksa semua fakta
		if str(fact.get("predicate", "")) == "role" and str(fact.get("subject", "")) == subject: # Cari fakta role milik NPC
			return str(fact.get("value", "")).to_upper() # Kembalikan role dalam huruf besar
	return "" # Kembalikan kosong jika role tidak ditemukan


func _find_leader(facts: Array[Dictionary]) -> String: # Cari NPC yang menjadi Leader
	for fact in facts: # Periksa semua fakta
		if str(fact.get("predicate", "")) == "role" and str(fact.get("value", "")).to_upper() == "LEADER": # Cari fakta dengan role Leader
			return str(fact.get("subject", "")) # Kembalikan ID Leader
	return "" # Kembalikan kosong jika Leader tidak ditemukan


func _is_low_hp(facts: Array[Dictionary], subject: String) -> bool: # Cek apakah HP NPC di bawah 25 persen
	var current_hp := -1.0 # Nilai awal HP saat ini
	var max_hp := -1.0 # Nilai awal HP maksimum

	for fact in facts: # Periksa semua fakta
		if str(fact.get("subject", "")) != subject: # Lewati fakta milik NPC lain
			continue # Lanjut ke fakta berikutnya
		match str(fact.get("predicate", "")): # Periksa jenis fakta
			"hp": # Jika fakta berisi HP saat ini
				current_hp = float(fact.get("value", -1)) # Ambil nilai HP
			"max_hp": # Jika fakta berisi HP maksimum
				max_hp = float(fact.get("value", -1)) # Ambil nilai HP maksimum

	return max_hp > 0.0 and current_hp >= 0.0 and current_hp / max_hp < 0.25 # True jika HP kurang dari 25 persen
