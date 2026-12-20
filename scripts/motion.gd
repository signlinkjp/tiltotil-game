extends RefCounted
# Sensor-independent, deterministic filter. All input components share device axes.
const Axis=preload("res://scripts/motion_axis.gd")
const CALIBRATION_SECONDS = 0.75
const DROPOUT_SECONDS = 0.35
# v4 response tuning: the sharpest, most direct tilt feel.
# Full tilt at a shallow 16 deg (was 24), faster low-pass cutoff so the picture
# reacts within a couple of frames, minimal deadzone (0.45 deg vs 0.84 deg)
# and a snappy rise/fall output stage. Standard sensitivity = this sharp curve.
const TILT_LIMIT_DEG = 16.0
# v5 gravity maze only: user-confirmed Safari tuner values (TILT_LIMIT_DEG=30,
# sensitivity=1.5). The other nine games keep TILT_LIMIT_DEG=16 and the
# player's sensitivity setting, so the maze uses its own input profile.
const MAZE_TILT_LIMIT_DEG = 30.0
const MAZE_SENSITIVITY = 1.5
# v9 bird only: Bird Flight steers through banking and lift, so at the shared
# 16 deg full-scale range a comfortable partial tilt barely moved it (Build 17
# feedback: "gyro reaction feels weak"). A shallower 13 deg full-scale range
# reaches full steering at an easy phone tilt; the player's sensitivity setting
# still applies on top (sensitivity_override stays -1).
const BIRD_TILT_LIMIT_DEG = 13.0
const DEADZONE_ENTER = 0.028
const DEADZONE_EXIT = 0.012
const FILTER_RATE_STILL = 24.0
const FILTER_RATE_MOVING = 56.0
const GYRO_FULL_SCALE = 1.1
const OUTPUT_RISE_RATE = 46.0
const OUTPUT_FALL_RATE = 34.0
var calibrated := false
var healthy := false
var output := Vector2.ZERO
var filtered := Vector3.ZERO
var neutral := Vector3.ZERO
var right := Vector3.RIGHT
var down := Vector3.DOWN
# v6: Godot 4.8 already rotates gravity/accelerometer into screen coordinates on
# iOS and Android (x = screen right, y = screen up, z = out of the screen).
# Rotating the horizontal axis again for landscape input double-rotated it:
# in landscape the old screen_right=(0,-1,0) was parallel to the calibrated
# neutral, so the axes collapsed to forward/back + depth and a right arrow sent
# the player the wrong way (Log Balance). The tangent basis now always uses the
# screen's own right axis; orientation is only recorded for reference.
var screen_right := Vector3.RIGHT
var screen_orientation := DisplayServer.SCREEN_PORTRAIT
var stable_time := 0.0
var missing_time := 0.0
var calibration_sum := Vector3.ZERO
var samples := 0
var sensitivity := 1.0
var tilt_limit_deg := TILT_LIMIT_DEG
var sensitivity_override := -1.0
var maze_profile := false
var bird_profile := false
var invert_x := false
var invert_y := false
var accel_est := Vector3.ZERO
var source := "none"
var axis_mode:=0
var in_deadzone := true

func set_maze_profile(enabled: bool) -> void:
	maze_profile = enabled
	_apply_profile()

func set_bird_profile(enabled: bool) -> void:
	bird_profile = enabled
	_apply_profile()

func _apply_profile() -> void:
	if maze_profile:
		tilt_limit_deg = MAZE_TILT_LIMIT_DEG
		sensitivity_override = MAZE_SENSITIVITY
	elif bird_profile:
		tilt_limit_deg = BIRD_TILT_LIMIT_DEG
		sensitivity_override = -1.0
	else:
		tilt_limit_deg = TILT_LIMIT_DEG
		sensitivity_override = -1.0

func reset() -> void:
	calibrated = false
	healthy = false
	output = Vector2.ZERO
	filtered = Vector3.ZERO
	neutral = Vector3.ZERO
	stable_time = 0.0
	missing_time = 0.0
	calibration_sum = Vector3.ZERO
	samples = 0
	accel_est = Vector3.ZERO
	right = Vector3.RIGHT
	down = Vector3.DOWN
	source = "none"
	in_deadzone = true

# v6: the sensor packet is delivered in screen coordinates for every
# orientation, so the screen's right axis is always +X. The orientation value is
# kept for diagnostics/QA only and never rotates or flips the controls.
func set_screen_orientation(orientation: int) -> void:
	screen_orientation = orientation
	screen_right = Vector3.RIGHT

