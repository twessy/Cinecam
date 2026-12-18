-- CineCam: a small set of self-drawn widgets.
-- Everything is built from plain frames and color textures, so the panel does
-- not depend on Blizzard templates that tend to change between patches.

local _, ns = ...

local W = {}
ns.Widgets = W

local floor, max, min, abs = math.floor, math.max, math.min, math.abs

W.ACCENT = { 0.40, 0.75, 1.00 }
local ACCENT = W.ACCENT

local function click()
  if SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
  end
end

function W.Fill(frame, r, g, b, a, layer)
  local t = frame:CreateTexture(nil, layer or "BACKGROUND")
  t:SetAllPoints()
  t:SetColorTexture(r, g, b, a)
  return t
end

function W.Border(frame, r, g, b, a)
  local function edge(p1, p2, horizontal)
    local t = frame:CreateTexture(nil, "BORDER")
    t:SetColorTexture(r, g, b, a or 1)
    t:SetPoint(p1)
    t:SetPoint(p2)
    if horizontal then t:SetHeight(1) else t:SetWidth(1) end
  end
  edge("TOPLEFT", "TOPRIGHT", true)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
  edge("TOPLEFT", "BOTTOMLEFT", false)
  edge("TOPRIGHT", "BOTTOMRIGHT", false)
end

function W.Text(parent, text, font, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  fs:SetText(text or "")
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

function W.Tooltip(frame, title, body)
  if not title then return end
  frame:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, 1, 1)
    if body then GameTooltip:AddLine(body, 0.85, 0.85, 0.85, true) end
    GameTooltip:Show()
  end)
  frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

function W.Header(parent, text, width)
  local fs = W.Text(parent, text, "GameFontNormalSmall")
  fs:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
  local line = parent:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.35)
  line:SetHeight(1)
  line:SetPoint("LEFT", fs, "RIGHT", 6, 0)
  line:SetWidth(max(10, width - fs:GetStringWidth() - 6))
  return fs
end

---------------------------------------------------------------------------
-- Button
---------------------------------------------------------------------------

function W.Button(parent, label, width, height, onClick, tipTitle, tipBody)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width, height or 22)
  b.bg = W.Fill(b, 0.15, 0.16, 0.20, 1)
  W.Border(b, 0.28, 0.30, 0.37, 1)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.08)
  b.text = W.Text(b, label, "GameFontHighlightSmall", "CENTER")
  b.text:SetPoint("CENTER")
  b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then self.text:SetPoint("CENTER", 1, -1) end end)
  b:SetScript("OnMouseUp", function(self) self.text:SetPoint("CENTER", 0, 0) end)
  b:SetScript("OnClick", function(self, button)
    click()
    if onClick then onClick(self, button) end
  end)
  function b:SetLabel(text) self.text:SetText(text) end
  function b:SetPrimary()
    self.bg:SetColorTexture(ACCENT[1] * 0.35, ACCENT[2] * 0.35, ACCENT[3] * 0.40, 1)
    self.text:SetFontObject("GameFontNormal")
    self.text:SetTextColor(1, 1, 1)
  end
  function b:SetDanger()
    self.bg:SetColorTexture(0.38, 0.12, 0.12, 1)
  end
  W.Tooltip(b, tipTitle, tipBody)
  return b
end

---------------------------------------------------------------------------
-- Check box
---------------------------------------------------------------------------

