class_name AudioLoader
extends RefCounted
## Loads and validates a data-driven audio manifest JSON file into an
## AudioCatalog. Reports every schema or missing-asset problem at once and
## never returns a broken catalog.

const ROOT_KEYS: PackedStringArray = [
	"schema_version", "id", "provenance", "cues", "contexts",
]
const CUE_KEYS: PackedStringArray = [
	"id", "kind", "bus", "asset", "loop", "duration_seconds", "volume_db",
	"fade_in_seconds", "fade_out_seconds", "cooldown_seconds", "max_polyphony",
	"priority", "duck_music_db", "duck_ambience_db", "duck_hold_seconds",
	"suppress_on_reload", "visual_cue", "provenance",
]
const CONTEXT_KEYS: PackedStringArray = [
	"id", "label", "music_cue", "ambience_cue", "crossfade_seconds",
	"is_overlay", "notes",
]

const MIN_VOLUME_DB := -60.0
const MAX_VOLUME_DB := 6.0
const MAX_FADE_SECONDS := 30.0
const MAX_COOLDOWN_SECONDS := 30.0
const MAX_POLYPHONY := 8
const MIN_DUCK_DB := -40.0


class Result extends RefCounted:
	var catalog: AudioCatalog
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return catalog != null and errors.is_empty()


static func load_file(path: String, check_assets := true) -> Result:
	var result := Result.new()
	var data: Variant = ContentChecks.load_json_object(path, result.errors, "Audio manifest")
	if data == null:
		return result
	return parse_dictionary(data, path, check_assets)


static func parse_text(text: String, source: String, check_assets := true) -> Result:
	var result := Result.new()
	var data: Variant = ContentChecks.parse_json_object(text, source, result.errors)
	if data == null:
		return result
	return parse_dictionary(data, source, check_assets)


static func parse_dictionary(data: Dictionary, source: String, check_assets := true) -> Result:
	var result := Result.new()
	var errors: PackedStringArray = []

	ContentChecks.check_known_keys(data, ROOT_KEYS, "", errors)
	ContentChecks.check_schema_version(data, errors)
	ContentChecks.check_id(data.get("id"), "audio", "id", errors)
	ContentChecks.check_optional(data, "provenance", TYPE_DICTIONARY, errors)

	var catalog := AudioCatalog.new()
	catalog.source = source
	if data.get("id") is String:
		catalog.id = StringName(data["id"])

	# Parse cues
	var raw_cues: Variant = data.get("cues")
	if not raw_cues is Array or (raw_cues as Array).is_empty():
		errors.append("cues must be a non-empty array.")
	else:
		var seen_cues: Dictionary[StringName, bool] = {}
		for i in (raw_cues as Array).size():
			var item: Variant = raw_cues[i]
			var prefix := "cues[%d]: " % i
			if not item is Dictionary:
				errors.append("%smust be an object." % prefix)
				continue
			var cue := _parse_cue(item, prefix, seen_cues, check_assets, errors)
			if cue != null:
				catalog.cues[cue.id] = cue
				catalog.cue_order.append(cue.id)

	# Parse contexts
	var raw_contexts: Variant = data.get("contexts")
	if not raw_contexts is Array or (raw_contexts as Array).is_empty():
		errors.append("contexts must be a non-empty array.")
	else:
		var seen_contexts: Dictionary[StringName, bool] = {}
		for i in (raw_contexts as Array).size():
			var item: Variant = raw_contexts[i]
			var prefix := "contexts[%d]: " % i
			if not item is Dictionary:
				errors.append("%smust be an object." % prefix)
				continue
			var ctx := _parse_context(item, prefix, seen_contexts, catalog, errors)
			if ctx != null:
				catalog.contexts[ctx.id] = ctx
				catalog.context_order.append(ctx.id)

	if not errors.is_empty():
		result.errors = ContentChecks.prefixed(source, errors)
		return result

	result.catalog = catalog
	return result


