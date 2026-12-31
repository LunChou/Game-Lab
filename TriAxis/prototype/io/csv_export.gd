## Writes a game's record (game.records) as CSV. One row per event-log line.
##
## The file is UTF-8 with a byte-order mark and CRLF line ends, so Excel opens
## the Chinese text correctly. Only what both players have seen is written:
## secret appointments appear only as "已秘密完成任命" until they are revealed.
extends RefCounted

const Game = preload("res://rules/game.gd")
const Config = preload("res://rules/config.gd")

## The first 14 columns are the original layout; the analysis columns
## (rulebook v0.2 §15.3) come after them so older readers keep working.
const HEADER := ["序號", "攻守手數", "階段", "破局階段", "行動方", "行動", "數值",
	"棋子", "起點", "終點", "移除棋子", "赤方棋子數", "青方棋子數", "說明",
	"規則版本", "對戰設定", "無進展手數", "赤士受保護", "青士受保護",
	"赤士封鎖王座", "青士封鎖王座", "赤方王座支援", "青方王座支援", "夾殺", "結果",
	"移除原因", "防禦夾殺權", "赤將覺醒", "青將覺醒"]


## The whole record as CSV text (without the byte-order mark).
## setup describes the match, e.g. "對電腦・普通・電腦執青方" or "雙人對戰".
static func to_csv(g, setup := "") -> String:
	var lines: Array = [_row(HEADER)]
	var version: String = Config.VERSION_NAMES.get(g.config.version, g.config.version)
	if g.config.version == "v3.0" or g.config.sovereign_awakening:
		version += "・王者覺醒 " + ("ON" if g.config.sovereign_awakening else "OFF")
	var last_seq: int = g.records.size()
	for r in g.records:
		var combat: bool = r.phase == Game.Phase.COMBAT or r.phase == Game.Phase.GAME_OVER
		var throne_known: bool = r.support[0] >= 0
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
			version,
			setup,
			r.no_progress if combat else "",
			_yes(r.protected[0]) if combat else "",
			_yes(r.protected[1]) if combat else "",
			_yes(r.blocking[0]) if throne_known else "",
			_yes(r.blocking[1]) if throne_known else "",
			r.support[0] if throne_known else "",
			r.support[1] if throne_known else "",
			r.encircle,
			_result(g) if r.seq == last_seq and g.is_over() else "",
			r.reason,
			r.right,
			_yes(r.awakened[0]) if combat else "",
			_yes(r.awakened[1]) if combat else "",
		]))
	return "\r\n".join(lines) + "\r\n"


## Saves the record to path. Returns OK or the FileAccess error.
static func save(g, path: String, setup := "") -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(char(0xFEFF) + to_csv(g, setup))
	f.close()
	return OK


## A default file name such as "Triaxis_20261224_153012.csv".
static func default_file_name() -> String:
	var t := Time.get_datetime_dict_from_system()
	return "Triaxis_%04d%02d%02d_%02d%02d%02d.csv" % [t.year, t.month, t.day, t.hour, t.minute, t.second]


static func _yes(b: bool) -> String:
	return "是" if b else "否"


## "青方・主權勝利", "和局" and so on.
static func _result(g) -> String:
	if g.winner == -1:
		return Game.RESULT_NAMES[g.result]
	return "%s・%s" % [Game.PLAYER_NAMES[g.winner], Game.RESULT_NAMES[g.result]]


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
