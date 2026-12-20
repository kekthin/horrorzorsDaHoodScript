-- ============================================================
--  Z: ZHD – Bounty Hunter Suite (Rayfield UI)
-- ============================================================

print("[ZHD] Script started")

local ScriptURL = "https://raw.githubusercontent.com/kekthin/horrorzorsDaHoodScript/refs/heads/main/v23.lua"
local TeleportService = game:GetService("TeleportService")
local LocalPlayer = game:GetService("Players").LocalPlayer

if ScriptURL ~= "" then
    pcall(function()
        LocalPlayer.OnTeleport:Connect(function(State)
            if State == Enum.TeleportState.Started then
                local qot = queue_on_teleport
                    or queueonteleport
                    or (syn and (syn.queue_on_teleport or syn.queueonteleport))
                    or (fluxus and (fluxus.queue_on_teleport or fluxus.queueonteleport))
                    or (krnl and (krnl.queue_on_teleport or krnl.queueonteleport))
                    or (http and http.queue_on_teleport)
                if qot then
                    pcall(function()
                        qot("loadstring(game:HttpGet('" .. ScriptURL .. "'))()")
                    end)
                end
            end
        end)
    end)
end

if _G.ZHD_BountyHunter_Cleanup then
    pcall(_G.ZHD_BountyHunter_Cleanup)
end

local connections = {}
local threads = {}
local running = true

local function trackConnection(conn)
    table.insert(connections, conn)
    return conn
end

local function trackThread(thread)
    table.insert(threads, thread)
    return thread
end

local Rayfield = nil
local rayfieldUrls = {
    "https://sirius.menu/rayfield",
    "https://raw.githubusercontent.com/shlexware/Rayfield/main/source"
}
for _, url in ipairs(rayfieldUrls) do
    local ok, result = pcall(function() return loadstring(game:HttpGet(url))() end)
    if ok and result then Rayfield = result; break end
end

if not Rayfield then warn("[ZHD] Failed to load Rayfield."); return end

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterGui       = game:GetService("StarterGui")
local TextChatService  = game:GetService("TextChatService")
local Workspace        = game:GetService("Workspace")
local Lighting         = game:GetService("Lighting")

local function getCharacter(plr)
    local char = plr.Character
    if char and char:FindFirstChild("HumanoidRootPart") and char:FindFirstChild("Humanoid") then
        return char, char.HumanoidRootPart, char.Humanoid
    end
    return nil
end

local function isPlayerKO(plr)
    local char = plr.Character
    if not char then return true end
    local hum = char:FindFirstChild("Humanoid")
    if hum and hum.Health <= 0 then return true end
    local be = char:FindFirstChild("BodyEffects")
    if be then
        local ko = be:FindFirstChild("K.O")
        local dead = be:FindFirstChild("Dead")
        if (ko and ko.Value) or (dead and dead.Value) then return true end
    end
    return false
end

local hasDrawingSquare = pcall(function() return Drawing.new("Square") end)
local hasDrawingCircle = pcall(function() return Drawing.new("Circle") end)
local hasDrawingText   = pcall(function() return Drawing.new("Text") end)
local hasDrawingLine   = pcall(function() return Drawing.new("Line") end)

local function addSection(tab, name)
    local ok = pcall(function() tab:CreateSection(name) end)
    if not ok then tab:CreateLabel("— " .. name .. " —") end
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

local Window = Rayfield:CreateWindow({
    Name = "ZHD | Bounty Hunter",
    LoadingTitle = "ZHD by horrorzor.",
    LoadingSubtitle = "by Rayfield",
    ConfigurationSaving = {
        Enabled = true,
        FolderName = "ZHD_BountyHunter",
        FileName = "Config_v2",
        IgnoreList = {
            "Hide_ShopHover",
            "SpamClick_Enabled",
            "SpamClick_Interval"
        }
    },
    KeySystem = false
})

-- ============================================================
--  TEAM LISTS
-- ============================================================
local EnemiesSet = {}
local FriendsSet = {}
local ActiveTargets = {}
local EnemyNames = {}
local FriendNames = {}
local ESPSelectedNames = {}

local function isEnemy(plr)  return EnemiesSet[plr] == true end
local function isFriend(plr) return FriendsSet[plr] == true end

local function rebuildActiveTargets()
    ActiveTargets = {}
    local function addSet(nameSet)
        for name in pairs(nameSet) do
            local plr = Players:FindFirstChild(name)
            if plr and plr ~= LocalPlayer then
                ActiveTargets[plr] = true
            end
        end
    end
    addSet(ESPSelectedNames)
    addSet(EnemyNames)
    addSet(FriendNames)
end

local function rebuildTeamSets()
    EnemiesSet = {}
    FriendsSet = {}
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

-- ============================================================
--  LUA-SIDE DRAWING CACHE (weak-key) — 10-100x faster than sv
-- ============================================================
local DrawCache = setmetatable({}, {__mode = "k"})

local function sset(drawing, prop, val)
    local c = DrawCache[drawing]
    if not c then
        c = {}
        DrawCache[drawing] = c
    end
    if c[prop] ~= val then
        c[prop] = val
        drawing[prop] = val
    end
end

-- ============================================================
--  SHARED RAYCAST PARAMS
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

trackConnection(LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.1)
    refreshRayFilter()
end))

-- ============================================================
--  TAB 1: ESP
-- ============================================================
local ESPTab = Window:CreateTab("ESP", 4483362458)

local ESPEnabled          = false
local ESPData             = {}
local PlayerCache         = {}

local showBoxEnabled       = true
local showHealthEnabled    = true
local showArmorEnabled     = true
local showNameEnabled      = true
local showDistanceEnabled  = true
local showSkeletonEnabled  = true
local showTracersEnabled   = true
local showLookAtEnabled    = true
local espUpdateRate        = 30

local COLOR_ENEMY   = Color3.fromRGB(255, 45, 45)
local COLOR_FRIEND  = Color3.fromRGB(45, 255, 90)
local COLOR_NEUTRAL = Color3.fromRGB(190, 110, 255)
local COLOR_HP_HIGH = Color3.fromRGB(0, 255, 0)
local COLOR_HP_MED  = Color3.fromRGB(255, 255, 0)
local COLOR_HP_LOW  = Color3.fromRGB(255, 0, 0)

local _camPos = Vector3.zero
local _camVP = Vector2.zero
local _camCX = 0
local _frameVP = {}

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

-- FIX: Only hide when point is BEHIND the camera (Z <= 0).
-- Off-screen but in-front points still project and Drawing clips them.
local function projectPart(part, camera)
    if not part or not part.Parent then return nil end
    local cached = _frameVP[part]
    if cached ~= nil then
        if cached == false then return nil end
        return cached
    end
    local pos = camera:WorldToViewportPoint(part.Position)
    if pos.Z <= 0 then
        _frameVP[part] = false
        return nil
    end
    local v = Vector2.new(pos.X, pos.Y)
    _frameVP[part] = v
    return v
end

local function createDrawings()
    local d = {}
    d.boxOutline = Drawing.new("Square")
    d.boxOutline.Thickness = 3
    d.boxOutline.Color = Color3.fromRGB(0, 0, 0)
    d.boxOutline.Filled = false

    d.box = Drawing.new("Square")
    d.box.Thickness = 1.5
    d.box.Filled = false

    d.hpBg = Drawing.new("Square")
    d.hpBg.Thickness = 1
    d.hpBg.Color = Color3.fromRGB(0, 0, 0)
    d.hpBg.Filled = true

    d.hpFill = Drawing.new("Square")
    d.hpFill.Thickness = 0
    d.hpFill.Color = COLOR_HP_HIGH
    d.hpFill.Filled = true

    d.apBg = Drawing.new("Square")
    d.apBg.Thickness = 1
    d.apBg.Color = Color3.fromRGB(0, 0, 0)
    d.apBg.Filled = true

    d.apFill = Drawing.new("Square")
    d.apFill.Thickness = 0
    d.apFill.Color = Color3.fromRGB(0, 180, 255)
    d.apFill.Filled = true

    d.name = Drawing.new("Text")
    d.name.Size = 14
    d.name.Center = true
    d.name.Outline = true
    d.name.OutlineColor = Color3.fromRGB(0, 0, 0)

    if hasDrawingLine then
        d.tracer = Drawing.new("Line")
        d.tracer.Thickness = 1
        d.tracer.Transparency = 0.5

        d.lookLine = Drawing.new("Line")
        d.lookLine.Thickness = 2
        d.lookLine.Color = Color3.fromRGB(255, 60, 200)
        d.lookLine.Transparency = 0.7
    end

    d.skel = {}
    return d
end

local function destroyDrawings(d)
    if not d then return end
    local objs = {d.boxOutline, d.box, d.hpBg, d.hpFill, d.apBg, d.apFill, d.name, d.tracer, d.lookLine}
    for _, obj in ipairs(objs) do
        if obj then pcall(function() obj:Remove() end) end
    end
    for _, line in ipairs(d.skel) do
        pcall(function() line:Remove() end)
    end
end

local function hideAllDrawings(d)
    if not d then return end
    sset(d.boxOutline, "Visible", false)
    sset(d.box, "Visible", false)
    sset(d.hpBg, "Visible", false)
    sset(d.hpFill, "Visible", false)
    sset(d.apBg, "Visible", false)
    sset(d.apFill, "Visible", false)
    sset(d.name, "Visible", false)
    if d.tracer then sset(d.tracer, "Visible", false) end
    if d.lookLine then sset(d.lookLine, "Visible", false) end
    for _, line in ipairs(d.skel) do
        sset(line, "Visible", false)
    end
end

local function getSkelLine(d, index)
    local line = d.skel[index]
    if not line then
        line = Drawing.new("Line")
        line.Thickness = 1.5
        line.Transparency = 0.9
        d.skel[index] = line
    end
    return line
end

-- ============================================================
--  PLAYER CACHE
-- ============================================================
local function clearPlayerCache(plr)
    PlayerCache[plr] = nil
end

local function clearAllCaches()
    PlayerCache = {}
end

