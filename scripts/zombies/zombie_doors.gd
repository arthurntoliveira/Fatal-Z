class_name ZombieDoors
extends RefCounted
## Dark doorways zombies come out of (the "windows" of CoD Zombies).
##
## Each building sprite in the map is named "<prop id>_NN". DOORS lists, per
## prop id, the dark doors measured on its art: [center x, width, height above
## the sprite bottom], in sprite pixels (x from the left edge of the sprite).
## collect() turns them into world positions for every building in the map,
## so the doors follow the buildings if the map is regenerated.

const DOORS := {
	"house_blue": [[56, 17, 0]],
	"house_orange": [[34, 18, 0]],
	"house_green": [[49, 18, 0]],
	"apt_blue": [[41, 20, 0]],
	"apt_blue_balc": [[78, 19, 0]],
	"school_big": [[95, 22, 0]],
	"bld_garage": [[68, 38, 0]],
	"warehouse_blue": [[94, 46, 0]],
	"shack_tin": [[46, 24, 0]],
	"shack_wood2": [[67, 20, 0]],
	"hut": [[41, 17, 0]],
	"bunker": [[80, 34, 0]],
	"watchtower": [[33, 16, 0]],
	"apt_ivy_brick": [[50, 16, 0]],
	"apt_ivy_brick2": [[84, 26, 0]],
	"apt_green2": [[41, 22, 0]],
	"bld_pink": [[88, 22, 17]],
	"bld_slate": [[44, 18, 0]],
	"bld_brown": [[46, 18, 0]],
	"brick_bld": [[46, 14, 0]],
	"bld_blue_shop": [[46, 20, 0]],
	"workshop": [[82, 18, 0]],
	"bld_green_shop": [[73, 14, 0]],
	"brick_ruin_double": [[39, 20, 0]],
	"warehouse_garage": [[54, 50, 0]],
	"shop_ruin": [[31, 18, 0]],
	"bld_brick_ruin": [[46, 18, 0]],
	"shanty": [[29, 14, 18], [92, 20, 18]],
	"ruin_house_b": [[23, 20, 0]],
	"barn_red": [[43, 40, 0]],
}

## How far in front of the doorway a zombie steps before it starts chasing.
const STEP_OUT := 30.0


## Every door in the map: {foot, exit, up, width, building}.
##   foot  world position of the doorway threshold (where the zombie appears)
##   exit  where the zombie has stepped out (in front of the building)
##   up    how far above the threshold the door bottom is drawn (world px)
static func collect(buildings_root: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if buildings_root == null:
		return out
	for s in buildings_root.find_children("*", "Sprite2D", true, false):
		var sprite := s as Sprite2D
		var id := String(sprite.name)
		var cut := id.rfind("_")
		if cut > 0:
			id = id.substr(0, cut)
		if not DOORS.has(id):
			continue
		var w := sprite.region_rect.size.x if sprite.region_enabled else float(sprite.texture.get_width())
		for d in DOORS[id]:
			var local := Vector2((float(d[0]) - w / 2.0), 0.0)
			var foot := sprite.to_global(local)
			out.append({
				"foot": foot + Vector2(0, 2),
				"exit": foot + Vector2(0, STEP_OUT),
				"up": float(d[2]) * sprite.global_scale.y,
				"width": float(d[1]) * sprite.global_scale.x,
				"building": sprite,
			})
	return out
