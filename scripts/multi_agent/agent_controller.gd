extends RefCounted
class_name AgentController

# Nama role yang digunakan oleh setiap agent
const ROLE_COORDINATOR: String = "COORDINATOR"
const ROLE_ATTACKER: String = "ATTACKER"
const ROLE_TRACKER: String = "TRACKER"

# Batas maksimal NPC dalam permainan
const MAX_NPC_COUNT: int = 5

# Distribusi role berdasarkan jumlah NPC
const ROLE_DISTRIBUTION: Dictionary = {
	1: {"attacker": 0, "tracker": 0},
	2: {"attacker": 1, "tracker": 0},
	3: {"attacker": 1, "tracker": 1},
	4: {"attacker": 2, "tracker": 1},
	5: {"attacker": 2, "tracker": 2}
}

# Membagikan role agent berdasarkan jumlah NPC
func assign_roles(npcs: Array[CharacterBody2D]) -> Dictionary:
	var valid_npcs: Array[CharacterBody2D] = []

	# Mengambil NPC yang masih aktif di dalam scene
	for enemy in npcs:
		if is_instance_valid(enemy):
			valid_npcs.append(enemy)

	var total_npcs: int = valid_npcs.size()

	# Memeriksa jumlah NPC sebelum pembagian role
	if total_npcs == 0:
		return {
			"success": false,
			"message": "Tidak ada NPC untuk diberi role."
		}

	if total_npcs > MAX_NPC_COUNT:
		return {
			"success": false,
			"message": "Jumlah NPC melebihi batas maksimum."
		}

	# Mengambil jumlah Attacker dan Tracker sesuai distribusi
	var distribution: Dictionary = ROLE_DISTRIBUTION[total_npcs]
	var attacker_count: int = int(distribution["attacker"])

	var coordinator: CharacterBody2D = null
	var attackers: Array[CharacterBody2D] = []
		# Menyimpan instance TrackerAgent yang dikelola Coordinator.
	var trackers: Array = []

	# NPC pertama ditetapkan sebagai Coordinator
	# NPC berikutnya dibagikan sebagai Attacker dan Tracker
	for i in range(total_npcs):
		var enemy: CharacterBody2D = valid_npcs[i]
		var role: String

		if i == 0:
			role = ROLE_COORDINATOR
			coordinator = enemy
		elif i <= attacker_count:
			role = ROLE_ATTACKER
			attackers.append(enemy)
		else:
			role = ROLE_TRACKER
			trackers.append(enemy)

		# Menyimpan identitas agent pada metadata NPC
		enemy.set_meta("agent_id", "AGENT-%02d" % (i + 1))
		enemy.set_meta("agent_role", role)

	# Mengembalikan hasil pembagian role
	return {
		"success": true,
		"coordinator": coordinator,
		"attackers": attackers,
		"trackers": trackers,
		"message": "Pembagian role agent berhasil."
	}