local function buildBonesSafe(char, isR15)
    local bones
    if isR15 then
        local head  = char:FindFirstChild("Head")
        local upper = char:FindFirstChild("UpperTorso")
        local lower = char:FindFirstChild("LowerTorso")
        local lua = char:FindFirstChild("LeftUpperArm")
        local lla = char:FindFirstChild("LeftLowerArm")
        local lh  = char:FindFirstChild("LeftHand")
        local rua = char:FindFirstChild("RightUpperArm")
        local rla = char:FindFirstChild("RightLowerArm")
        local rh  = char:FindFirstChild("RightHand")
        local lul = char:FindFirstChild("LeftUpperLeg")
        local lll = char:FindFirstChild("LeftLowerLeg")
        local lf  = char:FindFirstChild("LeftFoot")
        local rul = char:FindFirstChild("RightUpperLeg")
        local rll = char:FindFirstChild("RightLowerLeg")
        local rf  = char:FindFirstChild("RightFoot")
        if not (head and upper and lower and lua and rua and lul and rul) then
            return nil
        end
        bones = {
            {head, upper}, {upper, lower},
            {upper, lua}, {lua, lla}, {lla, lh},
            {upper, rua}, {rua, rla}, {rla, rh},
            {lower, lul}, {lul, lll}, {lll, lf},
            {lower, rul}, {rul, rll}, {rll, rf},
        }
    else
        local head  = char:FindFirstChild("Head")
        local torso = char:FindFirstChild("Torso")
        local la    = char:FindFirstChild("Left Arm")
        local ra    = char:FindFirstChild("Right Arm")
        local ll    = char:FindFirstChild("Left Leg")
        local rl    = char:FindFirstChild("Right Leg")
        if not (head and torso and la and ra and ll and rl) then
            return nil
        end
        bones = {
            {head, torso}, {torso, la}, {torso, ra},
            {torso, ll}, {torso, rl},
        }
    end
    return bones
end

local function getCache(plr)
    local char = plr.Character
    if not char then return nil end

    local c = PlayerCache[plr]
    if c and c.char ~= char then c = nil end

    if not c then
        c = {
            char  = char,
            isR15 = char:FindFirstChild("UpperTorso") ~= nil,
        }
        PlayerCache[plr] = c
    end

    if not c.hum  or not c.hum.Parent  then c.hum  = char:FindFirstChild("Humanoid") end
    if not c.hrp  or not c.hrp.Parent  then c.hrp  = char:FindFirstChild("HumanoidRootPart") end
    if not c.head or not c.head.Parent then c.head = char:FindFirstChild("Head") end
    if not c.bones then c.bones = buildBonesSafe(char, c.isR15) end

    -- FIX: throttle DataFolder lookup (was every frame)
    if not c.armorRef or not c.armorRef.Parent then
        if not c.armorCheckAt or (tick() - c.armorCheckAt) > 2 then
            c.armorCheckAt = tick()
            local df = plr:FindFirstChild("DataFolder")
            if df then
                local info = df:FindFirstChild("Information")
                if info then c.armorRef = info:FindFirstChild("ArmorSave") end
            end
        end
    end

    -- FIX: cache BodyEffects refs
    if not c.bodyEffects or not c.bodyEffects.Parent then
        c.bodyEffects = char:FindFirstChild("BodyEffects")
        c.koVal = nil
        c.deadVal = nil
    end
    if c.bodyEffects then
        if not c.koVal or not c.koVal.Parent then c.koVal = c.bodyEffects:FindFirstChild("K.O") end
        if not c.deadVal or not c.deadVal.Parent then c.deadVal = c.bodyEffects:FindFirstChild("Dead") end
    end

    return c
end

-- ============================================================
--  CLEANUP
-- ============================================================
local function cleanupPlayerESP(plr)
    local data = ESPData[plr]
    if data and data.drawings then
        destroyDrawings(data.drawings)
    end
    ESPData[plr] = nil
    clearPlayerCache(plr)
end

local function cleanupAllESP()
    for plr in pairs(ESPData) do
        cleanupPlayerESP(plr)
    end
    ESPData = {}
    clearAllCaches()
end

-- ============================================================
--  RENDER ONE PLAYER
-- ============================================================
local function updatePlayerESP(plr, camera, camCF)
    local c = getCache(plr)
    if not c or not c.hrp or not c.head then
        local data = ESPData[plr]
        if data and data.drawings then hideAllDrawings(data.drawings) end
        return
    end

    local head = c.head
    local hrp  = c.hrp

    local data = ESPData[plr]
    if not data then
        data = { drawings = createDrawings() }
        ESPData[plr] = data
    end

    -- === SKIP-IF-STATIONARY ===
    local headPos3 = head.Position
    local hp = c.hum and c.hum.Health or 0
    local armorVal = c.armorRef and c.armorRef.Value or 0

    if data.lastHeadPos == headPos3
        and data.lastCamCF == camCF
        and data.lastHp == hp
        and data.lastArmor == armorVal
        and data.lastVisible ~= nil then
        return
    end

    data.lastHeadPos = headPos3
    data.lastCamCF   = camCF
    data.lastHp      = hp
    data.lastArmor   = armorVal

    local d = data.drawings
    local color = getTeamColor(plr)
    local prefix = getTeamPrefix(plr)

    local headPos = projectPart(head, camera)
    if not headPos then
        hideAllDrawings(d)
        data.lastVisible = false
        return
    end

    -- FIX: feet use Z check, not onScreen boolean
    local feetWorld = hrp.Position - Vector3.new(0, 2.8, 0)
    local feetV3 = camera:WorldToViewportPoint(feetWorld)
    if feetV3.Z <= 0 then
        hideAllDrawings(d)
        data.lastVisible = false
        return
    end
    local feetPos = Vector2.new(feetV3.X, feetV3.Y)

    local boxHeight = math.abs(feetPos.Y - headPos.Y) * 1.1
    if boxHeight < 2 then
        hideAllDrawings(d)
        data.lastVisible = false
        return
    end

    data.lastVisible = true
    local boxWidth = boxHeight * 0.55
    local boxX = headPos.X - boxWidth / 2
    local boxY = math.min(headPos.Y, feetPos.Y) - boxHeight * 0.05

    -- Box
    if showBoxEnabled then
        sset(d.boxOutline, "Position", Vector2.new(boxX - 1, boxY - 1))
        sset(d.boxOutline, "Size",     Vector2.new(boxWidth + 2, boxHeight + 2))
        sset(d.boxOutline, "Visible",  true)

        sset(d.box, "Position", Vector2.new(boxX, boxY))
        sset(d.box, "Size",     Vector2.new(boxWidth, boxHeight))
        sset(d.box, "Color",    color)
        sset(d.box, "Visible",  true)
    else
        sset(d.boxOutline, "Visible", false)
        sset(d.box, "Visible", false)
    end

    -- Health bar
    if showHealthEnabled and c.hum then
        local maxHp = math.max(c.hum.MaxHealth, 1)
        local hpRatio = math.clamp(hp / maxHp, 0, 1)

        local barWidth = 3
        local hpX = boxX - 6

        sset(d.hpBg, "Position", Vector2.new(hpX - 1, boxY - 1))
        sset(d.hpBg, "Size",     Vector2.new(barWidth + 2, boxHeight + 2))
        sset(d.hpBg, "Visible",  true)

        local hpFillHeight = boxHeight * hpRatio
        sset(d.hpFill, "Position", Vector2.new(hpX, boxY + boxHeight - hpFillHeight))
        sset(d.hpFill, "Size",     Vector2.new(barWidth, hpFillHeight))
        local hpColor = (hpRatio > 0.5 and COLOR_HP_HIGH)
            or (hpRatio > 0.25 and COLOR_HP_MED)
            or COLOR_HP_LOW
        sset(d.hpFill, "Color",   hpColor)
        sset(d.hpFill, "Visible", true)
    else
        sset(d.hpBg, "Visible", false)
        sset(d.hpFill, "Visible", false)
    end

    -- Armor bar
    if showArmorEnabled and c.armorRef then
        local apRatio = math.clamp(armorVal / 100, 0, 1)

        local barWidth = 3
        local apX = boxX - 11

        sset(d.apBg, "Position", Vector2.new(apX - 1, boxY - 1))
        sset(d.apBg, "Size",     Vector2.new(barWidth + 2, boxHeight + 2))
        sset(d.apBg, "Visible",  true)

        local apFillHeight = boxHeight * apRatio
        sset(d.apFill, "Position", Vector2.new(apX, boxY + boxHeight - apFillHeight))
        sset(d.apFill, "Size",     Vector2.new(barWidth, apFillHeight))
        sset(d.apFill, "Visible",  apRatio > 0)
    else
        sset(d.apBg, "Visible", false)
        sset(d.apFill, "Visible", false)
    end

    -- Name + distance (FIX: clamp Y so name stays visible when head goes off-top)
    if showNameEnabled then
        local dx = _camPos.X - hrp.Position.X
        local dy = _camPos.Y - hrp.Position.Y
        local dz = _camPos.Z - hrp.Position.Z
        local dist = math.floor(math.sqrt(dx * dx + dy * dy + dz * dz))

        local txt = prefix .. plr.Name
        if showDistanceEnabled then
            txt = txt .. " [" .. dist .. "m]"
        end
        sset(d.name, "Text",     txt)
        sset(d.name, "Position", Vector2.new(headPos.X, math.max(boxY - 16, 5)))
        sset(d.name, "Color",    color)
        sset(d.name, "Visible",  true)
    else
        sset(d.name, "Visible", false)
    end

    -- Tracer
    if showTracersEnabled and d.tracer then
        sset(d.tracer, "From",    Vector2.new(_camCX, _camVP.Y))
        sset(d.tracer, "To",      Vector2.new(boxX + boxWidth / 2, boxY + boxHeight))
        sset(d.tracer, "Color",   color)
        sset(d.tracer, "Visible", true)
    elseif d.tracer then
        sset(d.tracer, "Visible", false)
    end

    -- Look-at line
    if showLookAtEnabled and d.lookLine then
        local endPos = head.Position + head.CFrame.LookVector * 6
        local sp3 = camera:WorldToViewportPoint(endPos)
        if sp3.Z > 0 then
            sset(d.lookLine, "From",    headPos)
            sset(d.lookLine, "To",      Vector2.new(sp3.X, sp3.Y))
            sset(d.lookLine, "Visible", true)
        else
            sset(d.lookLine, "Visible", false)
        end
    elseif d.lookLine then
        sset(d.lookLine, "Visible", false)
    end

    -- Skeleton (skip for small boxes)
    if showSkeletonEnabled and hasDrawingLine and boxHeight >= 40 and c.bones then
        local bones = c.bones
        for i, pair in ipairs(bones) do
            local line = getSkelLine(d, i)
            local p1 = projectPart(pair[1], camera)
            local p2 = projectPart(pair[2], camera)
            if p1 and p2 then
                sset(line, "From",    p1)
                sset(line, "To",      p2)
                sset(line, "Color",   color)
                sset(line, "Visible", true)
            else
                sset(line, "Visible", false)
            end
        end
        for i = #bones + 1, #d.skel do
            sset(d.skel[i], "Visible", false)
        end
    else
        for _, line in ipairs(d.skel) do
            sset(line, "Visible", false)
        end
    end
