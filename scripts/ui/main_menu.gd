class_name MainMenu
extends CanvasLayer
## Tela inicial (estilo Victoria 3 / Age of History): o mapa do mundo à deriva ao fundo, título e
## menu à esquerda, painéis de opções e créditos. Só apresentação: não toca na simulação.

signal new_game_pressed
signal continue_pressed
signal host_requested(player_name: String, port: int)
signal online_joined

const VERSION_SUFFIX := " · Notas"
const DRIFT_SECS := 16.0

var camera: MapCamera
var active: bool = true

var _root: Control
var _theme: Theme
var _menu_col: VBoxContainer
var _btn_continue: Button
var _panel: PanelContainer
var _panel_outer: VBoxContainer
var _panel_body: VBoxContainer
var _drift: Tween
var _stops: Array[Rect2] = []
var _stop_i: int = 0
var _msg: Label
var _logo_box: VBoxContainer
var _news: PanelContainer
var _cards: Array = []
var _ver_btn: Button
var _badge: ColorRect
var _pulse: Tween


## Fundo: céu de fim de tarde sobre o mapa, mais escuro à esquerda (onde fica o menu).
class Backdrop extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var dark := Color(0.02, 0.035, 0.07, 0.93)
		var clear := Color(0.03, 0.05, 0.10, 0.28)
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.7, 0), Vector2(w * 0.7, h), Vector2(0, h)]),
			PackedColorArray([dark, clear, clear, dark]))
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.5), Vector2(0, h * 0.5)]),
			PackedColorArray([Color(0.05, 0.08, 0.2, 0.55), Color(0.05, 0.08, 0.2, 0.55), Color(0, 0, 0, 0), Color(0, 0, 0, 0)]))
		draw_polygon(PackedVector2Array([Vector2(0, h * 0.62), Vector2(w, h * 0.62), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([Color(0.35, 0.18, 0.08, 0), Color(0.35, 0.18, 0.08, 0), Color(0.02, 0.02, 0.04, 0.85), Color(0.02, 0.02, 0.04, 0.85)]))


## Cenário animado desenhado em código: nuvens à deriva, globo girando com luzes de cidades,
## bandeiras ao vento e faíscas douradas. Só apresentação.
class Scenery extends Control:
	var t: float = 0.0
	var _lights: Array[Vector2] = []   # (longitude rad, latitude rad)
	var _clouds: Array[Vector4] = []   # x, y (0..1), escala, velocidade
	var _embers: Array[Vector4] = []   # x, y, velocidade, fase
	var _flag_cols: Array[Color] = [Color(0.72, 0.12, 0.14), Color(0.12, 0.25, 0.6), Color(0.9, 0.85, 0.75), Color(0.15, 0.4, 0.22), Color(0.75, 0.55, 0.12)]

	func _init() -> void:
		var r := RandomNumberGenerator.new()
		r.seed = 1836
		for i in 150:
			_lights.append(Vector2(r.randf_range(-PI, PI), asin(r.randf_range(-0.8, 0.9))))
		for i in 9:
			_clouds.append(Vector4(r.randf(), r.randf_range(0.04, 0.5), r.randf_range(0.6, 1.5), r.randf_range(0.004, 0.011)))
		for i in 40:
			_embers.append(Vector4(r.randf(), r.randf(), r.randf_range(0.02, 0.06), r.randf() * TAU))

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		_draw_clouds(w, h)
		_draw_flags(w, h)
		_draw_globe(w, h)
		_draw_embers(w, h)

	func _draw_clouds(w: float, h: float) -> void:
		for c in _clouds:
			var x: float = fposmod(c.x + t * c.w, 1.2) * w * 1.2 - w * 0.15
			var y: float = c.y * h
			var sc: float = c.z
			for k in 5:
				var off := Vector2(float(k) * 46.0 - 90.0, sin(float(k) * 1.7) * 14.0) * sc
				draw_circle(Vector2(x, y) + off, (38.0 + float(k % 3) * 12.0) * sc, Color(1.0, 0.86, 0.75, 0.05))

	func _draw_flags(w: float, h: float) -> void:
		for i in 5:
			var base := Vector2(w * (0.52 + 0.075 * float(i)), h * (0.02 + 0.03 * float(i % 2)))
			var fh := 120.0 + float(i % 3) * 22.0
			var fw := 70.0
			draw_line(base, base + Vector2(0, fh * 1.7), Color(0.12, 0.1, 0.08, 0.8), 3.0)
			var top := PackedVector2Array()
			var bot := PackedVector2Array()
			var cols := PackedColorArray()
			var n := 8
			for j in n + 1:
				var u := float(j) / float(n)
				var wave := sin(t * 2.2 + u * 4.2 + float(i)) * 9.0 * u
				top.append(base + Vector2(u * fw, wave))
				bot.append(base + Vector2(u * fw, fh * 0.55 + wave))
			var col: Color = _flag_cols[i % _flag_cols.size()]
			for j in n:
				var shade := 0.8 + 0.25 * sin(t * 2.2 + float(j) * 0.52 + float(i))
				var q := PackedVector2Array([top[j], top[j + 1], bot[j + 1], bot[j]])
				draw_colored_polygon(q, Color(col.r * shade, col.g * shade, col.b * shade, 0.62))

	func _draw_globe(w: float, h: float) -> void:
		var r: float = h * 0.52
		var c := Vector2(w * 0.7, h * 1.02 + r * 0.18)
		draw_circle(c, r * 1.07, Color(0.35, 0.55, 1.0, 0.08))
		draw_circle(c, r * 1.03, Color(0.45, 0.65, 1.0, 0.12))
		draw_circle(c, r, Color(0.04, 0.09, 0.2, 0.96))
		draw_circle(c + Vector2(-r * 0.12, -r * 0.1), r * 0.8, Color(0.07, 0.15, 0.3, 0.55))
		var rot: float = t * 0.07
		# meridianos e paralelos
		for i in 12:
			var lon: float = rot + TAU * float(i) / 12.0
			var k: float = sin(lon)
			var vis: float = cos(lon)
			if vis < -0.02:
				continue
			_ellipse(c, absf(k) * r, r, Color(0.55, 0.7, 1.0, 0.1 + 0.1 * vis))
		for j in range(-2, 3):
			var lat: float = float(j) * 0.4
			var y: float = sin(lat) * r
			var rr: float = cos(lat) * r
			draw_line(c + Vector2(-rr, -y), c + Vector2(rr, -y), Color(0.55, 0.7, 1.0, 0.1), 1.0)
		# luzes de cidades
		for L in _lights:
			var lon: float = L.x + rot * 1.0
			var lat: float = L.y
			var x3: float = cos(lat) * sin(lon)
			var z3: float = cos(lat) * cos(lon)
			if z3 <= 0.02:
				continue
			var p := c + Vector2(x3 * r, -sin(lat) * r)
			var tw: float = 0.55 + 0.45 * sin(t * 2.0 + L.x * 5.0)
			draw_circle(p, 2.2, Color(1.0, 0.82, 0.45, 0.55 * tw * z3))
			draw_circle(p, 5.0, Color(1.0, 0.75, 0.3, 0.1 * tw * z3))
		# arco de luz na borda superior
		draw_arc(c, r, PI * 1.12, PI * 1.88, 64, Color(0.8, 0.9, 1.0, 0.55), 3.0, true)
		draw_arc(c, r * 1.01, PI * 1.2, PI * 1.8, 64, Color(1.0, 0.9, 0.7, 0.35), 6.0, true)

	func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
		var pts := PackedVector2Array()
		for i in 49:
			var a: float = TAU * float(i) / 48.0
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
		draw_polyline(pts, col, 1.0, true)

	func _draw_embers(w: float, h: float) -> void:
		for e in _embers:
			var y: float = 1.0 - fposmod(e.y + t * e.z, 1.0)
			var x: float = e.x + sin(t * 0.6 + e.w) * 0.015
			var a: float = sin(y * PI) * 0.7
			draw_circle(Vector2(x * w, y * h), 1.6, Color(1.0, 0.82, 0.4, a))


class ShineRule extends Control:
	var t: float = 0.0

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y * 0.5)
		var half: float = minf(size.x * 0.5, 230.0)
		draw_line(c + Vector2(-half, 0), c + Vector2(half, 0), Color(UIKit.GOLD_DIM, 0.8), 1.5)
		var sx: float = fposmod(t * 0.35, 1.4) - 0.2
		var cx: float = c.x - half + sx * half * 2.0
		for k in range(-20, 21):
			var px: float = cx + float(k) * 2.0
			if px < c.x - half or px > c.x + half:
				continue
			draw_line(Vector2(px, c.y), Vector2(px + 2.0, c.y), Color(1.0, 0.95, 0.75, (1.0 - absf(float(k)) / 20.0) * 0.9), 2.5)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(8, 0), c + Vector2(0, 6), c + Vector2(-8, 0)]), UIKit.GOLD)


