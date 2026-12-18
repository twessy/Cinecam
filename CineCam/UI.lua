-- CineCam: the control panel (/cine).

local _, ns = ...
local W = ns.Widgets

local UI = {}
ns.UI = UI

local WIDTH, HEIGHT = 640, 604
local COL = 290          -- column width
local LX, RX = 16, 334   -- column x positions

local panel
local widgets = {}
local refreshing = false
local reopenAfterTake = false

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local SHOT_FIELDS = { "duration", "easing", "yaw", "pitch", "zoomFrom", "zoomTo", "slideFrom", "slideTo" }

local function shotsEqual(a, b)
  for _, k in ipairs(SHOT_FIELDS) do
    if a[k] ~= b[k] then return false end
  end
  return true
end

local function isDirty()
  local cur = ns.db.current
  local preset = ns.FindPreset(cur.name)
  return not preset or not shotsEqual(cur, preset)
end

local function trim(s) return (s or ""):match("^%s*(.-)%s*$") end

-- Called whenever the user edits the working shot.
local function edited()
  if refreshing then return end
  UI:RefreshShotHeader()
end

local function setShot(field, value)
  if refreshing then return end
  ns.db.current[field] = value
  edited()
end

local function setSetting(field, value)
  if refreshing then return end
  ns.db.settings[field] = value
  ns.Fire("SETTINGS_CHANGED")
end

---------------------------------------------------------------------------
-- Building the panel
---------------------------------------------------------------------------

local function buildFrame()
  local f = CreateFrame("Frame", "CineCamPanel", UIParent)
  f:SetSize(WIDTH, HEIGHT)
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    ns.db.panelPos = { point, relPoint, x, y }
  end)
  local pos = ns.db.panelPos
  if pos then
    f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else
    f:SetPoint("CENTER")
  end
  W.Fill(f, 0.05, 0.055, 0.07, 0.96)
  W.Border(f, 0.22, 0.24, 0.30, 1)

  local titleBar = CreateFrame("Frame", nil, f)
  titleBar:SetPoint("TOPLEFT", 1, -1)
  titleBar:SetPoint("TOPRIGHT", -1, -1)
  titleBar:SetHeight(28)
  W.Fill(titleBar, 0.09, 0.10, 0.13, 1)
  local title = W.Text(titleBar, "|cff66ccffCine|rCam", "GameFontNormalLarge")
  title:SetPoint("LEFT", 12, 0)
  title:SetTextColor(1, 1, 1)
  local sub = W.Text(titleBar, "cinematic camera moves for recording", "GameFontDisableSmall")
  sub:SetPoint("LEFT", title, "RIGHT", 10, -1)

  local close = W.Button(titleBar, "x", 22, 20, function() f:Hide() end)
  close:SetPoint("RIGHT", -4, 0)

  tinsert(UISpecialFrames, "CineCamPanel") -- Esc closes it
  f:Hide()
  return f
end

local function place(widget, x, y)
  widget:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
  return widget
end

