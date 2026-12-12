
extends RefCounted # Membuat class yang bisa digunakan tanpa Node.
class_name BattleState # Nama class untuk simulasi kondisi battle.

enum Action {ATTACK, DEFEND, POTION} # Daftar aksi yang tersedia dalam battle.

const PLAYER_MAX_HP := 100 # HP maksimal Player.
const NPC_MAX_HP := 100 # HP maksimal NPC.
const PLAYER_DAMAGE := 20 # Damage serangan Player.
const NPC_DAMAGE := 5 # Damage serangan NPC.
const DEFEND_REDUCTION := 0.5 # Pengurangan damage ketika defend.
const HEAL_AMOUNT := 10 # Jumlah HP yang dipulihkan potion.

var player_hp: int # Menyimpan HP Player saat ini.
var player_defending: bool = false # Menyimpan status defend Player.
var player_potions: int = 3 # Menyimpan jumlah potion Player.
var npc_hps: Array[int] = [] # Menyimpan HP setiap NPC.
var npc_defendings: Array[bool] = [] # Menyimpan status defend setiap NPC.
var npc_potions: Array[int] = [] # Menyimpan jumlah potion setiap NPC.
var npc_turn_order: Array[int] = [] # Menyimpan urutan giliran NPC.
var npc_turn_position: int = 0 # Menyimpan posisi NPC dalam urutan giliran.
var current_turn: String = "PLAYER" # Menentukan giliran Player atau NPC.
var target_index: int = 0 # Menyimpan index NPC yang menjadi target Player.

var npc_roles: Array[String] = []

# INISIALISASI BATTLE
func _init(player_hp_value: int = PLAYER_MAX_HP, npc_hp_value: int = NPC_MAX_HP, turn_value: String = "PLAYER", player_potions_value: int = 3, npc_potions_value: int = 3) -> void:
	player_hp = player_hp_value # Mengatur HP awal Player.
	current_turn = turn_value # Mengatur giliran awal.
	player_potions = player_potions_value # Mengatur jumlah potion Player.
	if npc_hp_value > 0: # Memastikan HP NPC valid.
		npc_hps.append(npc_hp_value) # Menambahkan HP NPC pertama.
		npc_defendings.append(false) # Mengatur NPC agar tidak sedang defend.
		npc_potions.append(npc_potions_value) # Mengatur potion NPC pertama.
	npc_turn_order.append_array(range(npc_hps.size())) # Membuat urutan awal NPC.

# MENYIAPKAN NPC DALAM BATTLE
func setup_npcs(count: int, hp_per_npc: int = NPC_MAX_HP) -> void:
	npc_hps.clear() # Menghapus data HP NPC sebelumnya.
	npc_defendings.clear() # Menghapus status defend sebelumnya.
	npc_potions.clear() # Menghapus data potion sebelumnya.
	npc_turn_order.clear() # Menghapus urutan NPC sebelumnya.
	for i in range(count): # Mengulang sesuai jumlah NPC.
		npc_hps.append(hp_per_npc) # Mengatur HP setiap NPC.
		npc_defendings.append(false) # Mengatur status defend awal.
		npc_potions.append(3) # Memberikan tiga potion kepada setiap NPC.
		npc_turn_order.append(i) # Menambahkan index NPC ke urutan giliran.
	npc_turn_position = 0 # Memulai urutan dari NPC pertama.
	target_index = 0 # Mengatur target awal ke NPC pertama.

# MENGATUR URUTAN NPC BERDASARKAN PLANNING
func set_npc_turn_order(order: Array) -> void:
	npc_turn_order.clear() # Menghapus urutan giliran sebelumnya.
	for index in order: # Membaca setiap index dari urutan Planning.
		var npc_index := int(index) # Mengubah index menjadi integer.
		if npc_index < 0 or npc_index >= npc_hps.size(): # Memeriksa batas index NPC.
			continue # Melewati index yang tidak valid.
		if npc_hps[npc_index] <= 0: # Memeriksa apakah NPC sudah mati.
			continue # Melewati NPC yang sudah mati.
		if not npc_turn_order.has(npc_index): # Mencegah index NPC tercatat dua kali.
			npc_turn_order.append(npc_index) # Menambahkan NPC ke urutan giliran.
	for i in range(npc_hps.size()): # Memeriksa seluruh NPC yang tersedia.
		if npc_hps[i] > 0 and not npc_turn_order.has(i): # Memeriksa NPC hidup yang belum masuk urutan.
			npc_turn_order.append(i) # Menambahkan NPC yang belum tercantum.
	npc_turn_position = 0 # Mengatur ulang posisi giliran NPC.

