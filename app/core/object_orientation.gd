extends RefCounted

## Native object orientation math. A BZN record stores the complete 3x3 basis,
## so an orientation edit must never silently rewrite another native property.
## Editing is supported only for the form that genuinely occurs in supported
## records: a right-handed unit rotation times positive axis scales. Sheared,
## mirrored or nearly singular bases are refused instead of being normalized.
## Decomposition keeps the exact bytes for a unit basis and preserves the three
## column lengths for the scaled form the same way the native readonly Scale
## readout reports them.

const MIN_SCALE := 1e-5
const ORTHO_EPSILON := 1e-4
const DET_EPSILON := 1e-6


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "error": message, "rotation": Basis.IDENTITY, "scales": Vector3.ONE, "basis": Basis.IDENTITY}


## Splits a basis into its orientation rotation and positive per-axis scales.
## `rotation` is orthonormal and right-handed; `scales` are the column lengths
## the native Scale readout already exposes.
static func decompose(basis: Basis) -> Dictionary:
	if not basis.is_finite():
		return _fail("The object basis is not finite and cannot be reoriented.")
	# Finite input components can still overflow the derived column lengths
	# (`1e20 * 1e20` overflows a single-precision length), so every derived
	# quantity is validated before it is treated as an orientation.
	var scales := Vector3(basis.x.length(), basis.y.length(), basis.z.length())
	if not scales.is_finite():
		return _fail("The object basis scale overflows the supported range and cannot be reoriented safely.")
	if scales.x < MIN_SCALE or scales.y < MIN_SCALE or scales.z < MIN_SCALE:
		return _fail("The object basis is nearly singular and cannot be reoriented safely.")
	var rotation := Basis(basis.x / scales.x, basis.y / scales.y, basis.z / scales.z)
	if not rotation.is_finite():
		return _fail("The object basis cannot be normalized to a finite rotation.")
	var dot_xy := absf(rotation.x.dot(rotation.y))
	var dot_xz := absf(rotation.x.dot(rotation.z))
	var dot_yz := absf(rotation.y.dot(rotation.z))
	if maxf(dot_xy, maxf(dot_xz, dot_yz)) > ORTHO_EPSILON:
		return _fail("The object basis is sheared and cannot be reoriented safely.")
	var determinant := rotation.determinant()
	if not is_finite(determinant) or absf(determinant) < DET_EPSILON:
		return _fail("The object basis is degenerate and cannot be reoriented safely.")
	if determinant < 0.0:
		return _fail("The object basis is mirrored and cannot be reoriented safely.")
	var normalized := rotation.orthonormalized()
	if not normalized.is_finite():
		return _fail("The object basis cannot be normalized to a finite rotation.")
	return {"ok": true, "error": "", "rotation": normalized, "scales": scales, "basis": basis}


## Empty when orientation editing is safe for this basis; otherwise the exact
## refusal shown to the user.
static func orientation_problem(basis: Basis) -> String:
	var parts := decompose(basis)
	return "" if bool(parts.get("ok", false)) else String(parts.get("error", "The object basis cannot be reoriented."))


## Euler angles of the editable orientation part. A scaled basis is decomposed
## first, so the readout and the current-angle comparison use exactly the
## rotation an orientation edit composes from. Raw matrix euler angles of a
## scaled basis are not an orientation and must never be shown as one.
static func editable_euler(basis: Basis) -> Vector3:
	var parts := decompose(basis)
	if bool(parts.get("ok", false)):
		return (parts["rotation"] as Basis).get_euler()
	return basis.get_euler()


## Per-axis column lengths for the readout. An unsupported basis still reports
## its actual columns; the orientation fields are disabled in that case.
static func editable_scale(basis: Basis) -> Vector3:
	var parts := decompose(basis)
	if bool(parts.get("ok", false)):
		return parts["scales"] as Vector3
	return basis.get_scale()


static func _scaled(rotation: Basis, scales: Vector3) -> Basis:
	return Basis(rotation.x * scales.x, rotation.y * scales.y, rotation.z * scales.z)


## Absolute pitch/yaw/roll (Godot's default YXZ order, matching the existing Yaw
## control) applied to the orientation part only; the scale columns survive.
static func compose_absolute(basis: Basis, pitch_deg: float, yaw_deg: float, roll_deg: float) -> Dictionary:
	if not is_finite(pitch_deg) or not is_finite(yaw_deg) or not is_finite(roll_deg):
		return _fail("Choose finite pitch, yaw and roll.")
	var parts := decompose(basis)
	if not bool(parts.get("ok", false)):
		return parts
	var target := Basis.from_euler(Vector3(deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), deg_to_rad(roll_deg)))
	if not target.is_finite():
		return _fail("The requested orientation is not finite.")
	var result := _scaled(target, parts["scales"])
	if not result.is_finite():
		return _fail("The requested orientation is not finite.")
	return {"ok": true, "error": "", "basis": result}


## Rotation about a local axis (X pitch, Y yaw, Z roll) applied to the
## orientation part; the scale columns survive. The axis is normalized.
static func compose_local(basis: Basis, axis: Vector3, radians: float) -> Dictionary:
	if not axis.is_finite() or not is_finite(radians):
		return _fail("Choose a finite local axis and a finite rotation.")
	var length_squared := axis.length_squared()
	if not is_finite(length_squared) or length_squared <= 1e-12:
		return _fail("Choose a finite local axis and a finite rotation.")
	var direction := axis.normalized()
	if not direction.is_finite() or absf(direction.length() - 1.0) > 0.01:
		return _fail("Choose a finite local axis and a finite rotation.")
	var parts := decompose(basis)
	if not bool(parts.get("ok", false)):
		return parts
	var target := (parts["rotation"] as Basis) * Basis(direction, radians)
	var result := _scaled(target, parts["scales"])
	if not result.is_finite():
		return _fail("The requested orientation is not finite.")
	return {"ok": true, "error": "", "basis": result}