local function buildShotColumn()
  place(W.Header(panel, "SHOT", COL), LX, -42)

  -- Preset picker
  widgets.preset = place(W.Dropdown(panel, COL,
    function()
      local items = {}
      for _, p in ipairs(ns.db.presets) do
        table.insert(items, {
          key = p.name,
          label = ("%s  |cff888888%gs|r"):format(p.name, p.duration or 0),
          tip = p.note,
        })
      end
      return items
    end,
    function(name)
      local p = ns.FindPreset(name)
      if p then
        ns.db.current = ns.CopyTable(p)
        UI:Refresh()
      end
    end), LX, -60)

  -- Name + save/delete
  widgets.name = place(W.Input(panel, 170, function() UI:SavePreset() end), LX, -88)
  W.Tooltip(widgets.name, "Shot name", "Type a name and press Save to store this shot as a preset.")
  widgets.save = W.Button(panel, "Save", 56, 22, function() UI:SavePreset() end,
    "Save preset", "Store the current settings under this name. An existing preset with the same name is replaced.")
  widgets.save:SetPoint("LEFT", widgets.name, "RIGHT", 5, 0)
  widgets.delete = W.Button(panel, "Delete", 56, 22, function() UI:DeletePreset() end,
    "Delete preset", "Remove the preset with this name.")
  widgets.delete:SetPoint("LEFT", widgets.save, "RIGHT", 4, 0)

  widgets.note = place(W.Text(panel, "", "GameFontDisableSmall"), LX, -116)
  widgets.note:SetWidth(COL)
  widgets.note:SetHeight(26)
  widgets.note:SetJustifyV("TOP")

  local y = -146
  local function row(widget, gap)
    place(widget, LX, y)
    y = y - (gap or 40)
    return widget
  end

  widgets.duration = row(W.Slider(panel, {
    label = "Duration", min = 1, max = 180, step = 0.5, wheel = 1, width = COL, format = "%.1f s",
    tip = "How long the whole move takes. Slow moves (15 s and up) look the most cinematic.",
    onChange = function(v) setShot("duration", v) end,
  }))

  local easingItems = {}
  for _, key in ipairs(ns.EASING_ORDER) do
    table.insert(easingItems, { key = key, label = ns.EASING_LABEL[key] })
  end
  widgets.easing = row(W.Cycler(panel, {
    label = "Easing", width = COL, items = easingItems,
    tip = "How the move speeds up and slows down. Ease in-out starts and stops softly like a real camera operator. Use Linear for loops.",
    onChange = function(key) setShot("easing", key) end,
  }), 44)

  widgets.yaw = row(W.Slider(panel, {
    label = "Orbit  (left - / right +)", min = -1080, max = 1080, step = 1, wheel = 15, width = COL,
    format = "%d deg",
    tip = "Circle around your character. 360 is one full turn, negative goes the other way.",
    onChange = function(v) setShot("yaw", v) end,
  }))

  widgets.pitch = row(W.Slider(panel, {
    label = "Tilt  (camera rises - / sinks +)", min = -180, max = 180, step = 1, wheel = 5, width = COL,
    format = "%d deg",
    tip = "Move the camera up or down around your character. Negative rises and looks down (top-down), positive sinks and looks up (low hero angle). WoW stops at straight up and straight down.",
    onChange = function(v) setShot("pitch", v) end,
  }))

  -- Sliders with a "keep current" check box next to them.
  local function rangeRow(field, label, lo, hi, step, wheel, fmt, checkLabel, tip, checkTip)
    local slider = W.Slider(panel, {
      label = label, min = lo, max = hi, step = step, wheel = wheel, width = COL - 92, format = fmt,
      tip = tip,
      onChange = function(v) setShot(field, v) end,
    })
    place(slider, LX, y)
    local check = W.Check(panel, checkLabel, function(on)
      if refreshing then return end
      ns.db.current[field] = (not on) and slider:GetValue() or nil
      slider:SetEnabledState(not on)
      edited()
    end, checkLabel, checkTip)
    check:SetPoint("BOTTOMLEFT", slider, "BOTTOMRIGHT", 10, -2)
    y = y - 40
    return slider, check
  end

  widgets.zoomFrom, widgets.zoomFromKeep = rangeRow("zoomFrom", "Zoom from", 0, 39, 0.1, 1, "%.1f yd",
    "current", "Camera distance at the start of the move, in yards.",
    "Start from whatever zoom the camera has when the take begins.")
  widgets.zoomTo, widgets.zoomToKeep = rangeRow("zoomTo", "Zoom to", 0, 39, 0.1, 1, "%.1f yd",
    "no zoom", "Camera distance at the end of the move. Smaller = closer (push in), bigger = further (pull back).",
    "Don't zoom during this shot.")
  widgets.slideFrom, widgets.slideFromKeep = rangeRow("slideFrom", "Slide from", -10, 10, 0.1, 0.5, "%.1f",
    "current", "Sideways camera position at the start. Negative = left of the character, positive = right.",
    "Start from the current sideways offset.")
  widgets.slideTo, widgets.slideToKeep = rangeRow("slideTo", "Slide to", -10, 10, 0.1, 0.5, "%.1f",
    "no slide", "Sideways camera position at the end. From -4 to 4 is a left-to-right rail move.",
    "Don't slide during this shot.")

  local capture = place(W.Button(panel, "Capture camera", 140, 22, function() UI:CaptureCamera() end,
    "Capture camera", "Set 'Zoom from' and 'Slide from' to where the camera is right now. Frame the start by hand, then capture."), LX, y + 2)
  local reverse = W.Button(panel, "Reverse", 70, 22, function() UI:ReverseShot() end,
    "Reverse", "Play the move backwards: flips orbit and tilt and swaps the from/to values.")
  reverse:SetPoint("LEFT", capture, "RIGHT", 6, 0)
  local mark = W.Button(panel, "Mark", 68, 22, function() ns.Director:MarkStart() end,
    "Mark start position", "Remember the camera angle right now. With 'Start from marked position' on, every take jumps here first, so retakes line up.")
  mark:SetPoint("LEFT", reverse, "RIGHT", 6, 0)

  widgets.play = place(W.Button(panel, "Play shot", 208, 30, function() ns.Director:PlayCurrent() end,
    "Play shot", "Hide the UI, count down, then play this move. Start your recording before pressing it."), LX, y - 30)
  widgets.play:SetPrimary()
  local stop = W.Button(panel, "Stop", 76, 30, function() ns.Director:Stop() end, "Stop", "Stop the take right now.")
  stop:SetPoint("LEFT", widgets.play, "RIGHT", 6, 0)
  stop:SetDanger()