func _ready() -> void:
	layer = 30
	_theme = UIKit.make_theme()
	_theme.set_type_variation("MenuBtn", "Button")
	UIKit._button_styles(_theme, "MenuBtn", Color(0.05, 0.08, 0.13, 0.86), Color(0.16, 0.26, 0.38, 0.95),
		Color(0.09, 0.15, 0.22), Color(UIKit.GOLD_DIM, 0.7), 8, 1, 10)
	_theme.set_type_variation("MenuBtnMain", "Button")
	UIKit._button_styles(_theme, "MenuBtnMain", Color(0.30, 0.22, 0.08, 0.92), Color(0.45, 0.33, 0.12, 0.98),
		Color(0.36, 0.26, 0.09), Color(UIKit.GOLD_BRIGHT, 0.9), 8, 2, 10)
	_root = Control.new()
	_root.theme = _theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var bd := Backdrop.new()
	bd.set_anchors_preset(Control.PRESET_FULL_RECT)
	bd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bd)
	var sc := Scenery.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(sc)
	_build_menu()
	_build_news()
	_build_top_right()
	_build_footer()
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.9)
	_animate_in()
	_start_drift()
	_setup_onboarding_and_updates()


func is_over_ui(_pos: Vector2) -> bool:
	return active   # a tela cheia bloqueia o mapa


func _exit_tree() -> void:
	if _drift != null and _drift.is_valid():
		_drift.kill()


# ---------------------------------------------------------------------------
func _save_subtitle() -> String:
	var sp: String = Game.latest_save_path()
	if sp == "":
		return "Nenhuma campanha salva"
	var f := FileAccess.open(sp, FileAccess.READ)
	if f == null:
		return "Retome sua campanha"
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		var d: Dictionary = parsed
		var dt: Dictionary = d.get("date", {})
		var pid: int = int(d.get("player", -1))
		if pid >= 0 and pid < Game.countries.size() and dt.has("year"):
			return "%s • %d" % [Game.countries[pid].name, int(dt["year"])]
	return "Retome sua campanha"


