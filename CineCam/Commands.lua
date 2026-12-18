-- CineCam: slash commands, keybindings and the addon compartment entry.

local _, ns = ...

---------------------------------------------------------------------------
-- Keybindings (Options > Keybindings > CineCam)
---------------------------------------------------------------------------

BINDING_NAME_CINECAM_TOGGLE      = "Open / close the panel"
BINDING_NAME_CINECAM_PLAY        = "Play the current shot"
BINDING_NAME_CINECAM_SEQUENCE    = "Play the sequence"
BINDING_NAME_CINECAM_STOP        = "Stop (take, manual moves, clean screen)"
BINDING_NAME_CINECAM_MARK        = "Mark start position"
BINDING_NAME_CINECAM_UI          = "Clean screen on / off (for manual filming)"
BINDING_NAME_CINECAM_ORBIT_LEFT  = "Hold: orbit left"
BINDING_NAME_CINECAM_ORBIT_RIGHT = "Hold: orbit right"
BINDING_NAME_CINECAM_RISE        = "Hold: camera rises (look down)"
BINDING_NAME_CINECAM_SINK        = "Hold: camera sinks (look up)"
BINDING_NAME_CINECAM_DOLLY_IN    = "Hold: dolly in"
BINDING_NAME_CINECAM_DOLLY_OUT   = "Hold: dolly out"
BINDING_NAME_CINECAM_SLIDE_LEFT  = "Hold: slide left"
BINDING_NAME_CINECAM_SLIDE_RIGHT = "Hold: slide right"

function CineCam_TogglePanel() ns.UI:Toggle() end
function CineCam_PlayShot() ns.Director:PlayCurrent() end
function CineCam_PlaySequence() ns.Director:PlaySequence() end
function CineCam_Stop() ns.Director:Stop() end
function CineCam_MarkStart() ns.Director:MarkStart() end
function CineCam_ToggleUI() ns.Director:ToggleCleanScreen() end

function CineCam_Manual(axis, dir, keystate)
  ns.Engine:SetManual(axis, dir, keystate ~= "up")
end

---------------------------------------------------------------------------
-- Addon compartment (the addon button on the minimap)
---------------------------------------------------------------------------

function CineCam_OnAddonCompartmentClick(_, info)
  -- Older builds pass the mouse button, newer ones a table holding it.
  local button = type(info) == "table" and info.buttonName or info
  if button == "RightButton" then
    ns.Director:PlayCurrent()
  else
    ns.UI:Toggle()
  end
end

function CineCam_OnAddonCompartmentEnter(_, owner)
  GameTooltip:SetOwner(owner or UIParent, "ANCHOR_LEFT")
  GameTooltip:SetText("CineCam", 1, 1, 1)
  GameTooltip:AddLine("Left-click: open the panel", 0.85, 0.85, 0.85)
  GameTooltip:AddLine("Right-click: play the current shot", 0.85, 0.85, 0.85)
  GameTooltip:Show()
end

function CineCam_OnAddonCompartmentLeave()
  GameTooltip:Hide()
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local HELP = {
  "|cff66ccff/cine|r  open or close the panel",
  "|cff66ccff/cine play|r [preset]  play the current shot, or a preset by name",
  "|cff66ccff/cine seq|r  play the sequence",
  "|cff66ccff/cine stop|r  stop everything",
  "|cff66ccff/cine mark|r  mark the start position for retakes",
  "|cff66ccff/cine clean|r  clean screen on/off for manual filming",
  "|cff66ccff/cine list|r  list presets",
  "|cff66ccff/cine letterbox|r off | 1.85 | 2.00 | 2.39 | 2.76",
  "|cff66ccff/cine test|r  slow 360 orbit to check the calibration",
  "|cff66ccff/cine calibrate|r yaw|pitch <factor>  fix an orbit that over/undershoots",
  "|cff66ccff/cine invert|r yaw|pitch  flip a direction",
  "|cff66ccff/cine resetpresets|r  bring back the built-in presets",
  "|cff66ccff/cine restore|r  put camera/display settings back now",
}

local commands = {}

commands.play = function(rest)
  if rest ~= "" then ns.Director:PlayPreset(rest) else ns.Director:PlayCurrent() end
end
commands.seq = function() ns.Director:PlaySequence() end
commands.sequence = commands.seq
commands.stop = function() ns.Director:Stop() end
commands.mark = function() ns.Director:MarkStart() end
commands.clean = function() ns.Director:ToggleCleanScreen() end

commands.list = function()
  ns.Print("Presets:")
  for _, p in ipairs(ns.db.presets) do
    print(("  %s |cff888888(%gs)|r"):format(p.name, p.duration or 0))
  end
end

commands.letterbox = function(rest)
  for _, lb in ipairs(ns.LETTERBOX) do
    if lb.key == rest or (lb.ratio and tonumber(rest) == lb.ratio) then
      ns.db.settings.letterbox = lb.key
      ns.Overlay:Refresh()
      ns.Fire("SETTINGS_CHANGED")
      ns.Print("Letterbox: %s", lb.label)
      return
    end
  end
  ns.Print("Use: /cine letterbox off | 1.85 | 2.00 | 2.39 | 2.76")
end

commands.preview = function()
  ns.Overlay:SetPreview(not ns.Overlay.preview)
end

commands.test = function()
  ns.Director:Start({
    { name = "Calibration orbit", duration = 30, easing = "linear", yaw = 360, pitch = 0 },
  }, "Calibration: a full circle in 30 s")
  ns.Print("Watch where the camera ends. It should face exactly where it started. If it stops short or turns too far, see /cine calibrate.")
end

commands.calibrate = function(rest)
  local axis, factor = rest:match("^(%a+)%s+([%d%.]+)$")
  local st = ns.db.settings
  if (axis == "yaw" or axis == "pitch") and tonumber(factor) then
    local key = axis .. "Scale"
    st[key] = ns.Clamp(tonumber(factor), 0.25, 4)
    ns.Print("%s speed factor set to %.3f.", axis, st[key])
    return
  end
  ns.Print("Orbit factor %.3f, tilt factor %.3f.", st.yawScale, st.pitchScale)
  ns.Print("If /cine test stops short of a full circle, raise the factor (e.g. /cine calibrate yaw 1.05); if it turns too far, lower it.")
end

commands.invert = function(rest)
  local st = ns.db.settings
  if rest == "yaw" then
    st.invertYaw = not st.invertYaw
    ns.Print("Orbit direction %s.", st.invertYaw and "inverted" or "normal")
  elseif rest == "pitch" then
    st.invertPitch = not st.invertPitch
    ns.Print("Tilt direction %s.", st.invertPitch and "inverted" or "normal")
  else
    ns.Print("Use: /cine invert yaw  or  /cine invert pitch")
  end
end

commands.resetpresets = function()
  ns.ResetPresets()
  ns.Print("Built-in presets restored. Your sequence is unchanged.")
end

commands.restore = function()
  ns.Director:Stop()
  ns.RestoreCVars()
  UIParent:SetAlpha(1)
  ns.Print("Settings restored.")
end

commands.help = function()
  ns.Print("commands:")
  for _, line in ipairs(HELP) do print("  " .. line) end
end

SLASH_CINECAM1 = "/cine"
SLASH_CINECAM2 = "/cinecam"
SlashCmdList.CINECAM = function(msg)
  local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  if cmd == "" then
    ns.UI:Toggle()
  elseif commands[cmd] then
    commands[cmd](rest or "")
  else
    commands.help()
  end
end