end

local function buildTakeColumn()
  place(W.Header(panel, "TAKE", COL), RX, -42)

  local y = -60
  widgets.countdown = place(W.Slider(panel, {
    label = "Countdown", min = 0, max = 10, step = 1, width = COL, format = "%d s",
    tip = "Seconds between pressing Play and the camera moving. Time to hit record and let the UI fade.",
    onChange = function(v) setSetting("countdown", v) end,
  }), RX, y)
  y = y - 40
  widgets.holdEnd = place(W.Slider(panel, {
    label = "Hold at end", min = 0, max = 10, step = 0.5, wheel = 0.5, width = COL, format = "%.1f s",
    tip = "Keep the final frame still for a moment before the UI comes back, so the clip ends cleanly.",
    onChange = function(v) setSetting("holdEnd", v) end,
  }), RX, y)
  y = y - 42

  local checks = {
    { "hideUI", "Hide the UI while filming", "Fades out the whole interface for the take (works in combat, too). Press Alt+Z to toggle it yourself any time." },
    { "cleanWorld", "Clean world (no names, nameplates, combat text)", "Hides names, nameplates, floating combat text and chat bubbles during the take. Nameplates can only be hidden out of combat." },
    { "steadyCam", "Steady cam", "Turns off ActionCam head bobbing and target focus for the take, so the camera moves only the way you planned." },
    { "returnToStart", "Return to start after the take", "Puts the camera back where it was when the take started, ready for a retake." },
    { "loop", "Loop", "Repeat the shot (or the whole sequence) until you press Stop. Use Linear easing for a seamless loop." },
    { "useMarkedView", "Start from marked position", "Every take jumps to the position saved with Mark first, so all takes start identically." },
    { "pauseOtherCams", "Pause DynamicCam during takes", "DynamicCam changes zoom and offsets on its own, which fights the move. It is switched off for the take and back on afterwards." },
  }
  for _, c in ipairs(checks) do
    local key = c[1]
    widgets[key] = place(W.Check(panel, c[2], function(on) setSetting(key, on) end, c[2], c[3]), RX, y)
    y = y - 21
  end
  y = y - 4

  local lbItems = {}
  for _, lb in ipairs(ns.LETTERBOX) do table.insert(lbItems, { key = lb.key, label = lb.label }) end
  widgets.letterbox = place(W.Cycler(panel, {
    label = "Letterbox", width = COL - 82, items = lbItems,
    tip = "Black cinema bars during the take. They are part of the recording, so you don't have to add them when editing.",
    onChange = function(key)
      setSetting("letterbox", key)
      ns.Overlay:Refresh()
    end,
  }), RX, y)
  widgets.lbPreview = W.Button(panel, "Preview", 76, 20, function()
    ns.Overlay:SetPreview(not ns.Overlay.preview)
  end, "Preview letterbox", "Show the bars now to frame your shot. Click again to hide them.")
  widgets.lbPreview:SetPoint("BOTTOMLEFT", widgets.letterbox, "BOTTOMRIGHT", 6, 0)
  y = y - 48

  -- Sequence
  place(W.Header(panel, "SEQUENCE", COL), RX, y)
  y = y - 18
  local box = CreateFrame("Frame", nil, panel)
  box:SetSize(COL, 96)
  place(box, RX, y)
  W.Fill(box, 0.08, 0.085, 0.11, 1)
  W.Border(box, 0.2, 0.22, 0.27, 1)
  widgets.seqText = W.Text(box, "")
  widgets.seqText:SetPoint("TOPLEFT", 8, -6)
  widgets.seqText:SetPoint("BOTTOMRIGHT", -8, 6)
  widgets.seqText:SetJustifyV("TOP")
  y = y - 102

  local add = place(W.Button(panel, "+ Add shot", 100, 22, function() UI:AddToSequence() end,
    "Add shot", "Append the selected preset to the sequence. Shots in a sequence play back to back as one continuous move."), RX, y)
  local removeLast = W.Button(panel, "- Last", 90, 22, function()
    table.remove(ns.db.sequence)
    UI:RefreshSequence()
  end, "Remove last", "Remove the last shot of the sequence.")
  removeLast:SetPoint("LEFT", add, "RIGHT", 4, 0)
  local clear = W.Button(panel, "Clear", 92, 22, function()
    wipe(ns.db.sequence)
    UI:RefreshSequence()
  end, "Clear", "Empty the sequence.")
  clear:SetPoint("LEFT", removeLast, "RIGHT", 4, 0)
  y = y - 28
  widgets.playSeq = place(W.Button(panel, "Play sequence", COL, 26, function() ns.Director:PlaySequence() end,
    "Play sequence", "Play all shots in order as one take."), RX, y)
  widgets.playSeq:SetPrimary()
  y = y - 36

  widgets.manualSpeed = place(W.Slider(panel, {
    label = "Manual move speed (keybinds)", min = 0.1, max = 3, step = 0.05, wheel = 0.1, width = COL,
    format = "x%.2f",
    tip = "Speed of the hold-to-move keys. Bind them under Options > Keybindings > CineCam: orbit, tilt, dolly and slide with smooth start and stop.",
    onChange = function(v) setSetting("manualSpeed", v) end,
  }), RX, y)