function W.Check(parent, label, onChange, tipTitle, tipBody)
  local c = CreateFrame("Button", nil, parent)
  c:SetHeight(18)
  local box = CreateFrame("Frame", nil, c)
  box:SetSize(14, 14)
  box:SetPoint("LEFT")
  W.Fill(box, 0.11, 0.12, 0.15, 1)
  W.Border(box, 0.36, 0.39, 0.46, 1)
  local mark = box:CreateTexture(nil, "ARTWORK")
  mark:SetPoint("TOPLEFT", 3, -3)
  mark:SetPoint("BOTTOMRIGHT", -3, 3)
  mark:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
  c.text = W.Text(c, label)
  c.text:SetPoint("LEFT", box, "RIGHT", 6, 0)
  c:SetWidth(22 + c.text:GetStringWidth())
  local hl = c:CreateTexture(nil, "HIGHLIGHT")
  hl:SetPoint("TOPLEFT", box)
  hl:SetPoint("BOTTOMRIGHT", box)
  hl:SetColorTexture(1, 1, 1, 0.12)

  c.checked = false
  function c:SetChecked(v)
    self.checked = v and true or false
    mark:SetShown(self.checked)
  end
  function c:GetChecked() return self.checked end
  function c:SetEnabledState(on)
    self:SetEnabled(on)
    self:SetAlpha(on and 1 or 0.4)
  end
  c:SetScript("OnClick", function(self)
    click()
    self:SetChecked(not self.checked)
    if onChange then onChange(self.checked) end
  end)
  c:SetChecked(false)
  W.Tooltip(c, tipTitle, tipBody)
  return c
end

---------------------------------------------------------------------------
-- Number box (used inside sliders)
---------------------------------------------------------------------------

local function NumberBox(parent, width)
  local eb = CreateFrame("EditBox", nil, parent)
  eb:SetSize(width, 16)
  eb:SetAutoFocus(false)
  eb:SetFontObject("GameFontHighlightSmall")
  eb:SetJustifyH("RIGHT")
  eb:SetTextInsets(3, 4, 0, 0)
  W.Fill(eb, 0.10, 0.11, 0.14, 1)
  W.Border(eb, 0.25, 0.27, 0.33, 1)
  return eb
end

---------------------------------------------------------------------------
-- Slider with label and typed value
---------------------------------------------------------------------------

