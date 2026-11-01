class_name StageCatalog
extends RefCounted
## Every stage: the StageData resources in res://data/stages/, sorted by order.

const DIR := "res://data/stages/"

static var _cache: Array[StageData] = []


static func all() -> Array[StageData]:
	if not _cache.is_empty():
		return _cache
	for f in DirAccess.get_files_at(DIR):
		var file := f.trim_suffix(".remap")
		if file.get_extension() != "tres":
			continue
		var s := load(DIR + file) as StageData
		if s and s.id != "":
			_cache.append(s)
	_cache.sort_custom(func(a: StageData, b: StageData) -> bool: return a.order < b.order)
	return _cache


static func get_stage(id: String) -> StageData:
	for s in all():
		if s.id == id:
			return s
	return all()[0] if not all().is_empty() else null
