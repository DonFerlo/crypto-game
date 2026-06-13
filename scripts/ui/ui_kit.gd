class_name UiKit
## Shared code-built UI widgets in the Duelverse style (dark space-purple,
## cyan, Solana green). Used by the lobby and the settings menu.

const ACCENT := Color(0.6, 0.35, 1.0)
const CYAN := Color(0.2, 0.85, 1.0)
const SOLANA := Color(0.08, 0.94, 0.65)
const BG := Color(0.04, 0.05, 0.12, 0.85)
const MUTED := Color(0.65, 0.67, 0.85)

static func label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 5)
	return l

static func spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c

static func flat_style(bg: Color, border: Color, border_w := 1, radius := 8,
		skew := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.skew = Vector2(skew, 0)
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 8.0
	s.content_margin_bottom = 8.0
	return s

static func button(text: String, font_size := 16) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	var style := flat_style(BG, ACCENT)
	b.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.15, 0.1, 0.3, 0.95)
	hover.border_color = CYAN
	b.add_theme_stylebox_override("hover", hover)
	var pressed := style.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.2, 0.12, 0.4)
	pressed.border_color = SOLANA
	b.add_theme_stylebox_override("pressed", pressed)
	var disabled := style.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.05, 0.05, 0.1, 0.6)
	disabled.border_color = Color(0.25, 0.25, 0.4)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.46, 0.6))
	_wire_hover_sfx(b)
	return b

## Soft tick on hover for any button. Plays a one-shot through the button's
## tree on the SFX bus; skips when disabled. Click/confirm sounds stay with
## the specific action handlers.
static func _wire_hover_sfx(b: Button) -> void:
	b.mouse_entered.connect(func() -> void:
		if b.disabled or not b.is_inside_tree():
			return
		if not ResourceLoader.exists("res://audio/ui_hover.wav"):
			return
		var p := AudioStreamPlayer.new()
		p.stream = load("res://audio/ui_hover.wav")
		p.bus = &"SFX"
		b.get_tree().current_scene.add_child(p)
		p.play()
		p.finished.connect(p.queue_free))

## Big slanted call-to-action (the FIND DUEL button from the mockup).
static func cta_button(text: String) -> Button:
	const VIOLET := Color(0.62, 0.40, 1.0)
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.18, 0.9))
	b.add_theme_constant_override("outline_size", 4)
	var style := flat_style(VIOLET, VIOLET, 1, 10, -0.07)
	b.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.74, 0.56, 1.0)
	hover.border_color = Color(0.74, 0.56, 1.0)
	b.add_theme_stylebox_override("hover", hover)
	var pressed := style.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.46, 0.28, 0.82)
	b.add_theme_stylebox_override("pressed", pressed)
	var disabled := style.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.16, 0.18, 0.22)
	disabled.border_color = Color(0.3, 0.32, 0.38)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_color_override("font_disabled_color", Color(0.55, 0.58, 0.65))
	_wire_hover_sfx(b)
	return b

## Small bordered status chip (e.g. username) for the top bar.
static func chip(text: String, border: Color, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel",
		flat_style(Color(0.02, 0.015, 0.07, 0.7), border, 1, 8))
	var l := label(text, 14, color)
	p.add_child(l)
	return p

static func panel(border := ACCENT) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel",
		flat_style(Color(0.03, 0.02, 0.1, 0.85), border, 1, 12))
	return p

## Frosted "glass" panel from the Broadcast Hero mock: low-alpha dark bg,
## faint white border, larger radius, roomy margins.
static func glass_panel(radius := 14) -> PanelContainer:
	var p := PanelContainer.new()
	var s := flat_style(Color(0.03, 0.035, 0.085, 0.62), Color(1, 1, 1, 0.10),
		1, radius)
	s.content_margin_left = 16.0
	s.content_margin_right = 16.0
	s.content_margin_top = 14.0
	s.content_margin_bottom = 14.0
	p.add_theme_stylebox_override("panel", s)
	return p

## Pill-shaped chip (fully rounded) for the top bar account chips.
static func pill(text: String, border: Color, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel",
		flat_style(Color(0.02, 0.015, 0.07, 0.7), border, 1, 18))
	p.add_child(label(text, 14, color))
	return p

## The Solana brand mark (gradient three-bar logo). Loaded at runtime so the
## SVG import order can't break script compilation.
static func sol_mark() -> Texture2D:
	return load("res://assets/ui/solana_mark.svg") as Texture2D

## Small TextureRect of the Solana mark, sized square for inline use in chips
## and stake displays. Replaces the old ◎ glyph (rendered as tofu).
static func sol_icon(px := 16) -> TextureRect:
	var t := TextureRect.new()
	t.texture = sol_mark()
	t.custom_minimum_size = Vector2(px, px)
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return t

## Pill chip with a leading Solana mark + text, e.g. the balance chip.
## The label is exposed as the pill's grandchild (HBox child 1) for updates.
static func sol_pill(text: String, border: Color, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel",
		flat_style(Color(0.02, 0.015, 0.07, 0.7), border, 1, 18))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.add_child(sol_icon(16))
	h.add_child(label(text, 14, color))
	p.add_child(h)
	return p

## Slim underline tab: transparent body, muted text; the active tab gets
## white text and a 2px SOLANA bottom border. Hover underlines in CYAN.
static func tab_button(text: String, active := false) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 15)
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0, 0, 0, 0)
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 10.0
	s.content_margin_bottom = 8.0
	if active:
		s.border_color = SOLANA
		s.border_width_bottom = 2
	var hover := s.duplicate() as StyleBoxFlat
	hover.border_color = CYAN
	hover.border_width_bottom = 2
	for state in ["normal", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, s)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_color_override("font_color", Color.WHITE if active else MUTED)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.46, 0.6))
	return b

static func slider(value: float, min_v: float, max_v: float, step: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(260, 24)
	return s
