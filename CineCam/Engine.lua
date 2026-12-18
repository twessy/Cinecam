-- CineCam: the motion engine.
--
-- Every frame it works out how fast the camera should orbit, tilt, zoom and
-- slide, from the running shot plus any held manual keys, and hands that to
-- WoW's camera:
--   orbit / tilt  MoveView{Left,Right,Up,Down}Start(speed). speed multiplies the
--                 cameraYawMoveSpeed / cameraPitchMoveSpeed CVars (degrees per second)
--   zoom          CameraZoomIn/Out(yards), sent in small steps along the curve
--   slide         the test_cameraOverShoulder CVar (the ActionCam sideways offset)
-- WoW has no API to read the camera's angle, so orbit and tilt are dead-reckoned:
-- we keep a model of how far we have turned and steer the speed so the model
-- follows the easing curve exactly, frame time jitter included.

local _, ns = ...

local Engine = {}
ns.Engine = Engine

local abs, max = math.abs, math.max
local exp = math.exp

local SLIDE_CVAR = "test_cameraOverShoulder"
local SLIDE_LIMIT = 15
local TRACKING_GAIN = 2.0      -- per second: how quickly drift from the curve is corrected
local ZOOM_STEP = 0.01         -- yards: smaller zoom commands are batched up

-- Manual (keybind) speeds at "Manual speed" 1.0
local MANUAL_RATE = { yaw = 30, pitch = 18, zoom = 4, slide = 1.5 }
local AXES = { "yaw", "pitch", "zoom", "slide" }

local driver = CreateFrame("Frame")
driver:Hide()

local shot -- the running shot, see Engine:RunShot
local manual = {
  keys = {},
  target = { yaw = 0, pitch = 0, zoom = 0, slide = 0 },
  vel = { yaw = 0, pitch = 0, zoom = 0, slide = 0 },
}

local yawCVarSpeed, pitchCVarSpeed = 180, 90
local yawState = { dir = 0, speed = 0 }
local pitchState = { dir = 0, speed = 0 }
local zoomPending = 0
local slideValue -- last value we wrote to the slide CVar (nil = read it fresh)

-- Where we last sent the zoom. GetCameraZoom() reports where the camera *is*,
-- which lags behind for a moment after a zoom command; a shot that starts right
-- after one must start from where the camera is *going*.
local zoomGoal, zoomGoalTime

local function setZoomGoal(value)
  zoomGoal, zoomGoalTime = value, GetTime()
end

local function currentZoom()
  if zoomGoal and GetTime() - zoomGoalTime < 5 then return zoomGoal end
  return GetCameraZoom()
end

---------------------------------------------------------------------------
-- Low-level camera output
---------------------------------------------------------------------------

local function refreshCVarSpeeds()
  yawCVarSpeed = max(1, ns.GetCVarNumber("cameraYawMoveSpeed", 180))
  pitchCVarSpeed = max(1, ns.GetCVarNumber("cameraPitchMoveSpeed", 90))
end

-- Drive one rotation axis with a signed speed multiplier.
local function drive(state, speed, posStart, posStop, negStart, negStop)
  local dir = (speed > 1e-5 and 1) or (speed < -1e-5 and -1) or 0
  if dir ~= state.dir then
    if state.dir == 1 then _G[posStop]() elseif state.dir == -1 then _G[negStop]() end
    state.dir, state.speed = dir, 0
  end
  if dir == 0 then return end
  local s = abs(speed)
  if abs(s - state.speed) > s * 0.002 + 1e-6 then
    if dir == 1 then _G[posStart](s) else _G[negStart](s) end
    state.speed = s
  end
end

local function setYawRate(degPerSec)
  local st = ns.db.settings
  if st.invertYaw then degPerSec = -degPerSec end
  drive(yawState, degPerSec / yawCVarSpeed * st.yawScale,
    "MoveViewRightStart", "MoveViewRightStop", "MoveViewLeftStart", "MoveViewLeftStop")
end

local function setPitchRate(degPerSec)
  local st = ns.db.settings
  if st.invertPitch then degPerSec = -degPerSec end
  drive(pitchState, degPerSec / pitchCVarSpeed * st.pitchScale,
    "MoveViewUpStart", "MoveViewUpStop", "MoveViewDownStart", "MoveViewDownStop")
end

