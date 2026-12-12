
class_name KnowledgeBase # Class untuk menyimpan aturan inference
extends RefCounted # Class ini tidak perlu menjadi node Godot

const R0 := "R0" # Aturan NPC boleh bertindak
const R1 := "R1" # Aturan Leader melakukan serangan
const R2 := "R2" # Aturan kelayakan koordinasi Follower
const R3 := "R3" # Aturan izin Coordinated Attack
const R4 := "R4" # Aturan pembatasan penggunaan koordinasi
const R5 := "R5" # Aturan kondisi Leader
const R6 := "R6" # Aturan NPC mati
const R7 := "R7" # Aturan fallback Normal Attack
const R8 := "R8" # Aturan promosi Leader
const R9 := "R9" # Aturan WAIT untuk Follower HP rendah

var rules: Array[Dictionary] = [] # Daftar seluruh aturan


func _init() -> void: # Jalankan saat KnowledgeBase dibuat
	load_default_rules() # Muat aturan bawaan


func load_default_rules() -> void: # Memuat semua aturan default
	rules = [ # Mulai daftar aturan
		{"id": R0, "priority": 0, "description": "NPC can act when alive, has turn, target alive and not acted."}, # Syarat NPC boleh bertindak
		{"id": R1, "priority": 1, "description": "Confirmed Leader attack establishes ally_attacked."}, # Serangan Leader mengaktifkan koordinasi
		{"id": R2, "priority": 2, "description": "Leader attack enables eligible Follower coordination."}, # Follower yang memenuhi syarat boleh koordinasi
		{"id": R3, "priority": 3, "description": "Eligible coordination produces COORDINATED_ATTACK decision."}, # Koordinasi menghasilkan Coordinated Attack
		{"id": R4, "priority": 4, "description": "Prevent the same Follower from coordinating more than once in the same round."}, # Follower tidak boleh koordinasi dua kali dalam ronde yang sama
		{"id": R5, "priority": 5, "description": "No coordination if Leader is dead or has not attacked."}, # Koordinasi tidak berlaku jika Leader mati atau belum menyerang
		{"id": R6, "priority": 6, "description": "Dead NPC cannot act."}, # NPC mati tidak boleh bertindak
		{"id": R7, "priority": 7, "description": "Normal attack fallback when coordination does not apply."}, # Normal Attack menjadi aksi cadangan
		{"id": R8, "priority": 8, "description": "Promote strongest living Follower after Leader death."}, # Follower terkuat dipromosikan menjadi Leader
		{"id": R9, "priority": 9, "description": "Advise low-HP Follower to wait when WAIT is supported."} # Follower HP rendah disarankan menunggu
	] # Selesai memuat aturan


func get_rules() -> Array[Dictionary]: # Mengambil semua aturan
	return rules.duplicate(true) # Kembalikan salinan agar data asli aman


func get_rule(rule_id: String) -> Dictionary: # Mengambil aturan berdasarkan ID
	for rule in rules: # Periksa semua aturan
		if str(rule.get("id", "")) == rule_id: # Cari ID yang sesuai
			return rule.duplicate(true) # Kembalikan salinan aturan
	return {} # Kosong jika aturan tidak ditemukan


func set_rule(rule_id: String, updates: Dictionary) -> bool: # Mengubah isi aturan
	for index in range(rules.size()): # Periksa semua indeks aturan
		if str(rules[index].get("id", "")) == rule_id: # Cari aturan berdasarkan ID
			for key in updates: # Periksa data yang ingin diubah
				rules[index][key] = updates[key] # Terapkan perubahan
			return true # Berhasil mengubah aturan
	return false # Aturan tidak ditemukan


func add_rule(rule: Dictionary) -> bool: # Menambahkan aturan baru
	var rule_id := str(rule.get("id", "")) # Ambil ID aturan baru
	if rule_id.is_empty() or not get_rule(rule_id).is_empty(): # Tolak ID kosong atau duplikat
		return false # Gagal menambahkan aturan

	rules.append(rule.duplicate(true)) # Tambahkan salinan aturan
	return true # Berhasil menambahkan aturan


func remove_rule(rule_id: String) -> bool: # Menghapus aturan berdasarkan ID
	for index in range(rules.size()): # Periksa semua indeks aturan
		if str(rules[index].get("id", "")) == rule_id: # Cari aturan yang ingin dihapus
			rules.remove_at(index) # Hapus aturan dari daftar
			return true # Berhasil menghapus aturan
	return false # Aturan tidak ditemukan
