-- CineCam: on-screen overlays that stay visible while the UI is hidden.
-- Both live on WorldFrame (not UIParent), so they show up in the recording
-- exactly as intended: letterbox bars yes, countdown only before the move.

local _, ns = ...

local Overlay = { preview = false, filming = false }
ns.Overlay = Overlay

local abs, min, floor, ceil = math.abs, math.min, math.floor, math.ceil

ns.LETTERBOX = {
  { key = "off",  label = "Off" },
  { key = "1.85", ratio = 1.85, label = "1.85 : 1  (flat)" },
  { key = "2.00", ratio = 2.00, label = "2.00 : 1  (streaming)" },
  { key = "2.39", ratio = 2.39, label = "2.39 : 1  (cinemascope)" },
  { key = "2.76", ratio = 2.76, label = "2.76 : 1  (ultra wide)" },
}

local function ratioFor(key)
  for _, lb in ipairs(ns.LETTERBOX) do
    if lb.key == key then return lb.ratio end
  end
end

---------------------------------------------------------------------------
-- Letterbox bars
---------------------------------------------------------------------------

local box = CreateFrame("Frame", nil, WorldFrame)
box:SetAllPoints(WorldFrame)
box:SetFrameStrata("HIGH")
box:EnableMouse(false)
box:Hide()
box.height, box.goal = 0, 0

local top = box:CreateTexture(nil, "OVERLAY")
top:SetColorTexture(0, 0, 0, 1)
top:SetPoint("TOPLEFT")
top:SetPoint("TOPRIGHT")

local bottom = box:CreateTexture(nil, "OVERLAY")
bottom:SetColorTexture(0, 0, 0, 1)
bottom:SetPoint("BOTTOMLEFT")
bottom:SetPoint("BOTTOMRIGHT")

local function applyHeight(h)
  box.height = h
  if h < 0.5 then
    top:Hide(); bottom:Hide()
  else
    top:SetHeight(h); bottom:SetHeight(h)
    top:Show(); bottom:Show()
  end
end

local function goalFor(key)
  local ratio = ratioFor(key)
  if not ratio then return 0 end
  local w, h = WorldFrame:GetSize()
  if not w or w <= 0 then return 0 end
  local picture = w / ratio
  return picture < h and (h - picture) / 2 or 0
end

box:SetScript("OnUpdate", function(self, elapsed)
  local diff = self.goal - self.height
  if abs(diff) < 0.5 then
    applyHeight(self.goal)
    if self.goal == 0 then self:Hide() end
    self:SetScript("OnUpdate", nil)
    return
  end
  applyHeight(self.height + diff * min(1, elapsed * 5))
end)
local slideScript = box:GetScript("OnUpdate")

local function setBars(key, instant)
  box.goal = goalFor(key)
  if instant then applyHeight(box.goal) end
  if box.goal > 0 or box.height > 0 then
    box:Show()
    box:SetScript("OnUpdate", slideScript)
  end
end

box:SetScript("OnSizeChanged", function() Overlay:Refresh(true) end)

-- Show the bars while filming (if a ratio is chosen) or while previewing.
function Overlay:Refresh(instant)
  if not ns.db then return end
  local key = ns.db.settings.letterbox
  if not (self.filming or self.preview) then key = "off" end
  setBars(key, instant)
end

function Overlay:SetPreview(on)
  self.preview = on and true or false
  self:Refresh()
  ns.Fire("SETTINGS_CHANGED")
end

---------------------------------------------------------------------------
-- Countdown
---------------------------------------------------------------------------

local cd = CreateFrame("Frame", nil, WorldFrame)
cd:SetAllPoints(WorldFrame)
cd:SetFrameStrata("FULLSCREEN_DIALOG")
cd:EnableMouse(false)
cd:Hide()

local number = cd:CreateFontString(nil, "OVERLAY")
number:SetFont(STANDARD_TEXT_FONT, 110, "THICKOUTLINE")
number:SetPoint("CENTER", 0, 60)
number:SetTextColor(1, 1, 1)

local caption = cd:CreateFontString(nil, "OVERLAY")
caption:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")
caption:SetPoint("TOP", number, "BOTTOM", 0, -10)
caption:SetTextColor(0.75, 0.85, 1)

function Overlay:ShowCountdown(secondsLeft, title)
  local n = ceil(secondsLeft)
  number:SetText(n)
  -- Each number pops in and fades out within its second.
  local phase = secondsLeft - floor(secondsLeft)
  if phase == 0 then phase = 1 end
  number:SetAlpha(0.25 + 0.75 * phase)
  caption:SetText((title or "Take") .. "  |cffaaaaaa(Stop key cancels)|r")
  cd:Show()
end

function Overlay:HideCountdown()
  cd:Hide()
end
