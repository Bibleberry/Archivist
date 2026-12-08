class_name DeskData
extends RefCounted
## The professor's desk as authored content (docs/schema.md §11): its drawers, each
## with a stable logical ID, where it sits in the desk (`bank` and its order in that
## bank, top first), its relative size, a neutral player-facing label, and the
## authored condition under which it becomes accessible. Read-only after loading.
##
## Identity is the drawer ID, never a position, a node or a picture: the presentation
## lays drawers out from `bank`, order and `size`, so artwork can replace it without
## changing any save or rule. What a drawer holds is authored on the resources
## themselves (`storage: "desk_drawer"`, `drawer: <id>`), so every resource has one,
## unambiguous home.

## Where a resource kept in a desk drawer says it lives (BookData / ArtifactData `storage`).
const STORAGE := "desk_drawer"
const BANK_LEFT := "left"
const BANK_RIGHT := "right"
## The pull-out drawer above the knee space, between the two pedestals.
const BANK_CENTRE := "centre"
const BANKS: PackedStringArray = [BANK_LEFT, BANK_RIGHT, BANK_CENTRE]
const SIZE_THIN := "thin"
const SIZE_MEDIUM := "medium"
const SIZE_LARGE := "large"
const SIZES: PackedStringArray = [SIZE_THIN, SIZE_MEDIUM, SIZE_LARGE]
## Relative heights of the drawer fronts, for the placeholder composition: a thin
## drawer is the unit. Presentation only; no rule reads them.
const SIZE_HEIGHTS: Dictionary[String, float] = {SIZE_THIN: 1.0, SIZE_MEDIUM: 1.55, SIZE_LARGE: 2.2}
## Most drawers one pedestal may hold, and the centre (a single drawer).
const MAX_PER_BANK: Dictionary[String, int] = {BANK_LEFT: 6, BANK_RIGHT: 6, BANK_CENTRE: 1}


class Drawer:
	extends RefCounted
	var id: StringName
	## Neutral, player-facing name ("Right pedestal, top drawer"). Never hints at contents.
	var label: String
	var bank: String
	## 0 = the top drawer of its bank.
	var position := 0
	var size: String = SIZE_THIN
	## When the drawer becomes accessible (schema §8 predicate): at the first progression
	## checkpoint where it holds, and from then on. `{}` holds at once (accessible from
	## the start). null: locked, with no way to open it in this content.
	var unlock: Availability


var id: StringName
var title: String
## In authored order: banks are read from it, each top to bottom.
var drawers: Array[Drawer] = []
var source_path: String


func drawer(drawer_id: StringName) -> Drawer:
	for candidate in drawers:
		if candidate.id == drawer_id:
			return candidate
	return null


## Drawers of one bank, top to bottom.
func bank(name: String) -> Array[Drawer]:
	var found: Array[Drawer] = []
	for candidate in drawers:
		if candidate.bank == name:
			found.append(candidate)
	return found


func drawer_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for candidate in drawers:
		ids.append(candidate.id)
	return ids
