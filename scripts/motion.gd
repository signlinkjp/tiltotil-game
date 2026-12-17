extends RefCounted
# Sensor-independent, deterministic filter. All input components must share device axes.
const Axis=preload("res://scripts/motion_axis.gd")
const CALIBRATION_SECONDS = 0.75
const DROPOUT_SECONDS = 0.35
var calibrated := false
var healthy := false
var output := Vector2.ZERO
var filtered := Vector3.ZERO
var neutral := Vector3.ZERO
var right := Vector3.RIGHT
var down := Vector3.DOWN
var stable_time := 0.0
var missing_time := 0.0
var calibration_sum := Vector3.ZERO
var samples := 0
var sensitivity := 1.0
var invert_x := false
var invert_y := false
var accel_est := Vector3.ZERO
var source := "none"
var axis_mode:=0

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
			accel_est = accel_est.lerp(accel, 1.0 - exp(-5.0 * dt))
	# Fused OS gravity is preferred; LPF accelerometer is fallback. Gyro modulates
	# cutoff (responsive in rotations, stable when stationary) and calibration gating.
	var measured := (gravity if has_gravity else accel_est).normalized()
	if filtered == Vector3.ZERO:
		filtered = measured
	var angle_delta := filtered.angle_to(measured)
	var rate := lerpf(7.0, 19.0, clampf(gyro_speed / 1.8, 0.0, 1.0))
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
				right = Vector3.RIGHT - neutral * Vector3.RIGHT.dot(neutral)
				# Holding the display on its side can make its x axis parallel to gravity.
				if right.length() < 0.15:
					right = Vector3.FORWARD - neutral * Vector3.FORWARD.dot(neutral)
				right = right.normalized()
				down = neutral.cross(right).normalized()
				calibrated = true
		return Vector2.ZERO
	var angles := Vector2(atan2(filtered.dot(right), maxf(0.08, filtered.dot(neutral))), atan2(filtered.dot(down),maxf(0.08, filtered.dot(neutral))))
	var limit := deg_to_rad(28.0)
	var target := (angles / limit * (clampf(sensitivity,0.6,1.5) if is_finite(sensitivity) else 1.0)).limit_length(1.0)
	if target.length() < 0.045:
		target = Vector2.ZERO
	target=Axis.transform(target,axis_mode)
	if invert_x: target.x *= -1.0
	if invert_y: target.y *= -1.0
	output = output.lerp(target, 1.0 - exp(-15.0 * dt))
	return output

func progress() -> float:
	return minf(1.0, stable_time / CALIBRATION_SECONDS)
