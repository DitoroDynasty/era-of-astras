class_name Story
extends Control
## Plain text cards over a dark screen: the prologue and each origin's opening.
## Any key or click turns the page; the last page calls `done`.

const PROLOGUE := [
	["", "We had only just reached space. We were opening wormholes to nearby galaxies, to see what was there."],
	["", "One of them opened onto a civilisation that had mastered wormhole travel long before us. It came through."],
	["", "They dropped bodies on us. Giant dolls of a green metal that is not from Earth. The first assault walked over cities."],
	["", "What is left of us lives in Oases: farms and water behind walls and guns. The Dolls do not come near the guns."],
	["", "The Dolls that did were brought down and dragged inside. Engineers took them apart and put them back together for us. We call them Astras."],
	["", "Those who pilot them are Reclaimers. Every Doll they bring down takes a little of Earth back."],
	["", "A Reclaimer needs an Astra. An Astra needs a captain: a Doll with slit eyes. Every platoon has one. Disable it, do not destroy it, and drag it home."],
]

const ORIGINS := {
	"wealthy": [["WEALTHY", "Your family paid Reclaimers to bring in a captain for you. Living and whole, more or less."], ["", "The engineers will build it to your order. It is the only time anyone will."]],
	"scavenger": [["SCAVENGER", "You were out looking for anything the storms had uncovered. The storm uncovered an Astra."], ["", "Half of it does not work. The other half might. You climb in anyway."]],
	"military": [["MILITARY", "You earned a place in the Oasis defence corps, and then they chose you for the Reclaimers."], ["", "You get a field manual, a standard issue Astra, and orders to bring home one of your own."]],
}

var pages: Array = []
var done: Callable
var _i := 0
var _t := 0.0
var _title: Label
var _body: Label
var _hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#07090d")
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(cc)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(980, 260)
	v.add_theme_constant_override("separation", 18)
	cc.add_child(v)
	_title = Ui.label("", 40, Hud.HOT, true)
	v.add_child(_title)
	_body = Ui.label("", 34, Hud.INK)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.x = 980
	v.add_child(_body)
	_hint = Ui.label("Any key", 22, Color(Hud.INK, 0.4))
	_hint.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	_hint.position.y -= 70
	add_child(_hint)
	_show()


func _show() -> void:
	_title.text = pages[_i][0]
	_body.text = pages[_i][1]
	_body.visible_ratio = 0.0
	_t = 0.0


func _process(dt: float) -> void:
	_t += dt
	_body.visible_ratio = minf(1.0, _t * 55.0 / maxf(1.0, _body.text.length()))
	_hint.modulate.a = 0.5 + 0.5 * sin(_t * 3.0) if _body.visible_ratio >= 1.0 else 0.0


func _input(e: InputEvent) -> void:
	if not ((e is InputEventKey or e is InputEventMouseButton) and e.is_pressed() and not e.is_echo()):
		return
	get_viewport().set_input_as_handled()
	if _body.visible_ratio < 1.0:
		_t = 99.0
		return
	Sfx.ui("click", -10.0)
	_i += 1
	if _i >= pages.size():
		set_process_input(false)
		done.call()
	else:
		_show()