local function sendZoom(yards)
  if yards > 0 then ns.CameraZoomOut(yards) else ns.CameraZoomIn(-yards) end
end

local function addZoom(delta)
  zoomPending = zoomPending + delta
  if abs(zoomPending) >= ZOOM_STEP then
    sendZoom(zoomPending)
    zoomPending = 0
  end
end

local function flushZoom()
  if abs(zoomPending) > 1e-4 then sendZoom(zoomPending) end
  zoomPending = 0
end

function Engine:GetSlide()
  return ns.GetCVarNumber(SLIDE_CVAR, 0)
end

local function writeSlide(value)
  slideValue = ns.Clamp(value, -SLIDE_LIMIT, SLIDE_LIMIT)
  ns.SetCVar(SLIDE_CVAR, string.format("%.4f", slideValue))
end

local function addSlide(delta)
  if abs(delta) < 1e-6 then return end
  writeSlide((slideValue or Engine:GetSlide()) + delta)
end

function Engine:GetMaxZoom()
  return 15 * ns.GetCVarNumber("cameraDistanceMaxZoomFactor", 2.6)
end

-- The motion sickness options "Keep Character Centered" and "Reduce Camera
-- Motion" pin the camera behind the character, which blocks sideways slides.
-- Lift them while sliding (journaled, so they come back after the take).
function Engine:UnlockSlide()
  ns.Override("CameraKeepCharacterCentered", 0)
  ns.Override("CameraReduceUnexpectedMovement", 0)
end

---------------------------------------------------------------------------
-- Shots
---------------------------------------------------------------------------

-- Put the camera at the shot's absolute start values (zoom, slide).
-- Called during the countdown so the move starts from a clean frame.
function Engine:PrepareShot(def)
  if def.zoomFrom then
    local target = ns.Clamp(def.zoomFrom, 0, self:GetMaxZoom())
    flushZoom()
    sendZoom(target - currentZoom())
    setZoomGoal(target)
  end
  if def.slideFrom then
    self:UnlockSlide()
    writeSlide(def.slideFrom)
  end
end

-- Does preparing this shot move the camera (so the director must wait)?
function Engine:NeedsPreparation(def)
  if def.zoomFrom and abs(ns.Clamp(def.zoomFrom, 0, self:GetMaxZoom()) - currentZoom()) > 0.05 then
    return true
  end
  if def.slideFrom and abs(def.slideFrom - self:GetSlide()) > 0.01 then
    return true
  end
  return false
end

function Engine:RunShot(def, onDone)
  refreshCVarSpeeds()
  flushZoom()
  local s = {
    def = def,
    t = 0,
    duration = max(0.1, tonumber(def.duration) or 10),
    ease = ns.GetEasing(def.easing),
    onDone = onDone,
    yaw = tonumber(def.yaw) or 0,
    pitch = tonumber(def.pitch) or 0,
    yawDone = 0, pitchDone = 0,   -- dead-reckoned degrees turned so far
    yawRate = 0, pitchRate = 0,   -- degrees/second currently commanded
    zoomDelta = 0, slideDelta = 0,
  }
  if def.zoomTo then
    s.zoomStart = currentZoom()
    s.zoomEnd = ns.Clamp(def.zoomTo, 0, self:GetMaxZoom())
    s.zoomLast = s.zoomStart
    zoomGoal = nil -- moving now; set again when the shot ends
  end
  if def.slideTo then
    self:UnlockSlide()
    slideValue = self:GetSlide()
    s.slideStart = slideValue
    s.slideEnd = ns.Clamp(def.slideTo, -SLIDE_LIMIT, SLIDE_LIMIT)
    s.slideLast = slideValue
  end
  shot = s
  driver:Show()
end

function Engine:StopShot()
  if not shot then return end
  shot = nil
  zoomGoal = nil
  setYawRate(0)
  setPitchRate(0)
  flushZoom()
end

function Engine:IsRunning() return shot ~= nil end

function Engine:GetProgress()
  if not shot then return nil end
  return shot.t, shot.duration, shot.def
end

