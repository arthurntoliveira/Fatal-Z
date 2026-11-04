class_name MapCatalog
extends RefCounted
## Every map: the MapData resources in res://data/maps/, sorted by order.

const DIR := "res://data/maps/"

static var _cache: Array[MapData] = []


static func all() -> Array[MapData]:
	if not _cache.is_empty():
		return _cache
	for f in DirAccess.get_files_at(DIR):
		var file := f.trim_suffix(".remap")
		if file.get_extension() != "tres":
			continue
		var m := load(DIR + file) as MapData
		if m and m.id != "":
			_cache.append(m)
	_cache.sort_custom(func(a: MapData, b: MapData) -> bool: return a.order < b.order)
	return _cache


## The map with this id, or the first map when there is none.
static func get_map(id: String) -> MapData:
	for m in all():
		if m.id == id:
			return m
	return all()[0] if not all().is_empty() else null