end

-- ============================================================
--  RENDER LOOP
-- ============================================================
local lastESPUpdate = 0

trackConnection(RunService.RenderStepped:Connect(function()
    if not ESPEnabled then return end

    local now = tick()
    if now - lastESPUpdate < (1 / espUpdateRate) then return end
    lastESPUpdate = now

    local camera = Workspace.CurrentCamera
    if not camera then return end

    _camPos = camera.CFrame.Position
    _camVP  = camera.ViewportSize
    _camCX  = _camVP.X / 2
    if table.clear then table.clear(_frameVP) else _frameVP = {} end
    local camCF = camera.CFrame

    for plr in pairs(ActiveTargets) do
        if plr.Parent then
            updatePlayerESP(plr, camera, camCF)
        end
    end

    -- Cleanup players no longer targeted
    local toRemove
    for plr in pairs(ESPData) do
        if not ActiveTargets[plr] then
            toRemove = toRemove or {}
            table.insert(toRemove, plr)
        end
    end
    if toRemove then
        for _, plr in ipairs(toRemove) do
            cleanupPlayerESP(plr)
        end
    end
end))

-- ============================================================
--  HELPERS
-- ============================================================
local function getESPList()
    local list = {}
    local seen = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            table.insert(list, plr.Name .. " (@" .. tostring(plr.DisplayName) .. ")")
            seen[plr.Name] = true
        end
    end
    local function addSet(nameSet)
        for name in pairs(nameSet) do
            if not seen[name] then
                table.insert(list, name .. " (@" .. name .. ")")
                seen[name] = true
            end
        end
    end
    addSet(ESPSelectedNames)
    addSet(EnemyNames)
    addSet(FriendNames)
    return list
end

local function parseNameFromOption(str)
    return string.match(str, "^(.-) %(") or str
end

-- ============================================================
--  UI: TARGET SELECTION
-- ============================================================
addSection(ESPTab, "Target Selection")

local targetDropdown = ESPTab:CreateDropdown({
    Name = "Selected Targets (Multi-Select)",
    Options = getESPList(),
    CurrentOption = {},
    MultipleOptions = true,
    Flag = "ESP_Targets",
    Callback = function(options)
        ESPSelectedNames = {}
        for _, opt in ipairs(options) do
            local name = parseNameFromOption(opt)
            if name then ESPSelectedNames[name] = true end
        end
        rebuildTeamSets()
    end
})

addSection(ESPTab, "Enemies & Friends")

local enemiesDropdown = ESPTab:CreateDropdown({
    Name = "Enemies (Red ESP + Aim Priority)",
    Options = getESPList(),
    CurrentOption = {},
    MultipleOptions = true,
    Flag = "ESP_Enemies",
    Callback = function(options)
        EnemyNames = {}
        for _, opt in ipairs(options) do
            local name = parseNameFromOption(opt)
            if name then
                EnemyNames[name] = true
                FriendNames[name] = nil
            end
        end
        rebuildTeamSets()
    end
})

local friendsDropdown = ESPTab:CreateDropdown({
    Name = "Friends (Green ESP)",
    Options = getESPList(),
    CurrentOption = {},
    MultipleOptions = true,
    Flag = "ESP_Friends",
    Callback = function(options)
        FriendNames = {}
        for _, opt in ipairs(options) do
            local name = parseNameFromOption(opt)
            if name then
                FriendNames[name] = true
                EnemyNames[name] = nil
            end
        end
        rebuildTeamSets()
    end
})

addSection(ESPTab, "ESP Options")

ESPTab:CreateToggle({
    Name = "Enable ESP (selected / enemies / friends)",
    CurrentValue = false,
    Flag = "ESP_Enabled",
    Callback = function(value)
        ESPEnabled = value
        if not value then
            cleanupAllESP()
        end
    end
})

ESPTab:CreateToggle({
    Name = "Show Box",
    CurrentValue = true,
    Flag = "ESP_ShowBox",
    Callback = function(v) showBoxEnabled = v end
})

ESPTab:CreateToggle({
    Name = "Show Health Bar",
    CurrentValue = true,
    Flag = "ESP_ShowHealth",
    Callback = function(v) showHealthEnabled = v end
})

ESPTab:CreateToggle({
    Name = "Show Armor Bar",
    CurrentValue = true,
    Flag = "ESP_ShowArmor",
    Callback = function(v) showArmorEnabled = v end
})

ESPTab:CreateToggle({
    Name = "Show Name",
    CurrentValue = true,
    Flag = "ESP_ShowName",
    Callback = function(v) showNameEnabled = v end
})

ESPTab:CreateToggle({
    Name = "Show Distance [m]",
    CurrentValue = true,
    Flag = "ESP_ShowDistance",
    Callback = function(v) showDistanceEnabled = v end
})

if hasDrawingLine then
    ESPTab:CreateToggle({
        Name = "Show Skeleton",
        CurrentValue = true,
        Flag = "ESP_ShowSkeleton",
        Callback = function(v) showSkeletonEnabled = v end
    })
    ESPTab:CreateToggle({
        Name = "Show Tracers",
        CurrentValue = true,
        Flag = "ESP_ShowTracers",
        Callback = function(v) showTracersEnabled = v end
    })
    ESPTab:CreateToggle({
        Name = "Show 'Looking At' Line (Pink)",
        CurrentValue = true,
        Flag = "ESP_ShowLookAt",
        Callback = function(v) showLookAtEnabled = v end
    })
end

ESPTab:CreateSlider({
    Name = "ESP Update Rate",
    Range = {15, 60},
    Increment = 5,
    Suffix = "fps",
    CurrentValue = 30,
    Flag = "ESP_UpdateRate",
    Callback = function(v) espUpdateRate = v end
})

ESPTab:CreateLabel("Lua-side cache + skip-if-stationary = smooth.")
ESPTab:CreateLabel("Only selected/enemies/friends are drawn.")

-- ============================================================
--  TAB 2: Bounty Hunt
-- ============================================================
local BountyTab = Window:CreateTab("Bounty Hunt", 4483362458)
local bountyEnabled = false
local autoTeleport  = false
local currentBountyTarget = nil

addSection(BountyTab, "Scanner")

BountyTab:CreateToggle({
    Name = "Enable Bounty Scanner",
    CurrentValue = false,
    Flag = "Bounty_Scan",
    Callback = function(v) bountyEnabled = v end
})

BountyTab:CreateToggle({
    Name = "Aggressive Auto-Teleport",
    CurrentValue = false,
    Flag = "Bounty_AutoTP",
    Callback = function(v) autoTeleport = v end
})

local bountyLabel = BountyTab:CreateLabel("Current Target: Not found target tag")

trackConnection(RunService.Heartbeat:Connect(function()
    if not bountyEnabled then return end
    local found = nil
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local char, hrp = getCharacter(plr)
            if char and hrp and hrp:FindFirstChild("WantedTag") and not isPlayerKO(plr) then
                found = plr
                break
            end
        end
    end
    currentBountyTarget = found
    if bountyLabel and bountyLabel.Set then
        local targetName = found and tostring(found.Name) or "Not found target tag"
        pcall(function() bountyLabel:Set("Current Target: " .. targetName) end)
    end
    if found and autoTeleport then
        local myChar, myHRP = getCharacter(LocalPlayer)
        local targetChar, targetHRP = getCharacter(found)
        if myChar and myHRP and targetChar and targetHRP then
            myHRP.CFrame = CFrame.lookAt(targetHRP.Position + Vector3.new(0, 3, 0), targetHRP.Position)
        end
    end
end))

BountyTab:CreateButton({
    Name = "Teleport to Current Bounty Target",
    Callback = function()
        if currentBountyTarget then
            local myChar, myHRP = getCharacter(LocalPlayer)
            local targetChar, targetHRP = getCharacter(currentBountyTarget)
            if myChar and myHRP and targetChar and targetHRP then
                myHRP.CFrame = CFrame.lookAt(targetHRP.Position + Vector3.new(0, 3, 0), targetHRP.Position)
                Rayfield:Notify({Title = "Bounty", Content = "Teleported to " .. currentBountyTarget.Name, Duration = 3})
            end
        end
    end
})

-- ============================================================
--  TAB 3: Combat
-- ============================================================
local CombatTab = Window:CreateTab("Combat", 4483362458)
local camlockEnabled = false
local fovEnabled = false
local fovSize = 20
local FovCircle = nil
local ignoreWalls = false
local lockedTarget = nil
local lockPartName = "Head"
local currentAimPart = "Head"

local lockMode = "Cam Lock"
local aimAssistStrength = (50 / 100) ^ 1.2 * 18
local assistRequireAim = true
local assistLockedTarget = nil

local humanizeEnabled = false
local humanizeInterval = 500
local humanizeLastPick = 0
local humanizeStatusLabel
local lastShownPart = nil

local spamClickEnabled = false
local spamClickIntervalMs = 20

local function forceReleaseTarget()
    lockedTarget = nil
    assistLockedTarget = nil
    currentAimPart = lockPartName
end

addSection(CombatTab, "Aim Mode")

CombatTab:CreateDropdown({
    Name = "Lock Mode",
    Options = { "Cam Lock", "Aim Assist" },
    CurrentOption = "Cam Lock",
    MultipleOptions = false,
    Flag = "Lock_Mode",
    Callback = function(option)
        if type(option) == "table" then
            lockMode = option[1] or "Cam Lock"
        else
            lockMode = option or "Cam Lock"
        end
        forceReleaseTarget()
    end
})

CombatTab:CreateSlider({
    Name = "Aim Assist Strength",
    Range = {1, 100},
    Increment = 1,
    Suffix = "%",
    CurrentValue = 50,
    Flag = "Aim_Assist_Strength",
    Callback = function(v) aimAssistStrength = (v / 100) ^ 1.2 * 18 end
})

CombatTab:CreateToggle({
    Name = "Require Aim (RMB) for Aim Assist",
    CurrentValue = true,
    Flag = "Assist_RequireAim",
    Callback = function(v) assistRequireAim = v end
})

CombatTab:CreateToggle({
    Name = "Spam Click While Aiming/Locked",
    CurrentValue = false,
    Flag = "SpamClick_Enabled",
    Callback = function(v) spamClickEnabled = v end
})

