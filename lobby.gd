extends Control

## Multiplayer lobby: host or join a room, see who is in it, start the match.
## The widgets are built in code so the scene file stays small.

const ACCENT := Color(1, 0.302, 0.239)
const MUTED := Color(0.62, 0.65, 0.72)

@onready var center: CenterContainer = $CenterContainer

var connect_panel: VBoxContainer
var room_panel: VBoxContainer

var name_edit: LineEdit
var address_edit: LineEdit
var code_edit: LineEdit
var message_label: Label

var room_code_label: Label
var player_list: VBoxContainer
var start_button: Button
var waiting_label: Label


func _ready() -> void:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(420, 0)
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(1, 1, 1, 0.04)
	card_style.border_color = Color(1, 1, 1, 0.12)
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(14)
	card_style.set_content_margin_all(28)
	card.add_theme_stylebox_override("panel", card_style)
	center.add_child(card)

	var stack := VBoxContainer.new()
	card.add_child(stack)

	_build_connect_panel(stack)
	_build_room_panel(stack)

	Net.joined_room.connect(_show_room)
	Net.join_failed.connect(_on_join_failed)
	Net.left_room.connect(_on_left_room)
	Net.roster_changed.connect(_refresh_players)

	if Net.is_in_room():
		_show_room()
	else:
		_show_connect("")


# --- Building the widgets ----------------------------------------------------

func _build_connect_panel(parent: Node) -> void:
	connect_panel = VBoxContainer.new()
	connect_panel.add_theme_constant_override("separation", 10)
	parent.add_child(connect_panel)

	connect_panel.add_child(_heading("MULTIPLAYER"))

	name_edit = _field(connect_panel, "Your name", Net.local_name)
	name_edit.max_length = 16
	address_edit = _field(connect_panel, "Host address", "127.0.0.1")
	code_edit = _field(connect_panel, "Room code (to join)", str(Net.args.get("room", "")))
	code_edit.max_length = 8

	message_label = Label.new()
	message_label.add_theme_color_override("font_color", ACCENT)
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	connect_panel.add_child(message_label)

	connect_panel.add_child(_button("HOST A ROOM", true, _on_host_pressed))
	connect_panel.add_child(_button("JOIN ROOM", false, _on_join_pressed))
	connect_panel.add_child(_button("BACK", false, _on_back_pressed))


func _build_room_panel(parent: Node) -> void:
	room_panel = VBoxContainer.new()
	room_panel.add_theme_constant_override("separation", 10)
	parent.add_child(room_panel)

	room_panel.add_child(_heading("ROOM"))

	room_code_label = Label.new()
	room_code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_code_label.add_theme_font_size_override("font_size", 40)
	room_code_label.add_theme_color_override("font_color", ACCENT)
	room_panel.add_child(room_code_label)

	var hint := Label.new()
	hint.text = "Share this code with the other players"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", MUTED)
	hint.add_theme_font_size_override("font_size", 13)
	room_panel.add_child(hint)

	player_list = VBoxContainer.new()
	player_list.custom_minimum_size = Vector2(0, 110)
	room_panel.add_child(player_list)

	waiting_label = Label.new()
	waiting_label.text = "Waiting for the host to start..."
	waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	waiting_label.add_theme_color_override("font_color", MUTED)
	room_panel.add_child(waiting_label)

	start_button = _button("START MATCH", true, func(): Net.start_match())
	room_panel.add_child(start_button)
	room_panel.add_child(_button("LEAVE", false, _on_leave_pressed))


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 22)
	return label


func _field(parent: Node, caption: String, value: String) -> LineEdit:
	var label := Label.new()
	label.text = caption
	label.add_theme_color_override("font_color", MUTED)
	label.add_theme_font_size_override("font_size", 13)
	parent.add_child(label)

	var edit := LineEdit.new()
	edit.text = value
	edit.custom_minimum_size = Vector2(0, 40)
	parent.add_child(edit)
	return edit


func _button(text: String, primary: bool, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 46)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(10)
		if primary:
			style.bg_color = ACCENT.lightened(0.12) if state == "hover" else ACCENT
			if state == "pressed":
				style.bg_color = ACCENT.darkened(0.15)
		else:
			style.bg_color = Color(1, 1, 1, 0.09 if state != "normal" else 0.03)
			style.border_color = Color(1, 1, 1, 0.18)
			style.set_border_width_all(1)
		button.add_theme_stylebox_override(state, style)

	button.pressed.connect(on_pressed)
	return button


# --- Switching panels --------------------------------------------------------

func _show_connect(message: String) -> void:
	connect_panel.show()
	room_panel.hide()
	message_label.text = message
	message_label.visible = message != ""


func _show_room() -> void:
	connect_panel.hide()
	room_panel.show()
	room_code_label.text = Net.room_code
	start_button.visible = Net.is_server()
	waiting_label.visible = not Net.is_server()
	_refresh_players(Net.roster)


func _refresh_players(roster: Dictionary) -> void:
	for child in player_list.get_children():
		child.queue_free()

	var peer_ids := roster.keys()
	peer_ids.sort()
	for peer_id in peer_ids:
		var row := Label.new()
		var suffix := ""
		if peer_id == 1:
			suffix += "  (host)"
		if peer_id == Net.my_id():
			suffix += "  (you)"
		row.text = "%s%s" % [roster[peer_id]["name"], suffix]
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		player_list.add_child(row)


# --- Button handlers ---------------------------------------------------------

func _apply_name() -> void:
	var entered := name_edit.text.strip_edges()
	if entered != "":
		Net.local_name = entered


func _on_host_pressed() -> void:
	_apply_name()
	var error := Net.host_room(int(Net.args.get("port", Net.DEFAULT_PORT)))
	if error != "":
		_show_connect(error)


func _on_join_pressed() -> void:
	_apply_name()
	if code_edit.text.strip_edges() == "":
		_show_connect("Enter the room code the host shared with you")
		return
	var error := Net.join_room(
		address_edit.text.strip_edges(),
		int(Net.args.get("port", Net.DEFAULT_PORT)),
		code_edit.text
	)
	_show_connect(error if error != "" else "Connecting...")


func _on_join_failed(reason: String) -> void:
	_show_connect(reason)


func _on_left_room(reason: String) -> void:
	_show_connect(reason)


func _on_leave_pressed() -> void:
	Net.leave()
	_show_connect("")


func _on_back_pressed() -> void:
	Net.leave()
	get_tree().change_scene_to_file(Net.MENU_SCENE)
