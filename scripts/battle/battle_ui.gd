extends CanvasLayer
signal return_to_menu_requested # Sinyal untuk kembali ke menu

var battle_system # Menyimpan referensi BattleSystem

# HP Player yang tampil di atas karakter
@onready var player_world_hp = $"../Player/HealthBar"

# UI battle
@onready var battle_panel = $BattlePanel
@onready var result_label = $ResultLabel
@onready var action_buttons = $ActionButtons

# Tombol aksi battle
@onready var attack_button: TextureButton = $ActionButtons/TextureButton
@onready var defend_button: TextureButton = $ActionButtons/TextureButton2
@onready var potion_button: TextureButton = $ActionButtons/TextureButton3

# Panel konfirmasi keluar battle
@onready var confirm_center: CenterContainer = $ConfirmCenter
@onready var confirm_panel: PanelContainer = $ConfirmCenter/ConfirmPanel
@onready var yes_button: Button = $ConfirmCenter/ConfirmPanel/VBoxContainer/HBoxContainer/YesButton
@onready var no_button: Button = $ConfirmCenter/ConfirmPanel/VBoxContainer/HBoxContainer/NoButton

# Isi panel konfirmasi
@onready var confirm_vbox: VBoxContainer = $ConfirmCenter/ConfirmPanel/VBoxContainer
@onready var title_label: Label = $ConfirmCenter/ConfirmPanel/VBoxContainer/TitleLabel
@onready var message_label: Label = $ConfirmCenter/ConfirmPanel/VBoxContainer/MessageLabel
@onready var button_container: HBoxContainer = $ConfirmCenter/ConfirmPanel/VBoxContainer/HBoxContainer


func _ready() -> void:
	# Sembunyikan UI saat eksplorasi
	battle_panel.hide()
	action_buttons.hide()
	result_label.hide()
	confirm_center.hide()

	# Atur tampilan panel konfirmasi
	setup_confirm_panel()

	# Sembunyikan panel setelah tampilannya selesai diatur
	confirm_panel.hide()
	confirm_center.hide()

	# Ambil node BattleSystem
	battle_system = get_parent().get_node_or_null("BattleSystem")

	# Berhenti kalau BattleSystem tidak ditemukan
	if battle_system == null:
		push_error("BattleSystem tidak ditemukan!")
		return

	# Hubungkan tombol aksi
	attack_button.pressed.connect(_on_attack_pressed)
	defend_button.pressed.connect(_on_defend_pressed)
	potion_button.pressed.connect(_on_potion_pressed)

	# Hubungkan tombol konfirmasi
	yes_button.pressed.connect(_on_confirm_yes)
	no_button.pressed.connect(_on_confirm_no)

	print("BATTLE UI READY")

func show_battle() -> void:
	# Tampilkan tombol aksi saat battle dimulai
	battle_panel.hide()
	action_buttons.show()
	result_label.hide()

	# Pastikan panel konfirmasi tertutup
	confirm_panel.hide()
	confirm_center.hide()

	# Perbarui tampilan battle
	update_ui()


func hide_battle() -> void:
	# Sembunyikan semua UI battle
	battle_panel.hide()
	action_buttons.hide()
	confirm_panel.hide()

func show_confirm_panel() -> void:
	# Pastikan battle masih berjalan
	if battle_system == null or not battle_system.battle_running:
		return

	# Sembunyikan tombol aksi
	action_buttons.hide()

	# Tampilkan panel konfirmasi
	confirm_center.show()
	confirm_panel.show()
	
func _on_confirm_yes() -> void:
	# Kirim permintaan untuk kembali ke Main Menu
	return_to_menu_requested.emit()

func _on_confirm_no() -> void:
	# Sembunyikan panel konfirmasi
	confirm_panel.hide()
	confirm_center.hide()

	# Kembalikan tombol aksi jika battle masih berjalan
	if battle_system != null and battle_system.battle_running:
		action_buttons.show()

func update_ui() -> void:
	# Cek apakah data BattleSystem tersedia
	if battle_system == null or battle_system.state == null:
		return
	# Ambil data kondisi battle
	var state = battle_system.state
	# Perbarui HP Player
	if player_world_hp != null:
		player_world_hp.value = state.player_hp
	# Ambil daftar NPC
	var enemies = get_parent().npcs
	# Perbarui HP setiap NPC
	for i in range(enemies.size()):
		if i >= state.npc_hps.size():
			break
		var enemy = enemies[i]
		# Lewati NPC yang sudah dihapus dari arena
		if not is_instance_valid(enemy):
			continue
		# Ambil NPC dan HealthBar miliknya
		var enemy_hp_bar = enemy.get_node_or_null("HealthBar") as ProgressBar
		# Perbarui nilai HP NPC
		if enemy_hp_bar != null:
			enemy_hp_bar.value = state.npc_hps[i]
	# Perbarui kondisi tombol dan jumlah potion
	update_buttons()
	update_potion_display()

