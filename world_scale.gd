extends RefCounted

# Metres in the idle pose, including boots and hair / knitted cap. Measured
# from the floor in tools/render_walk.py. All characters use the same camera.
const MAXIM_M := 1.80
const IRYNA_M := 1.71
const KEEPER_M := 1.65
const CAMERA_ANGLE := deg_to_rad(39.0)
const WIDTH := 132.0
const VERTICAL := WIDTH * cos(CAMERA_ANGLE)
const DEPTH := WIDTH * sin(CAMERA_ANGLE)
# A seated, slightly stooped figure. Her boots lie forward of her hips.
const SEATED_KEEPER := (KEEPER_M - 0.43) * VERTICAL + 0.29 * DEPTH

# World pixels per painted pixel. Measure one vertical edge at a single
# depth (sill to lintel, or front foot to worktop), never across the top.
# The bunker is drawn directly at world resolution.
const COURT := 2.05 * VERTICAL / 154.0      # pharmacy side door
const SHOP := 2.08 * VERTICAL / 232.0       # stockroom door
const TRACKS := 2.08 * VERTICAL / 206.0     # dispatcher's door
const DISTRICT := 2.05 * VERTICAL / 170.0   # entrance eight
const FLAT := 2.04 * VERTICAL / 264.0       # apartment door
const CONVOY := 1.88 * VERTICAL / 208.0     # minibus entry
const MOTEL := 0.96 * VERTICAL / 170.0      # counter, y=455..625

# Chapter II. Dimensions use the visible front of each door, excluding the frame.
const LANDING := 2.04 * VERTICAL / 194.0
const SHELTER := 2.06 * VERTICAL / 339.0
const CELLAR := 2.02 * VERTICAL / 327.0
const GALLEY := 2.07 * VERTICAL / 401.0

const JETTY := 2.04 * VERTICAL / 238.0  # boathouse
const BANK := 2.12 * VERTICAL / 194.0   # open shelter

# Chapter III. Measured on one door or cabinet at the back wall of each room.
const GATE := 2.2 * VERTICAL / 240.0       # iron gate leaf
const HALL := 2.05 * VERTICAL / 220.0      # red-cross door
const SICKROOM := 1.9 * VERTICAL / 360.0   # glass cabinet
const WARD := 2.05 * VERTICAL / 235.0      # chalk-name doors
const YARD := 2.05 * VERTICAL / 227.0      # boiler-house door

# Chapter IV. Measured on one fixed object in each painting.
const RAILS := 0.6 * VERTICAL / 55.0       # handcar wheel
const VILLAGE := 0.9 * VERTICAL / 84.0     # well-house frame
const PLATFORM := 2.0 * VERTICAL / 193.0   # station door
const DUTY := 0.88 * VERTICAL / 172.0      # stove body

# Save files through site v17 stored world positions without a scale field.
# Indexed by Trip.Place. Never use these for new artwork.
const LEGACY := [1.0, 1.32, 1.04, 1.25, 1.12, 0.90, 1.16, 0.92]
