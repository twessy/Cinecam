-- CineCam: the director runs a take from start to finish.
--
--   countdown  pause other camera addons, set up a steady camera, hide the UI,
--              bring in the letterbox, go to the marked start position and put
--              zoom/slide at the first shot's start values
--   rolling    play the shot (or each shot of a sequence, optionally looping)
--   holding    keep the last frame for a moment so the clip ends cleanly
--   finish     restore every setting and, if wanted, return to the start position

local _, ns = ...

local Director = {}
ns.Director = Director

local max = math.max

local VIEW_SETTLE = 0.8  -- seconds for SetView / other addons to settle before we prepare
local PREP_TIME = 1.0    -- seconds for the camera to reach the shot's start zoom/slide

-- World text hidden by "Clean world". Missing CVars are skipped.
local CLEAN_WORLD_CVARS = {
  "UnitNameOwn", "UnitNameNPC", "UnitNameNonCombatCreatureName",
  "UnitNameFriendlyPlayerName", "UnitNameFriendlyPetName", "UnitNameFriendlyGuardianName",
  "UnitNameFriendlyTotemName", "UnitNameFriendlyMinionName",
  "UnitNameEnemyPlayerName", "UnitNameEnemyPetName", "UnitNameEnemyGuardianName",
  "UnitNameEnemyTotemName", "UnitNameEnemyMinionName",
  "UnitNameFriendlySpecialNPCName", "UnitNameHostleNPC", "UnitNameInteractiveNPC",
  "nameplateShowAll", "nameplateShowEnemies", "nameplateShowFriends", "nameplateShowFriendlyNPCs",
  "enableFloatingCombatText", "floatingCombatTextCombatDamage", "floatingCombatTextCombatHealing",
  "chatBubbles", "chatBubblesParty",
}

-- Camera wobble that ruins a smooth move: head tracking and target focus.
local STEADY_CVARS = {
  test_cameraHeadMovementStrength = 0,
  test_cameraHeadMovementStandingStrength = 0,
  test_cameraHeadMovementMovingStrength = 0,
  test_cameraTargetFocusEnemyEnable = 0,
  test_cameraTargetFocusInteractEnable = 0,
}

local state = "idle" -- idle | countdown | rolling | holding
local take
local env = {}
local cleanMode = false -- recording environment on without a take (for manual moves)

local ticker = CreateFrame("Frame")
ticker:Hide()

---------------------------------------------------------------------------
-- Recording environment
---------------------------------------------------------------------------

local function pauseOtherCameraAddons()
  local DC = _G.DynamicCam
  if type(DC) == "table" and type(DC.IsEnabled) == "function" and type(DC.Disable) == "function"
      and DC:IsEnabled() then
    if pcall(DC.Disable, DC) then env.dynamicCamPaused = true end
  end
end

local function resumeOtherCameraAddons()
  if not env.dynamicCamPaused then return end
  env.dynamicCamPaused = nil
  local DC = _G.DynamicCam
  if type(DC) == "table" and type(DC.Enable) == "function" then pcall(DC.Enable, DC) end
end

-- Minimap blips (quest "!", vendors, tracking) are drawn by the engine and
-- ignore frame alpha, so they stay on screen when the UI is faded out. Only
-- hiding the minimap removes them, the same way the game's own Toggle Minimap
-- binding does. A frame property can come back as a "secret" value in 12.x,
-- so read them as plain booleans, assuming the harmless value when unknown.
local function plainBool(value, ifSecret)
  if issecretvalue and issecretvalue(value) then return ifSecret end
  return value and true or false
end

local function canTouch(frame)
  return not (InCombatLockdown() and plainBool(frame:IsProtected(), true))
end

local minimapShowPending = false -- hidden by us, Show() waits for combat to end
local minimapRegen = CreateFrame("Frame")
minimapRegen:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_REGEN_ENABLED")
  if not minimapShowPending then return end
  minimapShowPending = false
  local mm = _G.Minimap
  if mm and not plainBool(mm:IsShown(), true) then mm:Show() end
end)

