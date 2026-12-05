extends Control

@onready var content: VBoxContainer = $CenterContainer/VBoxContainer
@onready var play_button: Button = $CenterContainer/VBoxContainer/PlayButton
@onready var multiplayer_button: Button = $CenterContainer/VBoxContainer/MultiplayerButton
@onready var quit_button: Button = $CenterContainer/VBoxContainer/QuitButton


func _ready() -> void:
	# Started with --host or --join: skip the menu and go straight to the lobby.
	if Net.try_cli_autoconnect():
		get_tree().change_scene_to_file.call_deferred(Net.LOBBY_SCENE)
		return
	if Net.args.has("solo"):
		Net.start_solo.call_deferred()
		return

	play_button.pressed.connect(_on_play_pressed)
	multiplayer_button.pressed.connect(_on_multiplayer_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

	# Browsers can't close the tab for us, so a Quit button there would do nothing.
	quit_button.visible = not OS.has_feature("web")

	# Lets Enter/Space start the game and arrow keys move between buttons.
	play_button.grab_focus()

	content.modulate.a = 0.0
	create_tween().tween_property(content, "modulate:a", 1.0, 0.45) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and quit_button.visible:
		_on_quit_pressed()


func _on_play_pressed() -> void:
	Net.start_solo()


func _on_multiplayer_pressed() -> void:
	get_tree().change_scene_to_file(Net.LOBBY_SCENE)


func _on_quit_pressed() -> void:
	get_tree().quit()
