extends RefCounted
class_name BattleAI

# Algoritma yang digunakan
var algorithm: String = "minimax"

# Depth maksimum pencarin
var depth: int = 3

# Objek algoritma Minimax dan Aplha-Beta
var minimax
var alpha_beta

# Konstruktor battle ai dengan pilihan algoritma dan depth
func _init( selected_algorithm: String = "minimax", search_depth: int = 3):
	# Menyimpan algoritma yang dipilih
	algorithm = selected_algorithm
	# Menyimpan depth yang digunakan
	depth = search_depth
	# Membuat objek minimax dan alpha-beta dengan depth tersebut
	minimax = Minimax.new(depth)
	alpha_beta = AlphaBeta.new(depth)

# Meneruskan urutan action ke alpha-beta untuk eksperimen action ordering
func set_action_order(order: Array) -> void:
	alpha_beta.set_action_order(order)

# Fungsi untuk memintai ai mencari action terbaik (hanya untuk melakukan pencarian)
func get_best_action(state, evaluation) -> SearchResult:
	print("\n========== BATTLE AI ==========")
	print("[BattleAI] Fungsi get_best_action() dipanggil.")
	print("[BattleAI] Algorithm: ", algorithm)
	print("[BattleAI] Depth: ", depth)
	print("[BattleAI] State: ", state)
	print("[BattleAI] Evaluation tersedia: ", evaluation != null)

	var result: Dictionary

	if algorithm == "alpha_beta":
		print("[BattleAI] Menjalankan Alpha-Beta...")
		result = alpha_beta.find_best_action(state, evaluation)
	else:
		print("[BattleAI] Menjalankan Minimax...")
		result = minimax.find_best_action(state, evaluation)

	print("[BattleAI] Search result: ", result)

	var required_keys = [
		"best_action",
		"best_score",
		"node_count",
		"depth",
		"action_scores",
		"execution_time_ms"
	]

	for key in required_keys:
		if not result.has(key):
			push_error("[BattleAI] Hasil pencarian tidak memiliki key: " + key)
			return null

	print("[BattleAI] Best Action: ", result["best_action"])
	print("[BattleAI] Best Score: ", result["best_score"])
	print("[BattleAI] Node Count: ", result["node_count"])
	print("[BattleAI] Execution Time: ", result["execution_time_ms"], " ms")
	print("================================")

	# Mengubah dictionary hasil pencarian menjadi SearchResult
	return SearchResult.new(
		result["best_action"],
		result["best_score"],
		result["node_count"],
		result["depth"],
		algorithm,
		result["action_scores"],
		result["execution_time_ms"]
	)