CombatTab:CreateSlider({
    Name = "Spam Click Interval",
    Range = {5, 200},
    Increment = 5,
    Suffix = "ms",
    CurrentValue = 20,
    Flag = "SpamClick_Interval",
    Callback = function(v) spamClickIntervalMs = v end
})

addSection(CombatTab, "Lock Settings")

local camlockToggle = CombatTab:CreateToggle({
    Name = "Enable Aim Lock",
    CurrentValue = false,
    Flag = "Camlock_Enabled",
    Callback = function(v)
        camlockEnabled = v
        if not v then forceReleaseTarget() end
    end
})

CombatTab:CreateKeybind({
    Name = "Toggle Aim Lock Keybind",
    CurrentKeybind = "Q",
    HoldToInteract = false,
    Flag = "Camlock_Keybind",
    Callback = function()
        camlockEnabled = not camlockEnabled
        camlockToggle:Set(camlockEnabled)
        if not camlockEnabled then forceReleaseTarget() end
    end
})

CombatTab:CreateKeybind({
    Name = "Force Release Target Keybind",
    CurrentKeybind = "F",
    HoldToInteract = false,
    Flag = "ForceRelease_Keybind",
    Callback = function()
        if lockedTarget or assistLockedTarget then forceReleaseTarget() end
    end
})

CombatTab:CreateButton({
    Name = "Force Release Aim Lock Target",
    Callback = function()
        local had = lockedTarget ~= nil or assistLockedTarget ~= nil
        forceReleaseTarget()
        if had then
            Rayfield:Notify({Title = "Aim Lock", Content = "Target released. Re-aim to lock onto a new player.", Duration = 3})
        end
    end
})

CombatTab:CreateDropdown({
    Name = "Primary Lock Part",
    Options = { "Head", "HumanoidRootPart", "UpperTorso", "LowerTorso", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" },
    CurrentOption = "Head",
    MultipleOptions = false,
    Flag = "Camlock_Part",
    Callback = function(option)
        if type(option) == "table" then
            lockPartName = option[1] or "Head"
        else
            lockPartName = option or "Head"
        end
        if not humanizeEnabled then currentAimPart = lockPartName end
    end
})

CombatTab:CreateToggle({
    Name = "Ignore Walls (Lock through obstacles)",
    CurrentValue = false,
    Flag = "Ignore_Walls",
    Callback = function(v) ignoreWalls = v end
})

if hasDrawingCircle then
    CombatTab:CreateToggle({
        Name = "Show FOV Circle",
        CurrentValue = false,
        Flag = "FOV_Toggle",
        Callback = function(v)
            fovEnabled = v
            if not v and FovCircle then FovCircle.Visible = false end
        end
    })
    CombatTab:CreateSlider({
        Name = "FOV Size (Radius)",
        Range = {20, 500},
        Increment = 1,
        Suffix = "px",
        CurrentValue = 20,
        Flag = "FOV_Slider",
        Callback = function(v) fovSize = v end
    })
end

addSection(CombatTab, "Humanized Aim")

local HUMANIZE_PARTS = {
    { name = "Head",       weight = 35 },
    { name = "UpperTorso", weight = 25 },
    { name = "LowerTorso", weight = 15 },
    { name = "Torso",      weight = 10 },
    { name = "LeftArm",    weight = 5 },
    { name = "RightArm",   weight = 5 },
    { name = "LeftLeg",    weight = 2.5 },
    { name = "RightLeg",   weight = 2.5 },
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

CombatTab:CreateToggle({
    Name = "Humanize Aim (random body part)",
    CurrentValue = false,
    Flag = "Humanize_Enabled",
    Callback = function(v)
        humanizeEnabled = v
        if v then
            currentAimPart = pickWeightedPart()
            humanizeLastPick = tick() * 1000
        else
            currentAimPart = lockPartName
        end
    end
})

CombatTab:CreateSlider({
    Name = "Re-pick Interval",
    Range = {100, 3000},
    Increment = 50,
    Suffix = "ms",
    CurrentValue = 500,
    Flag = "Humanize_Interval",
    Callback = function(v) humanizeInterval = v end
})

humanizeStatusLabel = CombatTab:CreateLabel("Current Aim Part: Head")
local assistStatusLabel = CombatTab:CreateLabel("Current Target: None")

addSection(CombatTab, "Auto Trigger")

local autoTriggerEnabled  = false
local manualTriggerActive = false
local triggerDelayMs      = 100
local triggerMaxDist      = 500
local onlyWhenCamlock     = true
local lastTriggerTime     = 0
local lastTriggerCheck    = 0

CombatTab:CreateToggle({
    Name = "Enable Auto Trigger (Fire on visible)",
    CurrentValue = false,
    Flag = "AutoTrigger_Enabled",
    Callback = function(v) autoTriggerEnabled = v end
})

CombatTab:CreateKeybind({
    Name = "Manual Trigger (Hold Keypad 6)",
    CurrentKeybind = "KeypadSix",
    HoldToInteract = true,
    Flag = "ManualTrigger_Keybind",
    Callback = function(isHeld) manualTriggerActive = isHeld end
})

CombatTab:CreateSlider({
    Name = "Trigger Delay",
    Range = {20, 500},
    Increment = 5,
    Suffix = "ms",
    CurrentValue = 100,
    Flag = "AutoTrigger_Delay",
    Callback = function(v) triggerDelayMs = v end
})

CombatTab:CreateSlider({
    Name = "Max Trigger Distance",
    Range = {50, 2000},
    Increment = 10,
    Suffix = "studs",
    CurrentValue = 500,
    Flag = "AutoTrigger_MaxDist",
    Callback = function(v) triggerMaxDist = v end
})

CombatTab:CreateToggle({
    Name = "Only Fire When Aim Lock Active",
    CurrentValue = true,
    Flag = "AutoTrigger_OnlyCamlock",
    Callback = function(v) onlyWhenCamlock = v end
})

local function fireMouseClick()
    pcall(function()
        if mouse1click then
            mouse1click()
        elseif mouse1press and mouse1release then
            mouse1press()
            task.wait(0.01)
            mouse1release()
        else
            local vim = game:GetService("VirtualInputManager")
            local m = LocalPlayer:GetMouse()
            vim:SendMouseButtonEvent(m.X, m.Y, 0, true, game, 0)
            task.wait(0.01)
            vim:SendMouseButtonEvent(m.X, m.Y, 0, false, game, 0)
        end
    end)
end

local function fireWeaponFast()
    local char = LocalPlayer.Character
    if char then
        local tool = char:FindFirstChildOfClass("Tool")
        if tool then
            pcall(function() tool:Activate() end)
            return
        end
    end
    pcall(function()
        if mouse1click then
            mouse1click()
        elseif mouse1press and mouse1release then
            mouse1press()
            mouse1release()
        else
            local vim = game:GetService("VirtualInputManager")
            local m = LocalPlayer:GetMouse()
            vim:SendMouseButtonEvent(m.X, m.Y, 0, true, game, 0)
            vim:SendMouseButtonEvent(m.X, m.Y, 0, false, game, 0)
        end
    end)
end

-- FIX: uses shared RaycastParams (no per-call allocation)
local function findNearestTargetInFOV(Camera, partName)
    refreshRayFilter(Camera)
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)

    local enemyCandidates = {}
    local otherCandidates = {}

    local centerRay = Workspace:Raycast(Camera.CFrame.Position, Camera.CFrame.LookVector * 2000, _sharedRayParams)
    local aimedPlayer = nil
    if centerRay and centerRay.Instance then
        local model = centerRay.Instance:FindFirstAncestorOfClass("Model")
        if model then aimedPlayer = Players:GetPlayerFromCharacter(model) end
    end

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and not isPlayerKO(plr) then
            local char, hrp = getCharacter(plr)
            if char and hrp then
                local targetPart = resolveBodyPart(char, hrp, partName or lockPartName)
                if targetPart then
                    local direction = targetPart.Position - Camera.CFrame.Position
                    if direction.Magnitude <= triggerMaxDist then
                        local screenPos, onScreen = Camera:WorldToViewportPoint(targetPart.Position)
                        if onScreen then
                            local screenDist = (Vector2.new(screenPos.X, screenPos.Y) - center).Magnitude
                            if screenDist <= fovSize then
                                local visible = ignoreWalls
                                if not visible then
                                    local result = Workspace:Raycast(Camera.CFrame.Position, direction, _sharedRayParams)
                                    visible = (result == nil) or result.Instance:IsDescendantOf(char)
                                end
                                if visible then
                                    local entry = { plr = plr, screenDist = screenDist, aimed = (plr == aimedPlayer) }
                                    if isEnemy(plr) then
                                        table.insert(enemyCandidates, entry)
                                    else
                                        table.insert(otherCandidates, entry)
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if #enemyCandidates > 0 then
        table.sort(enemyCandidates, function(a, b) return a.screenDist < b.screenDist end)
        return enemyCandidates[1].plr
    end

    if #otherCandidates > 0 then
        for _, c in ipairs(otherCandidates) do
            if c.aimed then return c.plr end
        end
        table.sort(otherCandidates, function(a, b) return a.screenDist < b.screenDist end)
        return otherCandidates[1].plr
    end

    return nil
end

-- FIX: uses shared RaycastParams
local function isPlayerTriggerable(plr, Camera)
    local char, hrp = getCharacter(plr)
    if not char or not hrp then return false end
    local targetPart = resolveBodyPart(char, hrp, currentAimPart)
    if not targetPart then return false end
    local direction = targetPart.Position - Camera.CFrame.Position
    if direction.Magnitude > triggerMaxDist then return false end
    refreshRayFilter(Camera)
    local result = Workspace:Raycast(Camera.CFrame.Position, direction, _sharedRayParams)
    return (result == nil) or result.Instance:IsDescendantOf(char)
end

trackThread(task.spawn(function()
    while running do
        if spamClickEnabled and camlockEnabled and lockedTarget then
            local isHoldingAim = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
            if isHoldingAim then
                local char, hrp = getCharacter(lockedTarget)
                if char and hrp and not isPlayerKO(lockedTarget) then
                    local Camera = Workspace.CurrentCamera
                    if Camera and (ignoreWalls or isPlayerTriggerable(lockedTarget, Camera)) then
                        fireWeaponFast()
                    end
                end
            end
        end
        task.wait(spamClickIntervalMs / 1000)
    end
end))

-- FIX: throttle the expensive FOV scan to 20 Hz (was every frame)
trackConnection(RunService.RenderStepped:Connect(function()
    local now = tick()
    if (now - lastTriggerTime) * 1000 < triggerDelayMs then return end
    local Camera = Workspace.CurrentCamera
    if not Camera then return end

    if manualTriggerActive then
        if onlyWhenCamlock then
            if camlockEnabled and lockedTarget and isPlayerTriggerable(lockedTarget, Camera) then
                lastTriggerTime = now
                fireMouseClick()
                return
            end
        else
            if now - lastTriggerCheck < 0.05 then return end
            lastTriggerCheck = now
            if findNearestTargetInFOV(Camera, lockPartName) then
                lastTriggerTime = now
                fireMouseClick()
                return
            end
        end
    end

    if not autoTriggerEnabled then return end

    if onlyWhenCamlock then
        if camlockEnabled and lockedTarget and isPlayerTriggerable(lockedTarget, Camera) then
            lastTriggerTime = now
            fireMouseClick()
        end
    else
        if now - lastTriggerCheck < 0.05 then return end
        lastTriggerCheck = now
        if findNearestTargetInFOV(Camera, lockPartName) then
            lastTriggerTime = now
            fireMouseClick()
        end
    end
end))

trackConnection(RunService.RenderStepped:Connect(function()
    local Camera = Workspace.CurrentCamera
    if not Camera then return end

    if fovEnabled and hasDrawingCircle then
        if not FovCircle then
            FovCircle = Drawing.new("Circle")
            FovCircle.Color = Color3.fromRGB(255, 255, 255)
            FovCircle.Thickness = 1
            FovCircle.Filled = false
            FovCircle.Transparency = 0.5
            FovCircle.NumSides = 64
        end
        local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
        if FovCircle.Position ~= center then FovCircle.Position = center end
        if FovCircle.Radius ~= fovSize then FovCircle.Radius = fovSize end
        if not FovCircle.Visible then FovCircle.Visible = true end
    elseif FovCircle and FovCircle.Visible then
        FovCircle.Visible = false
    end
end))

local lastFrameTime = tick()

local function updateCamera()
    local now = tick()
    local dt = now - lastFrameTime
    lastFrameTime = now
    if dt > 0.1 then dt = 0.1 end
    if dt < 0.001 then dt = 0.001 end

    local Camera = Workspace.CurrentCamera
    if not Camera then return end

    if not camlockEnabled then
        lockedTarget = nil
        assistLockedTarget = nil
        return
    end

    if UserInputService:GetFocusedTextBox() then return end

    if humanizeEnabled then
        local nowMs = tick() * 1000
        if nowMs - humanizeLastPick >= humanizeInterval then
            currentAimPart = pickWeightedPart()
            humanizeLastPick = nowMs
        end
    else
        currentAimPart = lockPartName
    end

    local isAiming = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)

    if lockMode == "Cam Lock" then
        assistLockedTarget = nil

        if lockedTarget then
            local char, hrp = getCharacter(lockedTarget)
            if not char or not hrp or isPlayerKO(lockedTarget) or lockedTarget.Parent == nil then
                lockedTarget = nil
            end
        end

        if not lockedTarget and isAiming then
            local bestTarget = findNearestTargetInFOV(Camera, lockPartName)
            if bestTarget then
                lockedTarget = bestTarget
                if humanizeEnabled then
                    currentAimPart = pickWeightedPart()
                    humanizeLastPick = tick() * 1000
                else
                    currentAimPart = lockPartName
                end
            end
        end

        if lockedTarget and isAiming then
            local char, hrp = getCharacter(lockedTarget)
            if char and hrp then
                local targetPart = resolveBodyPart(char, hrp, currentAimPart)
                if targetPart then
                    Camera.CFrame = CFrame.lookAt(Camera.CFrame.Position, targetPart.Position)
                end
            end
        end
    else
        lockedTarget = assistLockedTarget

        if assistLockedTarget then
            local char, hrp = getCharacter(assistLockedTarget)
            if not char or not hrp or isPlayerKO(assistLockedTarget) or assistLockedTarget.Parent == nil then
                assistLockedTarget = nil
                lockedTarget = nil
            end
        end

        local canPull = true
        if assistRequireAim then canPull = isAiming end

        if not assistLockedTarget and canPull then
            assistLockedTarget = findNearestTargetInFOV(Camera, currentAimPart)
            lockedTarget = assistLockedTarget
        end

        if assistLockedTarget and canPull then
            local char, hrp = getCharacter(assistLockedTarget)
            if char and hrp then
                local targetPart = resolveBodyPart(char, hrp, currentAimPart)
                if targetPart then
                    local dirToTarget = targetPart.Position - Camera.CFrame.Position
                    local distance = dirToTarget.Magnitude
                    if distance > 0.01 then
                        local currentLook = Camera.CFrame.LookVector
                        local targetLook = dirToTarget.Unit
                        local dot = math.clamp(currentLook:Dot(targetLook), -1, 1)
                        local angleError = math.acos(dot)
                        local maxAssistAngle = math.rad(math.clamp(fovSize / 8, 5, 35))
                        if distance > 250 then maxAssistAngle = maxAssistAngle + math.rad(5) end
                        if angleError > 0.0001 and angleError <= maxAssistAngle then
                            local rangeMultiplier = 1.5 + math.min(distance / 500, 1.5)
                            local effectiveStrength = aimAssistStrength * rangeMultiplier
                            local correction = angleError * effectiveStrength * dt
                            correction = math.min(correction, angleError * 0.65, math.rad(22))
                            local axis = currentLook:Cross(targetLook)
                            if axis.Magnitude > 0.001 then
                                axis = axis.Unit
                                local newLook = (CFrame.fromAxisAngle(axis, correction) * currentLook).Unit
                                Camera.CFrame = CFrame.lookAt(Camera.CFrame.Position, Camera.CFrame.Position + newLook)
                            end
                        end
                    end
                end
            end
        end
    end

    if humanizeStatusLabel and humanizeStatusLabel.Set and currentAimPart ~= lastShownPart then
        lastShownPart = currentAimPart
        pcall(function()
            humanizeStatusLabel:Set("Current Aim Part: " .. currentAimPart .. (humanizeEnabled and "  (humanized)" or ""))
        end)
    end

    if assistStatusLabel and assistStatusLabel.Set then
        local activeTarget = lockedTarget or assistLockedTarget
        local newText = "Current Target: None"
        if activeTarget then
            newText = "Current Target: " .. activeTarget.Name .. "  (" .. lockMode .. ")"
        end
        if newText ~= (assistStatusLabel._lastText or "") then
            assistStatusLabel._lastText = newText
            pcall(function() assistStatusLabel:Set(newText) end)
        end
    end
