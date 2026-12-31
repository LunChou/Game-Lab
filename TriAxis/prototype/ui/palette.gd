## Colours shared by the 2D and 3D views, from Triaxis_Art_Direction_and_Visual_Design_v0.1 §4.
## Player 0 is 赤方 (赤玉), player 1 is 青方 (青玉).
extends RefCounted

## Set from the display settings; every view reads colors() when it redraws.
static var high_contrast := false

const NORMAL := {
	"team": [Color("#C35C52"), Color("#479D9B")],   # 赤玉, 青玉
	"team_text": ["#E07A6E", "#5FBDBA"],             # lighter, for text on dark panels
	"ink": Color("#242B2B"),        # 山霧石墨: far mountains, dark parts
	"mist": Color("#78928F"),       # 重疊灰青
	"cloud": Color("#D9E2D9"),      # 雲白
	"brass": Color("#C8A46A"),      # 古銅金: lattice and throne
	"move": Color("#C0E0DA"),       # 正常可行落點
	"danger": Color("#E76D58"),     # 攻擊、危險
	"select": Color("#F4EBD0"),
	"target": Color("#E9A23B"),
	"pick": Color("#7FC8BE"),
	"last": Color("#A99BD6"),
	"protect": Color("#9FD9B8"),
	"panel_bg": Color("#1E2323"),
	"cell_bg": Color("#2A3131"),
	"cell_corner": Color("#313A39"),
	"cell_center": Color("#3A3440"),
}

const HIGH_CONTRAST := {
	"team": [Color("#FF5A36"), Color("#1FB8FF")],
	"team_text": ["#FF7A5C", "#4CC8FF"],
	"ink": Color("#101414"),
	"mist": Color("#5A6E6C"),
	"cloud": Color("#F2F5F2"),
	"brass": Color("#F0C46A"),
	"move": Color("#FFFFFF"),
	"danger": Color("#FF2E2E"),
	"select": Color("#FFF27A"),
	"target": Color("#FF9F1A"),
	"pick": Color("#3CFFD8"),
	"last": Color("#D08CFF"),
	"protect": Color("#6CFF9E"),
	"panel_bg": Color("#0E1111"),
	"cell_bg": Color("#1E2424"),
	"cell_corner": Color("#283131"),
	"cell_center": Color("#352C40"),
}


static func colors() -> Dictionary:
	return HIGH_CONTRAST if high_contrast else NORMAL


## Highlight kind (see cell.gd / board3d.gd) to colour.
static func highlight(kind: String) -> Color:
	var c := colors()
	match kind:
		"select", "chosen": return c.select
		"move": return c.move
		"capture", "formation", "flash": return c.danger
		"target": return c.target
		"pick": return c.pick
		"last": return c.last
	return c.cloud