local function hideMinimap()
  local mm = _G.Minimap
  if not mm or env.minimapHidden then return end
  if minimapShowPending then
    -- Still hidden from the last take: keep it that way, it's ours again.
    minimapShowPending = false
    env.minimapHidden = true
    return
  end
  -- Leave a minimap the player has hidden alone; in combat a protected one can't be touched.
  if plainBool(mm:IsShown(), false) and canTouch(mm) then
    mm:Hide()
    env.minimapHidden = true
  end
end

local function showMinimap()
  if not env.minimapHidden then return end
  env.minimapHidden = nil
  local mm = _G.Minimap
  if not mm then return end
  if canTouch(mm) then
    if not plainBool(mm:IsShown(), true) then mm:Show() end
  else
    minimapShowPending = true
    minimapRegen:RegisterEvent("PLAYER_REGEN_ENABLED")
  end
end

local function beginEnvironment()
  local st = ns.db.settings
  -- Other camera addons first: shutting down DynamicCam re-applies its own
  -- CVars, which must not overwrite ours.
  if st.pauseOtherCams then pauseOtherCameraAddons() end

  ns.Override("cameraSmoothStyle", 0) -- don't swing behind the character mid-shot
  ns.Override("cameraZoomSpeed", 50)  -- zoom follows our curve without lag
  if st.returnToStart then
    -- Journal the current slide offset so the restore puts it back.
    ns.Override("test_cameraOverShoulder", ns.GetCVar("test_cameraOverShoulder") or 0)
  end
  if st.steadyCam then
    for name, value in pairs(STEADY_CVARS) do ns.Override(name, value) end
  end
  if st.cleanWorld then
    for _, name in ipairs(CLEAN_WORLD_CVARS) do ns.Override(name, 0) end
  end
  if st.hideUI then
    if not env.uiAlpha then
      -- Alpha rather than Hide(): it works in combat too and can't be blocked.
      env.uiAlpha = UIParent:GetAlpha()
      UIParent:SetAlpha(0)
    end
    hideMinimap()
  end
  ns.Overlay.filming = true
  ns.Overlay:Refresh()
end

local function endEnvironment()
  ns.Overlay:HideCountdown()
  ns.Overlay.filming = false
  ns.Overlay:Refresh()
  if env.uiAlpha then
    UIParent:SetAlpha(env.uiAlpha)
    env.uiAlpha = nil
  end
  showMinimap()
  ns.RestoreCVars()
  resumeOtherCameraAddons()
end

---------------------------------------------------------------------------
-- Take flow
---------------------------------------------------------------------------

local function finish()
  local goBack = take and take.savedReturn
  ns.Engine:StopShot()
  ticker:Hide()
  state, take = "idle", nil
  endEnvironment()
  if goBack then SetView(ns.RETURN_VIEW_SLOT) end
  ns.Fire("STATUS")
end

local onShotDone

local function runCurrent()
  ns.Engine:RunShot(take.list[take.index], onShotDone)
  ns.Fire("STATUS")
end

onShotDone = function()
  if not take then return end
  if take.index < #take.list then
    take.index = take.index + 1
  elseif take.loop then
    take.index = 1
  else
    state = "holding"
    take.holdLeft = ns.db.settings.holdEnd or 0
    ns.Fire("STATUS")
    return
  end
  ns.Engine:PrepareShot(take.list[take.index])
  runCurrent()
end

local function roll()
  ns.Overlay:HideCountdown()
  state = "rolling"
  if ns.db.settings.returnToStart then
    SaveView(ns.RETURN_VIEW_SLOT)
    take.savedReturn = true
  end
  runCurrent()
end

local lastStatus = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
  if not take then ticker:Hide() return end
  if state == "countdown" then
    take.elapsed = take.elapsed + elapsed
    if not take.prepared and take.elapsed >= take.prepAt then
      take.prepared = true
      ns.Engine:PrepareShot(take.list[1])
    end
    local left = take.countdown - take.elapsed
    if left <= 0 then
      roll()
    elseif take.showCountdown then
      ns.Overlay:ShowCountdown(left, take.label)
    end
  elseif state == "holding" then
    take.holdLeft = take.holdLeft - elapsed
    if take.holdLeft <= 0 then finish() end
  end
  lastStatus = lastStatus + elapsed
  if lastStatus > 0.1 then
    lastStatus = 0
    ns.Fire("STATUS")
  end
