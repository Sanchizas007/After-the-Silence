extends RefCounted

# Pixel offsets register the painted poses on a common character anchor.
const WALKS := [
	[ # north
		[Vector2(-3.73, 1.95), Vector2(-3.73, 1.95), Vector2(-3.16, 1.95), Vector2(-3.73, 2.18), Vector2(-0.75, 2.18), Vector2(-0.06, 1.95), Vector2(-0.63, 1.72), Vector2(-0.98, 1.95)],
		[Vector2(-3.50, 2.96), Vector2(-2.70, 2.50), Vector2(-1.89, 2.73), Vector2(-3.50, 2.27), Vector2(-1.32, 2.73), Vector2(-1.32, 2.73), Vector2(-1.67, 2.27), Vector2(-2.01, 2.73)],
	],
	[ # northeast
		[Vector2(-1.85, -1.26), Vector2(-1.50, -1.26), Vector2(-2.53, -1.26), Vector2(-1.50, -1.26), Vector2(-0.81, -1.26), Vector2(-2.65, -1.26), Vector2(0.11, -1.26), Vector2(-0.93, -1.26)],
		[Vector2(-1.27, -1.63), Vector2(-1.85, -1.63), Vector2(-1.85, -1.63), Vector2(-0.47, -1.63), Vector2(-0.35, -1.63), Vector2(-2.08, -1.63), Vector2(-0.01, -1.63), Vector2(0.22, -1.63)],
	],
	[ # southeast
		[Vector2(2.63, 1.72), Vector2(4.47, 1.49), Vector2(5.16, 1.03), Vector2(7.69, 0.80), Vector2(3.67, 1.72), Vector2(4.36, 1.03), Vector2(5.50, 0.34), Vector2(5.96, 0.80)],
		[Vector2(4.01, 1.81), Vector2(4.59, 1.58), Vector2(5.85, 1.35), Vector2(7.46, 1.58), Vector2(4.01, 2.50), Vector2(4.47, 1.58), Vector2(5.16, 0.43), Vector2(6.54, 0.66)],
	],
	[ # south
		[Vector2(-2.01, 1.03), Vector2(-0.75, 0.57), Vector2(-1.78, 0.34), Vector2(-1.89, 0.57), Vector2(-0.06, 0.57), Vector2(-1.09, 0.11), Vector2(0.29, 0.11), Vector2(0.75, 0.11)],
		[Vector2(-1.55, 1.58), Vector2(-1.21, 0.66), Vector2(-1.55, 0.66), Vector2(-1.89, 0.66), Vector2(-0.17, 0.66), Vector2(-0.86, 0.43), Vector2(-0.98, 0.43), Vector2(-0.29, 0.20)],
	],
	[ # southwest
		[Vector2(-10.00, -3.33), Vector2(-9.87, -3.79), Vector2(-9.41, -3.79), Vector2(-8.15, -3.33), Vector2(-10.00, -3.33), Vector2(-9.75, -3.79), Vector2(-9.29, -4.25), Vector2(-8.72, -3.10)],
		[Vector2(-9.75, -1.86), Vector2(-9.75, -2.55), Vector2(-9.87, -2.55), Vector2(-9.29, -2.09), Vector2(-9.52, -2.78), Vector2(-9.64, -2.78), Vector2(-9.98, -2.78), Vector2(-10.00, -2.32)],
	],
	[ # northwest
		[Vector2(-7.57, -0.35), Vector2(-7.23, -0.80), Vector2(-5.16, -0.80), Vector2(-6.54, -0.57), Vector2(-8.15, -0.57), Vector2(-9.06, -1.49), Vector2(-8.60, -1.72), Vector2(-10.00, -1.03)],
		[Vector2(-7.11, -0.49), Vector2(-6.88, -0.49), Vector2(-5.39, -0.49), Vector2(-6.31, -0.49), Vector2(-7.92, -0.49), Vector2(-9.52, -0.94), Vector2(-8.60, -1.17), Vector2(-10.00, -1.17)],
	],
]

const IDLES := [
	[Vector2(-5.17, 1.03), Vector2(10.00, 0.34), Vector2(10.00, 1.72), Vector2(-4.25, 1.49), Vector2(-5.20, 0.11), Vector2(-6.80, 1.72)],
	[Vector2(-5.51, 2.73), Vector2(10.00, 2.73), Vector2(10.00, 1.81), Vector2(-4.59, 2.50), Vector2(-7.15, 2.73), Vector2(-6.46, 2.50)],
]