# MEMERIKSA KONDISI AKHIR BATTLE
func is_terminal() -> bool:
	if player_hp <= 0: # Memeriksa apakah Player sudah kalah.
		return true # Battle berakhir jika Player mati.
	for hp in npc_hps: # Memeriksa HP seluruh NPC.
		if hp > 0: # Memeriksa apakah masih ada NPC hidup.
			return false # Battle belum berakhir.
	return true # Battle berakhir jika seluruh NPC mati.

# MENCARI NPC HIDUP PERTAMA
func _first_living_npc() -> int:
	for i in range(npc_hps.size()): # Memeriksa seluruh NPC.
		if npc_hps[i] > 0: # Memeriksa apakah NPC masih hidup.
			return i # Mengembalikan index NPC yang ditemukan.
	return -1 # Mengembalikan -1 jika tidak ada NPC hidup.

# MENCARI TARGET PLAYER
func _get_player_target_index() -> int:
	if target_index >= 0 and target_index < npc_hps.size(): # Memeriksa apakah index target valid.
		if npc_hps[target_index] > 0: # Memeriksa apakah target masih hidup.
			return target_index # Menggunakan target yang dipilih Player.
	return _first_living_npc() # Menggunakan NPC hidup pertama jika target tidak valid.

# MENCARI NPC BERIKUTNYA YANG MASIH HIDUP
func _get_next_living_position(start_position: int) -> int:
	for i in range(start_position, npc_turn_order.size()): # Memeriksa urutan mulai dari posisi tertentu.
		var npc_index: int = npc_turn_order[i] # Mengambil index NPC dalam urutan.
		if npc_index >= 0 and npc_index < npc_hps.size(): # Memastikan index NPC valid.
			if npc_hps[npc_index] > 0: # Memeriksa apakah NPC masih hidup.
				return i # Mengembalikan posisi NPC berikutnya.
	return -1 # Mengembalikan -1 jika tidak ada NPC yang tersisa.

# MENGAMBIL AKSI YANG TERSEDIA
func get_available_actions() -> Array:
	if is_terminal():
		return []

	var actions: Array = []

	if current_turn == "PLAYER":
		actions = [Action.ATTACK, Action.DEFEND]

		if player_potions > 0 and player_hp < PLAYER_MAX_HP:
			actions.append(Action.POTION)

	elif current_turn == "NPC":
		var position := _get_next_living_position(npc_turn_position)

		if position == -1:
			return []

		var npc_index: int = npc_turn_order[position]

		# Serangan hanya tersedia jika diizinkan oleh role NPC.
		if can_npc_attack(npc_index):
			actions.append(Action.ATTACK)

		actions.append(Action.DEFEND)

		if npc_potions[npc_index] > 0 and npc_hps[npc_index] < NPC_MAX_HP:
			actions.append(Action.POTION)

	return actions

