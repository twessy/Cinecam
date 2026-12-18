-- CineCam: built-in shot presets.
--
-- A shot moves several "tracks" at once over one duration, all following the
-- same easing curve:
--   yaw        degrees to orbit around the character (+ = right, - = left)
--   pitch      degrees to tilt (+ = view tilts up, camera sinks / - = camera rises)
--   zoomFrom   camera distance in yards at the start (nil = keep current)
--   zoomTo     camera distance at the end (nil = no zoom move)
--   slideFrom  sideways camera offset at the start (nil = keep current)
--   slideTo    sideways offset at the end (nil = no slide); - = left, + = right
-- Orbit and tilt are relative to wherever the camera is when the take rolls.

local _, ns = ...

ns.BUILTIN_PRESETS = {
  {
    name = "Orbit 360", duration = 24, easing = "inOutSine",
    yaw = 360, pitch = 0,
    note = "A full circle around your character that starts and ends softly.",
  },
  {
    name = "Turntable (loop)", duration = 40, easing = "linear",
    yaw = 360, pitch = 0,
    note = "Constant-speed circle. Turn on Loop for an endless, seamless spin.",
  },
  {
    name = "Half orbit reveal", duration = 12, easing = "inOutSine",
    yaw = 180, pitch = 0, zoomFrom = 10, zoomTo = 7,
    note = "Swing from one side to the other while pushing in slightly.",
  },
  {
    name = "Slide left to right", duration = 10, easing = "inOutSine",
    yaw = 0, pitch = 0, slideFrom = -4, slideTo = 4,
    note = "The camera travels sideways on a straight line, like a rail dolly.",
  },
  {
    name = "Slide right to left", duration = 10, easing = "inOutSine",
    yaw = 0, pitch = 0, slideFrom = 4, slideTo = -4,
    note = "Sideways rail move, the other way.",
  },
  {
    name = "Arc slide", duration = 12, easing = "inOutSine",
    yaw = 40, pitch = 0, slideFrom = -3, slideTo = 3,
    note = "Slide plus a gentle orbit for a parallax feel.",
  },
  {
    name = "Push in", duration = 8, easing = "inOutSine",
    yaw = 0, pitch = 0, zoomFrom = 18, zoomTo = 5,
    note = "Dolly in towards the character to build tension.",
  },
  {
    name = "Pull-back reveal", duration = 14, easing = "inOutCubic",
    yaw = 0, pitch = -12, zoomFrom = 3, zoomTo = 32,
    note = "Start tight, then pull back and rise to reveal the surroundings.",
  },
  {
    name = "Crane up", duration = 10, easing = "inOutSine",
    yaw = 0, pitch = -35, zoomFrom = 10, zoomTo = 14,
    note = "The camera rises up and ends looking down on the character.",
  },
  {
    name = "Crane down", duration = 10, easing = "inOutSine",
    yaw = 0, pitch = 35, zoomFrom = 14, zoomTo = 10,
    note = "The camera comes down from high above to a lower angle.",
  },
  {
    name = "Hero low angle", duration = 9, easing = "inOutSine",
    yaw = 40, pitch = 25, zoomFrom = 9, zoomTo = 6,
    note = "Sink low while circling in: makes the character look powerful.",
  },
  {
    name = "Spiral out", duration = 20, easing = "inOutSine",
    yaw = 300, pitch = -15, zoomFrom = 5, zoomTo = 26,
    note = "Circle while climbing and pulling away. Great opener or closer.",
  },
  {
    name = "Spiral in", duration = 18, easing = "inOutSine",
    yaw = -270, pitch = 15, zoomFrom = 26, zoomTo = 6,
    note = "Circle in from far away and end close to the character.",
  },
  {
    name = "Sky tilt", duration = 8, easing = "inOutSine",
    yaw = 0, pitch = 40,
    note = "Tilt the view up to the sky. Reverse it for a tilt-down opener.",
  },
  {
    name = "Slow drift (B-roll)", duration = 15, easing = "linear",
    yaw = 15, pitch = 0, slideFrom = 0, slideTo = 0.8,
    note = "Barely-there movement that keeps static scenes alive.",
  },
  {
    name = "Hold", duration = 4, easing = "linear",
    yaw = 0, pitch = 0,
    note = "No movement. Use it as a pause inside a sequence.",
  },
}
