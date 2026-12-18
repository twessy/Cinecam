-- CineCam: cinematic camera moves for World of Warcraft (Retail).
-- Core: namespace, saved variables, CVar journal, easing curves.

local ADDON, ns = ...
ns.ADDON = ADDON
_G.CineCam = ns -- lets macros call e.g. /run CineCam.Director:PlayPreset("Orbit 360")

-- Capture the original zoom functions right away. Other camera addons (DynamicCam's
-- "reactive zoom", for one) replace these globals later on, which would bend our curves.
ns.CameraZoomIn = CameraZoomIn
ns.CameraZoomOut = CameraZoomOut

local GetCVar = (C_CVar and C_CVar.GetCVar) or GetCVar
local SetCVar = (C_CVar and C_CVar.SetCVar) or SetCVar

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------

local PREFIX = "|cff66ccffCineCam|r: "

function ns.Print(fmt, ...)
  local msg = select("#", ...) > 0 and fmt:format(...) or tostring(fmt)
  print(PREFIX .. msg)
end

function ns.Clamp(v, lo, hi)
  if v < lo then return lo elseif v > hi then return hi end
  return v
end

function ns.CopyTable(src)
  if type(src) ~= "table" then return src end
  local dst = {}
  for k, v in pairs(src) do dst[k] = ns.CopyTable(v) end
  return dst
end

-- Tiny callback registry so modules can react to state changes without
-- knowing about each other (UI listens, Director/Engine fire).
local listeners = {}
function ns.On(event, fn)
  listeners[event] = listeners[event] or {}
  table.insert(listeners[event], fn)
end
function ns.Fire(event, ...)
  local list = listeners[event]
  if not list then return end
  for i = 1, #list do list[i](...) end
end

---------------------------------------------------------------------------
-- CVars and the crash-safe journal
---------------------------------------------------------------------------

function ns.GetCVar(name) return GetCVar(name) end

function ns.GetCVarNumber(name, fallback)
  return tonumber(GetCVar(name)) or fallback
end

function ns.SetCVar(name, value)
  if GetCVar(name) == nil then return false end
  local ok = pcall(SetCVar, name, tostring(value))
  return ok
end

-- Nameplate CVars cannot be changed in combat.
local function combatLocked(name)
  return InCombatLockdown() and name:find("^nameplate") ~= nil
end

-- Override a CVar for the duration of a take. The user's original value is
-- written to the SavedVariables *before* we change anything, so a /reload,
-- disconnect or crash mid-take can never leave their settings changed:
-- leftovers are restored at the next login.
function ns.Override(name, value)
  local current = GetCVar(name)
  if current == nil or combatLocked(name) then return false end
  local journal = ns.db.journal
  if journal[name] == nil then journal[name] = current end
  if current ~= tostring(value) then ns.SetCVar(name, value) end
  return true
end

local regenFrame = CreateFrame("Frame")

function ns.RestoreCVars()
  local journal = ns.db.journal
  local deferred = false
  for name, value in pairs(journal) do
    if combatLocked(name) then
      deferred = true
    else
      ns.SetCVar(name, value)
      journal[name] = nil -- clearing existing keys during pairs() is allowed
    end
  end
  if deferred then
    regenFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  end
end

regenFrame:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_REGEN_ENABLED")
  ns.RestoreCVars()
end)

---------------------------------------------------------------------------
-- Easing curves (u in 0..1 -> 0..1)
---------------------------------------------------------------------------

local sin, cos, pi = math.sin, math.cos, math.pi

ns.Easing = {
  linear     = function(u) return u end,
  inOutSine  = function(u) return -(cos(pi * u) - 1) / 2 end,
  inOutCubic = function(u)
    if u < 0.5 then return 4 * u * u * u end
    local f = -2 * u + 2
    return 1 - f * f * f / 2
  end,
  smoother   = function(u) return u * u * u * (u * (u * 6 - 15) + 10) end,
  inSine     = function(u) return 1 - cos(u * pi / 2) end,
  outSine    = function(u) return sin(u * pi / 2) end,
}