end)

function Director:Start(list, label)
  if not list or #list == 0 then return end
  if state ~= "idle" then finish() end
  cleanMode = false -- the take takes over the environment and restores it at the end
  local st = ns.db.settings
  take = { list = list, index = 1, label = label, loop = st.loop, elapsed = 0 }

  beginEnvironment()

  local settle = env.dynamicCamPaused and VIEW_SETTLE or 0
  if st.useMarkedView then
    if ns.db.hasMarkedView then
      SetView(ns.MARK_VIEW_SLOT)
      settle = VIEW_SETTLE
    else
      ns.Print("No start position marked yet, filming from the current camera.")
    end
  end
  local first = list[1]
  local prep = (first.zoomFrom or first.slideFrom) and PREP_TIME or 0
  take.prepAt = settle
  take.countdown = max(st.countdown or 0, settle + prep)
  take.showCountdown = (st.countdown or 0) > 0

  state = "countdown"
  ticker:Show()
  ns.Fire("STATUS")
end

function Director:Stop()
  if state == "idle" then
    ns.Engine:StopAll() -- also halts manual moves
    if cleanMode then self:ToggleCleanScreen() end
    return
  end
  ns.Engine:StopAll()
  finish()
end

function Director:IsBusy() return state ~= "idle" end

-- Clean screen without a take: hides the UI, letterbox, steady cam and so on,
-- for filming with the manual keys. Press again (or Stop) to bring it all back.
function Director:ToggleCleanScreen()
  if state ~= "idle" then return end
  if cleanMode then
    cleanMode = false
    endEnvironment()
  else
    cleanMode = true
    beginEnvironment()
  end
  ns.Fire("STATUS")
end

function Director:IsCleanScreen() return cleanMode end
function Director:GetState() return state end

function Director:PlayCurrent()
  local shot = ns.CopyTable(ns.db.current)
  self:Start({ shot }, shot.name or "Shot")
end

function Director:PlayPreset(name)
  local preset = ns.FindPreset(name)
  if not preset then
    ns.Print("No preset called \"%s\". Type /cine list to see them.", tostring(name))
    return
  end
  self:Start({ ns.CopyTable(preset) }, preset.name)
end

function Director:PlaySequence()
  local list, missing = {}, {}
  for _, name in ipairs(ns.db.sequence) do
    local preset = ns.FindPreset(name)
    if preset then
      table.insert(list, ns.CopyTable(preset))
    else
      table.insert(missing, name)
    end
  end
  if #missing > 0 then
    ns.Print("Skipping shots that no longer exist: %s", table.concat(missing, ", "))
  end
  if #list == 0 then
    ns.Print("The sequence is empty. Add shots to it in the panel (/cine).")
    return
  end
  self:Start(list, ("Sequence (%d shots)"):format(#list))
end

function Director:MarkStart()
  SaveView(ns.MARK_VIEW_SLOT)
  ns.db.hasMarkedView = true
  ns.db.settings.useMarkedView = true
  ns.Print("Start position marked. Every take now begins from here, so retakes match.")
  ns.Fire("SETTINGS_CHANGED")
end

function Director:GoToMark()
  if ns.db.hasMarkedView then SetView(ns.MARK_VIEW_SLOT) end
end

function Director:GetStatus()
  if state == "idle" then return cleanMode and "Clean screen (press the key again to leave)" or "Ready" end
  if state == "countdown" then
    return ("Starting in %.1f s"):format(max(0, take.countdown - take.elapsed))
  end
  if state == "holding" then return "Holding the last frame" end
  local t, duration, def = ns.Engine:GetProgress()
  if not t then return "Rolling" end
  local part = #take.list > 1 and ("  [%d/%d]"):format(take.index, #take.list) or ""
  return ("Rolling: %s  %.1f / %.1f s%s"):format(def.name or "Shot", math.min(t, duration), duration, part)
end

-- A loading screen ends the take; nothing sensible can continue across it.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LEAVING_WORLD")
events:SetScript("OnEvent", function()
  if state ~= "idle" then Director:Stop() end
end)
