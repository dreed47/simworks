class_name PlaneSetup
extends Resource
## Numbers for one plane. The defaults are a small four-seat trainer close to a Cessna 172.
## Aerodynamic numbers are the usual textbook coefficients: forces and turning moments are
## worked out from them, the air speed and the plane's size.

@export_group("Mass")
## Kg, with pilot and some fuel.
@export var mass := 1000.0
## Resistance to pitching (nose up and down), yawing (nose left and right) and rolling, in kg m².
@export var inertia_pitch := 1825.0
@export var inertia_yaw := 2667.0
@export var inertia_roll := 1285.0

@export_group("Wing")
## Wing area in m², span tip to tip in m, and average chord (front to back) in m.
@export var wing_area := 16.2
@export var wing_span := 11.0
@export var wing_chord := 1.5
## How close the wing comes to the ideal for drag caused by lift. 1 is ideal.
@export var span_efficiency := 0.8
## Lift with the plane's nose along its path, and extra lift per radian of nose-up angle.
@export var lift_at_zero := 0.3
@export var lift_slope := 4.9
## Angle between the nose and the path where the wing stalls (stops lifting well), in degrees.
@export var stall_angle_deg := 15.0
## Drag of the whole plane with no lift.
@export var drag_base := 0.032

@export_group("Stability")
## Pitch: a nose-up moment at no angle, how strongly the plane points back along its path,
## and how much pitching is damped. Negative numbers steady it.
@export var pitch_zero := 0.017
@export var pitch_stability := -0.89
@export var pitch_damping := -12.4
## Roll from sideslip (makes the plane level its wings in a slip), roll damping, and roll
## from yawing.
@export var roll_from_slip := -0.089
@export var roll_damping := -0.47
@export var roll_from_yaw := 0.096
## Yaw: how strongly the nose turns into the airflow, and yaw damping.
@export var yaw_stability := 0.065
@export var yaw_damping := -0.099
## Sideways force from sideslip.
@export var side_from_slip := -0.31

@export_group("Controls")
## Turning moment per radian of control surface, and the most each surface moves, in degrees.
@export var elevator_power := 1.28
@export var elevator_max_deg := 25.0
@export var aileron_power := 0.178
@export var aileron_max_deg := 12.0
@export var rudder_power := 0.0657
@export var rudder_max_deg := 20.0

@export_group("Engine")
## Engine power at full throttle in W (160 hp), the propeller's share of it that becomes
## thrust, and the most thrust the propeller gives at a standstill, in N.
@export var engine_power := 119000.0
@export var propeller_efficiency := 0.6
@export var static_thrust := 2300.0
## How fast the engine follows the throttle lever, in full travels per second.
@export var throttle_rate := 1.0

@export_group("Landing gear")
## Spring stiffness in N/m and damping in N s/m for each wheel, and the strut's full length
## (top of the strut to the ground at full stretch) in m.
@export var gear_spring := 40000.0
@export var gear_damping := 4500.0
@export var gear_length := 0.6
## Rolling resistance and brake grip, as shares of the weight on the wheel. Brakes are on the
## main wheels only.
@export var rolling_resistance := 0.02
@export var brake_grip := 0.6
## Sideways grip of a tire, as a share of the weight on it.
@export var tire_grip := 0.8
## Most the nose wheel steers, in degrees.
@export var nose_steer_deg := 20.0
## Wheel strut tops relative to the plane's centre of mass, in m. -Z is forward.
@export var nose_wheel := Vector3(0.0, -0.7, -1.6)
@export var main_wheel_left := Vector3(-1.2, -0.7, 0.5)
@export var main_wheel_right := Vector3(1.2, -0.7, 0.5)


## Wing span squared over area: long thin wings have a high number and less drag from lift.
func aspect_ratio() -> float:
	return wing_span * wing_span / wing_area