# MEMBUAT SIMULASI AKSI TANPA MENGUBAH STATE ASLI
func apply_action_simulation(action: int) -> BattleState:
	var next_state := BattleState.new(player_hp, 0, current_turn, player_potions, 0) # Membuat state simulasi baru.
	next_state.npc_hps = npc_hps.duplicate() # Menyalin HP NPC.
	next_state.npc_defendings = npc_defendings.duplicate() # Menyalin status defend NPC.
	next_state.npc_potions = npc_potions.duplicate() # Menyalin jumlah potion NPC.
	next_state.npc_roles = npc_roles.duplicate()
	next_state.npc_turn_order = npc_turn_order.duplicate() # Menyalin urutan giliran NPC.
	next_state.player_defending = player_defending # Menyalin status defend Player.
	next_state.player_potions = player_potions # Menyalin potion Player.
	next_state.npc_turn_position = npc_turn_position # Menyalin posisi giliran NPC.
	next_state.target_index = target_index # Menyalin target Player.
	
	if next_state.is_terminal(): # Memeriksa apakah state sudah berakhir.
		return next_state # Mengembalikan state tanpa perubahan.
	if current_turn == "NPC": # Memeriksa apakah aksi dilakukan NPC.
		var position := next_state._get_next_living_position(next_state.npc_turn_position) # Mencari posisi NPC yang bertindak.
		if position == -1: # Memeriksa apakah tidak ada NPC yang tersisa.
			next_state.current_turn = "PLAYER" # Mengembalikan giliran kepada Player.
			return next_state # Mengakhiri simulasi.
		var actor_index: int = next_state.npc_turn_order[position] # Mengambil index NPC yang bertindak.
		match action: # Memproses aksi NPC.
			Action.ATTACK: # Jika NPC memilih menyerang.
				var damage := NPC_DAMAGE # Mengatur damage awal NPC.
				if next_state.player_defending: # Memeriksa apakah Player sedang defend.
					damage = int(damage * DEFEND_REDUCTION) # Mengurangi damage serangan.
					next_state.player_defending = false # Menghapus status defend Player.
				next_state.player_hp = max(0, next_state.player_hp - damage) # Mengurangi HP Player.
			Action.DEFEND: # Jika NPC memilih defend.
				next_state.npc_defendings[actor_index] = true # Mengaktifkan defend NPC.
			Action.POTION: # Jika NPC memilih potion.
				if next_state.npc_potions[actor_index] > 0: # Memeriksa ketersediaan potion NPC.
					next_state.npc_hps[actor_index] = min(NPC_MAX_HP, next_state.npc_hps[actor_index] + HEAL_AMOUNT) # Memulihkan HP NPC.
					next_state.npc_potions[actor_index] -= 1 # Mengurangi jumlah potion NPC.
		next_state.npc_turn_position = position + 1 # Memindahkan posisi ke NPC berikutnya.
		var next_position := next_state._get_next_living_position(next_state.npc_turn_position) # Mencari NPC berikutnya yang masih hidup.
		if next_position == -1: # Memeriksa apakah seluruh NPC sudah bertindak.
			next_state.current_turn = "PLAYER" # Memberikan giliran kepada Player.
	else: # Jika aksi dilakukan Player.
		var player_target := next_state._get_player_target_index() # Mengambil target Player.
		if player_target == -1: # Memeriksa apakah tidak ada target hidup.
			return next_state # Mengakhiri simulasi jika tidak ada target.
		match action: # Memproses aksi Player.
			Action.ATTACK: # Jika Player memilih menyerang.
				var damage := PLAYER_DAMAGE # Mengatur damage awal Player.
				if next_state.npc_defendings[player_target]: # Memeriksa apakah NPC sedang defend.
					damage = int(damage * DEFEND_REDUCTION) # Mengurangi damage serangan.
					next_state.npc_defendings[player_target] = false # Menghapus status defend NPC.
				next_state.npc_hps[player_target] = max(0, next_state.npc_hps[player_target] - damage) # Mengurangi HP NPC.
				next_state.target_index = player_target # Mempertahankan target yang dipilih.
			Action.DEFEND: # Jika Player memilih defend.
				next_state.player_defending = true # Mengaktifkan defend Player.
			Action.POTION: # Jika Player memilih potion.
				if next_state.player_potions > 0: # Memeriksa ketersediaan potion Player.
					next_state.player_hp = min(PLAYER_MAX_HP, next_state.player_hp + HEAL_AMOUNT) # Memulihkan HP Player.
					next_state.player_potions -= 1 # Mengurangi jumlah potion Player.
		next_state.current_turn = "NPC" # Mengembalikan giliran kepada NPC.
		next_state.npc_turn_position = 0 # Memulai kembali urutan NPC dari awal.
	return next_state # Mengembalikan hasil simulasi.


# Memeriksa apakah NPC boleh melakukan serangan berdasarkan role.
func can_npc_attack(npc_index: int) -> bool:
	if npc_index < 0 or npc_index >= npc_roles.size():
		return false

	var role := npc_roles[npc_index]
	var living_attackers := 0
	var critical_attacker := false

	for i in range(npc_hps.size()):
		if i >= npc_roles.size():
			continue

		if npc_roles[i] != "ATTACKER":
			continue

		if npc_hps[i] <= 0:
			continue

		living_attackers += 1

		if npc_hps[i] <= NPC_MAX_HP * 0.3:
			critical_attacker = true

	if role == "ATTACKER":
		return true

	if role == "COORDINATOR":
		return critical_attacker or living_attackers == 0

	if role == "TRACKER":
		return living_attackers == 0

	return false