static func _parse_cue(
	data: Dictionary,
	prefix: String,
	seen: Dictionary[StringName, bool],
	check_assets: bool,
	errors: PackedStringArray
) -> AudioCatalog.Cue:
	ContentChecks.check_known_keys(data, CUE_KEYS, prefix, errors)
	var id_ok := ContentChecks.check_id(data.get("id"), "cue", prefix + "id", errors)
	var cue_id := StringName(data["id"]) if id_ok else &""
	if id_ok:
		if seen.has(cue_id):
			errors.append("%scue \"%s\" is duplicated." % [prefix, cue_id])
		else:
			seen[cue_id] = true

	var kind_val: Variant = data.get("kind")
	var kind := &""
	if not kind_val is String or not AudioCatalog.VALID_KINDS.has(StringName(kind_val)):
		errors.append("%skind must be one of music, ambience, sfx, event (found %s)." % [
			prefix, ContentChecks.describe(kind_val)])
	else:
		kind = StringName(kind_val)

	var bus_val: Variant = data.get("bus")
	var bus := &""
	if not bus_val is String or not AudioCatalog.CUE_BUSES.has(StringName(bus_val)):
		errors.append("%sbus must be one of Music, Ambience, SFX (found %s)." % [
			prefix, ContentChecks.describe(bus_val)])
	else:
		bus = StringName(bus_val)

	var asset_path := ""
	if not data.has("asset"):
		errors.append("%sasset is required (null for authored silence, or res://assets/... path)." % prefix)
	elif data["asset"] != null:
		if check_assets:
			if ContentChecks.check_asset(data["asset"], prefix + "asset", errors, "AudioStream"):
				asset_path = data["asset"]
		else:
			if data["asset"] is String and (data["asset"] as String).begins_with(ContentChecks.ASSET_PREFIX):
				asset_path = data["asset"]
			else:
				errors.append("%sasset must be null or a %s path." % [prefix, ContentChecks.ASSET_PREFIX])

	var loop := false
	if data.has("loop") and data["loop"] != null:
		if not data["loop"] is bool:
			errors.append("%sloop must be a boolean." % prefix)
		else:
			loop = data["loop"]

	var duration := 0.0 if (kind == AudioCatalog.KIND_MUSIC or kind == AudioCatalog.KIND_AMBIENCE) else 0.5
	if data.has("duration_seconds") and data["duration_seconds"] != null:
		if not ContentChecks.is_number(data["duration_seconds"]) or float(data["duration_seconds"]) < 0.0:
			errors.append("%sduration_seconds must be a non-negative number." % prefix)
		else:
			duration = float(data["duration_seconds"])

	var volume_db := _check_float_range(data, "volume_db", 0.0, MIN_VOLUME_DB, MAX_VOLUME_DB, prefix, errors)
	var fade_in := _check_float_range(data, "fade_in_seconds", 0.0, 0.0, MAX_FADE_SECONDS, prefix, errors)
	var fade_out := _check_float_range(data, "fade_out_seconds", 0.0, 0.0, MAX_FADE_SECONDS, prefix, errors)
	var cooldown := _check_float_range(data, "cooldown_seconds", 0.0, 0.0, MAX_COOLDOWN_SECONDS, prefix, errors)

	var default_poly := 2 if kind == AudioCatalog.KIND_SFX else 1
	var max_poly := default_poly
	if data.has("max_polyphony") and data["max_polyphony"] != null:
		if not ContentChecks.is_integer(data["max_polyphony"]) or int(data["max_polyphony"]) < 1 or int(data["max_polyphony"]) > MAX_POLYPHONY:
			errors.append("%smax_polyphony must be an integer from 1 to %d." % [prefix, MAX_POLYPHONY])
		else:
			max_poly = int(data["max_polyphony"])

	var priority := 50
	if data.has("priority") and data["priority"] != null:
		if not ContentChecks.is_integer(data["priority"]) or int(data["priority"]) < 0 or int(data["priority"]) > 100:
			errors.append("%spriority must be an integer from 0 to 100." % prefix)
		else:
			priority = int(data["priority"])

	var duck_music := _check_float_range(data, "duck_music_db", 0.0, MIN_DUCK_DB, 0.0, prefix, errors)
	var duck_amb := _check_float_range(data, "duck_ambience_db", 0.0, MIN_DUCK_DB, 0.0, prefix, errors)
	var duck_hold := _check_float_range(data, "duck_hold_seconds", 0.0, 0.0, MAX_FADE_SECONDS, prefix, errors)

	var suppress_on_reload := false
	if data.has("suppress_on_reload") and data["suppress_on_reload"] != null:
		if not data["suppress_on_reload"] is bool:
			errors.append("%ssuppress_on_reload must be a boolean." % prefix)
		else:
			suppress_on_reload = data["suppress_on_reload"]

	var visual_cue := ""
	if data.has("visual_cue") and data["visual_cue"] != null:
		if not data["visual_cue"] is String:
			errors.append("%svisual_cue must be a string." % prefix)
		else:
			visual_cue = (data["visual_cue"] as String).strip_edges()

	if data.has("provenance") and data["provenance"] != null and not data["provenance"] is Dictionary:
		errors.append("%sprovenance must be an object." % prefix)

	if not id_ok or kind == &"" or bus == &"":
		return null

	var cue := AudioCatalog.Cue.new()
	cue.id = cue_id
	cue.kind = kind
	cue.bus = bus
	cue.asset_path = asset_path
	cue.loop = loop
	cue.duration_seconds = duration
	cue.volume_db = volume_db
	cue.fade_in_seconds = fade_in
	cue.fade_out_seconds = fade_out
	cue.cooldown_seconds = cooldown
	cue.max_polyphony = max_poly
	cue.priority = priority
	cue.duck_music_db = duck_music
	cue.duck_ambience_db = duck_amb
	cue.duck_hold_seconds = duck_hold
	cue.suppress_on_reload = suppress_on_reload
	cue.visual_cue = visual_cue
	return cue


