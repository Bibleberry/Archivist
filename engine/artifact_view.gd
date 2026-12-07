class_name ArtifactView
extends RefCounted
## One authored way of looking at an artifact: the face of a photograph or its back,
## the front or the back of a carved object. Its ID (`view_…`) is unique across the
## library and is the evidence unit the player can add to findings, as a page is for a
## book. The label names the face neutrally ("Front", "Back"); it never says what the
## face shows or what it means.

var id: StringName
## Neutral name of the face, shown on its switch button.
var label: String
## res:// path of the high-resolution artwork inspected close up, or "" (placeholder).
var artwork: String
## res:// path of a small image for the desk, the cabinet and the findings, or "".
var thumbnail: String
## In-world writing on this face, transcribed (for example a pencilled note), so the
## words are text rather than only pixels. Not a description or an identification.
var transcription: String
