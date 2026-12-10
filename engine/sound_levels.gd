class_name SoundLevels
extends RefCounted
## Applies the player's sound preferences to Godot's audio buses (Build 022).
##
## Build 021 (the audio director) owns the production bus layout, under the agreed
## names Master, Music, Ambience and SFX. This adapter creates no buses and plays
## nothing: it sets the level and mute of whichever of those buses exist and skips the
## rest. Master always exists. For a sound whose bus is missing, `route` sends it to
## Master with that bus's level folded into the player's own volume, so a setting can
## still take effect (the office's knock, while there is no SFX bus on main).


static func has_bus(bus: StringName) -> bool:
	return AudioServer.get_bus_index(bus) >= 0


## Sets every present bus from `preferences`. Returns the buses that are missing.
static func apply(preferences: Preferences) -> Array[StringName]:
	var missing: Array[StringName] = []
	for bus in Preferences.BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			missing.append(bus)
			continue
		AudioServer.set_bus_volume_db(index, preferences.volume_db(bus))
		AudioServer.set_bus_mute(index, preferences.muted[bus] or preferences.volume[bus] <= 0)
	return missing


## Points `player` at `bus` with its own level `base_db`. If the bus is missing, the
## player goes to Master and the bus's preference is applied to the player instead.
static func route(player: Node, bus: StringName, base_db: float, preferences: Preferences) -> void:
	if has_bus(bus):
		player.set("bus", bus)
		player.set("volume_db", base_db)
		return
	player.set("bus", &"Master")
	var level := preferences.volume_db(bus) if preferences else 0.0
	player.set("volume_db", maxf(base_db + level, -80.0))


## Adds the agreed buses that are missing, each sending to Master. For an isolated
## demonstration only (the options workshop): the game itself never calls this.
static func add_demo_buses() -> Array[StringName]:
	var added: Array[StringName] = []
	for bus in Preferences.BUSES:
		if not has_bus(bus):
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, &"Master")
			added.append(bus)
	return added
