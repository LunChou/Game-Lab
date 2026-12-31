## Writes a game's record (game.records) as CSV. One row per event-log line.
##
## The file is UTF-8 with a byte-order mark and CRLF line ends, so Excel opens
## the Chinese text correctly. Only what both players have seen is written:
## secret appointments appear only as "已秘密完成任命" until they are revealed.
extends RefCounted

const Game = preload("res://rules/game.gd")

const HEADER := ["序號", "攻守手數", "階段", "破局階段", "行動方", "行動", "數值",
	"棋子", "起點", "終點", "移除棋子", "赤方棋子數", "青方棋子數", "說明"]


## The whole record as CSV text (without the byte-order mark).
static func to_csv(g) -> String:
	var lines: Array = [_row(HEADER)]
	for r in g.records:
		lines.append(_row([
			r.seq,
			r.move_no if r.move_no > 0 else "",
			Game.PHASE_NAMES[r.phase],
			Game.STAGE_NAMES[r.stage] if r.phase == Game.Phase.COMBAT else "",
			Game.PLAYER_NAMES[r.actor] if r.actor >= 0 else "",
			r.action,
			r.amount if r.amount >= 0 else "",
			r.piece,
			r.from,
			r.to,
			r.removed,
			r.count0,
			r.count1,
			r.text,
		]))
	return "\r\n".join(lines) + "\r\n"


## Saves the record to path. Returns OK or the FileAccess error.
static func save(g, path: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(char(0xFEFF) + to_csv(g))
	f.close()
	return OK


## A default file name such as "Triaxis_20261224_153012.csv".
static func default_file_name() -> String:
	var t := Time.get_datetime_dict_from_system()
	return "Triaxis_%04d%02d%02d_%02d%02d%02d.csv" % [t.year, t.month, t.day, t.hour, t.minute, t.second]


static func _row(fields: Array) -> String:
	var out: Array = []
	for v in fields:
		out.append(_field(str(v)))
	return ",".join(out)


## Quotes a field when it holds a comma, quote or line break (RFC 4180).
static func _field(s: String) -> String:
	if s.contains(",") or s.contains("\"") or s.contains("\n") or s.contains("\r"):
		return "\"" + s.replace("\"", "\"\"") + "\""
	return s