ns.EASING_ORDER = { "inOutSine", "inOutCubic", "smoother", "linear", "inSine", "outSine" }

ns.EASING_LABEL = {
  linear     = "Linear (constant speed)",
  inOutSine  = "Ease in-out (soft)",
  inOutCubic = "Ease in-out (strong)",
  smoother   = "Smootherstep (film)",
  inSine     = "Ease in (speeds up)",
  outSine    = "Ease out (slows down)",
}

function ns.GetEasing(key)
  return ns.Easing[key] or ns.Easing.inOutSine
end

-- Slope of the curve at u, used to turn a position curve into a rotation speed.
function ns.EaseSlope(ease, u)
  local h = 1e-3
  local a, b = u - h, u + h
  if a < 0 then a = 0 end
  if b > 1 then b = 1 end
  return (ease(b) - ease(a)) / (b - a)
end

---------------------------------------------------------------------------
-- Saved variables
---------------------------------------------------------------------------

ns.DEFAULT_SETTINGS = {
  countdown       = 3,      -- seconds before the move starts
  holdEnd         = 1.5,    -- seconds to hold the last frame before the UI returns
  hideUI          = true,
  cleanWorld      = false,  -- hide names, nameplates and combat text
  steadyCam       = true,   -- no head bob or target focus while filming
  returnToStart   = true,
  loop            = false,
  useMarkedView   = false,
  letterbox       = "off",  -- "off" or a ratio key from ns.LETTERBOX
  pauseOtherCams  = true,   -- pause DynamicCam during a take
  manualSpeed     = 1.0,
  manualRamp      = 0.6,    -- seconds to reach full speed on manual keys
  invertYaw       = false,
  invertPitch     = false,
  yawScale        = 1.0,    -- calibration multipliers
  pitchScale      = 1.0,
}

ns.MARK_VIEW_SLOT   = 5 -- "Mark start" saves the camera here
ns.RETURN_VIEW_SLOT = 4 -- the camera position at roll time, for "Return to start"

local function fillDefaults(dst, defaults)
  for k, v in pairs(defaults) do
    if dst[k] == nil then dst[k] = v end
  end
end

local function initDB()
  CineCamDB = CineCamDB or {}
  local db = CineCamDB
  db.settings = db.settings or {}
  fillDefaults(db.settings, ns.DEFAULT_SETTINGS)
  db.journal = db.journal or {}
  db.sequence = db.sequence or {}
  if not db.presets then
    db.presets = ns.CopyTable(ns.BUILTIN_PRESETS)
  end
  if not db.current then
    db.current = ns.CopyTable(db.presets[1] or ns.BUILTIN_PRESETS[1])
  end
  ns.db = db
end

function ns.FindPreset(name)
  if not name then return nil end
  local lower = name:lower()
  for i, p in ipairs(ns.db.presets) do
    if p.name:lower() == lower then return p, i end
  end
end

function ns.ResetPresets()
  ns.db.presets = ns.CopyTable(ns.BUILTIN_PRESETS)
  ns.Fire("PRESETS_CHANGED")
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------

local loadCallbacks = {}
function ns.OnLoad(fn) table.insert(loadCallbacks, fn) end

local function suppressExperimentalPopup()
  -- Setting test_camera* CVars would otherwise ask the user to confirm
  -- "experimental features" every time. WoW 12.1 moved this event into
  -- Blizzard's internal event router; older builds keep it on UIParent.
  if GameEvent and GameEvent.UnregisterInternalEvent then
    pcall(GameEvent.UnregisterInternalEvent, "EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED")
  end
  pcall(UIParent.UnregisterEvent, UIParent, "EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED")
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON then
    self:UnregisterEvent("ADDON_LOADED")
    initDB()
    suppressExperimentalPopup()
    for _, fn in ipairs(loadCallbacks) do fn() end
  elseif event == "PLAYER_LOGIN" then
    self:UnregisterEvent("PLAYER_LOGIN")
    -- A take was interrupted by a reload or crash: put the user's settings back.
    if next(ns.db.journal) then
      ns.RestoreCVars()
      ns.Print("Restored camera and display settings from an interrupted take.")
    end
  end
end)
