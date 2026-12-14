class_name PlayerInputFrame
extends RefCounted
## Pure per-tick player input intent sampled on the client and fed into PlayerController.
## Keeping input decoupled from movement simulation lets the same controller run locally
## in Slice 0.1 and on an authoritative --headless server once networking is added.

var move_axis: float = 0.0
var climb_up_held: bool = false
var drop_held: bool = false
var drop_just_pressed: bool = false
var jump_held: bool = false
var jump_just_pressed: bool = false
var jump_just_released: bool = false
var crouch_held: bool = false
var dodge_just_pressed: bool = false


static func sample_local() -> PlayerInputFrame:
	var frame: PlayerInputFrame = PlayerInputFrame.new()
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