end

RunService:BindToRenderStep("ZHD_Camlock", Enum.RenderPriority.Camera.Value + 1, updateCamera)

-- ============================================================
--  TAB 4: FARM (ATM)
-- ============================================================
local FarmTab = Window:CreateTab("Farm", 4483362458)
addSection(FarmTab, "ATM Farm")

local atmFarmEnabled = false
local isFarming = false

local blacklistedATMs = {
    Vector3.new(412.799988, 44.9799995, -944.280029),
    Vector3.new(241.5, 44.9900017, -546.119995),
    Vector3.new(502.375, 44.9799995, -605),
    Vector3.new(441.119995, 45.0099983, 21)
}

local function isATMBlacklisted(pos)
    for _, bp in ipairs(blacklistedATMs) do
        if (pos - bp).Magnitude < 15 then return true end
    end
    return false
end

local function equipGun(char)
    local bp = LocalPlayer:FindFirstChild("Backpack")
    if bp then
        for _, tool in ipairs(bp:GetChildren()) do
            if tool:IsA("Tool") and not string.find(string.lower(tool.Name), "mask") then
                char.Humanoid:EquipTool(tool)
                task.wait(0.3)
                return tool
            end
        end
    end
    local equipped = char:FindFirstChildOfClass("Tool")
    if equipped and not string.find(string.lower(equipped.Name), "mask") then
        return equipped
    end
    return nil
end

local function waitFarm(seconds)
    local t = 0
    while t < seconds and atmFarmEnabled do
        task.wait(1)
        t = t + 1
    end
end

FarmTab:CreateToggle({
    Name = "Enable ATM Farm",
    CurrentValue = false,
    Callback = function(v)
        atmFarmEnabled = v
        if v and not isFarming then
            task.spawn(function()
                isFarming = true
                Rayfield:Notify({Title = "Farm", Content = "Started ATM Farm", Duration = 3})

                while atmFarmEnabled do
                    local char, hrp = getCharacter(LocalPlayer)
                    if not char or not hrp then
                        task.wait(1)
                    else
                        local atmsFolder = Workspace:FindFirstChild("ATMs")
                        if atmsFolder then
                            local foundAny = false
                            for _, atm in ipairs(atmsFolder:GetChildren()) do
                                if not atmFarmEnabled then break end
                                if atm.Name == "ATM" and not isATMBlacklisted(atm.Position) then
                                    foundAny = true
                                    Rayfield:Notify({Title = "Farm", Content = "Teleporting to ATM...", Duration = 2})

                                    local targetPos = atm.Position - Vector3.new(0, 3.5, 0)
                                    char:PivotTo(CFrame.new(targetPos, atm.Position))
                                    task.wait(0.5)

                                    local tool = equipGun(char)
                                    if tool then
                                        Workspace.CurrentCamera.CFrame = CFrame.lookAt(hrp.Position, atm.Position)
                                        task.wait(0.1)

                                        tool:Activate()
                                        pcall(function() mouse1click() end)
                                        task.wait(1.5)

                                        local ignored = Workspace:FindFirstChild("Ignored")
                                        local drops = ignored and ignored:FindFirstChild("Drops")
                                        if drops then
                                            for _, drop in ipairs(drops:GetChildren()) do
                                                if drop:IsA("BasePart") or drop:IsA("Model") then
                                                    local dPos = drop:IsA("Model") and drop:GetPivot().Position or drop.Position
                                                    if (dPos - atm.Position).Magnitude < 50 then
                                                        char:PivotTo(CFrame.new(dPos + Vector3.new(0, 3, 0)))
                                                        task.wait(0.1)
                                                        local cd = drop:FindFirstChildOfClass("ClickDetector")
                                                        if cd then
                                                            pcall(function() fireclickdetector(cd) end)
                                                        else
                                                            pcall(function() mouse1click() end)
                                                        end
                                                    end
                                                end
                                            end
                                        end

                                        Rayfield:Notify({Title = "Farm", Content = "Finished sweep. Waiting 2 mins.", Duration = 3})
                                        waitFarm(120)
                                    end
                                end
                            end
                            if not foundAny then
                                Rayfield:Notify({Title = "Farm", Content = "No valid ATMs found. Retrying in 10s.", Duration = 3})
                                waitFarm(10)
                            end
                        else
                            Rayfield:Notify({Title = "Farm", Content = "ATMs folder not found.", Duration = 3})
                            waitFarm(5)
                        end
                    end
                end
                isFarming = false
            end)
        end
    end
})