func update_buttons() -> void:
	# Cek apakah data BattleSystem tersedia
	if battle_system == null or battle_system.state == null:
		return

	# Ambil data kondisi battle
	var state = battle_system.state

	# Cek apakah giliran Player
	var player_turn = state.current_turn == "PLAYER"

	# Cek apakah battle sudah selesai
	var battle_over = (
		state.is_terminal()
		or not battle_system.battle_running
	)

	# Player hanya bisa bertindak saat gilirannya
	var can_act = player_turn and not battle_over and not battle_system.ai_thinking

	# Atur kondisi tombol Attack dan Defend
	attack_button.disabled = not can_act
	defend_button.disabled = not can_act

	# Tombol Potion juga mengecek jumlah potion
	potion_button.disabled = (
		not can_act
		or state.player_potions <= 0
	)

func update_potion_display() -> void:
	# Cek apakah data BattleSystem tersedia
	if battle_system == null or battle_system.state == null:
		return

	# Ambil jumlah potion Player
	var potion_count = battle_system.state.player_potions

	# Tampilkan jumlah potion pada tooltip
	potion_button.tooltip_text = "Potion (" + str(potion_count) + ")"

func show_battle_result(result: String) -> void:
	# Tampilkan hasil akhir battle
	result_label.text = result
	result_label.show()

	# Sembunyikan tombol aksi setelah battle selesai
	action_buttons.hide()


func _on_attack_pressed() -> void:
	# Cek apakah BattleSystem tersedia
	if battle_system == null:
		return

	# Cek apakah battle masih berjalan
	if not battle_system.battle_running:
		return

	# Jalankan aksi Attack dari Player
	battle_system.execute_action(
		battle_system.Action.ATTACK,
		"PLAYER"
	)


func _on_defend_pressed() -> void:
	# Cek apakah BattleSystem tersedia
	if battle_system == null:
		return

	# Cek apakah battle masih berjalan
	if not battle_system.battle_running:
		return

	# Jalankan aksi Defend dari Player
	battle_system.execute_action(
		battle_system.Action.DEFEND,
		"PLAYER"
	)


func _on_potion_pressed() -> void:
	# Cek apakah BattleSystem tersedia
	if battle_system == null:
		return

	# Cek apakah battle masih berjalan
	if not battle_system.battle_running:
		return

	# Gunakan Potion dari Player
	battle_system.execute_action(
		battle_system.Action.POTION,
		"PLAYER"
	)


func setup_confirm_panel() -> void:
	# Buat container memenuhi seluruh layar
	confirm_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm_center.offset_left = 0
	confirm_center.offset_top = 0
	confirm_center.offset_right = 0
	confirm_center.offset_bottom = 0

	# Atur ukuran minimum panel
	confirm_panel.custom_minimum_size = Vector2(500, 230)

	# Atur jarak antar elemen
	confirm_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm_vbox.add_theme_constant_override("separation", 16)
	confirm_vbox.alignment = BoxContainer.ALIGNMENT_CENTER

	# Atur judul panel
	title_label.text = "RETURN TO MENU?"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 25)
	title_label.add_theme_color_override("font_color", Color("#F5DFA8"))
	title_label.custom_minimum_size = Vector2(0, 40)

	# Atur pesan konfirmasi
	message_label.text = "Are you sure you want to leave this battle?"
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.add_theme_font_size_override("font_size", 15)
	message_label.add_theme_color_override("font_color", Color.WHITE)
	message_label.custom_minimum_size = Vector2(0, 35)

	# Atur posisi tombol
	button_container.alignment = BoxContainer.ALIGNMENT_CENTER
	button_container.add_theme_constant_override("separation", 24)

	# Atur tombol YES
	yes_button.text = "YES"
	yes_button.custom_minimum_size = Vector2(140, 48)

	# Atur tombol NO
	no_button.text = "NO"
	no_button.custom_minimum_size = Vector2(140, 48)

func create_button_style(background_color: String, border_color: String) -> StyleBoxFlat:
	# Buat style baru untuk tombol
	var style := StyleBoxFlat.new()

	# Atur warna latar tombol
	style.bg_color = Color(background_color)

	# Atur garis tepi tombol
	style.border_color = Color(border_color)
	style.set_border_width_all(2)

	# Buat sudut tombol sedikit melengkung
	style.set_corner_radius_all(8)

	# Atur jarak teks dari tepi tombol
	style.content_margin_left = 15
	style.content_margin_right = 15
	style.content_margin_top = 8
	style.content_margin_bottom = 8

	# Kembalikan style yang sudah dibuat
	return style