static func _parse_context(
	data: Dictionary,
	prefix: String,
	seen: Dictionary[StringName, bool],
	catalog: AudioCatalog,
	errors: PackedStringArray
) -> AudioCatalog.Context:
	ContentChecks.check_known_keys(data, CONTEXT_KEYS, prefix, errors)
	var id_ok := ContentChecks.check_id(data.get("id"), "ctx", prefix + "id", errors)
	var ctx_id := StringName(data["id"]) if id_ok else &""
	if id_ok:
		if seen.has(ctx_id):
			errors.append("%scontext \"%s\" is duplicated." % [prefix, ctx_id])
		else:
			seen[ctx_id] = true

	var label_val: Variant = data.get("label")
	if not ContentChecks.is_non_empty_string(label_val):
		errors.append("%slabel must be a non-empty string." % prefix)

	var music_cue := _check_context_cue_ref(data, "music_cue", AudioCatalog.KIND_MUSIC, catalog, prefix, errors)
	var ambience_cue := _check_context_cue_ref(data, "ambience_cue", AudioCatalog.KIND_AMBIENCE, catalog, prefix, errors)
	var crossfade := _check_float_range(data, "crossfade_seconds", 1.5, 0.0, MAX_FADE_SECONDS, prefix, errors)

	var is_overlay := false
	if data.has("is_overlay") and data["is_overlay"] != null:
		if not data["is_overlay"] is bool:
			errors.append("%sis_overlay must be a boolean." % prefix)
		else:
			is_overlay = data["is_overlay"]

	var notes := ""
	if data.has("notes") and data["notes"] != null:
		if not data["notes"] is String:
			errors.append("%snotes must be a string." % prefix)
		else:
			notes = data["notes"]

	if not id_ok or not ContentChecks.is_non_empty_string(label_val):
		return null

	var ctx := AudioCatalog.Context.new()
	ctx.id = ctx_id
	ctx.label = (label_val as String).strip_edges()
	ctx.music_cue = music_cue
	ctx.ambience_cue = ambience_cue
	ctx.crossfade_seconds = crossfade
	ctx.is_overlay = is_overlay
	ctx.notes = notes
	return ctx


static func _check_context_cue_ref(
	data: Dictionary,
	key: String,
	expected_kind: StringName,
	catalog: AudioCatalog,
	prefix: String,
	errors: PackedStringArray
) -> StringName:
	if not data.has(key) or data[key] == null:
		return &""
	var raw: Variant = data[key]
	if not raw is String:
		errors.append("%s%s must be null or a cue ID string." % [prefix, key])
		return &""
	var cue_id := StringName(raw)
	var referenced := catalog.cue(cue_id)
	if referenced == null:
		errors.append("%s%s references unknown cue \"%s\"." % [prefix, key, cue_id])
		return &""
	if referenced.kind != expected_kind:
		errors.append("%s%s must reference a %s cue (\"%s\" is %s)." % [
			prefix, key, expected_kind, cue_id, referenced.kind])
		return &""
	return cue_id


static func _check_float_range(
	data: Dictionary,
	key: String,
	default_val: float,
	min_val: float,
	max_val: float,
	prefix: String,
	errors: PackedStringArray
) -> float:
	if not data.has(key) or data[key] == null:
		return default_val
	var raw: Variant = data[key]
	if not ContentChecks.is_number(raw):
		errors.append("%s%s must be a number between %s and %s." % [prefix, key, min_val, max_val])
		return default_val
	var v := float(raw)
	if v < min_val or v > max_val:
		errors.append("%s%s must be between %s and %s (found %s)." % [prefix, key, min_val, max_val, v])
		return default_val
	return v
