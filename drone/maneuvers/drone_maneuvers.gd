class_name DroneManeuvers
## The freestyle maneuvers the game recognizes. How each one is told apart is in
## `ManeuverDetector`.

static var ROLL := Trick.new(&"roll", "MANEUVER_ROLL", 100)
static var FRONT_FLIP := Trick.new(&"front_flip", "MANEUVER_FRONT_FLIP", 100)
static var BACK_FLIP := Trick.new(&"back_flip", "MANEUVER_BACK_FLIP", 100)
static var YAW_SPIN := Trick.new(&"yaw_spin", "MANEUVER_YAW_SPIN", 100)
static var DIVE := Trick.new(&"dive", "MANEUVER_DIVE", 200)
static var SPLIT_S := Trick.new(&"split_s", "MANEUVER_SPLIT_S", 300)
static var IMMELMANN := Trick.new(&"immelmann", "MANEUVER_IMMELMANN", 300)
static var ORBIT := Trick.new(&"orbit", "MANEUVER_ORBIT", 400)
static var POWER_LOOP := Trick.new(&"power_loop", "MANEUVER_POWER_LOOP", 500)