-- ============================================================
--  TAB 5: WAYPOINTS
-- ============================================================
local WaypointTab = Window:CreateTab("Waypoints", 4483362458)

local wpStorage
local function initWaypointStorage()
    local env
    if getgenv then env = getgenv() else env = _G end
    if not env.ZHD_Waypoints then env.ZHD_Waypoints = {} end
    wpStorage = env.ZHD_Waypoints
end
initWaypointStorage()

local function getWaypointNames()
    local names = {}
    for name in pairs(wpStorage) do table.insert(names, name) end
    table.sort(names)
    return names
end

local selectedWaypoint = nil
local waypointInputName = ""

local function getWaypointDropdownOptions()
    local names = getWaypointNames()
    if #names == 0 then return { "(No waypoints saved)" } end
    return names
end

addSection(WaypointTab, "Create Waypoint")

WaypointTab:CreateInput({
    Name = "Waypoint Name",
    PlaceholderText = "e.g. Safe Spot / Bank",
    RemoveTextAfterFocusLost = false,
    Callback = function(text) waypointInputName = text end
})

local waypointDropdown = WaypointTab:CreateDropdown({
    Name = "Select Waypoint",
    Options = getWaypointDropdownOptions(),
    CurrentOption = nil,
    MultipleOptions = false,
    Callback = function(option)
        if option == "(No waypoints saved)" then selectedWaypoint = nil; return end
        if type(option) == "table" then
            selectedWaypoint = option[1]
        else
            selectedWaypoint = option
        end
    end
})

