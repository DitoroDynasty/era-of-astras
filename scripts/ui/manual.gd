extends Control
## The Reclaimer field manual: a book, page by page. Military recruits read it before going out;
## anyone can open it from the menu.

const PAGES := [
	["RECLAIMER FIELD MANUAL", "Oasis Defence Command\nIssue 41\n\nRead it. Then read it again. Nobody out there will explain anything to you."],
	["1. What you pilot", "An Astra is a Doll that was brought down, dragged inside the walls and rebuilt for a human pilot. The frame is alien. The guns, reactor and backpack are ours.\n\nThe legs and the torso are separate. You move the legs; the torso follows your eyes at its own pace. Heavy frames turn slowly. You will feel it."],
	["2. Moving", "W A S D moves you relative to where you look. Ctrl switches between gliding on your jets and walking.\n\nShift is a quick boost to the side, back or front. There is no cooldown, but chaining boosts costs more each time. Space jumps, and climbs if you have a jetpack. F is an assault boost: a full burn where you aim.\n\nX braces you: you stop, and recoil barely moves you."],
	["3. Shooting", "Your rounds go exactly where your barrel points. Every gun kicks the same way every time, so learn it and pull against it.\n\nMagazines reload all at once. Shotguns load shell by shell and fire in between. Energy weapons feed from the reactor. With an Ammo Drum on your back, arm guns never reload, but they overheat.\n\nLock-on (Tab) shows you range and guides missiles. It will never aim for you."],
	["4. Blades and fists", "A sword in both hands, or two empty fists, fights properly. Press Tab to lock on (an enemy that attacks you locks you on by itself). Locked on, your view stays on them, WASD circles them, and the mouse moves your guard: left, top or right. An attack is blocked when your guard is on the side it comes from.\n\nLeft button is a light attack, right button a heavy one, both from the side your guard is on. Once you swing you are committed. Strike where their guard is not.\n\nAttack into an enemy blow from its side just before it lands, and you parry it. They are thrown open for a moment. Guards and parries do nothing against bullets.\n\nA blade beside a gun has one side only, its own. It cuts from that side, and it can only blunt blows that come at that side. It never locks on."],
	["5. Keeping it alive", "Heat: past 100 everything still works, but the core burns. Hold C to vent. Your armour is open while you do.\n\nEnergy: it comes back fastest on your feet.\n\nBalance: hits and recoil drain it. At zero your legs skid. A quick boost catches you.\n\nPower: 1, 2 and 3 move power to drive, guns or cooling. 4 evens it out."],
	["6. The Dolls", "They come in platoons of three to five: light, medium and heavy builds.\n\nThey carry no weapons. They walk at you and punch. They are slow and they are not clever, but one punch from a heavy will knock you over.\n\nEvery platoon has one captain. You will know it by its eyes: two slits, glowing red."],
	["7. Reclaiming", "Only a captain can become an Astra.\n\nBring its core down past the green line on your sensor, then break its balance. It goes down and stays down. Destroy it and the frame is lost.\n\nPress E to hook a tow cable and drag it home through the Oasis gates. Or press B to call a retrieval chopper for 250 scrap. The chopper will not land while Dolls are close.\n\nAny other Doll you destroy leaves limbs and scrap."],
	["8. The Oasis", "Bring everything back through the gates. If your Astra goes down out there, the recovery crew brings you home, but not your haul.\n\nThe workshop sells weapons, reactors, backpacks and Doll limbs for scrap. It does not sell bodies. Nobody does.\n\nDolls do not come near the guns on our walls. Out past them, they get tougher the further you go."],
	["", "Every Doll you bring down takes a little of Earth back.\n\nGood hunting, Reclaimer."],
]

var i := 0
var title: Label
var body: Label
var num: Label
var next: Button
var duty := false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	duty = Game.pilot.get("origin", "") == "military" and not Game.pilot.get("briefed", false)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#2a2f2a")
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(cc)
	var page := PanelContainer.new()
	var sb := Ui.box(Color("#e7dfc8"), 56)
	sb.border_width_left = 22
	sb.border_color = Color("#5d6b55")
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 18
	page.add_theme_stylebox_override("panel", sb)
	page.custom_minimum_size = Vector2(900, 700)
	cc.add_child(page)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 22)
	page.add_child(v)
	title = Ui.label("", 42, Color("#2b2b24"), true)
	v.add_child(title)
	body = Ui.label("", 26, Color("#33322b"))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = 780
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	row.add_child(Ui.button("Back", func() -> void: _turn(-1)))
	num = Ui.label("", 22, Color("#5d6b55"))
	num.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(num)
	next = Ui.button("Next", func() -> void: _turn(1), true)
	row.add_child(next)
	if not duty:
		row.add_child(Ui.button("Close", func() -> void: Game.go("menu")))
	_show()


func _show() -> void:
	title.text = PAGES[i][0]
	body.text = PAGES[i][1]
	num.text = "%d / %d" % [i + 1, PAGES.size()]
	next.text = ("REPORT FOR DUTY" if duty else "Close") if i == PAGES.size() - 1 else "Next"


func _turn(d: int) -> void:
	if i == PAGES.size() - 1 and d > 0:
		if duty:
			Game.pilot.briefed = true
			Game.save_game()
			Game.go("explore")
		else:
			Game.go("menu")
		return
	i = clampi(i + d, 0, PAGES.size() - 1)
	Sfx.ui("click", -8.0, 0.8)
	_show()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode in [KEY_RIGHT, KEY_D, KEY_SPACE, KEY_ENTER]:
			_turn(1)
		elif e.keycode in [KEY_LEFT, KEY_A]:
			_turn(-1)
		elif e.keycode == KEY_ESCAPE and not duty:
			Game.go("menu")
