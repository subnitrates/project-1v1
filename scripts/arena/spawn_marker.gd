extends Marker3D
class_name SpawnMarker

# Editable spawn point marker for Orbital Depot.
# Move, rotate, duplicate, or edit team_tag/slices directly in the Godot Editor!

@export_enum("team_a", "team_b", "ffa") var team_tag: String = "ffa"
@export var slices: PackedStringArray = PackedStringArray(["full_depot", "foundry_catwalks", "plaza_tower", "plaza_duel"])
