-- ============================================================
--  ZHD | LinoriaLib Edition – Full Suite
--  Base logic: v38 (Da Hood / Bounty Hunter)
--  UI: LinoriaLib (purple theme)
--  Features: Dupe Guns, Rapid Fire, Kill Aura, Character Morph,
--            ESP, Aim Lock/Assist, Movement, Protection, etc.
--  Removed: ATM Farm, Waypoints, Auto Trigger / Spam Click
-- ============================================================

print("[ZHD] LinoriaLib Edition loading...")

-- ============================================================
--  SERVICES
-- ============================================================
local Players            = game:GetService("Players")
local RunService         = game:GetService("RunService")
local UserInputService   = game:GetService("UserInputService")
local StarterGui         = game:GetService("StarterGui")
local TextChatService    = game:GetService("TextChatService")
local Workspace          = game:GetService("Workspace")
local Lighting           = game:GetService("Lighting")
local TeleportService    = game:GetService("TeleportService")
local HttpService        = game:GetService("HttpService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local LocalPlayer        = Players.LocalPlayer

if _G.ZHD_Cleanup then pcall(_G.ZHD_Cleanup) end

-- ============================================================
--  LOAD LINORIA LIBRARY
-- ============================================================
local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/Library.lua"))()
local ThemeManager = loadstring(game:HttpGet("https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/addons/ThemeManager.lua"))()
local SaveManager = loadstring(game:HttpGet("https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/addons/SaveManager.lua"))()

-- ============================================================
--  THEME (purple / dark reference palette)
-- ============================================================
local Theme = {
    Main         = Color3.fromRGB(13, 13, 16),
    Background   = Color3.fromRGB(21, 21, 25),
    Outline      = Color3.fromRGB(48, 38, 63),
    Accent       = Color3.fromRGB(145, 70, 255),
    FontColor    = Color3.fromRGB(228, 228, 231),
    Button       = Color3.fromRGB(28, 28, 34),
    ButtonHover  = Color3.fromRGB(41, 35, 50),
}

pcall(function()
    Library:SetTheme(Theme)
end)

-- ============================================================
--  CORE STATE
-- ============================================================
local running     = true
local connections = {}
local threads     = {}

local function trackConn(c) table.insert(connections, c); return c end
local function trackThread(t) table.insert(threads, t); return t end

local function getCharacter(plr)
    plr = plr or LocalPlayer
    local char = plr.Character
    if char then
        local hrp = char:FindFirstChild("HumanoidRootPart")
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hrp and hum then return char, hrp, hum end
    end
    return nil
end

local function isPlayerKO(plr)
    local char = plr.Character
    if not char then return true end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum and hum.Health <= 0 then return true end
    local be = char:FindFirstChild("BodyEffects")
    if be then
        local ko = be:FindFirstChild("K.O")
        local dead = be:FindFirstChild("Dead")
        if (ko and ko.Value) or (dead and dead.Value) then return true end
    end
    return false
end

local function resolveBodyPart(char, hrp, wantedPart)
    if not char then return nil end
    local part = char:FindFirstChild(wantedPart)
    if part then return part end
    if wantedPart == "UpperTorso" or wantedPart == "LowerTorso" then
        part = char:FindFirstChild("Torso")
    end
    if not part and wantedPart == "Torso" then
        part = char:FindFirstChild("UpperTorso")
    end
    if not part then part = char:FindFirstChild("Head") end
    if not part then part = hrp end
    return part
end

-- ============================================================
--  FEATURE STATE
-- ============================================================
local ESPEnabled = false
local showBoxEnabled, showHealthEnabled, showArmorEnabled = true, true, true
local showNameEnabled, showDistanceEnabled, showSkeletonEnabled = true, true, true
local showTracersEnabled, showLookAtEnabled = true, true
local espUpdateRate = 30

local camlockEnabled = false
local lockMode = "Cam Lock"
local lockPartName = "Head"
local currentAimPart = "Head"
local fovEnabled, fovSize = false, 20
local ignoreWalls = false
local lockedTarget, assistLockedTarget = nil, nil
local assistRequireAim = true
local aimAssistStrength = (50 / 100) ^ 1.2 * 18
local humanizeEnabled, humanizeInterval, humanizeLastPick = false, 500, 0

local rapidFireEnabled, rapidFireIntervalMs = false, 5
local dupeGunsEnabled = false
local targetGunName = "[Revolver]"
local dupedTools = {}
local killAuraEnabled = false
local killAuraRange = 80
local killAuraIgnoreWalls = false

local speedEnabled, customSpeed = false, 16
local jumpEnabled, customJump = false, 50
local infJumpEnabled = false
local removeJumpCooldown = false
local removeSlowdowns = false
local noclipEnabled = false
local flyEnabled, flySpeed = false, 50
local voidHideEnabled, savedVoidCFrame = false, nil
local spinEnabled, spinSpeed = false, 180

local antiStompEnabled = false
local chatSpyEnabled = false
local autoTalkEnabled, autoTalkDelay = false, 5
local autoTalkCustom, autoTalkWordSet = "", "Toxic"

local bountyEnabled, autoTeleportBounty = false, false
local currentBountyTarget = nil

-- Team lists
local EnemiesSet, FriendsSet, ActiveTargets = {}, {}, {}
local EnemyNames, FriendNames, ESPSelectedNames = {}, {}, {}

local function isEnemy(plr) return EnemiesSet[plr] == true end
local function isFriend(plr) return FriendsSet[plr] == true end

local function rebuildActiveTargets()
    ActiveTargets = {}
    local function addSet(nameSet)
        for name in pairs(nameSet) do
            local plr = Players:FindFirstChild(name)
            if plr and plr ~= LocalPlayer then ActiveTargets[plr] = true end
        end
    end
    addSet(ESPSelectedNames); addSet(EnemyNames); addSet(FriendNames)
end

local function rebuildTeamSets()
    EnemiesSet, FriendsSet = {}, {}
    for name in pairs(EnemyNames) do
        local plr = Players:FindFirstChild(name)
        if plr then EnemiesSet[plr] = true end
    end
    for name in pairs(FriendNames) do
        local plr = Players:FindFirstChild(name)
        if plr then FriendsSet[plr] = true end
    end
    rebuildActiveTargets()
end

local function getPlayerList()
    local list, seen = {}, {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then table.insert(list, plr.Name); seen[plr.Name] = true end
    end
    for name in pairs(ESPSelectedNames) do
        if not seen[name] then table.insert(list, name); seen[name] = true end
    end
    for name in pairs(EnemyNames) do
        if not seen[name] then table.insert(list, name); seen[name] = true end
    end
    for name in pairs(FriendNames) do
        if not seen[name] then table.insert(list, name); seen[name] = true end
    end
    return list
end

-- ============================================================
--  RAYCAST & DRAWING CACHE
-- ============================================================
local _sharedRayParams = RaycastParams.new()
_sharedRayParams.FilterType = Enum.RaycastFilterType.Exclude

local function refreshRayFilter(cam)
    local filt = {}
    if LocalPlayer.Character then table.insert(filt, LocalPlayer.Character) end
    cam = cam or Workspace.CurrentCamera
    if cam then table.insert(filt, cam) end
    _sharedRayParams.FilterDescendantsInstances = filt
end
refreshRayFilter()

local DrawCache = setmetatable({}, {__mode = "k"})
local function sset(drawing, prop, val)
    local c = DrawCache[drawing]
    if not c then c = {}; DrawCache[drawing] = c end
    if c[prop] ~= val then c[prop] = val; drawing[prop] = val end
end

-- ============================================================
--  CREATE WINDOW
-- ============================================================
local Window = Library:CreateWindow({
    Title = "ZHD | Lockers Hood / Custom",
    Center = true,
    AutoShow = true,
    TabPadding = 8,
})

local Tabs = {
    Combat   = Window:AddTab("Combat"),
    Rage     = Window:AddTab("Rage"),
    Visuals  = Window:AddTab("Visuals"),
    Movement = Window:AddTab("Movement"),
    Misc     = Window:AddTab("Misc"),
    Settings = Window:AddTab("Settings"),
}

-- ============================================================
--  ESP LOGIC (same as v38)
-- ============================================================
local ESPData = {}
local PlayerCache = {}
local COLOR_ENEMY   = Color3.fromRGB(255, 45, 45)
local COLOR_FRIEND  = Color3.fromRGB(45, 255, 90)
local COLOR_NEUTRAL = Color3.fromRGB(190, 110, 255)
local COLOR_HP_HIGH, COLOR_HP_MED, COLOR_HP_LOW = Color3.fromRGB(0,255,0), Color3.fromRGB(255,255,0), Color3.fromRGB(255,0,0)

local _camPos, _camVP, _camCX = Vector3.zero, Vector2.zero, 0
local _frameVP = {}

local hasDrawingLine = pcall(function() return Drawing.new("Line") end)
local hasDrawingCircle = pcall(function() return Drawing.new("Circle") end)

local function getTeamColor(plr)
    if isEnemy(plr) then return COLOR_ENEMY end
    if isFriend(plr) then return COLOR_FRIEND end
    return COLOR_NEUTRAL
end

local function getTeamPrefix(plr)
    if isEnemy(plr) then return "[ENEMY] " end
    if isFriend(plr) then return "[FRIEND] " end
    return ""
end

local function projectPart(part, camera)
    if not part or not part.Parent then return nil end
    local cached = _frameVP[part]
    if cached ~= nil then
        if cached == false then return nil end
        return cached
    end
    local pos = camera:WorldToViewportPoint(part.Position)
    if pos.Z <= 0 then _frameVP[part] = false; return nil end
    local v = Vector2.new(pos.X, pos.Y)
    _frameVP[part] = v
    return v
end

local function buildBonesSafe(char, isR15)
    if isR15 then
        local head, upper, lower = char:FindFirstChild("Head"), char:FindFirstChild("UpperTorso"), char:FindFirstChild("LowerTorso")
        local lua, lla, lh = char:FindFirstChild("LeftUpperArm"), char:FindFirstChild("LeftLowerArm"), char:FindFirstChild("LeftHand")
        local rua, rla, rh = char:FindFirstChild("RightUpperArm"), char:FindFirstChild("RightLowerArm"), char:FindFirstChild("RightHand")
        local lul, lll, lf = char:FindFirstChild("LeftUpperLeg"), char:FindFirstChild("LeftLowerLeg"), char:FindFirstChild("LeftFoot")
        local rul, rll, rf = char:FindFirstChild("RightUpperLeg"), char:FindFirstChild("RightLowerLeg"), char:FindFirstChild("RightFoot")
        if not (head and upper and lower and lua and rua and lul and rul) then return nil end
        return {
            { head, upper }, { upper, lower },
            { upper, lua }, { lua, lla }, { lla, lh },
            { upper, rua }, { rua, rla }, { rla, rh },
            { lower, lul }, { lul, lll }, { lll, lf },
            { lower, rul }, { rul, rll }, { rll, rf },
        }
    else
        local head, torso = char:FindFirstChild("Head"), char:FindFirstChild("Torso")
        local la, ra = char:FindFirstChild("Left Arm"), char:FindFirstChild("Right Arm")
        local ll, rl = char:FindFirstChild("Left Leg"), char:FindFirstChild("Right Leg")
        if not (head and torso and la and ra and ll and rl) then return nil end
        return { { head, torso }, { torso, la }, { torso, ra }, { torso, ll }, { torso, rl } }
    end
end

local function createDrawings()
    local d = {}
    d.boxOutline = Drawing.new("Square"); d.boxOutline.Thickness = 3; d.boxOutline.Color = Color3.new(0,0,0); d.boxOutline.Filled = false
    d.box = Drawing.new("Square"); d.box.Thickness = 1.5; d.box.Filled = false
    d.hpBg = Drawing.new("Square"); d.hpBg.Color = Color3.new(0,0,0); d.hpBg.Filled = true
    d.hpFill = Drawing.new("Square"); d.hpFill.Filled = true
    d.apBg = Drawing.new("Square"); d.apBg.Color = Color3.new(0,0,0); d.apBg.Filled = true
    d.apFill = Drawing.new("Square"); d.apFill.Color = Color3.fromRGB(0, 180, 255); d.apFill.Filled = true
    d.name = Drawing.new("Text"); d.name.Size = 14; d.name.Center = true; d.name.Outline = true
    if hasDrawingLine then
        d.tracer = Drawing.new("Line"); d.tracer.Thickness = 1; d.tracer.Transparency = 0.5
        d.lookLine = Drawing.new("Line"); d.lookLine.Thickness = 2; d.lookLine.Color = Color3.fromRGB(255, 60, 200); d.lookLine.Transparency = 0.7
    end
    d.skel = {}
    return d
end

local function destroyDrawings(d)
    if not d then return end
    for _, obj in ipairs({ d.boxOutline, d.box, d.hpBg, d.hpFill, d.apBg, d.apFill, d.name, d.tracer, d.lookLine }) do
        if obj then pcall(function() obj:Remove() end) end
    end
    for _, line in ipairs(d.skel) do pcall(function() line:Remove() end) end
end

local function hideAllDrawings(d)
    if not d then return end
    for _, obj in ipairs({ d.boxOutline, d.box, d.hpBg, d.hpFill, d.apBg, d.apFill, d.name, d.tracer, d.lookLine }) do
        if obj then sset(obj, "Visible", false) end
    end
    for _, line in ipairs(d.skel) do sset(line, "Visible", false) end
end

local function getCache(plr)
    local char = plr.Character
    if not char then return nil end
    local c = PlayerCache[plr]
    if c and c.char ~= char then c = nil end
    if not c then
        c = { char = char, isR15 = char:FindFirstChild("UpperTorso") ~= nil }
        PlayerCache[plr] = c
    end
    if not c.hum or not c.hum.Parent then c.hum = char:FindFirstChildOfClass("Humanoid") end
    if not c.hrp or not c.hrp.Parent then c.hrp = char:FindFirstChild("HumanoidRootPart") end
    if not c.head or not c.head.Parent then c.head = char:FindFirstChild("Head") end
    if not c.bones then c.bones = buildBonesSafe(char, c.isR15) end
    if not c.armorRef or not c.armorRef.Parent then
        if not c.armorCheckAt or (tick() - c.armorCheckAt) > 2 then
            c.armorCheckAt = tick()
            local df = plr:FindFirstChild("DataFolder")
            local info = df and df:FindFirstChild("Information")
            c.armorRef = info and info:FindFirstChild("ArmorSave")
        end
    end
    return c
end

local function updatePlayerESP(plr, camera, camCF)
    local c = getCache(plr)
    if not c or not c.hrp or not c.head then
        local data = ESPData[plr]
        if data and data.drawings then hideAllDrawings(data.drawings) end
        return
    end
    local head, hrp = c.head, c.hrp
    local data = ESPData[plr]
    if not data then data = { drawings = createDrawings() }; ESPData[plr] = data end

    local headPos3 = head.Position
    local hp = c.hum and c.hum.Health or 0
    local armorVal = c.armorRef and c.armorRef.Value or 0
    if data.lastHeadPos == headPos3 and data.lastCamCF == camCF and data.lastHp == hp
        and data.lastArmor == armorVal and data.lastVisible ~= nil then
        return
    end
    data.lastHeadPos, data.lastCamCF, data.lastHp, data.lastArmor = headPos3, camCF, hp, armorVal

    local d = data.drawings
    local color = getTeamColor(plr)
    local headPos = projectPart(head, camera)
    if not headPos then hideAllDrawings(d); data.lastVisible = false; return end

    local feetV3 = camera:WorldToViewportPoint(hrp.Position - Vector3.new(0, 2.8, 0))
    if feetV3.Z <= 0 then hideAllDrawings(d); data.lastVisible = false; return end
    local feetPos = Vector2.new(feetV3.X, feetV3.Y)
    local boxHeight = math.abs(feetPos.Y - headPos.Y) * 1.1
    if boxHeight < 2 then hideAllDrawings(d); data.lastVisible = false; return end

    data.lastVisible = true
    local boxWidth = boxHeight * 0.55
    local boxX = headPos.X - boxWidth / 2
    local boxY = math.min(headPos.Y, feetPos.Y) - boxHeight * 0.05

    if showBoxEnabled then
        sset(d.boxOutline, "Position", Vector2.new(boxX - 1, boxY - 1))
        sset(d.boxOutline, "Size", Vector2.new(boxWidth + 2, boxHeight + 2))
        sset(d.boxOutline, "Visible", true)
        sset(d.box, "Position", Vector2.new(boxX, boxY))
        sset(d.box, "Size", Vector2.new(boxWidth, boxHeight))
        sset(d.box, "Color", color)
        sset(d.box, "Visible", true)
    else
        sset(d.boxOutline, "Visible", false); sset(d.box, "Visible", false)
    end

    if showHealthEnabled and c.hum then
        local ratio = math.clamp(hp / math.max(c.hum.MaxHealth, 1), 0, 1)
        local hpX = boxX - 6
        sset(d.hpBg, "Position", Vector2.new(hpX - 1, boxY - 1))
        sset(d.hpBg, "Size", Vector2.new(5, boxHeight + 2))
        sset(d.hpBg, "Visible", true)
        local fh = boxHeight * ratio
        sset(d.hpFill, "Position", Vector2.new(hpX, boxY + boxHeight - fh))
        sset(d.hpFill, "Size", Vector2.new(3, fh))
        sset(d.hpFill, "Color", (ratio > 0.5 and COLOR_HP_HIGH) or (ratio > 0.25 and COLOR_HP_MED) or COLOR_HP_LOW)
        sset(d.hpFill, "Visible", true)
    else
        sset(d.hpBg, "Visible", false); sset(d.hpFill, "Visible", false)
    end

    if showArmorEnabled and c.armorRef then
        local ratio = math.clamp(armorVal / 100, 0, 1)
        local apX = boxX - 11
        sset(d.apBg, "Position", Vector2.new(apX - 1, boxY - 1))
        sset(d.apBg, "Size", Vector2.new(5, boxHeight + 2))
        sset(d.apBg, "Visible", true)
        local fh = boxHeight * ratio
        sset(d.apFill, "Position", Vector2.new(apX, boxY + boxHeight - fh))
        sset(d.apFill, "Size", Vector2.new(3, fh))
        sset(d.apFill, "Visible", ratio > 0)
    else
        sset(d.apBg, "Visible", false); sset(d.apFill, "Visible", false)
    end

    if showNameEnabled then
        local dist = math.floor((_camPos - hrp.Position).Magnitude)
        local txt = getTeamPrefix(plr) .. plr.Name
        if showDistanceEnabled then txt = txt .. " [" .. dist .. "m]" end
        sset(d.name, "Text", txt)
        sset(d.name, "Position", Vector2.new(headPos.X, math.max(boxY - 16, 5)))
        sset(d.name, "Color", color)
        sset(d.name, "Visible", true)
    else
        sset(d.name, "Visible", false)
    end

    if showTracersEnabled and d.tracer then
        sset(d.tracer, "From", Vector2.new(_camCX, _camVP.Y))
        sset(d.tracer, "To", Vector2.new(boxX + boxWidth / 2, boxY + boxHeight))
        sset(d.tracer, "Color", color)
        sset(d.tracer, "Visible", true)
    elseif d.tracer then
        sset(d.tracer, "Visible", false)
    end

    if showLookAtEnabled and d.lookLine then
        local sp3 = camera:WorldToViewportPoint(head.Position + head.CFrame.LookVector * 6)
        if sp3.Z > 0 then
            sset(d.lookLine, "From", headPos)
            sset(d.lookLine, "To", Vector2.new(sp3.X, sp3.Y))
            sset(d.lookLine, "Visible", true)
        else
            sset(d.lookLine, "Visible", false)
        end
    elseif d.lookLine then
        sset(d.lookLine, "Visible", false)
    end

    if showSkeletonEnabled and hasDrawingLine and boxHeight >= 40 and c.bones then
        for i, pair in ipairs(c.bones) do
            local line = d.skel[i]
            if not line then
                line = Drawing.new("Line"); line.Thickness = 1.5; line.Transparency = 0.9
                d.skel[i] = line
            end
            local p1, p2 = projectPart(pair[1], camera), projectPart(pair[2], camera)
            if p1 and p2 then
                sset(line, "From", p1); sset(line, "To", p2)
                sset(line, "Color", color); sset(line, "Visible", true)
            else
                sset(line, "Visible", false)
            end
        end
        for i = #c.bones + 1, #d.skel do sset(d.skel[i], "Visible", false) end
    else
        for _, line in ipairs(d.skel) do sset(line, "Visible", false) end
    end
end

local lastESPUpdate = 0
trackConn(RunService.RenderStepped:Connect(function()
    if not ESPEnabled then return end
    local now = tick()
    if now - lastESPUpdate < (1 / espUpdateRate) then return end
    lastESPUpdate = now
    local camera = Workspace.CurrentCamera
    if not camera then return end
    _camPos = camera.CFrame.Position
    _camVP = camera.ViewportSize
    _camCX = _camVP.X / 2
    if table.clear then table.clear(_frameVP) else _frameVP = {} end
    local camCF = camera.CFrame
    for plr in pairs(ActiveTargets) do
        if plr.Parent then updatePlayerESP(plr, camera, camCF) end
    end
    local toRemove
    for plr in pairs(ESPData) do
        if not ActiveTargets[plr] then
            toRemove = toRemove or {}; table.insert(toRemove, plr)
        end
    end
    if toRemove then
        for _, plr in ipairs(toRemove) do
            local data = ESPData[plr]
            if data and data.drawings then destroyDrawings(data.drawings) end
            ESPData[plr] = nil; PlayerCache[plr] = nil
        end
    end
end))

-- ============================================================
--  COMBAT LOGIC
-- ============================================================
local FovCircle = nil
local HUMANIZE_PARTS = {
    { name = "Head", weight = 35 }, { name = "UpperTorso", weight = 25 },
    { name = "LowerTorso", weight = 15 }, { name = "Torso", weight = 10 },
    { name = "LeftArm", weight = 5 }, { name = "RightArm", weight = 5 },
    { name = "LeftLeg", weight = 2.5 }, { name = "RightLeg", weight = 2.5 },
}

local function pickWeightedPart()
    local total = 0
    for _, p in ipairs(HUMANIZE_PARTS) do total = total + p.weight end
    local roll = math.random() * total
    local accum = 0
    for _, p in ipairs(HUMANIZE_PARTS) do
        accum = accum + p.weight
        if roll <= accum then return p.name end
    end
    return "Head"
end

local function forceReleaseTarget()
    lockedTarget = nil; assistLockedTarget = nil; currentAimPart = lockPartName
end

local function fireWeaponFast()
    local char = LocalPlayer.Character
    if char then
        for _, c in ipairs(char:GetChildren()) do
            if c:IsA("Tool") then pcall(function() c:Activate() end) end
        end
    end
    pcall(function()
        if mouse1click then
            mouse1click()
        elseif mouse1press and mouse1release then
            mouse1press(); mouse1release()
        else
            local m = LocalPlayer:GetMouse()
            VirtualInputManager:SendMouseButtonEvent(m.X, m.Y, 0, true, game, 0)
            VirtualInputManager:SendMouseButtonEvent(m.X, m.Y, 0, false, game, 0)
        end
    end)
end

local function findNearestTargetInRange(maxDist, checkWalls)
    local Camera = Workspace.CurrentCamera
    if not Camera then return nil end
    refreshRayFilter(Camera)
    local char, hrp = getCharacter(LocalPlayer)
    if not char or not hrp then return nil end
    local origin = Camera.CFrame.Position
    local best, bestDist = nil, maxDist
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and not isPlayerKO(plr) then
            local tChar, tHrp = getCharacter(plr)
            if tChar and tHrp then
                local dist = (tHrp.Position - hrp.Position).Magnitude
                if dist <= bestDist then
                    local tPart = resolveBodyPart(tChar, tHrp, currentAimPart) or tHrp
                    if tPart then
                        local visible = not checkWalls
                        if checkWalls then
                            local dir = tPart.Position - origin
                            local res = Workspace:Raycast(origin, dir, _sharedRayParams)
                            visible = (res == nil) or res.Instance:IsDescendantOf(tChar)
                        end
                        if visible then
                            best = { plr = plr, part = tPart, char = tChar, hrp = tHrp }
                            bestDist = dist
                        end
                    end
                end
            end
        end
    end
    return best
end

-- Dupe Guns
local function findGunTemplate()
    local char = LocalPlayer.Character
    if char then
        for _, c in ipairs(char:GetChildren()) do
            if c:IsA("Tool") and (c.Name == targetGunName or string.find(c.Name, "Revolver", 1, true)) then
                return c
            end
        end
    end
    local bp = LocalPlayer:FindFirstChild("Backpack")
    if bp then
        for _, c in ipairs(bp:GetChildren()) do
            if c:IsA("Tool") and (c.Name == targetGunName or string.find(c.Name, "Revolver", 1, true)) then
                return c
            end
        end
    end
    return nil
end

trackThread(task.spawn(function()
    while running do
        if dupeGunsEnabled then
            local char = LocalPlayer.Character
            local template = findGunTemplate()
            if char and template and #dupedTools < 40 then
                local clone = template:Clone()
                clone.Name = targetGunName
                clone.Parent = char
                table.insert(dupedTools, clone)
                pcall(function()
                    if char:FindFirstChildOfClass("Humanoid") then
                        char.Humanoid:EquipTool(template)
                    end
                end)
            end
            task.wait(0.12)
        else
            task.wait(0.1)
        end
    end
end))

-- Rapid Fire
trackThread(task.spawn(function()
    while running do
        if rapidFireEnabled then
            fireWeaponFast()
            task.wait(math.max(rapidFireIntervalMs, 1) / 1000)
        else
            task.wait(0.05)
        end
    end
end))

-- Kill Aura
trackConn(RunService.Heartbeat:Connect(function()
    if not killAuraEnabled then return end
    local target = findNearestTargetInRange(killAuraRange, not killAuraIgnoreWalls)
    if target then
        local Camera = Workspace.CurrentCamera
        if Camera then Camera.CFrame = CFrame.lookAt(Camera.CFrame.Position, target.part.Position) end
        fireWeaponFast()
    end
end))

-- Camlock / Aim Assist
local lastFrameTime = tick()
local function updateCamera()
    local now = tick()
    local dt = math.clamp(now - lastFrameTime, 0.001, 0.1)
    lastFrameTime = now
    local Camera = Workspace.CurrentCamera
    if not Camera then return end
    if not camlockEnabled then lockedTarget = nil; assistLockedTarget = nil; return end
    if UserInputService:GetFocusedTextBox() then return end

    if humanizeEnabled then
        if now * 1000 - humanizeLastPick >= humanizeInterval then
            currentAimPart = pickWeightedPart()
            humanizeLastPick = now * 1000
        end
    else
        currentAimPart = lockPartName
    end

    local isAiming = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)

    if lockMode == "Cam Lock" then
        assistLockedTarget = nil
        if lockedTarget then
            local char, hrp = getCharacter(lockedTarget)
            if not char or not hrp or isPlayerKO(lockedTarget) or lockedTarget.Parent == nil then lockedTarget = nil end
        end
        if not lockedTarget and isAiming then
            local best = findNearestTargetInRange(500, not ignoreWalls)
            if best then lockedTarget = best.plr end
        end
        if lockedTarget and isAiming then
            local char, hrp = getCharacter(lockedTarget)
            if char and hrp then
                local part = resolveBodyPart(char, hrp, currentAimPart)
                if part then Camera.CFrame = CFrame.lookAt(Camera.CFrame.Position, part.Position) end
            end
        end
    else
        lockedTarget = assistLockedTarget
        local canPull = (not assistRequireAim) or isAiming
        if assistLockedTarget then
            local char, hrp = getCharacter(assistLockedTarget)
            if not char or not hrp or isPlayerKO(assistLockedTarget) or assistLockedTarget.Parent == nil then
                assistLockedTarget = nil; lockedTarget = nil
            end
        end
        if not assistLockedTarget and canPull then
            local best = findNearestTargetInRange(500, not ignoreWalls)
            if best then assistLockedTarget = best.plr; lockedTarget = assistLockedTarget end
        end
        if canPull and assistLockedTarget then
            local char, hrp = getCharacter(assistLockedTarget)
            if char and hrp then
                local part = resolveBodyPart(char, hrp, currentAimPart)
                if part then
                    local dir = part.Position - Camera.CFrame.Position
                    if dir.Magnitude > 0.01 then
                        local curLook = Camera.CFrame.LookVector
                        local targetLook = dir.Unit
                        local angleErr = math.acos(math.clamp(curLook:Dot(targetLook), -1, 1))
                        if angleErr > 0.0001 then
                            local corr = math.min(angleErr * aimAssistStrength * dt, angleErr * 0.65)
                            local axis = curLook:Cross(targetLook)
                            if axis.Magnitude > 0.001 then
                                local newLook = (CFrame.fromAxisAngle(axis.Unit, corr) * curLook).Unit
                                Camera.CFrame = CFrame.lookAt(Camera.CFrame.Position, Camera.CFrame.Position + newLook)
                            end
                        end
                    end
                end
            end
        end
    end
end
RunService:BindToRenderStep("ZHD_Camlock", Enum.RenderPriority.Camera.Value + 1, updateCamera)

trackConn(RunService.RenderStepped:Connect(function()
    local Camera = Workspace.CurrentCamera
    if not Camera then return end
    if fovEnabled and hasDrawingCircle then
        if not FovCircle then
            FovCircle = Drawing.new("Circle")
            FovCircle.Color = Color3.fromRGB(255, 255, 255)
            FovCircle.Thickness = 1; FovCircle.Filled = false
            FovCircle.Transparency = 0.5; FovCircle.NumSides = 64
        end
        FovCircle.Position = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
        FovCircle.Radius = fovSize
        FovCircle.Visible = true
    elseif FovCircle and FovCircle.Visible then
        FovCircle.Visible = false
    end
end))

-- ============================================================
--  MOVEMENT LOGIC
-- ============================================================
local highFriction = PhysicalProperties.new(0.7, 5, 0.5, 1, 1)
local flyConn = nil

local function toggleFly(state)
    flyEnabled = state
    local char, hrp = getCharacter(LocalPlayer)
    if not char or not hrp then return end
    if state then
        local bv = hrp:FindFirstChild("ZHD_Fly") or Instance.new("BodyVelocity", hrp)
        bv.Name = "ZHD_Fly"; bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
        if flyConn then flyConn:Disconnect() end
        flyConn = trackConn(RunService.RenderStepped:Connect(function()
            local c, h = getCharacter(LocalPlayer)
            if not c or not h or not flyEnabled then return end
            local b = h:FindFirstChild("ZHD_Fly"); if not b then return end
            local moveDir = Vector3.zero
            local cam = Workspace.CurrentCamera
            if cam then
                if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir = moveDir + cam.CFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir = moveDir - cam.CFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir = moveDir - cam.CFrame.RightVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir = moveDir + cam.CFrame.RightVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDir = moveDir + Vector3.new(0, 1, 0) end
                if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then moveDir = moveDir - Vector3.new(0, 1, 0) end
            end
            b.Velocity = moveDir.Magnitude > 0 and (moveDir.Unit * flySpeed) or Vector3.zero
        end))
    else
        if flyConn then flyConn:Disconnect(); flyConn = nil end
        local b = hrp:FindFirstChild("ZHD_Fly"); if b then b:Destroy() end
    end
end

local function setVoidHide(state)
    voidHideEnabled = state
    local char, hrp = getCharacter(LocalPlayer)
    if not char or not hrp then return end
    if state then
        savedVoidCFrame = hrp.CFrame
        hrp.Anchored = true; hrp.CanCollide = false
        hrp.CFrame = CFrame.new(0, 45000, 0)
        Library:Notify("Void Hide ON (safe position)", 3)
    else
        if savedVoidCFrame then hrp.CFrame = savedVoidCFrame + Vector3.new(0, 3, 0) end
        hrp.Anchored = false; hrp.CanCollide = true
        Library:Notify("Void Hide OFF", 3)
    end
end

trackConn(RunService.Heartbeat:Connect(function()
    local char, hrp, hum = getCharacter(LocalPlayer)
    if not char or not hrp or not hum then return end
    if speedEnabled then
        hum.WalkSpeed = customSpeed
        if hrp.CustomPhysicalProperties ~= highFriction then hrp.CustomPhysicalProperties = highFriction end
    end
    if jumpEnabled then
        if not hum.UseJumpPower then hum.UseJumpPower = true end
        hum.JumpPower = customJump
    end
    if removeSlowdowns then
        local targetSpeed = speedEnabled and customSpeed or 16
        if hum.WalkSpeed < targetSpeed and hum.WalkSpeed > 0 then hum.WalkSpeed = targetSpeed end
    end
    if spinEnabled then
        local dt = 1 / 60
        hrp.CFrame = hrp.CFrame * CFrame.Angles(0, math.rad(spinSpeed * dt), 0)
    end
end))

trackConn(RunService.Stepped:Connect(function()
    if noclipEnabled then
        local char = LocalPlayer.Character
        if char then
            for _, v in ipairs(char:GetDescendants()) do
                if v:IsA("BasePart") and v.CanCollide then v.CanCollide = false end
            end
        end
    end
end))

trackConn(UserInputService.JumpRequest:Connect(function()
    if infJumpEnabled or removeJumpCooldown then
        local _, _, hum = getCharacter(LocalPlayer)
        if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
    end
end))

-- ============================================================
--  MISC LOGIC
-- ============================================================
trackConn(RunService.Heartbeat:Connect(function()
    if not antiStompEnabled then return end
    local char, hrp, hum = getCharacter(LocalPlayer)
    if not char or not hrp or not hum then return end
    local be = char:FindFirstChild("BodyEffects")
    local isKO = be and be:FindFirstChild("K.O") and be["K.O"].Value
    local isDead = be and be:FindFirstChild("Dead") and be["Dead"].Value
    if isKO or isDead or hum.Health <= 0 then
        hrp.CFrame = CFrame.new(0, -5000, 0)
        hrp.Anchored = true; hrp.CanCollide = false
        hum.Health = 0
    end
end))

local function applyGodmode()
    local char = LocalPlayer.Character
    if not char then Library:Notify("No character", 3); return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    pcall(function() hum.Health = 0 end)
    local newChar = LocalPlayer.CharacterAdded:Wait()
    task.wait(0.3)
    local rc = newChar:FindFirstChild("RagdollConstraints")
    if rc then rc:Destroy() end
    local spoof = Instance.new("Folder", newChar)
    spoof.Name = "FULLY_LOADED_CHAR"
    Library:Notify("Godmode attempted", 3)
end

local function hookChatted(plr)
    plr.Chatted:Connect(function(msg)
        if chatSpyEnabled then
            print("[ChatSpy] " .. plr.Name .. ": " .. tostring(msg))
        end
    end)
end
for _, plr in ipairs(Players:GetPlayers()) do hookChatted(plr) end
trackConn(Players.PlayerAdded:Connect(hookChatted))

trackThread(task.spawn(function()
    local toxicWords = { "ez", "noob", "gg", "trash", "stop crying" }
    while running do
        if autoTalkEnabled and LocalPlayer.Character then
            local msg = autoTalkWordSet == "Custom" and autoTalkCustom or toxicWords[math.random(#toxicWords)]
            if msg and msg ~= "" then
                pcall(function()
                    if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
                        TextChatService.ChatInputBarConfiguration.TargetTextChannel:SendAsync(msg)
                    else
                        game:GetService("ReplicatedStorage").DefaultChatSystemChatEvents.SayMessageRequest:FireServer(msg, "All")
                    end
                end)
            end
            task.wait(math.max(autoTalkDelay, 1))
        else
            task.wait(0.5)
        end
    end
end))

-- Shop teleports
local shopItems = {}
local function scanShopItems()
    shopItems = {}
    local ignored = Workspace:FindFirstChild("Ignored")
    local shop = ignored and ignored:FindFirstChild("Shop")
    if not shop then return end
    for _, desc in ipairs(shop:GetDescendants()) do
        if desc:IsA("BasePart") or desc:IsA("Model") then
            local name = desc.Name
            if name and name ~= "" and not shopItems[name] then
                local pos = desc:IsA("Model") and desc:GetPivot().Position or desc.Position
                shopItems[name] = pos
            end
        end
    end
end
scanShopItems()

local function tpToShopItem(keyword)
    if not keyword or keyword == "" then return end
    local bestName, bestPos
    for name, pos in pairs(shopItems) do
        if string.find(string.lower(name), string.lower(keyword), 1, true) then
            bestName, bestPos = name, pos; break
        end
    end
    if not bestPos then
        scanShopItems()
        for name, pos in pairs(shopItems) do
            if string.find(string.lower(name), string.lower(keyword), 1, true) then
                bestName, bestPos = name, pos; break
            end
        end
    end
    if bestPos then
        local _, hrp = getCharacter(LocalPlayer)
        if hrp then
            hrp.CFrame = CFrame.new(bestPos + Vector3.new(0, 3, 0))
            Library:Notify("TP: " .. tostring(bestName), 3)
        end
    else
        Library:Notify("Shop item not found: " .. tostring(keyword), 3)
    end
end

local function applyMuscle(val)
    local char = LocalPlayer.Character; if not char then return end
    local be = char:FindFirstChild("BodyEffects")
    local muscle = be and be:FindFirstChild("Muscle")
    if muscle then pcall(function() muscle.Value = tonumber(val) or 100 end) end
    Library:Notify("Muscle set to " .. tostring(val), 3)
end

local function applyWanted(val)
    local char = LocalPlayer.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return end
    local hrp = char.HumanoidRootPart
    local tag = hrp:FindFirstChild("WantedTag") or Instance.new("BoolValue", hrp)
    tag.Name = "WantedTag"; tag.Value = true
    local df = LocalPlayer:FindFirstChild("DataFolder")
    if df then
        local info = df:FindFirstChild("Information")
        if info then
            local w = info:FindFirstChild("Wanted") or Instance.new("NumberValue", info)
            w.Name = "Wanted"; w.Value = tonumber(val) or 9e9
        end
    end
    Library:Notify("Wanted set to: " .. tostring(val), 3)
end

trackConn(RunService.Heartbeat:Connect(function()
    if not bountyEnabled then return end
    local found = nil
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local char, hrp = getCharacter(plr)
            if char and hrp and hrp:FindFirstChild("WantedTag") and not isPlayerKO(plr) then
                found = plr; break
            end
        end
    end
    currentBountyTarget = found
    if found and autoTeleportBounty then
        local myChar, myHRP = getCharacter(LocalPlayer)
        local targetChar, targetHRP = getCharacter(found)
        if myChar and myHRP and targetChar and targetHRP then
            myHRP.CFrame = CFrame.lookAt(targetHRP.Position + Vector3.new(0, 3, 0), targetHRP.Position)
        end
    end
end))

-- ============================================================
--  CHARACTER MORPH
-- ============================================================
local function clearAppearance(char)
    for _, v in ipairs(char:GetChildren()) do
        if v:IsA("Accessory") or v:IsA("Shirt") or v:IsA("Pants")
            or v:IsA("ShirtGraphic") or v:IsA("BodyColors") then
            pcall(function() v:Destroy() end)
        end
    end
end

local function morphToPlayer(target)
    local localChar = LocalPlayer.Character
    local targetChar = target and target.Character
    if not localChar or not targetChar then
        Library:Notify("Character not ready", 3)
        return
    end
    clearAppearance(localChar)
    local targetColors = targetChar:FindFirstChildOfClass("BodyColors")
    if targetColors then
        local clone = targetColors:Clone()
        clone.Parent = localChar
    end
    for _, v in ipairs(targetChar:GetChildren()) do
        if v:IsA("Accessory") or v:IsA("Shirt") or v:IsA("Pants") or v:IsA("ShirtGraphic") then
            local clone = v:Clone()
            clone.Parent = localChar
        end
    end
    for _, part in ipairs(localChar:GetChildren()) do
        if part:IsA("BasePart") then
            local tp = targetChar:FindFirstChild(part.Name)
            if tp and tp:IsA("BasePart") then
                pcall(function()
                    part.Color = tp.Color
                    part.Material = tp.Material
                end)
            end
        end
    end
    local targetHead = targetChar:FindFirstChild("Head")
    local localHead = localChar:FindFirstChild("Head")
    if targetHead and localHead then
        local targetMesh = targetHead:FindFirstChildOfClass("SpecialMesh")
        local localMesh = localHead:FindFirstChildOfClass("SpecialMesh")
        if targetMesh then
            if not localMesh then localMesh = Instance.new("SpecialMesh", localHead) end
            pcall(function()
                localMesh.MeshId = targetMesh.MeshId
                localMesh.TextureId = targetMesh.TextureId
                localMesh.Scale = targetMesh.Scale
            end)
        elseif localMesh then
            pcall(function() localMesh:Destroy() end)
        end
        local targetFace = targetHead:FindFirstChildOfClass("Decal")
        local localFace = localHead:FindFirstChildOfClass("Decal")
        if targetFace then
            if not localFace then localFace = Instance.new("Decal", localHead) end
            pcall(function()
                localFace.Texture = targetFace.Texture
                localFace.Face = targetFace.Face
            end)
        end
    end
    Library:Notify("Morphed into " .. target.Name, 3)
end

-- ============================================================
--  UI: COMBAT TAB
-- ============================================================
local CombatGroup = Tabs.Combat:AddLeftGroupbox("Aim Lock")
CombatGroup:AddDropdown("LockMode", {
    Values = { "Cam Lock", "Aim Assist" },
    Default = 1,
    Multi = false,
}, function(v) lockMode = v; forceReleaseTarget() end)
CombatGroup:AddToggle("CamlockEnabled", {
    Text = "Enable Aim Lock [Q]",
    Default = false,
}, function(v) camlockEnabled = v; if not v then forceReleaseTarget() end end)
CombatGroup:AddSlider("AimAssistStrength", {
    Text = "Aim Assist Strength",
    Min = 1, Max = 100, Default = 50, Rounding = 1,
}, function(v) aimAssistStrength = (v / 100) ^ 1.2 * 18 end)
CombatGroup:AddToggle("AssistRequireAim", {
    Text = "Require RMB for Aim Assist",
    Default = true,
}, function(v) assistRequireAim = v end)
CombatGroup:AddDropdown("LockPart", {
    Values = { "Head","HumanoidRootPart","UpperTorso","LowerTorso","Torso","LeftArm","RightArm","LeftLeg","RightLeg" },
    Default = 1,
    Multi = false,
}, function(v)
    lockPartName = v
    if not humanizeEnabled then currentAimPart = lockPartName end
end)
CombatGroup:AddToggle("IgnoreWalls", {
    Text = "Ignore Walls",
    Default = false,
}, function(v) ignoreWalls = v end)
CombatGroup:AddToggle("HumanizeEnabled", {
    Text = "Humanize Aim",
    Default = false,
}, function(v)
    humanizeEnabled = v
    if v then currentAimPart = pickWeightedPart(); humanizeLastPick = tick() * 1000
    else currentAimPart = lockPartName end
end)
CombatGroup:AddSlider("HumanizeInterval", {
    Text = "Humanize Re-pick (ms)",
    Min = 100, Max = 3000, Default = 500, Rounding = 50,
}, function(v) humanizeInterval = v end)
CombatGroup:AddButton("Force Release Target [F]", function()
    forceReleaseTarget(); Library:Notify("Target released", 3)
end)

local FOVGroup = Tabs.Combat:AddLeftGroupbox("FOV & Rapid Fire")
FOVGroup:AddToggle("FOVEnabled", {
    Text = "Show FOV Circle",
    Default = false,
}, function(v) fovEnabled = v; if not v and FovCircle then FovCircle.Visible = false end end)
FOVGroup:AddSlider("FOVSize", {
    Text = "FOV Size (Radius)",
    Min = 20, Max = 500, Default = 20, Rounding = 1,
}, function(v) fovSize = v end)
FOVGroup:AddToggle("RapidFireEnabled", {
    Text = "Rapid Fire [R]",
    Default = false,
}, function(v)
    rapidFireEnabled = v
    Library:Notify(v and "Rapid Fire ON" or "Rapid Fire OFF", 3)
end)
FOVGroup:AddSlider("RapidFireInterval", {
    Text = "Rapid Fire Interval (ms)",
    Min = 1, Max = 50, Default = 5, Rounding = 1,
}, function(v) rapidFireIntervalMs = v end)

local DupeGroup = Tabs.Combat:AddRightGroupbox("Dupe Guns")
DupeGroup:AddInput("DupeGunName", {
    Text = "Gun Name",
    Default = "[Revolver]",
    Placeholder = "[Revolver]",
}, function(v) if v ~= "" then targetGunName = v end end)
DupeGroup:AddToggle("DupeEnabled", {
    Text = "Dupe Guns (Start/Stop)",
    Default = false,
}, function(v)
    dupeGunsEnabled = v
    Library:Notify(v and ("Duping " .. targetGunName) or "Stopped duping", 3)
end)
DupeGroup:AddButton("Clear Duped Guns", function()
    for _, t in ipairs(dupedTools) do
        if t and t.Parent then pcall(function() t:Destroy() end) end
    end
    dupedTools = {}; Library:Notify("Cleared duped guns", 3)
end)

local TeamGroup = Tabs.Combat:AddRightGroupbox("Team Lists")
TeamGroup:AddDropdown("Enemies", {
    Values = getPlayerList(),
    Default = {},
    Multi = true,
}, function(opts)
    EnemyNames = {}
    for _, n in ipairs(opts) do EnemyNames[n] = true; FriendNames[n] = nil end
    rebuildTeamSets()
end)
TeamGroup:AddDropdown("Friends", {
    Values = getPlayerList(),
    Default = {},
    Multi = true,
}, function(opts)
    FriendNames = {}
    for _, n in ipairs(opts) do FriendNames[n] = true; EnemyNames[n] = nil end
    rebuildTeamSets()
end)
TeamGroup:AddDropdown("ESPTargets", {
    Values = getPlayerList(),
    Default = {},
    Multi = true,
}, function(opts)
    ESPSelectedNames = {}
    for _, n in ipairs(opts) do ESPSelectedNames[n] = true end
    rebuildTeamSets()
end)

-- ============================================================
--  UI: RAGE TAB
-- ============================================================
local KillAuraGroup = Tabs.Rage:AddLeftGroupbox("Kill Aura")
KillAuraGroup:AddToggle("KillAuraEnabled", {
    Text = "Enable Kill Aura [K]",
    Default = false,
}, function(v)
    killAuraEnabled = v
    Library:Notify(v and "Kill Aura ON" or "Kill Aura OFF", 3)
end)
KillAuraGroup:AddSlider("KillAuraRange", {
    Text = "Kill Aura Range",
    Min = 10, Max = 500, Default = 80, Rounding = 1,
}, function(v) killAuraRange = v end)
KillAuraGroup:AddToggle("KillAuraIgnoreWalls", {
    Text = "Ignore Walls",
    Default = false,
}, function(v) killAuraIgnoreWalls = v end)

local FunGroup = Tabs.Rage:AddLeftGroupbox("Fun Exploits")
FunGroup:AddSlider("MuscleValue", {
    Text = "Muscle Value",
    Min = 1, Max = 100000, Default = 100, Rounding = 1,
}, function(v) end)
FunGroup:AddButton("Apply Muscle", function()
    applyMuscle(100)
end)
FunGroup:AddInput("WantedValue", {
    Text = "Wanted Value",
    Default = "9e9",
    Placeholder = "9e9",
}, function(v) end)
FunGroup:AddButton("Apply Wanted", function()
    applyWanted("9e9")
end)
FunGroup:AddButton("Inf Armor / Refill", function()
    local char = LocalPlayer.Character
    if char then
        local be = char:FindFirstChild("BodyEffects")
        if be then
            for _, name in ipairs({ "Armor", "ArmorSave" }) do
                local v = be:FindFirstChild(name)
                if v and v:IsA("ValueBase") then pcall(function() v.Value = 100 end) end
            end
        end
    end
    Library:Notify("Armor refilled", 3)
end)

-- ============================================================
--  UI: VISUALS TAB
-- ============================================================
local ESPGroup = Tabs.Visuals:AddLeftGroupbox("ESP")
ESPGroup:AddToggle("ESPEnabled", {
    Text = "Enable ESP",
    Default = false,
}, function(v)
    ESPEnabled = v
    if not v then
        for plr, data in pairs(ESPData) do
            if data.drawings then destroyDrawings(data.drawings) end
        end
        ESPData = {}
    end
end)
ESPGroup:AddToggle("ShowBox", { Text = "Show Box", Default = true }, function(v) showBoxEnabled = v end)
ESPGroup:AddToggle("ShowHealth", { Text = "Show Health Bar", Default = true }, function(v) showHealthEnabled = v end)
ESPGroup:AddToggle("ShowArmor", { Text = "Show Armor Bar", Default = true }, function(v) showArmorEnabled = v end)
ESPGroup:AddToggle("ShowName", { Text = "Show Name & Distance", Default = true }, function(v)
    showNameEnabled = v; showDistanceEnabled = v
end)
ESPGroup:AddToggle("ShowSkeleton", { Text = "Show Skeleton", Default = true }, function(v) showSkeletonEnabled = v end)
ESPGroup:AddToggle("ShowTracers", { Text = "Show Tracers", Default = true }, function(v) showTracersEnabled = v end)
ESPGroup:AddToggle("ShowLookAt", { Text = "Show Look-At Line", Default = true }, function(v) showLookAtEnabled = v end)
ESPGroup:AddSlider("UpdateRate", {
    Text = "ESP Update Rate",
    Min = 15, Max = 60, Default = 30, Rounding = 5,
}, function(v) espUpdateRate = v end)

local PerfGroup = Tabs.Visuals:AddRightGroupbox("Performance")
PerfGroup:AddToggle("FPSBoost", {
    Text = "FPS Boost",
    Default = false,
}, function(v) pcall(function() setfpscap(v and 9999 or 60) end) end)
PerfGroup:AddSlider("FPSCap", {
    Text = "FPS Cap",
    Min = 60, Max = 9999, Default = 9999, Rounding = 60,
}, function(v) pcall(function() setfpscap(v) end) end)
PerfGroup:AddToggle("DisableLighting", {
    Text = "Disable Heavy Lighting",
    Default = false,
}, function(v)
    local names = {"BloomEffect","BlurEffect","SunRaysEffect","DepthOfFieldEffect"}
    for _, n in ipairs(names) do
        local eff = Lighting:FindFirstChildOfClass(n)
        if eff then pcall(function() eff.Enabled = not v end) end
    end
end)

-- ============================================================
--  UI: MOVEMENT TAB
-- ============================================================
local SpeedGroup = Tabs.Movement:AddLeftGroupbox("Speed & Jump")
SpeedGroup:AddToggle("SpeedEnabled", { Text = "Enable Custom Speed", Default = false }, function(v) speedEnabled = v end)
SpeedGroup:AddSlider("SpeedValue", {
    Text = "Walk Speed",
    Min = 16, Max = 300, Default = 16, Rounding = 1,
}, function(v) customSpeed = v end)
SpeedGroup:AddToggle("JumpEnabled", { Text = "Enable Custom Jump", Default = false }, function(v) jumpEnabled = v end)
SpeedGroup:AddSlider("JumpValue", {
    Text = "Jump Power",
    Min = 50, Max = 500, Default = 50, Rounding = 1,
}, function(v) customJump = v end)
SpeedGroup:AddToggle("InfJumpEnabled", { Text = "Infinite Jump", Default = false }, function(v) infJumpEnabled = v end)
SpeedGroup:AddToggle("RemoveJumpCooldown", { Text = "Remove Jump Cooldown", Default = false }, function(v) removeJumpCooldown = v end)
SpeedGroup:AddToggle("RemoveSlowdowns", { Text = "Remove Slowdowns", Default = false }, function(v) removeSlowdowns = v end)

local VoidGroup = Tabs.Movement:AddLeftGroupbox("Void & Spin")
VoidGroup:AddToggle("VoidHideEnabled", {
    Text = "Void Hide (Safe) [V]",
    Default = false,
}, function(v) setVoidHide(v) end)
VoidGroup:AddToggle("SpinEnabled", { Text = "Spin", Default = false }, function(v) spinEnabled = v end)
VoidGroup:AddSlider("SpinSpeed", {
    Text = "Spin Speed",
    Min = 10, Max = 1000, Default = 180, Rounding = 10,
}, function(v) spinSpeed = v end)

local FlyGroup = Tabs.Movement:AddRightGroupbox("Fly & Noclip")
FlyGroup:AddToggle("FlyEnabled", {
    Text = "Enable Fly (WASD + Space/Shift)",
    Default = false,
}, function(v) toggleFly(v) end)
FlyGroup:AddSlider("FlySpeed", {
    Text = "Fly Speed",
    Min = 10, Max = 250, Default = 50, Rounding = 1,
}, function(v) flySpeed = v end)
FlyGroup:AddToggle("NoclipEnabled", { Text = "Noclip", Default = false }, function(v) noclipEnabled = v end)

-- ============================================================
--  UI: MISC TAB
-- ============================================================
local MorphGroup = Tabs.Misc:AddLeftGroupbox("Character Morph")
local playerList = getPlayerList()
local morphTargetName = nil
MorphGroup:AddDropdown("MorphTarget", {
    Values = playerList,
    Default = 1,
    Multi = false,
}, function(v) morphTargetName = v end)
MorphGroup:AddInput("MorphUsername", {
    Text = "Or Type Username",
    Default = "",
    Placeholder = "Player name",
}, function(v) morphTargetName = v end)
MorphGroup:AddButton("Refresh Player List", function()
    local list = getPlayerList()
    -- Note: Linoria dropdown refresh requires re-creating; this is a simplified approach
    Library:Notify("Player list refreshed (reopen tab to see)", 3)
end)
MorphGroup:AddButton("Morph Into Selected / Typed Player", function()
    local name = morphTargetName
    if not name or name == "" then Library:Notify("Select a player or type a username", 3); return end
    local target = Players:FindFirstChild(name)
    if target and target ~= LocalPlayer then morphToPlayer(target)
    else Library:Notify("Player not found: " .. tostring(name), 3) end
end)
MorphGroup:AddButton("Morph Into Random Player", function()
    local candidates = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and not isPlayerKO(plr) then table.insert(candidates, plr) end
    end
    if #candidates == 0 then Library:Notify("No other players available", 3); return end
    local target = candidates[math.random(#candidates)]
    morphToPlayer(target)
end)

local ShopGroup = Tabs.Misc:AddLeftGroupbox("Shop Teleports")
ShopGroup:AddButton("Refresh Shop Items", function()
    scanShopItems()
    Library:Notify("Scanned " .. #shopItems .. " shop items", 3)
end)
ShopGroup:AddButton("TP Surgeon Mask", function() tpToShopItem("Surgeon Mask") end)
ShopGroup:AddButton("TP Stim", function() tpToShopItem("Stim") end)
ShopGroup:AddButton("TP Armor", function() tpToShopItem("Armor") end)

local ServerGroup = Tabs.Misc:AddRightGroupbox("Server Manager")
ServerGroup:AddButton("Rejoin Server", function()
    Library:Notify("Rejoining server...", 3)
    task.wait(0.5)
    pcall(function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end)
end)
ServerGroup:AddButton("Server Hop", function()
    Library:Notify("Searching server...", 3)
    local ok, res = pcall(function()
        return HttpService:JSONDecode(game:HttpGet("https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100"))
    end)
    if ok and res and res.data then
        for _, srv in ipairs(res.data) do
            if srv.id ~= game.JobId and srv.playing < srv.maxPlayers then
                pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, srv.id, LocalPlayer) end)
                return
            end
        end
    end
    Library:Notify("No server found", 3)
end)
ServerGroup:AddButton("Server Info", function()
    local ping = math.floor(LocalPlayer:GetNetworkPing() * 1000)
    Library:Notify("Ping: " .. ping .. "ms | Job: " .. tostring(game.JobId):sub(1, 8), 3)
end)

local ProtectGroup = Tabs.Misc:AddRightGroupbox("Protection & Chat")
ProtectGroup:AddToggle("ChatSpyEnabled", { Text = "Chat Spy (Console)", Default = false }, function(v) chatSpyEnabled = v end)
ProtectGroup:AddToggle("AntiStompEnabled", {
    Text = "Anti-Stomp (Toggle)",
    Default = false,
}, function(v)
    antiStompEnabled = v
    Library:Notify(v and "Anti-Stomp ON" or "Anti-Stomp OFF", 3)
end)
ProtectGroup:AddButton("Godmode (Da Hood Style)", function() applyGodmode() end)

local BountyGroup = Tabs.Misc:AddRightGroupbox("Bounty Hunter")
BountyGroup:AddToggle("BountyEnabled", { Text = "Enable Bounty Scanner", Default = false }, function(v) bountyEnabled = v end)
BountyGroup:AddToggle("AutoTpBounty", { Text = "Aggressive Auto-Teleport", Default = false }, function(v) autoTeleportBounty = v end)
BountyGroup:AddButton("Teleport to Current Bounty Target", function()
    if currentBountyTarget then
        local myChar, myHRP = getCharacter(LocalPlayer)
        local targetChar, targetHRP = getCharacter(currentBountyTarget)
        if myChar and myHRP and targetChar and targetHRP then
            myHRP.CFrame = CFrame.lookAt(targetHRP.Position + Vector3.new(0, 3, 0), targetHRP.Position)
            Library:Notify("Teleported to " .. currentBountyTarget.Name, 3)
        end
    else Library:Notify("No bounty target found", 3) end
end)

-- ============================================================
--  UI: SETTINGS TAB
-- ============================================================
local SettingsGroup = Tabs.Settings:AddLeftGroupbox("Config")
SettingsGroup:AddButton("Save Config", function()
    -- Linoria SaveManager handles this
    Library:Notify("Use SaveManager to save configs", 3)
end)
SettingsGroup:AddButton("Load Config", function()
    Library:Notify("Use SaveManager to load configs", 3)
end)

-- ============================================================
--  KEYBINDS
-- ============================================================
trackConn(UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.Q then
        camlockEnabled = not camlockEnabled
        if not camlockEnabled then forceReleaseTarget() end
        Library:Notify("Aim Lock: " .. (camlockEnabled and "ON" or "OFF"), 3)
    elseif input.KeyCode == Enum.KeyCode.F then
        forceReleaseTarget(); Library:Notify("Target released", 3)
    elseif input.KeyCode == Enum.KeyCode.K then
        killAuraEnabled = not killAuraEnabled
        Library:Notify("Kill Aura: " .. (killAuraEnabled and "ON" or "OFF"), 3)
    elseif input.KeyCode == Enum.KeyCode.R then
        rapidFireEnabled = not rapidFireEnabled
        Library:Notify("Rapid Fire: " .. (rapidFireEnabled and "ON" or "OFF"), 3)
    elseif input.KeyCode == Enum.KeyCode.V then
        setVoidHide(not voidHideEnabled)
    end
end))

-- ============================================================
--  CLEANUP
-- ============================================================
_G.ZHD_Cleanup = function()
    running = false
    dupeGunsEnabled = false
    rapidFireEnabled = false
    killAuraEnabled = false
    toggleFly(false)
    if FovCircle then pcall(function() FovCircle:Remove() end) end
    pcall(function() RunService:UnbindFromRenderStep("ZHD_Camlock") end)
    for plr, data in pairs(ESPData) do
        if data.drawings then destroyDrawings(data.drawings) end
    end
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    for _, t in ipairs(threads) do pcall(function() task.cancel(t) end) end
    if Library and Library.Unload then pcall(function() Library:Unload() end) end
    _G.ZHD_Cleanup = nil
end

-- ============================================================
--  INIT
-- ============================================================
Library:Notify("ZHD Linoria Edition loaded | Q Aim | K Aura | R Rapid", 5)
print("[ZHD] LinoriaLib Edition fully loaded")