-- opts: label, min, max, step, wheel, width, format (e.g. "%.1f s"), onChange, tip
function W.Slider(parent, opts)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(opts.width, 34)
  local lo, hi, step = opts.min, opts.max, opts.step or 1
  local fmt = opts.format or "%.0f"

  f.label = W.Text(f, opts.label, "GameFontNormalSmall")
  f.label:SetPoint("TOPLEFT", 0, -1)
  f.label:SetTextColor(0.82, 0.84, 0.9)

  local eb = NumberBox(f, opts.boxWidth or 64)
  eb:SetPoint("TOPRIGHT", 0, 1)

  local s = CreateFrame("Slider", nil, f)
  s:SetOrientation("HORIZONTAL")
  s:SetPoint("BOTTOMLEFT", 0, 0)
  s:SetPoint("BOTTOMRIGHT", 0, 0)
  s:SetHeight(14)
  s:SetHitRectInsets(0, 0, -4, -4)
  s:SetMinMaxValues(lo, hi)
  s:SetValueStep(step)
  s:SetObeyStepOnDrag(true)
  s:EnableMouseWheel(true)

  local track = s:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("LEFT")
  track:SetPoint("RIGHT")
  track:SetHeight(4)
  track:SetColorTexture(0.20, 0.22, 0.27, 1)

  local fill = s:CreateTexture(nil, "ARTWORK")
  fill:SetHeight(4)
  fill:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.8)

  local thumb = s:CreateTexture(nil, "OVERLAY")
  thumb:SetSize(8, 14)
  thumb:SetColorTexture(0.92, 0.94, 1, 1)
  s:SetThumbTexture(thumb)

  local function snap(v)
    v = min(hi, max(lo, v))
    return floor((v - lo) / step + 0.5) * step + lo
  end

  local function updateVisuals(v)
    eb:SetText(fmt:format(v))
    local w = s:GetWidth()
    if not w or w <= 0 then return end
    local origin = (lo < 0 and hi > 0) and 0 or lo
    local x1 = (origin - lo) / (hi - lo) * w
    local x2 = (v - lo) / (hi - lo) * w
    fill:ClearAllPoints()
    fill:SetPoint("LEFT", track, "LEFT", min(x1, x2), 0)
    fill:SetWidth(max(1, abs(x2 - x1)))
  end

  f.value = snap(opts.default or lo)

  s:SetScript("OnValueChanged", function(_, v)
    v = snap(v)
    if v == f.value and not f.forceUpdate then return end
    f.value = v
    updateVisuals(v)
    if not f.silent and opts.onChange then opts.onChange(v) end
  end)
  s:SetScript("OnMouseWheel", function(self, delta)
    if not self:IsMouseEnabled() then return end
    local nv = snap(f.value + delta * (opts.wheel or step))
    self:SetValue(nv)
  end)
  s:SetScript("OnSizeChanged", function() updateVisuals(f.value) end)

  local function commitTyped()
    local n = tonumber((eb:GetText() or ""):match("[-+]?%d*%.?%d+"))
    if n then
      f:SetValue(n, true)
    else
      updateVisuals(f.value)
    end
    eb:ClearFocus()
  end
  eb:SetScript("OnEnterPressed", commitTyped)
  eb:SetScript("OnTabPressed", commitTyped)
  eb:SetScript("OnEscapePressed", function(self) updateVisuals(f.value); self:ClearFocus() end)
  eb:SetScript("OnEditFocusLost", function() updateVisuals(f.value) end)
  eb:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)

  -- notify = true fires onChange (typed values); false updates silently (refresh)
  function f:SetValue(v, notify)
    v = snap(tonumber(v) or lo)
    self.silent = not notify
    self.forceUpdate = true
    s:SetValue(v)
    self.forceUpdate = false
    self.silent = false
    if self.value ~= v then
      self.value = v
      if notify and opts.onChange then opts.onChange(v) end
    end
    updateVisuals(v)
  end
  function f:GetValue() return self.value end
  function f:SetEnabledState(on)
    s:EnableMouse(on)
    s:EnableMouseWheel(on)
    eb:EnableMouse(on)
    if not on then eb:ClearFocus() end
    self:SetAlpha(on and 1 or 0.4)
  end

  f.slider, f.box = s, eb
  W.Tooltip(s, opts.tipTitle or opts.label, opts.tip)
  W.Tooltip(f.box, opts.tipTitle or opts.label, opts.tip)
  f:SetValue(f.value)
  return f
end

---------------------------------------------------------------------------
-- Cycler: < value >
---------------------------------------------------------------------------

-- opts: label, width, items = { {key=, label=}, ... }, onChange, tip
function W.Cycler(parent, opts)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(opts.width, opts.label and 38 or 22)
  if opts.label then
    f.label = W.Text(f, opts.label, "GameFontNormalSmall")
    f.label:SetPoint("TOPLEFT", 0, -1)
    f.label:SetTextColor(0.82, 0.84, 0.9)
  end
  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("BOTTOMLEFT")
  bar:SetPoint("BOTTOMRIGHT")
  bar:SetHeight(20)
  W.Fill(bar, 0.10, 0.11, 0.14, 1)
  W.Border(bar, 0.25, 0.27, 0.33, 1)
  local text = W.Text(bar, "", "GameFontHighlightSmall", "CENTER")
  text:SetPoint("LEFT", 24, 0)
  text:SetPoint("RIGHT", -24, 0)

  f.index = 1
  local function show()
    local item = opts.items[f.index]
    text:SetText(item and item.label or "")
  end
  local function step(delta)
    local n = #opts.items
    f.index = (f.index - 1 + delta) % n + 1
    show()
    if opts.onChange then opts.onChange(opts.items[f.index].key) end
  end
  local prev = W.Button(bar, "<", 20, 18, function() step(-1) end)
  prev:SetPoint("LEFT", 1, 0)
  local nextb = W.Button(bar, ">", 20, 18, function() step(1) end)
  nextb:SetPoint("RIGHT", -1, 0)
  bar:EnableMouseWheel(true)
  bar:SetScript("OnMouseWheel", function(_, delta) step(-delta) end)

  function f:SetValue(key)
    for i, item in ipairs(opts.items) do
      if item.key == key then f.index = i end
    end
    show()
  end
  function f:GetValue() return opts.items[f.index].key end
  W.Tooltip(bar, opts.tipTitle or opts.label, opts.tip)
  show()
  return f