func _build_menu() -> void:
	var col := VBoxContainer.new()
	col.anchor_top = 0.0
	col.anchor_bottom = 1.0
	col.offset_left = 40
	col.offset_right = 470
	col.offset_top = 22
	col.offset_bottom = -64
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 7)
	_root.add_child(col)
	_menu_col = col

	_logo_box = VBoxContainer.new()
	_logo_box.add_theme_constant_override("separation", 2)
	col.add_child(_logo_box)
	var crest := UiIcon.make("crown", 40.0, UIKit.GOLD_BRIGHT)
	crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_logo_box.add_child(crest)
	var tl := HBoxContainer.new()
	tl.alignment = BoxContainer.ALIGNMENT_CENTER
	tl.add_theme_constant_override("separation", 6)
	_logo_box.add_child(tl)
	var t := UIKit.serif_label("GEOEMPIRE", 58, UIKit.GOLD_BRIGHT)
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	t.add_theme_constant_override("shadow_offset_y", 4)
	tl.add_child(t)
	var eight := UIKit.serif_label("8", 76, Color(1.0, 0.93, 0.7))
	eight.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	eight.add_theme_constant_override("shadow_offset_y", 4)
	tl.add_child(eight)
	var rule := ShineRule.new()
	rule.custom_minimum_size = Vector2(0, 16)
	_logo_box.add_child(rule)
	var s := UIKit.serif_label("CONQUISTE  ·  GOVERNE  ·  EXPANDA", 17, Color(UIKit.TEXT, 0.9))
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_logo_box.add_child(s)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8)
	col.add_child(sp)

	var has_save: bool = Game.latest_save_path() != ""
	_btn_continue = _menu_card("play", "Continuar Jogo", _save_subtitle(), has_save)
	_btn_continue.disabled = not has_save
	_btn_continue.pressed.connect(_on_continue)
	col.add_child(_btn_continue)
	var b_new := _menu_card("globe", "Novo Jogo", "Comece uma nova campanha")
	b_new.pressed.connect(func(): new_game_pressed.emit())
	col.add_child(b_new)
	var b_mp := _menu_card("people", "Multijogador", "Hospedar ou entrar por IP")
	b_mp.pressed.connect(_show_multiplayer)
	col.add_child(b_mp)
	var b_opt := _menu_card("gear", "Configurações", "Personalize sua experiência")
	b_opt.pressed.connect(_show_options)
	col.add_child(b_opt)
	var b_ach := _menu_card("star", "Conquistas", "Em breve")
	b_ach.disabled = true
	col.add_child(b_ach)
	var b_cred := _menu_card("book", "Créditos", "Conheça a equipe")
	b_cred.pressed.connect(_show_credits)
	col.add_child(b_cred)
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		var b_quit := _menu_card("close", "Sair do Jogo", "Até a próxima!")
		b_quit.pressed.connect(func(): get_tree().quit())
		col.add_child(b_quit)
	_msg = UIKit.label("", 16, UIKit.WARN)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_msg)
	_cards = []
	for ch in col.get_children():
		if ch is Button:
			_cards.append(ch)


func _ignore_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in n.get_children():
		_ignore_mouse(ch)


## Cartão de menu: ícone, título, subtítulo e seta. O brilho dourado vem do tema (hover/toque).
func _menu_card(icon: String, title: String, sub: String, main: bool = false) -> Button:
	var b := UIKit.button("", Vector2(0, 62), "MenuBtnMain" if main else "MenuBtn")
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -14
	row.add_theme_constant_override("separation", 14)
	b.add_child(row)
	var ic := UiIcon.make(icon, 34.0, UIKit.GOLD_BRIGHT if main else UIKit.GOLD)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var tx := VBoxContainer.new()
	tx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tx.alignment = BoxContainer.ALIGNMENT_CENTER
	tx.add_theme_constant_override("separation", 0)
	row.add_child(tx)
	tx.add_child(UIKit.label(title, 22, UIKit.TEXT))
	tx.add_child(UIKit.label(sub, 14, UIKit.TEXT_DIM))
	var ar := UIKit.label("›", 34, UIKit.GOLD)
	ar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ar)
	_ignore_mouse(row)
	b.button_down.connect(func(): _sfx_tap())
	return b


func _sfx_tap() -> void:
	pass


## Entrada em cascata: logo desce suavemente e os cartões surgem um a um.
func _animate_in() -> void:
	_logo_box.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_logo_box, "modulate:a", 1.0, 1.0).set_delay(0.2)
	var i := 0
	for c in _cards:
		c.modulate.a = 0.0
		var tc := create_tween()
		tc.tween_interval(0.5 + 0.09 * float(i))
		tc.tween_property(c, "modulate:a", 1.0, 0.45)
		i += 1
	if _news != null:
		_news.modulate.a = 0.0
		create_tween().tween_property(_news, "modulate:a", 1.0, 0.8).set_delay(1.1)


func _build_news() -> void:
	_news = PanelContainer.new()
	_news.anchor_left = 1.0
	_news.anchor_right = 1.0
	_news.anchor_top = 1.0
	_news.anchor_bottom = 1.0
	_news.offset_left = -330
	_news.offset_right = -22
	_news.offset_top = -300
	_news.offset_bottom = -76
	_root.add_child(_news)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_news.add_child(v)
	v.add_child(UIKit.serif_label("Novidades", 22, UIKit.GOLD_BRIGHT))
	v.add_child(HSeparator.new())
	var notes: Dictionary = UpdateManager.current_notes()
	v.add_child(UIKit.label("Atualização v%s" % str(notes.get("version", UpdateManager.current_version)), 19, UIKit.TEXT))
	var d := UIKit.label(HudFormat.news_summary(str(notes.get("body", ""))), 15, UIKit.TEXT_DIM)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(d)
	var more := UIKit.button("Saiba mais  →", Vector2(0, 42))
	more.pressed.connect(_show_news)
	v.add_child(more)


