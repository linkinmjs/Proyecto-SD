class_name DroneManeuvers
## The freestyle maneuvers the game recognizes. How each one is told apart is in
## `ManeuverDetector`.

static var ROLL := Trick.new(&"roll", "MANEUVER_ROLL")
static var FRONT_FLIP := Trick.new(&"front_flip", "MANEUVER_FRONT_FLIP")
static var BACK_FLIP := Trick.new(&"back_flip", "MANEUVER_BACK_FLIP")
static var YAW_SPIN := Trick.new(&"yaw_spin", "MANEUVER_YAW_SPIN")
static var DIVE := Trick.new(&"dive", "MANEUVER_DIVE")
static var SPLIT_S := Trick.new(&"split_s", "MANEUVER_SPLIT_S")
static var IMMELMANN := Trick.new(&"immelmann", "MANEUVER_IMMELMANN")
static var ORBIT := Trick.new(&"orbit", "MANEUVER_ORBIT")
static var POWER_LOOP := Trick.new(&"power_loop", "MANEUVER_POWER_LOOP")
