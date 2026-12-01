extends ColorRect
## The first scene: the game opens on the loading screen (already covering
## the window) while the first menu and the city behind the menus load, so
## nothing freezes in plain sight. The name screen comes first on the very
## first launch, else the main menu.


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	color = LoadingScreen.NIGHT
	var first := Game.MENU_SCENE if Save.has_profile() else Game.NAME_SCENE
	LoadingScreen.open(get_tree(), first, "", "HOW LONG CAN YOU LAST?", true, true, true)