func _show_news() -> void:
	var notes: Dictionary = UpdateManager.current_notes()
	var body := _open_panel("Novidades da v%s" % str(notes.get("version", UpdateManager.current_version)))
	for ln in HudFormat.news_lines(str(notes.get("body", ""))):
		var l := UIKit.label("•  " + ln, 18, UIKit.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(l)
	_add_close()


func _build_top_right() -> void:
	var chip := PanelContainer.new()
	chip.anchor_left = 1.0
	chip.anchor_right = 1.0
	chip.offset_left = -250
	chip.offset_right = -22
	chip.offset_top = 16
	chip.offset_bottom = 62
	_root.add_child(chip)
	var l := UIKit.label("Português (Brasil)", 18, UIKit.TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.add_child(l)


func _build_footer() -> void:
	var bar := ColorRect.new()
	bar.color = Color(0.02, 0.03, 0.05, 0.88)
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.anchor_right = 1.0
	bar.offset_top = -52
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bar)
	var line := ColorRect.new()
	line.color = Color(UIKit.GOLD_DIM, 0.7)
	line.anchor_right = 1.0
	line.offset_bottom = 1.5
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(line)
	var cr := UiIcon.make("crown", 26.0, UIKit.GOLD)
	cr.position = Vector2(34, 13)
	bar.add_child(cr)
	var q := UIKit.serif_label("Grande estratégia: economia, política, diplomacia e guerra (1836–2012)", 17, Color(UIKit.TEXT, 0.85))
	q.position = Vector2(72, 12)
	bar.add_child(q)
	_ver_btn = UIKit.button("v%s%s" % [str(ProjectSettings.get_setting("application/config/version", "0.0.0")), VERSION_SUFFIX], Vector2(150, 38))
	_ver_btn.anchor_left = 1.0
	_ver_btn.anchor_right = 1.0
	_ver_btn.offset_left = -176
	_ver_btn.offset_right = -22
	_ver_btn.offset_top = 7
	_ver_btn.offset_bottom = 45
	_ver_btn.pressed.connect(_show_update_panel)
	bar.add_child(_ver_btn)
	_badge = ColorRect.new()
	_badge.color = Color(0.95, 0.35, 0.25)
	_badge.size = Vector2(12, 12)
	_badge.position = Vector2(138, -4)
	_badge.visible = false
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ver_btn.add_child(_badge)
	var gh := UIKit.button("GitHub", Vector2(100, 38))
	gh.anchor_left = 1.0
	gh.anchor_right = 1.0
	gh.offset_left = -300
	gh.offset_right = -190
	gh.offset_top = 7
	gh.offset_bottom = 45
	gh.pressed.connect(func(): OS.shell_open("https://github.com/guilherme814/geoempire8"))
	bar.add_child(gh)


# ---------------------------------------------------------------------------
# Painéis (opções / créditos)
# ---------------------------------------------------------------------------
func _open_panel(title: String) -> VBoxContainer:
	_close_panel()
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_top = 14
	_panel.offset_bottom = -14
	_panel.custom_minimum_size = Vector2(620, 0)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.offset_left = 280
	_panel.offset_right = 280
	_root.add_child(_panel)
	# Cabeçalho fixo, conteúdo rolável (cabe em qualquer tela) e botão Fechar sempre visível.
	_panel_outer = VBoxContainer.new()
	_panel_outer.add_theme_constant_override("separation", 10)
	_panel.add_child(_panel_outer)
	_panel_outer.add_child(UIKit.serif_label(title, 32, UIKit.GOLD_BRIGHT))
	_panel_outer.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel_outer.add_child(scroll)
	_panel_body = VBoxContainer.new()
	_panel_body.add_theme_constant_override("separation", 10)
	_panel_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_panel_body)
	return _panel_body


func _close_panel() -> void:
	if _panel != null and is_instance_valid(_panel):
		_panel.queue_free()
	_panel = null


func _add_close() -> void:
	var b := UIKit.button("Fechar", Vector2(0, 54))
	b.pressed.connect(_close_panel)
	_panel_outer.add_child(b)


## Boas-vindas no primeiro acesso, pulso no "Novo Jogo" e notas de versão (offline primeiro).
func _setup_onboarding_and_updates() -> void:
	UpdateManager.update_check_completed.connect(_on_update_checked)
	_badge.visible = UpdateManager.has_remote_update
	if not Onboarding.welcomed():
		_pulse_new_game()
		get_tree().create_timer(1.6).timeout.connect(func():
			if active and is_inside_tree():
				Onboarding.show_welcome(get_parent(), Callable()))
	elif UpdateManager.consume_just_updated():
		get_tree().create_timer(1.6).timeout.connect(func():
			if active and is_inside_tree():
				_show_version_notes(true))


func _on_update_checked(has_new: bool, _info: Dictionary) -> void:
	if _badge != null and is_instance_valid(_badge):
		_badge.visible = has_new


## Brilho pulsante no cartão "Novo Jogo" até o jogador tocá-lo.
func _pulse_new_game() -> void:
	if _cards.size() < 2:
		return
	var card: Button = _cards[1]
	_pulse = create_tween().set_loops()
	_pulse.tween_property(card, "self_modulate", Color(1.5, 1.35, 0.9), 0.7).set_trans(Tween.TRANS_SINE)
	_pulse.tween_property(card, "self_modulate", Color(1, 1, 1), 0.7).set_trans(Tween.TRANS_SINE)
	card.pressed.connect(func():
		if _pulse != null and _pulse.is_valid():
			_pulse.kill()
		card.self_modulate = Color(1, 1, 1))


func _show_version_notes(just_updated: bool = false) -> void:
	var m := ModalCard.new()
	get_parent().add_child(m)
	var cur: Dictionary = UpdateManager.current_notes()
	var title := "Seu jogo foi atualizado para a v%s" % UpdateManager.current_version if just_updated else str(cur.get("title", "Notas da versão"))
	var sub := "ATUALIZAÇÃO CONCLUÍDA" if just_updated else "NOTAS DA VERSÃO INSTALADA"
	var body := UpdateRules.to_bbcode(str(cur.get("body", "")))
	var buttons: Array = []
	if UpdateManager.has_remote_update:
		var latest: Dictionary = UpdateManager.latest_release
		sub = "NOVA VERSÃO DISPONÍVEL: v%s" % str(latest.get("version", "?"))
		body = UpdateRules.to_bbcode(str(latest.get("body", ""))) + "\n\n[color=#9aa7b4]— Instalada: v%s —[/color]\n" % UpdateManager.current_version + body
		buttons.append({"text": "Ver na página oficial", "keep": true, "cb": func(): UpdateManager.open_release_page()})
	buttons.append({"text": "Fechar", "primary": true})
	m.show_text(title, sub, body, buttons)

## Aba única de atualização: o conteúdo muda conforme o estado (em dia, disponível, baixando,
## verificando, pronto, erro). Nunca mexe na instalação atual.
var _upd_body: VBoxContainer