-- Advance the running shot by one frame. Returns true when it has finished.
local function stepShot(s, elapsed)
  -- What the camera turned during the frame that just passed, at the speed we set.
  s.yawDone = s.yawDone + s.yawRate * elapsed
  s.pitchDone = s.pitchDone + s.pitchRate * elapsed
  s.t = s.t + elapsed

  local u = s.t / s.duration
  local finished = u >= 1
  if finished then u = 1 end
  local e = s.ease(u)

  if finished then
    s.yawRate, s.pitchRate = 0, 0
  else
    -- Feed-forward from the curve's slope, plus a gentle pull back onto the curve.
    local slope = ns.EaseSlope(s.ease, u) / s.duration
    s.yawRate = s.yaw * slope + (s.yaw * e - s.yawDone) * TRACKING_GAIN
    s.pitchRate = s.pitch * slope + (s.pitch * e - s.pitchDone) * TRACKING_GAIN
  end

  s.zoomDelta, s.slideDelta = 0, 0
  if s.zoomEnd then
    local target = s.zoomStart + (s.zoomEnd - s.zoomStart) * e
    s.zoomDelta = target - s.zoomLast
    s.zoomLast = target
  end
  if s.slideEnd then
    local target = s.slideStart + (s.slideEnd - s.slideStart) * e
    s.slideDelta = target - s.slideLast
    s.slideLast = target
  end
  return finished
end

---------------------------------------------------------------------------
-- Manual control (hold-to-move keybinds with smooth acceleration)
---------------------------------------------------------------------------

function Engine:SetManual(axis, dir, pressed)
  if not manual.target[axis] then return end
  manual.keys[axis .. dir] = pressed or nil
  manual.target[axis] = (manual.keys[axis .. "1"] and 1 or 0) - (manual.keys[axis .. "-1"] and 1 or 0)
  if pressed then
    refreshCVarSpeeds()
    if axis == "slide" then self:UnlockSlide() end
    driver:Show()
  end
end

-- Ease manual velocities towards their targets. Returns true while anything moves.
local function stepManual(elapsed)
  local active = false
  local ramp = max(0.05, ns.db.settings.manualRamp or 0.6)
  local k = 1 - exp(-elapsed * 3 / ramp) -- ~95% of full speed after `ramp` seconds
  for _, axis in ipairs(AXES) do
    local target = manual.target[axis]
    local v = manual.vel[axis] + (target - manual.vel[axis]) * k
    if target == 0 and abs(v) < 0.005 then v = 0 end
    manual.vel[axis] = v
    if v ~= 0 or target ~= 0 then active = true end
  end
  return active
end

function Engine:ReleaseManual()
  for _, axis in ipairs(AXES) do
    manual.target[axis] = 0
    manual.vel[axis] = 0
  end
  wipe(manual.keys)
end

---------------------------------------------------------------------------
-- Frame driver
---------------------------------------------------------------------------

local function sleep()
  setYawRate(0)
  setPitchRate(0)
  flushZoom()
  slideValue = nil -- other addons may change the offset while we sleep
  driver:Hide()
end

driver:SetScript("OnUpdate", function(_, elapsed)
  local yawRate, pitchRate, zoomDelta, slideDelta = 0, 0, 0, 0

  local finished = false
  local current = shot
  if current then
    finished = stepShot(current, elapsed)
    yawRate, pitchRate = current.yawRate, current.pitchRate
    zoomDelta, slideDelta = current.zoomDelta, current.slideDelta
  end

  local manualActive = stepManual(elapsed)
  if manualActive then
    local k = ns.db.settings.manualSpeed or 1
    local v = manual.vel
    yawRate = yawRate + v.yaw * MANUAL_RATE.yaw * k
    pitchRate = pitchRate + v.pitch * MANUAL_RATE.pitch * k
    zoomDelta = zoomDelta + v.zoom * MANUAL_RATE.zoom * k * elapsed
    slideDelta = slideDelta + v.slide * MANUAL_RATE.slide * k * elapsed
  end

  setYawRate(yawRate)
  setPitchRate(pitchRate)
  addZoom(zoomDelta)
  addSlide(slideDelta)

  if manualActive and manual.vel.zoom ~= 0 then zoomGoal = nil end

  if finished and shot == current then
    shot = nil
    flushZoom()
    if current.zoomEnd then setZoomGoal(current.zoomEnd) end
    if current.onDone then current.onDone() end -- may start the next shot
  end

  if not shot and not manualActive then sleep() end
end)

-- Stop everything right now (the panic button).
function Engine:StopAll()
  shot = nil
  zoomGoal = nil
  self:ReleaseManual()
  sleep()
end