end

local function buildStatusBar()
  local bar = CreateFrame("Frame", nil, panel)
  bar:SetPoint("BOTTOMLEFT", 1, 1)
  bar:SetPoint("BOTTOMRIGHT", -1, 1)
  bar:SetHeight(22)
  W.Fill(bar, 0.09, 0.10, 0.13, 1)
  widgets.status = W.Text(bar, "Ready")
  widgets.status:SetPoint("LEFT", 10, 0)
  local hint = W.Text(bar, "/cine help  |  Alt+Z hides the UI", "GameFontDisableSmall", "RIGHT")
  hint:SetPoint("RIGHT", -10, 0)
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------

function UI:RefreshShotHeader()
  if not panel then return end
  local cur = ns.db.current
  local dirty = isDirty()
  widgets.preset:SetText((cur.name or "Untitled") .. (dirty and "  |cffffcc00(modified)|r" or ""))
  local preset = ns.FindPreset(cur.name)
  widgets.note:SetText(preset and not dirty and preset.note or (dirty and "Unsaved changes. Name it and press Save to keep it as a preset." or ""))
end

local function refreshRange(slider, check, value, fallback)
  slider:SetValue(value or fallback)
  check:SetChecked(value == nil)
  slider:SetEnabledState(value ~= nil)
end

function UI:RefreshShot()
  if not panel then return end
  refreshing = true
  local cur = ns.db.current
  widgets.name:SetText(cur.name or "")
  widgets.duration:SetValue(cur.duration or 10)
  widgets.easing:SetValue(cur.easing or "inOutSine")
  widgets.yaw:SetValue(cur.yaw or 0)
  widgets.pitch:SetValue(cur.pitch or 0)
  local zoom = GetCameraZoom and GetCameraZoom() or 10
  refreshRange(widgets.zoomFrom, widgets.zoomFromKeep, cur.zoomFrom, zoom)
  refreshRange(widgets.zoomTo, widgets.zoomToKeep, cur.zoomTo, zoom)
  refreshRange(widgets.slideFrom, widgets.slideFromKeep, cur.slideFrom, 0)
  refreshRange(widgets.slideTo, widgets.slideToKeep, cur.slideTo, 0)
  refreshing = false
  self:RefreshShotHeader()
end

function UI:RefreshSettings()
  if not panel then return end
  refreshing = true
  local st = ns.db.settings
  widgets.countdown:SetValue(st.countdown)
  widgets.holdEnd:SetValue(st.holdEnd)
  for _, key in ipairs({ "hideUI", "cleanWorld", "steadyCam", "returnToStart", "loop", "useMarkedView", "pauseOtherCams" }) do
    widgets[key]:SetChecked(st[key])
  end
  widgets.useMarkedView.text:SetText(ns.db.hasMarkedView and "Start from marked position"
    or "Start from marked position  |cff888888(press Mark first)|r")
  widgets.useMarkedView:SetWidth(22 + widgets.useMarkedView.text:GetStringWidth())
  widgets.pauseOtherCams:SetEnabledState(_G.DynamicCam ~= nil)
  widgets.letterbox:SetValue(st.letterbox)
  widgets.lbPreview:SetLabel(ns.Overlay.preview and "Hide" or "Preview")
  widgets.manualSpeed:SetValue(st.manualSpeed)
  refreshing = false
end

