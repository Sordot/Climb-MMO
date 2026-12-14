class_name PlayerInputFrame
extends RefCounted
## Pure per-tick player input intent sampled on the client and fed into PlayerController.
## Includes sequence numbering and compact bitmask serialization for ENet transport.

const FLAG_CLIMB_UP: int = 1 << 0
const FLAG_DROP_HELD: int = 1 << 1
const FLAG_DROP_JUST_PRESSED: int = 1 << 2
const FLAG_JUMP_HELD: int = 1 << 3
const FLAG_JUMP_JUST_PRESSED: int = 1 << 4
const FLAG_JUMP_JUST_RELEASED: int = 1 << 5
const FLAG_CROUCH_HELD: int = 1 << 6
const FLAG_DODGE_JUST_PRESSED: int = 1 << 7

var seq: int = 0
var move_axis: float = 0.0
var climb_up_held: bool = false
var drop_held: bool = false
var drop_just_pressed: bool = false
var jump_held: bool = false
var jump_just_pressed: bool = false
var jump_just_released: bool = false
var crouch_held: bool = false
var dodge_just_pressed: bool = false


static func sample_local(sequence_number: int = 0) -> PlayerInputFrame:
	var frame: PlayerInputFrame = PlayerInputFrame.new()
	frame.seq = sequence_number
	frame.move_axis = Input.get_axis(&"move_left", &"move_right")
	frame.climb_up_held = Input.is_action_pressed(&"climb_up")
	frame.drop_held = Input.is_action_pressed(&"drop_through")
	frame.drop_just_pressed = Input.is_action_just_pressed(&"drop_through")
	frame.jump_held = Input.is_action_pressed(&"jump")
	frame.jump_just_pressed = Input.is_action_just_pressed(&"jump")
	frame.jump_just_released = Input.is_action_just_released(&"jump")
	frame.crouch_held = Input.is_action_pressed(&"crouch")
	frame.dodge_just_pressed = Input.is_action_just_pressed(&"dodge_roll")
	return frame


func to_packet() -> Array:
	var flags: int = 0
	if climb_up_held:
		flags |= FLAG_CLIMB_UP
	if drop_held:
		flags |= FLAG_DROP_HELD
	if drop_just_pressed:
		flags |= FLAG_DROP_JUST_PRESSED
	if jump_held:
		flags |= FLAG_JUMP_HELD
	if jump_just_pressed:
		flags |= FLAG_JUMP_JUST_PRESSED
	if jump_just_released:
		flags |= FLAG_JUMP_JUST_RELEASED
	if crouch_held:
		flags |= FLAG_CROUCH_HELD
	if dodge_just_pressed:
		flags |= FLAG_DODGE_JUST_PRESSED

	var quantized_move: int = clampi(int(roundf(move_axis * 100.0)), -100, 100)
	return [seq, quantized_move, flags]


static func from_packet(data: Array) -> PlayerInputFrame:
	var frame: PlayerInputFrame = PlayerInputFrame.new()
	if data.size() < 3:
		return frame
	frame.seq = int(data[0])
	frame.move_axis = clampf(float(int(data[1])) / 100.0, -1.0, 1.0)
	var flags: int = int(data[2])
	frame.climb_up_held = (flags & FLAG_CLIMB_UP) != 0
	frame.drop_held = (flags & FLAG_DROP_HELD) != 0
	frame.drop_just_pressed = (flags & FLAG_DROP_JUST_PRESSED) != 0
	frame.jump_held = (flags & FLAG_JUMP_HELD) != 0
	frame.jump_just_pressed = (flags & FLAG_JUMP_JUST_PRESSED) != 0
	frame.jump_just_released = (flags & FLAG_JUMP_JUST_RELEASED) != 0
	frame.crouch_held = (flags & FLAG_CROUCH_HELD) != 0
	frame.dodge_just_pressed = (flags & FLAG_DODGE_JUST_PRESSED) != 0
	return frame


## Produces a copy preserving held directional/stance inputs while clearing one-tick edges.
func duplicate_held_only() -> PlayerInputFrame:
	var copy: PlayerInputFrame = PlayerInputFrame.new()
	copy.seq = seq
	copy.move_axis = move_axis
	copy.climb_up_held = climb_up_held
	copy.drop_held = drop_held
	copy.jump_held = jump_held
	copy.crouch_held = crouch_held
	return copy