local waypointCountLabel = WaypointTab:CreateLabel("Waypoints saved: " .. tostring(#getWaypointNames()))

local function refreshWaypointUI()
    local names = getWaypointNames()
    if selectedWaypoint and not wpStorage[selectedWaypoint] then selectedWaypoint = nil end
    local opts = getWaypointDropdownOptions()
    if waypointDropdown and waypointDropdown.Refresh then
        pcall(function() waypointDropdown:Refresh(opts) end)
    end
    if selectedWaypoint then
        pcall(function() waypointDropdown:Set(selectedWaypoint) end)
    end
    if waypointCountLabel and waypointCountLabel.Set then
        pcall(function() waypointCountLabel:Set("Waypoints saved: " .. tostring(#names)) end)
    end
end

addSection(WaypointTab, "Manage Waypoints")

WaypointTab:CreateButton({
    Name = "Save Current Position as Waypoint",
    Callback = function()
        if not waypointInputName or waypointInputName == "" then
            Rayfield:Notify({Title = "Waypoints", Content = "Enter a name first.", Duration = 3})
            return
        end
        local char, hrp = getCharacter(LocalPlayer)
        if not char or not hrp then
            Rayfield:Notify({Title = "Waypoints", Content = "Character not loaded.", Duration = 3})
            return
        end
        wpStorage[waypointInputName] = hrp.CFrame
        selectedWaypoint = waypointInputName
        refreshWaypointUI()
        Rayfield:Notify({Title = "Waypoints", Content = "Saved '" .. waypointInputName .. "'", Duration = 3})
    end
})

WaypointTab:CreateButton({
    Name = "Teleport to Selected Waypoint",
    Callback = function()
        if not selectedWaypoint then
            Rayfield:Notify({Title = "Waypoints", Content = "Select a waypoint from the dropdown first.", Duration = 3})
            return
        end
        local cf = wpStorage[selectedWaypoint]
        if not cf then
            Rayfield:Notify({Title = "Waypoints", Content = "Waypoint '" .. selectedWaypoint .. "' missing.", Duration = 3})
            return
        end
        local char, hrp = getCharacter(LocalPlayer)
        if not char or not hrp then
            Rayfield:Notify({Title = "Waypoints", Content = "Character not loaded.", Duration = 3})
            return
        end

        pcall(function() hrp.Anchored = false end)
        local flyBV = hrp:FindFirstChild("ZHD_Fly")
        if flyBV then pcall(function() flyBV:Destroy() end) end
        pcall(function()
            hrp.Velocity = Vector3.zero
            hrp.AssemblyLinearVelocity = Vector3.zero
        end)

        local targetPos = cf.Position + Vector3.new(0, 3, 0)
        local targetCF = CFrame.new(targetPos) * (cf - cf.Position)

        local ok = pcall(function() char:PivotTo(targetCF) end)
        if not ok then ok = pcall(function() hrp.CFrame = targetCF end) end

        if ok then
            Rayfield:Notify({Title = "Waypoints", Content = "Teleported to '" .. selectedWaypoint .. "'", Duration = 3})
        else
            Rayfield:Notify({Title = "Waypoints", Content = "Teleport failed. Try again.", Duration = 3})
        end
    end
})

WaypointTab:CreateButton({
    Name = "Update Selected with Current Position",
    Callback = function()
        if not selectedWaypoint then
            Rayfield:Notify({Title = "Waypoints", Content = "Select a waypoint first.", Duration = 3})
            return
        end
        local char, hrp = getCharacter(LocalPlayer)
        if not char or not hrp then return end
        wpStorage[selectedWaypoint] = hrp.CFrame
        Rayfield:Notify({Title = "Waypoints", Content = "Updated '" .. selectedWaypoint .. "'", Duration = 3})
    end
})

WaypointTab:CreateButton({
    Name = "Delete Selected Waypoint",
    Callback = function()
        if not selectedWaypoint then
            Rayfield:Notify({Title = "Waypoints", Content = "Select a waypoint first.", Duration = 3})
            return
        end
        local name = selectedWaypoint
        wpStorage[name] = nil
        selectedWaypoint = nil
        refreshWaypointUI()
        Rayfield:Notify({Title = "Waypoints", Content = "Deleted '" .. name .. "'", Duration = 3})
    end
})

WaypointTab:CreateButton({
    Name = "Refresh Waypoint List",
    Callback = function() refreshWaypointUI() end
})

-- ============================================================
--  TAB 6: Speed & Jump
-- ============================================================
local MoveTab = Window:CreateTab("Speed / Jump", 4483362458)
local speedEnabled = false
local jumpEnabled  = false
local customSpeed  = 16
local customJump   = 50
local originalFriction = {}
local highFriction = PhysicalProperties.new(0.7, 5, 0.5, 1, 1)

addSection(MoveTab, "Movement")

MoveTab:CreateSlider({
    Name = "Walk Speed",
    Range = {16, 250},
    Increment = 1,
    Suffix = "studs/s",
    CurrentValue = 16,
    Flag = "SpeedValue",
    Callback = function(v) customSpeed = v end
})

MoveTab:CreateSlider({
    Name = "Jump Power",
    Range = {50, 500},
    Increment = 1,
    Suffix = "",
    CurrentValue = 50,
    Flag = "JumpValue",
    Callback = function(v) customJump = v end
})

MoveTab:CreateToggle({
    Name = "Enable Custom Speed (Anti-Slip)",
    CurrentValue = false,
    Flag = "SpeedToggle",
    Callback = function(v) speedEnabled = v end
})

MoveTab:CreateToggle({
    Name = "Enable Custom Jump",
    CurrentValue = false,
    Flag = "JumpToggle",
    Callback = function(v) jumpEnabled = v end
})

trackConnection(RunService.Heartbeat:Connect(function()
    local char, hrp, hum = getCharacter(LocalPlayer)
    if not char or not hum or not hrp then return end

    if speedEnabled then
        hum.WalkSpeed = customSpeed
        if hrp.CustomPhysicalProperties ~= highFriction then
            if not originalFriction[hrp] then originalFriction[hrp] = hrp.CustomPhysicalProperties end
            hrp.CustomPhysicalProperties = highFriction
        end
    else
        if originalFriction[hrp] then
            hrp.CustomPhysicalProperties = originalFriction[hrp]
            originalFriction[hrp] = nil
        end
    end

    if jumpEnabled then
        if not hum.UseJumpPower then hum.UseJumpPower = true end
        hum.JumpPower = customJump
    end
end))

trackConnection(LocalPlayer.CharacterAdded:Connect(function(char)
    originalFriction = {}
    task.wait(0.5)
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if hrp then hrp.Anchored = false end
end))

-- ============================================================
--  TAB 7: Protection
-- ============================================================
local ProtectionTab = Window:CreateTab("Protection", 4483362458)
local antiStompEnabled = false

addSection(ProtectionTab, "Anti-Stomp")

ProtectionTab:CreateToggle({
    Name = "Enable Anti-Stomp",
    CurrentValue = false,
    Flag = "AntiStompToggle",
    Callback = function(v) antiStompEnabled = v end
})

trackConnection(RunService.Heartbeat:Connect(function()
    if not antiStompEnabled then return end
    local char, hrp, hum = getCharacter(LocalPlayer)
    if not char or not hrp or not hum then return end

    local be = char:FindFirstChild("BodyEffects")
    local isKO = be and be:FindFirstChild("K.O") and be["K.O"].Value
    local isDead = be and be:FindFirstChild("Dead") and be["Dead"].Value

    if isKO or isDead or hum.Health <= 0 then
        hrp.CFrame = CFrame.new(0, -5000, 0)
        hrp.Anchored = true
        hrp.CanCollide = false
        hum.Health = 0
        if not _G.AntiStompNotified then
            _G.AntiStompNotified = true
            Rayfield:Notify({Title = "Anti-Stomp", Content = "Voided and respawned.", Duration = 3})
            task.delay(5, function() _G.AntiStompNotified = nil end)
        end
    end
end))

addSection(ProtectionTab, "Godmode (game-specific)")

local godmodeEnabled = false

local function applyGodmode(state)
    godmodeEnabled = state
    if not state then return end

    local char = LocalPlayer.Character
    if not char then
        Rayfield:Notify({Title = "Godmode", Content = "Character not loaded.", Duration = 3})
        return
    end

    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then
        Rayfield:Notify({Title = "Godmode", Content = "No Humanoid found.", Duration = 3})
        return
    end

    pcall(function() hum.Health = 0 end)

    local newChar
    local ok, result = pcall(function() return LocalPlayer.CharacterAdded:Wait() end)
    if ok then newChar = result else return end
    task.wait(0.3)

    pcall(function()
        local rc = newChar:FindFirstChild("RagdollConstraints")
        if rc then rc:Destroy() end
    end)
    pcall(function()
        local spoof = Instance.new("Folder")
        spoof.Name = "FULLY_LOADED_CHAR"
        spoof.Parent = newChar
    end)
    pcall(function()
        local val = Instance.new("BoolValue", newChar)
        val.Name = "RagdollConstraints"
    end)
    pcall(function()
        local be = newChar:FindFirstChild("BodyEffects")
        if be then
            local bp = be:FindFirstChild("BreakingParts")
            if bp then bp:Destroy() end
        end
    end)

    Rayfield:Notify({
        Title = "Godmode",
        Content = "Attempted. Works on Da Hood-style games only.",
        Duration = 4
    })
end

ProtectionTab:CreateToggle({
    Name = "Enable Godmode (Da Hood–style)",
    CurrentValue = false,
    Callback = function(v) applyGodmode(v) end
})

ProtectionTab:CreateLabel("⚠ Kills you once to spoof. May conflict with Anti-Stomp.")

-- ============================================================
--  TAB 8: Performance
-- ============================================================
local PerfTab = Window:CreateTab("Performance", 4483362458)

local fpsBoostEnabled = false
local fpsCapValue = 9999
local oldFpsCap = 60
local lightingEffectsDisabled = false
local disabledEffects = {}

addSection(PerfTab, "FPS Boost")

PerfTab:CreateToggle({
    Name = "Enable FPS Boost",
    CurrentValue = false,
    Callback = function(v)
        fpsBoostEnabled = v
        if v then
            pcall(function() setfpscap(fpsCapValue) end)
        else
            pcall(function() setfpscap(oldFpsCap) end)
        end
    end
})

PerfTab:CreateSlider({
    Name = "FPS Cap",
    Range = {60, 9999},
    Increment = 60,
    Suffix = "fps",
    CurrentValue = 9999,
    Callback = function(v)
        fpsCapValue = v
        if fpsBoostEnabled then pcall(function() setfpscap(v) end) end
    end
})

addSection(PerfTab, "Visual Cleanup")

PerfTab:CreateToggle({
    Name = "Disable Heavy Lighting Effects",
    CurrentValue = false,
    Callback = function(v)
        lightingEffectsDisabled = v
        local effectNames = { "BloomEffect", "BlurEffect", "SunRaysEffect", "DepthOfFieldEffect", "ColorCorrectionEffect" }
        if v then
            for _, name in ipairs(effectNames) do
                local eff = Lighting:FindFirstChildOfClass(name) or Lighting:FindFirstChild(name)
                if eff and eff:IsA("PostEffect") then
                    disabledEffects[eff] = eff.Enabled
                    pcall(function() eff.Enabled = false end)
                end
            end
            pcall(function()
                Lighting.GlobalShadows = false
                Lighting.FogEnd = 1e6
                Lighting.Brightness = 2
            end)
        else
            for eff, wasEnabled in pairs(disabledEffects) do
                if eff and eff.Parent then pcall(function() eff.Enabled = wasEnabled end) end
            end
            disabledEffects = {}
        end
    end
})

-- ============================================================
--  TAB 9: UI / Disable-Enable
-- ============================================================
local UITab = Window:CreateTab("Disable/Enable", 4483362458)

local hideShopHoverEnabled = false
local aimFrames = {}
local shopHoverFrame = nil
local aimStatusLabel = nil
local lastCacheSearch = 0
local lastShopHoverSearch = 0

-- FIX: hoist Color3 constants (were allocated every frame per crosshair element)
local COLOR_CROSSHAIR_ON  = Color3.fromRGB(21, 255, 0)
local COLOR_CROSSHAIR_OFF = Color3.fromRGB(255, 255, 255)
local COLOR_BLACK         = Color3.fromRGB(0, 0, 0)

local function updateFrameAppearance(frame, isEnabled)
    if not frame or not frame.Parent then return end
    if isEnabled then
        if frame.BackgroundColor3 ~= COLOR_CROSSHAIR_ON then
            frame.BackgroundColor3 = COLOR_CROSSHAIR_ON
        end
        local stroke = frame:FindFirstChild("ZHD_Stroke")
        if not stroke then
            stroke = Instance.new("UIStroke")
            stroke.Name = "ZHD_Stroke"
            stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            stroke.Thickness = 1
            stroke.Parent = frame
        end
        if stroke.Color ~= COLOR_BLACK then stroke.Color = COLOR_BLACK end
    else
        if frame.BackgroundColor3 ~= COLOR_CROSSHAIR_OFF then
            frame.BackgroundColor3 = COLOR_CROSSHAIR_OFF
        end
        local stroke = frame:FindFirstChild("ZHD_Stroke")
        if stroke then stroke:Destroy() end
    end
end

local function hookFrame(frame)
    if frame:GetAttribute("ZHD_Hooked") then return end
    frame:SetAttribute("ZHD_Hooked", true)

    trackConnection(frame:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
        updateFrameAppearance(frame, camlockEnabled)
    end))

    trackConnection(frame.ChildRemoved:Connect(function(child)
        if child.Name == "ZHD_Stroke" and camlockEnabled then
            updateFrameAppearance(frame, true)
        end
    end))
end

local function findCrosshairFrames()
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if not playerGui then return {} end
    local aimFolders = {}
    local mainGui = playerGui:FindFirstChild("MainScreenGui")
    if mainGui then
        local helpful = mainGui:FindFirstChild("Helpful")
        if helpful then
            local a = helpful:FindFirstChild("Aim")
            if a then table.insert(aimFolders, a) end
        end
    end
    if mainGui then
        for _, desc in ipairs(mainGui:GetDescendants()) do
            if desc.Name == "Aim" and (desc:IsA("Frame") or desc:IsA("Folder")) then
                if not table.find(aimFolders, desc) then table.insert(aimFolders, desc) end
            end
        end
    end
    if #aimFolders == 0 then
        for _, desc in ipairs(playerGui:GetDescendants()) do
            if desc.Name == "Aim" and (desc:IsA("Frame") or desc:IsA("Folder")) then
                table.insert(aimFolders, desc)
            end
        end
    end
    local frames = {}
    for _, aimFolder in ipairs(aimFolders) do
        if aimFolder:IsA("Frame") or aimFolder:IsA("TextLabel") then
            if not table.find(frames, aimFolder) then table.insert(frames, aimFolder) end
        end
        for _, desc in ipairs(aimFolder:GetDescendants()) do
            if (desc:IsA("Frame") or desc:IsA("TextLabel")) and not desc:IsA("ImageLabel") and not desc:IsA("ImageButton") then
                if not table.find(frames, desc) then table.insert(frames, desc) end
            end
        end
    end
    return frames
end

local function isCacheValid()
    if #aimFrames == 0 then return false end
    for _, f in ipairs(aimFrames) do
        if not f or not f.Parent then return false end
    end
    return true
end

-- FIX: always throttled, never per-frame; also throttles ShopHover search
local function updateUICache()
    local now = tick()
    if now - lastCacheSearch > 2 or (not isCacheValid() and now - lastCacheSearch > 0.5) then
        aimFrames = findCrosshairFrames()
        for _, f in ipairs(aimFrames) do hookFrame(f) end
        lastCacheSearch = now
    end
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if playerGui and (not shopHoverFrame or not shopHoverFrame.Parent)
        and now - lastShopHoverSearch > 3 then
        lastShopHoverSearch = now
        local shopHover = playerGui:FindFirstChild("ShopHover", true)
        if shopHover then
            local frame = shopHover:FindFirstChild("Frame")
            if frame and frame:IsA("GuiObject") then
                shopHoverFrame = frame
            elseif shopHover:IsA("GuiObject") then
                shopHoverFrame = shopHover
            end
        end
    end
end

addSection(UITab, "Crosshair Settings")
aimStatusLabel = UITab:CreateLabel("Crosshair: Searching for UI...")

addSection(UITab, "UI Elements")

UITab:CreateToggle({
    Name = "Hide ShopHover",
    CurrentValue = false,
    Flag = "Hide_ShopHover",
    Callback = function(v) hideShopHoverEnabled = v end
})

-- FIX: debounce cache invalidation from DescendantAdded
local pg = LocalPlayer:FindFirstChild("PlayerGui")
if pg then
    local lastInvalidate = 0
    trackConnection(pg.DescendantAdded:Connect(function(desc)
        if desc.Name == "Aim" then
            local now = tick()
            if now - lastInvalidate > 0.5 then
                lastInvalidate = now
                lastCacheSearch = 0
            end
        end
    end))
end

trackConnection(RunService.RenderStepped:Connect(function()
    updateUICache()

    if aimStatusLabel and aimStatusLabel.Set then
        if #aimFrames > 0 then
            aimStatusLabel._lastTxt = "Crosshair: " .. #aimFrames .. " elements found"
        else
            aimStatusLabel._lastTxt = "Crosshair: Not found yet (waiting...)"
        end
        if aimStatusLabel._lastTxt ~= aimStatusLabel._lastSet then
            aimStatusLabel._lastSet = aimStatusLabel._lastTxt
            pcall(function() aimStatusLabel:Set(aimStatusLabel._lastTxt) end)
        end
    end

    if #aimFrames > 0 then
        for _, frame in ipairs(aimFrames) do
            updateFrameAppearance(frame, camlockEnabled)
        end
    end

    if shopHoverFrame and shopHoverFrame.Parent then
        local shouldBeVisible = not hideShopHoverEnabled
        if shopHoverFrame.Visible ~= shouldBeVisible then
            shopHoverFrame.Visible = shouldBeVisible
        end
    end
end))

-- ============================================================
--  TAB 10: Cool Stuff
-- ============================================================
local CoolTab = Window:CreateTab("Cool Stuff", 4483362458)

addSection(CoolTab, "Movement Utilities")

local noclipEnabled = false
CoolTab:CreateToggle({
    Name = "Noclip",
    CurrentValue = false,
    Flag = "NoclipToggle",
    Callback = function(v) noclipEnabled = v end
})

trackConnection(RunService.Stepped:Connect(function()
    if noclipEnabled then
        local char = LocalPlayer.Character
        if char then
            for _, v in pairs(char:GetDescendants()) do
                if v:IsA("BasePart") and v.CanCollide then v.CanCollide = false end
            end
        end
    end
end))

local infJumpEnabled = false
CoolTab:CreateToggle({
    Name = "Infinite Jump",
    CurrentValue = false,
    Flag = "InfJumpToggle",
    Callback = function(v) infJumpEnabled = v end
})

trackConnection(UserInputService.JumpRequest:Connect(function()
    if infJumpEnabled then
        local char, _, hum = getCharacter(LocalPlayer)
        if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
    end
end))

local clickTPEnabled = false
CoolTab:CreateToggle({
    Name = "Click Teleport",
    CurrentValue = false,
    Flag = "ClickTPToggle",
    Callback = function(v) clickTPEnabled = v end
})

trackConnection(UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 and clickTPEnabled then
        local mouse = LocalPlayer:GetMouse()
        local char, hrp = getCharacter(LocalPlayer)
        if mouse.Hit and hrp then hrp.CFrame = CFrame.new(mouse.Hit.Position + Vector3.new(0, 3, 0)) end
    end
end))

addSection(CoolTab, "Fly")

local flyEnabled = false
local flySpeed = 50
local flyConn = nil

CoolTab:CreateSlider({
    Name = "Fly Speed",
    Range = {10, 200},
    Increment = 1,
    Suffix = "speed",
    CurrentValue = 50,
    Flag = "FlySpeedValue",
    Callback = function(v) flySpeed = v end
})

local function toggleFly(state)
    flyEnabled = state
    local char, hrp, hum = getCharacter(LocalPlayer)
    if not char or not hrp then return end
    if state then
        local bv = Instance.new("BodyVelocity")
        bv.Name = "ZHD_Fly"
        bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
        bv.Parent = hrp
        if flyConn then flyConn:Disconnect() end
        flyConn = trackConnection(RunService.RenderStepped:Connect(function()
            local c, h = getCharacter(LocalPlayer)
            if not c or not h or not flyEnabled then return end
            local b = h:FindFirstChild("ZHD_Fly")
            if not b then return end
            local moveDir = Vector3.new(0, 0, 0)
            local cam = Workspace.CurrentCamera
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir = moveDir + cam.CFrame.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir = moveDir - cam.CFrame.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir = moveDir - cam.CFrame.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir = moveDir + cam.CFrame.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDir = moveDir + Vector3.new(0, 1, 0) end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then moveDir = moveDir - Vector3.new(0, 1, 0) end
            if moveDir.Magnitude > 0 then b.Velocity = moveDir.Unit * flySpeed else b.Velocity = Vector3.new(0, 0, 0) end
        end))
    else
        if flyConn then flyConn:Disconnect() end
        local b = hrp:FindFirstChild("ZHD_Fly")
        if b then b:Destroy() end
    end
end

CoolTab:CreateToggle({
    Name = "Enable Fly (WASD + Space/Shift)",
    CurrentValue = false,
    Flag = "FlyToggle",
    Callback = function(v) toggleFly(v) end
})

trackConnection(LocalPlayer.CharacterAdded:Connect(function()
    if flyEnabled then task.wait(1); toggleFly(true) end
end))

addSection(CoolTab, "Server / Chat")

CoolTab:CreateButton({
    Name = "Rejoin Server",
    Callback = function()
        Rayfield:Notify({
            Title = "Rejoining Server...",
            Content = "Attempting to teleport you back to this server.",
            Duration = 3
        })
        task.wait(1)
        pcall(function()
            TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
        end)
    end
})

local function toggleFullChat(state)
    if state then
        pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, true) end)
        if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
            local chatWindow = TextChatService:FindFirstChild("ChatWindowConfiguration")
            if chatWindow then pcall(function() chatWindow.Enabled = true end) end
            TextChatService.OnIncomingMessage = function(message)
                local props = Instance.new("TextChatMessageProperties")
                props.Text = message.Text
                return props
            end
        end
    else
        if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
            TextChatService.OnIncomingMessage = nil
        end
    end
end

CoolTab:CreateToggle({
    Name = "Force Full Chat (TextChatService / CoreGui)",
    CurrentValue = false,
    Flag = "FullChatToggle",
    Callback = function(v) toggleFullChat(v) end
})

-- ============================================================
--  TAB 11: OPENING (TokenCrates / Crates Frame)
-- ============================================================
local OpeningTab = Window:CreateTab("Opening", 4483362458)
addSection(OpeningTab, "Token Crates")

local function getCratesFrame()
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    local tokenCrates = playerGui and playerGui:FindFirstChild("TokenCrates", true)
    if not tokenCrates then
        local coreGui = game:GetService("CoreGui")
        tokenCrates = coreGui:FindFirstChild("TokenCrates", true)
    end
    if tokenCrates then
        if tokenCrates:IsA("ScreenGui") then tokenCrates.Enabled = true end
        return tokenCrates:FindFirstChild("Crates", true)
    end
    return nil
end

local openingCratesToggle
openingCratesToggle = OpeningTab:CreateToggle({
    Name = "Show Crates Frame",
    CurrentValue = false,
    Callback = function(v)
        local crates = getCratesFrame()
        if crates and crates:IsA("GuiObject") then
            crates.Visible = v
        else
            Rayfield:Notify({Title = "Opening", Content = "TokenCrates -> Crates not found!", Duration = 3})
        end
    end
})

OpeningTab:CreateButton({
    Name = "Toggle Crates Frame (Visible True/False)",
    Callback = function()
        local crates = getCratesFrame()
        if crates and crates:IsA("GuiObject") then
            crates.Visible = not crates.Visible
            if openingCratesToggle and openingCratesToggle.Set then
                pcall(function() openingCratesToggle:Set(crates.Visible) end)
            end
            Rayfield:Notify({
                Title = "Opening",
                Content = "Crates Visible: " .. tostring(crates.Visible),
                Duration = 2
            })
        else
            Rayfield:Notify({Title = "Opening", Content = "TokenCrates -> Crates not found!", Duration = 3})
        end
    end
})

OpeningTab:CreateButton({
    Name = "Force Crates Visible True",
    Callback = function()
        local crates = getCratesFrame()
        if crates and crates:IsA("GuiObject") then
            crates.Visible = true
            if openingCratesToggle and openingCratesToggle.Set then
                pcall(function() openingCratesToggle:Set(true) end)
            end
        else
            Rayfield:Notify({Title = "Opening", Content = "TokenCrates -> Crates not found!", Duration = 3})
        end
    end
})

OpeningTab:CreateButton({
    Name = "Force Crates Visible False",
    Callback = function()
        local crates = getCratesFrame()
        if crates and crates:IsA("GuiObject") then
            crates.Visible = false
            if openingCratesToggle and openingCratesToggle.Set then
                pcall(function() openingCratesToggle:Set(false) end)
            end
        else
            Rayfield:Notify({Title = "Opening", Content = "TokenCrates -> Crates not found!", Duration = 3})
        end
    end
})

OpeningTab:CreateLabel("Targets: PlayerGui.TokenCrates.Crates")

-- ============================================================
--  Player List Refresh & ESP Lifecycle
-- ============================================================
trackConnection(Players.PlayerAdded:Connect(function(plr)
    if targetDropdown then pcall(function() targetDropdown:Refresh(getESPList()) end) end
    if enemiesDropdown then pcall(function() enemiesDropdown:Refresh(getESPList()) end) end
    if friendsDropdown then pcall(function() friendsDropdown:Refresh(getESPList()) end) end
    rebuildTeamSets()
    clearPlayerCache(plr)
    -- FIX: track CharacterAdded for newly joined players
    if plr ~= LocalPlayer then
        trackConnection(plr.CharacterAdded:Connect(function()
            clearPlayerCache(plr)
        end))
    end
end))

-- FIX: track CharacterAdded connections for pre-existing players
for _, plr in ipairs(Players:GetPlayers()) do
    if plr ~= LocalPlayer then
        trackConnection(plr.CharacterAdded:Connect(function()
            clearPlayerCache(plr)
        end))
    end
end

trackConnection(Players.PlayerRemoving:Connect(function(plr)
    if targetDropdown then pcall(function() targetDropdown:Refresh(getESPList()) end) end
    if enemiesDropdown then pcall(function() enemiesDropdown:Refresh(getESPList()) end) end
    if friendsDropdown then pcall(function() friendsDropdown:Refresh(getESPList()) end) end
    cleanupPlayerESP(plr)
    clearPlayerCache(plr)
    ActiveTargets[plr] = nil
    rebuildTeamSets()
    if assistLockedTarget == plr then
        assistLockedTarget = nil
        lockedTarget = nil
    end
    if lockedTarget == plr then lockedTarget = nil end
end))

-- ============================================================
--  LOAD CONFIGURATION & CLEANUP
-- ============================================================
pcall(function() Rayfield:LoadConfiguration() end)

task.spawn(function()
    task.wait(0.5)
    rebuildTeamSets()
    pcall(function()
        if targetDropdown then targetDropdown:Refresh(getESPList()) end
        if enemiesDropdown then enemiesDropdown:Refresh(getESPList()) end
        if friendsDropdown then friendsDropdown:Refresh(getESPList()) end
    end)
end)

_G.ZHD_BountyHunter_Cleanup = function()
    running = false
    toggleFly(false)
    toggleFullChat(false)
    if FovCircle then pcall(function() FovCircle:Remove() end) end
    atmFarmEnabled = false

    pcall(function() RunService:UnbindFromRenderStep("ZHD_Camlock") end)

    if fpsBoostEnabled then pcall(function() setfpscap(oldFpsCap or 60) end) end

    if lightingEffectsDisabled then
        for eff, wasEnabled in pairs(disabledEffects) do
            if eff and eff.Parent then pcall(function() eff.Enabled = wasEnabled end) end
        end
        disabledEffects = {}
    end

    local Camera = Workspace.CurrentCamera
    if Camera and Camera.CameraType == Enum.CameraType.Scriptable then
        Camera.CameraType = Enum.CameraType.Custom
    end

    cleanupAllESP()

    for _, conn in ipairs(connections) do pcall(function() conn:Disconnect() end) end
    for _, thread in ipairs(threads) do pcall(function() task.cancel(thread) end) end
    if Window and Window.Destroy then pcall(function() Window:Destroy() end) end

    _G.ZHD_BountyHunter_Cleanup = nil
    _G.AntiStompNotified = nil
end

Rayfield:Notify({
    Title = "ZHD by horrorzor.",
    Content = "Loaded. Q = aim lock. F = force release target.",
    Duration = 5
})

print("[ZHD] Script fully loaded successfully")