function UI:RefreshSequence()
  if not panel then return end
  local seq = ns.db.sequence
  if #seq == 0 then
    widgets.seqText:SetText("|cff888888Empty. Pick a preset on the left and press + Add shot to chain moves into one continuous take.|r")
    return
  end
  local lines, total = {}, 0
  for i, name in ipairs(seq) do
    local p = ns.FindPreset(name)
    total = total + (p and p.duration or 0)
    if i <= 5 or #seq == 6 then
      table.insert(lines, p and ("%d. %s  |cff888888%gs|r"):format(i, name, p.duration)
        or ("%d. |cffff6666%s (deleted)|r"):format(i, name))
    end
  end
  if #seq > 6 then table.insert(lines, ("|cff888888... and %d more|r"):format(#seq - 5)) end
  table.insert(lines, ("|cff66ccffTotal %g s|r"):format(total))
  widgets.seqText:SetText(table.concat(lines, "\n"))
end

function UI:RefreshStatus()
  if not panel or not panel:IsShown() then return end
  widgets.status:SetText(ns.Director:GetStatus())
end

function UI:Refresh()
  self:RefreshShot()
  self:RefreshSettings()
  self:RefreshSequence()
  self:RefreshStatus()
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

function UI:SavePreset()
  local name = trim(widgets.name:GetText())
  if name == "" then
    ns.Print("Type a name for the shot first.")
    return
  end
  local shot = ns.CopyTable(ns.db.current)
  shot.name = name
  local existing, index = ns.FindPreset(name)
  if existing then
    shot.note = existing.note
    ns.db.presets[index] = shot
    ns.Print("Updated preset \"%s\".", name)
  else
    shot.note = nil
    table.insert(ns.db.presets, shot)
    ns.Print("Saved new preset \"%s\".", name)
  end
  ns.db.current = ns.CopyTable(shot)
  widgets.name:ClearFocus()
  self:Refresh()
end

function UI:DeletePreset()
  local name = trim(widgets.name:GetText())
  local _, index = ns.FindPreset(name)
  if not index then
    ns.Print("There is no preset called \"%s\".", name)
    return
  end
  table.remove(ns.db.presets, index)
  ns.Print("Deleted preset \"%s\".", name)
  self:Refresh()
end

function UI:AddToSequence()
  local cur = ns.db.current
  if isDirty() then
    ns.Print("This shot has unsaved changes. Save it as a preset first, then add it.")
    return
  end
  table.insert(ns.db.sequence, cur.name)
  self:RefreshSequence()
end

function UI:CaptureCamera()
  local cur = ns.db.current
  cur.zoomFrom = math.floor(GetCameraZoom() * 10 + 0.5) / 10
  cur.slideFrom = math.floor(ns.Engine:GetSlide() * 10 + 0.5) / 10
  self:RefreshShot()
  ns.Print("Captured zoom %.1f yd and slide %.1f as the start.", cur.zoomFrom, cur.slideFrom)
end

function UI:ReverseShot()
  local cur = ns.db.current
  cur.yaw = -(cur.yaw or 0)
  cur.pitch = -(cur.pitch or 0)
  -- A "current" start has no value to swap in, so use where the camera is now.
  local function round(v) return math.floor(v * 10 + 0.5) / 10 end
  if cur.zoomTo then
    cur.zoomFrom, cur.zoomTo = cur.zoomTo, cur.zoomFrom or round(GetCameraZoom())
  end
  if cur.slideTo then
    cur.slideFrom, cur.slideTo = cur.slideTo, cur.slideFrom or round(ns.Engine:GetSlide())
  end
  if cur.easing == "inSine" then cur.easing = "outSine" elseif cur.easing == "outSine" then cur.easing = "inSine" end
  self:RefreshShot()
end

function UI:Toggle()
  if not panel then
    panel = buildFrame()
    buildShotColumn()
    buildTakeColumn()
    buildStatusBar()
    panel:SetScript("OnShow", function() UI:Refresh() end)
  end
  if panel:IsShown() then panel:Hide() else panel:Show() end
end

function UI:Show()
  if not panel or not panel:IsShown() then self:Toggle() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

ns.On("SETTINGS_CHANGED", function() UI:RefreshSettings() end)
ns.On("PRESETS_CHANGED", function() UI:Refresh() end)
ns.On("STATUS", function()
  if not panel then return end
  -- Get the panel out of the shot while filming, bring it back afterwards.
  local busy = ns.Director:IsBusy() or ns.Director:IsCleanScreen()
  if busy and panel:IsShown() then
    reopenAfterTake = true
    panel:Hide()
  elseif not busy and reopenAfterTake then
    reopenAfterTake = false
    panel:Show()
  end
  UI:RefreshStatus()
end)
