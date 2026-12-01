class_name MapData
extends Resource
## One map of the Zombies mode: the play area, its areas and the barricades
## between them, the start, the Mystery Box spots and the wall weapons. New
## maps are new .tres files in res://data/maps/ (MapCatalog finds them); no
## code changes needed.

@export var id: String = ""
@export var title: String = ""
## Short line under the title.
@export var subtitle: String = ""
@export_multiline var description: String = ""
## Order in the map list.
@export var order: int = 0
## City prop shown as the map picture in the menu (see city_props.gd).
@export var preview_prop: String = "hosp_main"

@export_group("Place")
## Building the game starts from, and the offset from its base (world px).
## Empty building = start_position is used as is (world px).
@export var start_building: String = ""
@export var start_offset: Vector2 = Vector2.ZERO
@export var start_position: Vector2 = Vector2.ZERO
## Playable area (world px). Invisible walls and the edge fog close it off;
## zombies only come out of doorways inside it.
@export var bounds: Rect2 = Rect2(96, 288, 5568, 3840)

@export_group("Areas and barricades")
## Areas of the map, the first one is where the game starts (the others open
## when a barricade is bought). Each entry:
##   id     unique id, e.g. "camp"
##   name   shown in the HUD and the prompts, e.g. "SURVIVOR CAMP"
##   rect   Rect2 in world px
## Empty = the whole map is open.
@export var areas: Array = []
## Barricades between areas (see Barricade). Each entry:
##   from, to   ends of the line, world px (it gets a solid wall and a pile of junk)
##   price      points to clear it
##   areas      [id, id] of the two areas it separates
@export var barricades: Array = []

@export_group("Mystery Box")
## spot_id of the MysteryBoxSpawn markers the box may use (see build_city.gd).
## The box starts at a random one of them.
@export var box_spots: Array = []

@export_group("Wall weapons")
## Weapons chalked on building walls. Each entry:
##   weapon    WeaponCatalog index
##   building  name of the building sprite in the city (e.g. "hosp_main_01")
##   at        where on the building sprite, 0 (left edge) .. 1 (right edge)
##   up        optional, height of the drawing above the bottom of the sprite,
##             world px (default 30). Pick a plain patch of wall: the bottom
##             of many sprites is ground, rubble or props.
##   size      optional, drawing size factor (default 1), for small walls
##   price     points to buy it (ammo costs half)
@export var wall_buys: Array = []