func _show_update_panel() -> void:
	_upd_body = _open_panel("Atualização")
	_add_close()
	var dl := UpdateManager.downloader
	if dl != null:
		if not dl.state_changed.is_connected(_upd_refresh):
			dl.state_changed.connect(_upd_refresh)
		if not dl.progress.is_connected(_upd_progress):
			dl.progress.connect(_upd_progress)
	if not UpdateManager.update_check_completed.is_connected(_upd_checked):
		UpdateManager.update_check_completed.connect(_upd_checked)
	_upd_refresh(0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and _upd_body != null and is_instance_valid(_upd_body):
		_upd_refresh(0)   # voltou da tela de permissão do Android


func _upd_checked(_a: bool, _b: Dictionary) -> void:
	_upd_refresh(0)


var _upd_bar: ProgressBar
var _upd_bar_lbl: Label


func _upd_progress(done: int, total: int) -> void:
	if _upd_bar != null and is_instance_valid(_upd_bar):
		_upd_bar.max_value = float(total)
		_upd_bar.value = float(done)
	if _upd_bar_lbl != null and is_instance_valid(_upd_bar_lbl):
		_upd_bar_lbl.text = "%s de %s (%d%%)" % [UpdateRules.format_bytes(done), UpdateRules.format_bytes(total), done * 100 / maxi(1, total)]


func _upd_refresh(_s: int) -> void:
	if _upd_body == null or not is_instance_valid(_upd_body):
		return
	UIKit.clear(_upd_body)
	_upd_bar = null
	_upd_bar_lbl = null
	var dl := UpdateManager.downloader
	var m: Dictionary = UpdateManager.manifest
	_upd_body.add_child(UIKit.kv_row("Versão instalada", "v%s (build %d)" % [UpdateManager.current_version, UpdateManager.current_build]))
	if not UpdateManager.has_remote_update or m.is_empty():
		if UpdateManager.last_error != "":
			_upd_note("Não foi possível verificar: " + UpdateManager.last_error_text, Color(0.95, 0.55, 0.45))
		else:
			_upd_note("Seu jogo está em dia.", UIKit.GOLD_BRIGHT)
		var cur: Dictionary = UpdateManager.current_notes()
		_upd_notes(str(cur.get("body", "")))
		_upd_button("Verificar agora", func():
			UpdateManager.last_error = ""
			UpdateManager.check_for_update(true)
			_upd_note("Verificando…", UIKit.TEXT))
		_upd_button("Página oficial", func(): UpdateManager.open_release_page())
		return
	var apk: Dictionary = m["apk"]
	_upd_body.add_child(UIKit.kv_row("Nova versão", "v%s (build %d, %s)" % [m["version"], m["build"], m["channel"]], UIKit.GOLD_BRIGHT))
	_upd_body.add_child(UIKit.kv_row("Tamanho", UpdateRules.format_bytes(int(apk["size"]))))
	if UpdateManager.below_minimum:
		_upd_note("Esta versão não é mais suportada: atualize para continuar jogando online.", Color(0.95, 0.55, 0.45))
	_upd_notes(str(m.get("notes", "")))
	match dl.state:
		UpdateDownloader.State.DOWNLOADING:
			_upd_note("Baixando…", UIKit.TEXT)
			_upd_bar = UIKit.bar(float(dl.done), float(dl.total), UIKit.GOLD_BRIGHT, 16.0)
			_upd_body.add_child(_upd_bar)
			_upd_bar_lbl = UIKit.label("", 17, UIKit.TEXT)
			_upd_body.add_child(_upd_bar_lbl)
			_upd_progress(dl.done, dl.total)
			_upd_button("Pausar", func(): dl.pause())
		UpdateDownloader.State.VERIFYING:
			_upd_note("Verificando integridade (SHA-256)…", UIKit.TEXT)
		UpdateDownloader.State.READY:
			_upd_note("Download concluído e verificado (SHA-256 confere).", UIKit.GOLD_BRIGHT)
			var bad := UpdateRules.compat_error(m, AndroidInstaller.sdk_int(), AndroidInstaller.abi())
			if bad != "":
				_upd_note(UpdateRules.error_text(bad), Color(0.95, 0.55, 0.45))
			elif AndroidInstaller.available():
				if AndroidInstaller.can_install():
					_upd_note("Ao instalar, o Android pede sua confirmação. Seus dados e saves são mantidos; se cancelar, nada muda.", UIKit.TEXT)
					_upd_button("Instalar agora", func():
						var r: Dictionary = AndroidInstaller.install(dl.apk_path)
						Events.trace.emit("atualizacao", "Instalar: " + ("ok" if r["ok"] else str(r["code"])) + " | " + " > ".join(PackedStringArray(r["steps"])))
						if r["ok"] and bool(r.get("manual", false)):
							var where: String = str(r.get("path", "Download/GeoEmpire")).trim_prefix("/storage/emulated/0/")
							if bool(r.get("listed", true)):
								_upd_note("O Android não abriu o instalador direto. O APK foi salvo em %s e abri a lista de Downloads: toque no arquivo para instalar. Seus saves são mantidos." % where, UIKit.GOLD_BRIGHT)
							else:
								_upd_note("O Android não abriu o instalador direto. O APK está salvo em %s: abra o app Arquivos, vá nessa pasta e toque no arquivo para instalar. Seus saves são mantidos." % where, UIKit.GOLD_BRIGHT)
						elif r["ok"]:
							_upd_note("Instalador aberto. Confirme na tela do Android.", UIKit.GOLD_BRIGHT)
						else:
							_upd_note(UpdateRules.error_text(str(r["code"])) + "\n(" + " > ".join(PackedStringArray(r["steps"])).left(260) + ")", Color(0.95, 0.55, 0.45)))
				else:
					_upd_note("Para instalar de dentro do jogo, libere \"instalar apps desconhecidos\" para o GeoEmpire e volte aqui.", UIKit.TEXT)
					_upd_button("Liberar instalação", func():
						var code := AndroidInstaller.open_install_settings()
						if code != "":
							_upd_note(UpdateRules.error_text(code), Color(0.95, 0.55, 0.45)))
			else:
				_upd_note("A instalação dentro do jogo só existe no Android. Use a página oficial.", UIKit.TEXT)
			_upd_button("Página oficial (instalação manual)", func(): UpdateManager.open_release_page())
			_upd_button("Apagar download", func(): dl.discard(); dl.prepare(apk))
		UpdateDownloader.State.ERROR:
			_upd_note(dl.error_text, Color(0.95, 0.55, 0.45))
			if dl.error_code != "espaco":
				_upd_button("Continuar download" if dl.done > 0 else "Tentar de novo", func(): dl.start())
			if dl.done > 0:
				_upd_button("Descartar o que foi baixado", func(): dl.discard(); dl.prepare(apk))
			_upd_button("Página oficial (instalação manual)", func(): UpdateManager.open_release_page())
		_:
			if dl.done > 0:
				_upd_note("Já baixado: %s de %s." % [UpdateRules.format_bytes(dl.done), UpdateRules.format_bytes(dl.total)], UIKit.TEXT)
			_upd_button(("Continuar download" if dl.done > 0 else "Baixar atualização (%s)" % UpdateRules.format_bytes(int(apk["size"]))), func(): dl.start())
			_upd_button("Página oficial (instalação manual)", func(): UpdateManager.open_release_page())


func _upd_note(text: String, color: Color) -> void:
	var l := UIKit.label(text, 18, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(560, 0)
	_upd_body.add_child(l)


func _upd_notes(md: String) -> void:
	if md.strip_edges() == "":
		return
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.custom_minimum_size = Vector2(560, 0)
	r.text = UpdateRules.to_bbcode(md)
	_upd_body.add_child(r)


func _upd_button(text: String, cb: Callable) -> void:
	var b := UIKit.button(text, Vector2(0, 54))
	b.pressed.connect(cb)
	_upd_body.add_child(b)



## Painel Multijogador: apresenta e pede ações; quem decide é o Net (e o motor).
func _show_multiplayer() -> void:
	var body := _open_panel("Multijogador")
	var info := UIKit.label("Cada jogador comanda um país; o anfitrião dita o ritmo do tempo. As salas da mesma rede Wi-Fi aparecem sozinhas. Salas pela internet virão em uma próxima fase. Recurso novo, ainda não testado em aparelhos reais.", 15, UIKit.TEXT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(info)
	body.add_child(UIKit.label("Seu nome", 16, UIKit.TEXT_DIM))
	var name_in := LineEdit.new()
	name_in.text = Net.local_name
	name_in.max_length = NetRules.MAX_NAME
	name_in.custom_minimum_size = Vector2(0, 48)
	body.add_child(name_in)
	var msg := UIKit.label("", 16, UIKit.WARN)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# --- Partidas na rede local (descoberta automática) ---
	body.add_child(HSeparator.new())
	body.add_child(UIKit.serif_label("Partidas na rede local", 22, UIKit.GOLD_BRIGHT))
	var lan_status := UIKit.label("Procurando salas na sua rede Wi-Fi…", 15, UIKit.TEXT_DIM)
	lan_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(lan_status)
	var lan_pass := LineEdit.new()
	lan_pass.placeholder_text = "Senha da sala (se a sala tiver cadeado)"
	lan_pass.secret = true
	lan_pass.custom_minimum_size = Vector2(0, 44)
	body.add_child(lan_pass)
	var lan_list := VBoxContainer.new()
	lan_list.add_theme_constant_override("separation", 8)
	body.add_child(lan_list)
	var do_join := func(addr: String, port: int, pw: String, btn: Button):
		var bad := NetRules.check_address(addr)
		if bad != "":
			msg.text = bad
			return
		if not NetRules.valid_port(port):
			msg.text = "Porta inválida (use 1024–65535)."
			return
		Net.local_name = NetRules.sanitize_name(name_in.text)
		var err: int = Net.join_game(addr.strip_edges(), port, pw)
		if err != OK:
			msg.text = NetRules.error_text(err, false)
			if Net.last_error_detail != "":
				msg.text += "\n(" + Net.last_error_detail + ")"
			return
		msg.text = "Conectando…"
		if btn != null:
			btn.disabled = true
		var on_fail := func(reason: String):
			msg.text = reason
			if btn != null and is_instance_valid(btn):
				btn.disabled = false
		Net.join_failed.connect(on_fail, CONNECT_ONE_SHOT)
		var on_state := func(s: int):
			if s == Net.State.CONNECTED:
				online_joined.emit()
		Net.state_changed.connect(on_state, CONNECT_ONE_SHOT)
	var lan := LanDiscovery.new()
	body.add_child(lan)
	var last_sig := [""]
	var refresh := func():
		var sig: String = lan.rooms.signature() + str(Net.map_id())
		if sig == last_sig[0]:
			return
		last_sig[0] = sig
		for ch in lan_list.get_children():
			ch.queue_free()
		var rooms: Array = lan.rooms.list()
		lan_status.text = "Procurando salas na sua rede Wi-Fi…" if rooms.is_empty() else "%d sala(s) encontrada(s). Toque para entrar." % rooms.size()
		for r in rooms:
			var why := LanProto.incompatible_reason(r, NetRules.PROTOCOL_VERSION, Net.map_id())
			var b := UIKit.button("", Vector2(0, 64))
			var txt := "%s%s  —  %s\n%s · %d/%d jogadores · %s" % ["[senha] " if bool(r["pw"]) else "", r["camp"], r["host"], r["country"], r["players"], r["max"], "aguardando" if r["state"] == "waiting" else ("em andamento" if r["state"] == "started" else "cheia")]
			if why != "":
				txt += "\n" + why
				b.disabled = true
			b.text = txt
			var addr: String = str(r["ip"])
			var prt: int = int(r["port"])
			b.pressed.connect(func(): do_join.call(addr, prt, lan_pass.text, b))
			lan_list.add_child(b)
	lan.rooms_changed.connect(refresh)
	if not lan.escutar():
		lan_status.text = lan.last_error + " Use a conexão direta abaixo."
	# --- Criar partida ---
	body.add_child(HSeparator.new())
	body.add_child(UIKit.serif_label("Criar partida", 22, UIKit.GOLD_BRIGHT))
	body.add_child(UIKit.label("Nome da sala", 16, UIKit.TEXT_DIM))
	var room_in := LineEdit.new()
	room_in.placeholder_text = "ex.: Mesa do Luis"
	room_in.max_length = NetRules.MAX_ROOM_NAME
	room_in.custom_minimum_size = Vector2(0, 48)
	body.add_child(room_in)
	body.add_child(UIKit.label("Máximo de jogadores", 16, UIKit.TEXT_DIM))
	var max_in := OptionButton.new()
	for n in range(NetRules.MIN_ROOM_PLAYERS, NetRules.MAX_ROOM_PLAYERS + 1):
		max_in.add_item(str(n), n)
	max_in.select(2)   # 4 jogadores
	max_in.custom_minimum_size = Vector2(0, 48)
	body.add_child(max_in)
	body.add_child(UIKit.label("Senha (opcional; proteção simples, não criptografada)", 16, UIKit.TEXT_DIM))
	var pass_in := LineEdit.new()
	pass_in.secret = true
	pass_in.custom_minimum_size = Vector2(0, 48)
	body.add_child(pass_in)
	body.add_child(UIKit.label("Porta", 16, UIKit.TEXT_DIM))
	var port_in := LineEdit.new()
	port_in.text = str(Net.DEFAULT_PORT)
	port_in.custom_minimum_size = Vector2(0, 48)
	body.add_child(port_in)
	var b_host := UIKit.button("Hospedar partida (escolher país)", Vector2(0, 56))
	b_host.pressed.connect(func():
		var p := int(port_in.text.strip_edges())
		if not NetRules.valid_port(p):
			msg.text = "Porta inválida (use 1024–65535)."
			return
		Net.local_name = NetRules.sanitize_name(name_in.text)
		Net.pending_opts = {"name": room_in.text, "max": max_in.get_selected_id(), "password": pass_in.text}
		_close_panel()
		host_requested.emit(Net.local_name, p))
	body.add_child(b_host)
	# --- Conexão direta (avançado) ---
	body.add_child(HSeparator.new())
	body.add_child(UIKit.serif_label("Conexão direta (avançado)", 22, UIKit.GOLD_BRIGHT))
	body.add_child(UIKit.label("Endereço do anfitrião (IP ou nome)", 16, UIKit.TEXT_DIM))
	var addr_in := LineEdit.new()
	addr_in.placeholder_text = "ex.: 192.168.0.10"
	addr_in.custom_minimum_size = Vector2(0, 48)
	body.add_child(addr_in)
	var dport_in := LineEdit.new()
	dport_in.text = str(Net.DEFAULT_PORT)
	dport_in.placeholder_text = "Porta"
	dport_in.custom_minimum_size = Vector2(0, 48)
	body.add_child(dport_in)
	var dpass_in := LineEdit.new()
	dpass_in.placeholder_text = "Senha (se houver)"
	dpass_in.secret = true
	dpass_in.custom_minimum_size = Vector2(0, 48)
	body.add_child(dpass_in)
	var b_join := UIKit.button("Entrar na partida", Vector2(0, 56))
	b_join.pressed.connect(func(): do_join.call(addr_in.text, int(dport_in.text.strip_edges()), dpass_in.text, b_join))
	body.add_child(b_join)
	body.add_child(msg)
	_add_close()


func _show_options() -> void:
	var body := _open_panel("Opções")
	var b_how := UIKit.button("Como jogar", Vector2(0, 56))
	b_how.pressed.connect(func():
		_close_panel()
		Onboarding.show_tutorial(get_parent(), false))
	body.add_child(b_how)
	var b_music := UIKit.button("", Vector2(0, 56))
	b_music.text = "Música: ligada" if AudioManager.music_on else "Música: desligada"
	b_music.pressed.connect(func():
		AudioManager.set_music(not AudioManager.music_on)
		b_music.text = "Música: ligada" if AudioManager.music_on else "Música: desligada")
	body.add_child(b_music)
	var b_sfx := UIKit.button("", Vector2(0, 56))
	b_sfx.text = "Efeitos sonoros: ligados" if AudioManager.sfx_on else "Efeitos sonoros: desligados"
	b_sfx.pressed.connect(func():
		AudioManager.set_sfx(not AudioManager.sfx_on)
		b_sfx.text = "Efeitos sonoros: ligados" if AudioManager.sfx_on else "Efeitos sonoros: desligados")
	body.add_child(b_sfx)
	var b_gfx := UIKit.button("", Vector2(0, 56))
	b_gfx.text = "Qualidade gráfica do mapa: " + str(AppSettings.GFX_NAMES[AppSettings.gfx_base()])
	b_gfx.pressed.connect(func():
		AppSettings.set_gfx_quality((AppSettings.gfx_base() + 1) % 3)
		b_gfx.text = "Qualidade gráfica do mapa: " + str(AppSettings.GFX_NAMES[AppSettings.gfx_base()])
		Events.gfx_changed.emit()
		Events.trace.emit("graficos", "Qualidade do mapa: " + str(AppSettings.GFX_NAMES[AppSettings.gfx_base()])))
	body.add_child(b_gfx)
	var b_res := UIKit.button("", Vector2(0, 56))
	b_res.text = "Resolução: " + str(AppSettings.RENDER_NAMES[AppSettings.render_mode()])
	b_res.pressed.connect(func():
		AppSettings.set_render_mode((AppSettings.render_mode() + 1) % 2)
		AppSettings.apply_render_mode(get_tree().root)
		b_res.text = "Resolução: " + str(AppSettings.RENDER_NAMES[AppSettings.render_mode()])
		Events.trace.emit("graficos", "Resolução: " + str(AppSettings.RENDER_NAMES[AppSettings.render_mode()])))
	body.add_child(b_res)
	var b_probe := UIKit.button("Teste de desempenho do mapa (≈15 s)", Vector2(0, 56))
	var probe_out := UIKit.label("", 14, UIKit.TEXT_DIM)
	probe_out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	probe_out.visible = false
	b_probe.pressed.connect(func():
		b_probe.disabled = true
		probe_out.visible = true
		probe_out.text = "Medindo… não toque na tela."
		var probe := PerfProbe.new()
		get_tree().root.add_child(probe)
		probe.run(get_parent(), func(r: String):
			probe_out.text = r
			b_probe.disabled = false
			probe.queue_free()))
	body.add_child(b_probe)
	body.add_child(probe_out)
	_add_log_options(body)
	_add_close()


## Logs de diagnóstico: exportação automática ao sair, exportação manual e cópia para a área de transferência.
func _add_log_options(body: Control) -> void:
	var status := UIKit.label(GameLog.last_export_status, 15, UIKit.TEXT_DIM)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var b_auto := UIKit.button("", Vector2(0, 56))
	b_auto.text = "Enviar log para Downloads ao sair: " + ("ligado" if GameLog.downloads_enabled() else "desligado")
	b_auto.pressed.connect(func():
		GameLog.set_downloads_enabled(not GameLog.downloads_enabled())
		b_auto.text = "Enviar log para Downloads ao sair: " + ("ligado" if GameLog.downloads_enabled() else "desligado"))
	body.add_child(b_auto)
	if GameLog.uploader != null and GameLog.uploader.configured:
		var b_net := UIKit.button("", Vector2(0, 56))
		b_net.text = "Enviar log ao GitHub (internet): " + ("ligado" if LogUploader.enabled() else "desligado")
		b_net.pressed.connect(func():
			LogUploader.set_enabled(not LogUploader.enabled())
			b_net.text = "Enviar log ao GitHub (internet): " + ("ligado" if LogUploader.enabled() else "desligado"))
		body.add_child(b_net)
	var b_now := UIKit.button("Exportar log agora", Vector2(0, 56))
	b_now.pressed.connect(func():
		status.text = GameLog.export_now("manual")
		if GameLog.uploader != null and GameLog.uploader.configured:
			status.text += "\n" + GameLog.uploader.status)
	body.add_child(b_now)
	var b_copy := UIKit.button("Copiar log (colar no chat)", Vector2(0, 56))
	b_copy.pressed.connect(func():
		var txt: String = GameLog.build_report("cópia manual")
		DisplayServer.clipboard_set(txt.substr(maxi(0, txt.length() - 60000)))
		status.text = "Log copiado (últimos 60 mil caracteres).")
	body.add_child(b_copy)
	var b_ged := UIKit.button("Exportar diagnóstico econômico (.zip)", Vector2(0, 56))
	b_ged.pressed.connect(func():
		if not Game.loaded:
			status.text = "Abra ou carregue uma partida antes de exportar o diagnóstico."
			return
		status.text = str(GedExport.export_game(Game)["status"]))
	body.add_child(b_ged)
	if OS.get_name() == "Android":
		var b_perm := UIKit.button("Permitir acesso a arquivos", Vector2(0, 56))
		b_perm.pressed.connect(func():
			OS.request_permissions()
			status.text = "Se o Android abrir a tela de acesso a arquivos, ative para o GeoEmpire.")
		body.add_child(b_perm)
	body.add_child(status)


func _show_credits() -> void:
	var body := _open_panel("Créditos")
	var lines := [
		["Design e direção", "Luis"],
		["Programação", "GDScript · Godot 4.3"],
		["Inspirações", "Victoria 3 · Age of History"],
		["Música e efeitos", "Trilha própria + síntese em código"],
	]
	for ln in lines:
		var r := HBoxContainer.new()
		var k := UIKit.label(str(ln[0]), 18, UIKit.TEXT_DIM)
		k.custom_minimum_size = Vector2(210, 0)
		r.add_child(k)
		var vv := UIKit.label(str(ln[1]), 19, UIKit.TEXT)
		vv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(vv)
		body.add_child(r)
	_add_close()


func _on_continue() -> void:
	# Tenta o save mais recente; se estiver corrompido (ex.: travou ao gravar), tenta os outros.
	var tried: Array = []
	var first: String = Game.latest_save_path()
	for p in [first, Game.AUTOSAVE_PATH, Game.AUTOSAVE_PREV, Game.SAVE_PATH]:
		if p == "" or tried.has(p) or not FileAccess.file_exists(p):
			continue
		tried.append(p)
		if Game.load_game(p):
			continue_pressed.emit()
			return
	if true:
		_msg.text = "Não foi possível carregar o save."


# ---------------------------------------------------------------------------
# Câmera à deriva sobre as grandes capitais
# ---------------------------------------------------------------------------
func _start_drift() -> void:
	if camera == null:
		return
	for tag in ["GBR", "RUS", "QNG", "USA", "OTT", "BRZ", "FRA", "JAP"]:
		for c in Game.countries:
			if c.tag == tag and c.capital >= 0:
				var cp: Vector2 = Game.provinces[c.capital].center
				_stops.append(Rect2(cp - Vector2(330, 200), Vector2(660, 400)))
	if _stops.is_empty():
		return
	_stop_i = randi() % _stops.size()
	_drift_to(true)


func _drift_to(first: bool) -> void:
	if not active or camera == null or _stops.is_empty():
		return
	var r: Rect2 = _stops[_stop_i]
	var vs := camera.get_viewport_rect().size
	var z := clampf(minf(vs.x / (r.size.x * 1.1), vs.y / (r.size.y * 1.1)), camera.zoom_min, 3.0)
	# o centro do mapa visível fica à direita do menu: desloca o alvo para a esquerda
	var shift := Vector2(vs.x * 0.18 / z, 0.0)
	var target := r.get_center() - shift
	if first:
		camera.position = target + Vector2(120, 40)
		camera.zoom = Vector2.ONE * z
	_drift = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_drift.tween_property(camera, "position", target + Vector2(-120, -40), DRIFT_SECS)
	_drift.tween_property(camera, "zoom", Vector2.ONE * z * 1.12, DRIFT_SECS)
	_drift.chain().tween_interval(0.1)
	_drift.finished.connect(func():
		_stop_i = (_stop_i + 1) % _stops.size()
		_drift_to(true))


func close() -> void:
	active = false
	if _drift != null and _drift.is_valid():
		_drift.kill()
	if camera != null:
		create_tween().tween_property(camera, "zoom", camera.zoom * 1.18, 0.6).set_trans(Tween.TRANS_SINE)
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.5)
	tw.finished.connect(queue_free)