func usable(v: Vector3) -> bool:
	return v.is_finite() and v.length() > 0.15 and v.length() < 30.0

func feed(gravity: Vector3, accel: Vector3, gyro: Vector3, dt: float) -> Vector2:
	if not is_finite(dt) or dt <= 0.0:
		output = Vector2.ZERO
		return output
	dt = clampf(dt, 0.001, 0.1)
	var has_acc := usable(accel)
	var has_gravity := usable(gravity)
	var gyro_speed := gyro.length() if gyro.is_finite() else 0.0
	if not has_acc and not has_gravity:
		# Never apply the last tilt while a sensor packet is unavailable.
		missing_time += dt
		output = Vector2.ZERO
		accel_est = Vector3.ZERO
		source = "none"
		in_deadzone = true
		if not calibrated:
			stable_time = 0.0
			samples = 0
			calibration_sum = Vector3.ZERO
		if missing_time >= DROPOUT_SECONDS:
			healthy = false
			calibrated = false
			stable_time = 0.0
			samples = 0
			calibration_sum = Vector3.ZERO
			filtered = Vector3.ZERO
		return output
	missing_time = 0.0
	healthy = true
	source = "gravity" if has_gravity else "accelerometer"
	if has_acc:
		if accel_est == Vector3.ZERO:
			accel_est = accel
		else:
			accel_est = accel_est.lerp(accel, 1.0 - exp(-8.0 * dt))
	# Fused OS gravity is preferred; LPF accelerometer is fallback. Gyro speed
	# opens the filter cutoff during real rotations and tightens it at rest.
	var measured := (gravity if has_gravity else accel_est).normalized()
	if filtered == Vector3.ZERO:
		filtered = measured
	var angle_delta := filtered.angle_to(measured)
	var motion01 := clampf(gyro_speed / GYRO_FULL_SCALE, 0.0, 1.0)
	var rate := lerpf(FILTER_RATE_STILL, FILTER_RATE_MOVING, motion01)
	filtered = filtered.lerp(measured, 1.0 - exp(-rate * dt)).normalized()
	if not calibrated:
		if gyro_speed > 0.24 or angle_delta > 0.12:
			stable_time = 0.0
			calibration_sum = Vector3.ZERO
			samples = 0
		else:
			stable_time += dt
			calibration_sum += filtered * dt
			samples += 1
			if stable_time >= CALIBRATION_SECONDS:
				neutral = calibration_sum.normalized()
				right = screen_right - neutral * screen_right.dot(neutral)
				# Holding the display upright on its short edge can make the
				# screen's horizontal axis parallel to gravity.
				if right.length() < 0.15:
					right = Vector3.FORWARD - neutral * Vector3.FORWARD.dot(neutral)
				right = right.normalized()
				down = neutral.cross(right).normalized()
				calibrated = true
		return Vector2.ZERO
	# Recompute the tangent basis as the calibrated neutral settles slightly.
	right = screen_right - neutral * screen_right.dot(neutral)
	if right.length() < 0.15:
		right = Vector3.FORWARD - neutral * Vector3.FORWARD.dot(neutral)
	right = right.normalized()
	down = neutral.cross(right).normalized()
	var angles := Vector2(atan2(filtered.dot(right), maxf(0.08, filtered.dot(neutral))), atan2(filtered.dot(down),maxf(0.08,filtered.dot(neutral))))
	var limit := deg_to_rad(tilt_limit_deg)
	var raw_gain: float = sensitivity_override if sensitivity_override > 0.0 else sensitivity
	var gain := clampf(raw_gain,0.6,1.5) if is_finite(raw_gain) else 1.0
	var norm := angles / limit
	# Deadzone with hysteresis, measured in degrees before sensitivity gain so a
	# high sensitivity setting never amplifies hand tremor.
	var magnitude := norm.length()
	if magnitude > DEADZONE_ENTER:
		in_deadzone = false
	elif magnitude < DEADZONE_EXIT:
		in_deadzone = true
	var target := Vector2.ZERO if in_deadzone else (norm * gain).limit_length(1.0)
	target=Axis.transform(target,axis_mode)
	if invert_x: target.x *= -1.0
	if invert_y: target.y *= -1.0
	var respond := OUTPUT_RISE_RATE if target.length() > output.length() else OUTPUT_FALL_RATE
	output = output.lerp(target, 1.0 - exp(-respond * dt))
	if output.length() < 0.0005:
		output = Vector2.ZERO
	return output

func progress() -> float:
	return minf(1.0, stable_time / CALIBRATION_SECONDS)