end

---------------------------------------------------------------------------
-- Dropdown list (for presets)
---------------------------------------------------------------------------

-- getItems() -> { {key=, label=, tip=}, ... }; onSelect(key)
function W.Dropdown(parent, width, getItems, onSelect)
  local ROWS, ROW_H = 14, 18
  local b = W.Button(parent, "", width, 22)
  b.text:ClearAllPoints()
  b.text:SetPoint("LEFT", 8, 0)
  b.text:SetPoint("RIGHT", -22, 0)
  b.text:SetJustifyH("LEFT")
  local arrow = W.Text(b, "v", "GameFontNormalSmall", "CENTER")
  arrow:SetPoint("RIGHT", -8, 0)

  local list = CreateFrame("Frame", nil, b)
  list:SetFrameStrata("FULLSCREEN_DIALOG")
  list:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
  list:SetWidth(width)
  list:EnableMouse(true)
  list:EnableMouseWheel(true)
  list:Hide()
  W.Fill(list, 0.07, 0.075, 0.095, 0.98)
  W.Border(list, 0.36, 0.39, 0.46, 1)

  local rows = {}
  for i = 1, ROWS do
    local r = CreateFrame("Button", nil, list)
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", 1, -1 - (i - 1) * ROW_H)
    r:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * ROW_H)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.25)
    r.text = W.Text(r, "")
    r.text:SetPoint("LEFT", 8, 0)
    r.text:SetPoint("RIGHT", -8, 0)
    r:SetScript("OnClick", function(self)
      click()
      list:Hide()
      onSelect(self.key)
    end)
    r:SetScript("OnEnter", function(self)
      if self.tip then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.text:GetText(), 1, 1, 1)
        GameTooltip:AddLine(self.tip, 0.85, 0.85, 0.85, true)
        GameTooltip:Show()
      end
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
  end

  local items, offset = {}, 0
  local function render()
    local shown = min(ROWS, #items)
    for i = 1, ROWS do
      local item = items[i + offset]
      local r = rows[i]
      if i <= shown and item then
        r.key, r.tip = item.key, item.tip
        r.text:SetText(item.label)
        r:Show()
      else
        r:Hide()
      end
    end
    list:SetHeight(max(1, shown) * ROW_H + 2)
  end

  list:SetScript("OnMouseWheel", function(_, delta)
    offset = max(0, min(#items - ROWS, offset - delta))
    render()
  end)

  b:SetScript("OnClick", function()
    click()
    if list:IsShown() then list:Hide() return end
    items = getItems()
    offset = 0
    render()
    list:Show()
  end)
  b:HookScript("OnHide", function() list:Hide() end)

  function b:SetText(text) self.text:SetText(text) end
  b.list = list
  return b
end

---------------------------------------------------------------------------
-- Text input
---------------------------------------------------------------------------

function W.Input(parent, width, onEnter)
  local eb = CreateFrame("EditBox", nil, parent)
  eb:SetSize(width, 22)
  eb:SetAutoFocus(false)
  eb:SetFontObject("GameFontHighlightSmall")
  eb:SetTextInsets(6, 6, 0, 0)
  eb:SetMaxLetters(40)
  W.Fill(eb, 0.10, 0.11, 0.14, 1)
  W.Border(eb, 0.25, 0.27, 0.33, 1)
  eb:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    if onEnter then onEnter(self:GetText()) end
  end)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  return eb
end
