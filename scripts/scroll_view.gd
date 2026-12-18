extends ScrollContainer
# Touch-friendly vertical scroll view.
# Children (cards, buttons, toggles) use MOUSE_FILTER_PASS so a drag that starts
# anywhere on the page bubbles up to this container and scrolls smoothly.
# `dragging` also lets tap handlers ignore the release of a scroll gesture.
const DRAG_DEADZONE := 14.0
var dragging := false
var _touch_index := -1
var _moved := 0.0
var _mouse_down := false
var _mouse_moved := 0.0

func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	mouse_filter = Control.MOUSE_FILTER_STOP
	follow_focus = false
	scroll_deadzone = int(DRAG_DEADZONE)
	clip_contents = true
	_style_scrollbar()

func _style_scrollbar() -> void:
	var bar := get_v_scroll_bar()
	bar.custom_minimum_size.x = 10
	bar.add_theme_stylebox_override("scroll", _bar_style(Color(1, 1, 1, 0.05), 5))
	bar.add_theme_stylebox_override("scroll_focus", _bar_style(Color(1, 1, 1, 0.07), 5))
	bar.add_theme_stylebox_override("grabber", _bar_style(Color(0.45, 0.9, 0.82, 0.55), 5))
	bar.add_theme_stylebox_override("grabber_highlight", _bar_style(Color(0.55, 0.95, 0.88, 0.8), 5))
	bar.add_theme_stylebox_override("grabber_pressed", _bar_style(Color(0.65, 1.0, 0.92, 0.95), 5))

func _bar_style(color: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.content_margin_left = 2
	s.content_margin_right = 2
	return s

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_index = event.index
			_moved = 0.0
			dragging = false
		elif event.index == _touch_index:
			# `dragging` stays set until the next press so the tap handler can
			# reject the click a Button emits when a scroll gesture ends on it.
			_touch_index = -1
	elif event is InputEventScreenDrag:
		if event.index == _touch_index:
			_moved += event.relative.length()
			if _moved > DRAG_DEADZONE:
				dragging = true
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
			if event.pressed:
				_mouse_down = true
				_mouse_moved = 0.0
				dragging = false
			else:
				_mouse_down = false
	elif event is InputEventMouseMotion:
		if _mouse_down and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_mouse_moved += event.relative.length()
			if _mouse_moved > DRAG_DEADZONE:
				dragging = true
				scroll_vertical = int(round(float(scroll_vertical) - event.relative.y))

func is_dragging() -> bool:
	return dragging
