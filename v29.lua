-- ============================================================
--  Z: ZHD – Bounty Hunter Suite (Rayfield UI)
-- ============================================================

print("[ZHD] Script started")

-- ------------------------------------------------------------------
--  AUTO-REJOIN / TP HANDLER
-- ------------------------------------------------------------------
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

-- ------------------------------------------------------------------
--  CLEANUP PREVIOUS EXECUTION
-- ------------------------------------------------------------------
if _G.ZHD_BountyHunter_Cleanup then
    pcall(_G.ZHD_BountyHunter_Cleanup)
end

local connections = {}
local threads = {}
local running = true
local Hitboxes = {}

local function trackConnection(conn)
    table.insert(connections, conn)
    return conn
end

local function trackThread(thread)
    table.insert(threads, thread)
    return thread
end

-- ------------------------------------------------------------------
--  LOAD RAYFIELD
-- ------------------------------------------------------------------
local Rayfield = nil
local rayfieldUrls = {
    "https://sirius.menu/rayfield",
    "https://raw.githubusercontent.com/shlexware/Rayfield/main/source"
}

for _, url in ipairs(rayfieldUrls) do
    local ok, result = pcall(function()
        return loadstring(game:HttpGet(url))()
    end)
    if ok and result then
        Rayfield = result
        break
    end
end

if not Rayfield then
    warn("[ZHD] Failed to load Rayfield.")
    return
end

print("[ZHD] Rayfield loaded")

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterGui       = game:GetService("StarterGui")
local TextChatService  = game:GetService("TextChatService")
local Workspace        = game:GetService("Workspace")
local Lighting         = game:GetService("Lighting")

-- ------------------------------------------------------------------
--  Utility functions
-- ------------------------------------------------------------------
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

local function getTorso(char)
    if not char then return nil end
    return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or char:FindFirstChild("HumanoidRootPart")
end

local function getArmor(plr)
    local df = plr:FindFirstChild("DataFolder")
    if df then
        local info = df:FindFirstChild("Information")
        if info then
            local armor = info:FindFirstChild("ArmorSave")
            if armor then return armor.Value end
        end
    end
    return 0
end

local hasDrawingSquare = pcall(function() return Drawing.new("Square") end)
local hasDrawingCircle = pcall(function() return Drawing.new("Circle") end)
local hasDrawingText   = pcall(function() return Drawing.new("Text") end)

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

-- ------------------------------------------------------------------
--  PER-PLAYER STATE CACHE
-- ------------------------------------------------------------------
local PlayerStateCache = {}

local function clearPlayerState(plr)
    if plr then PlayerStateCache[plr] = nil end
end

local function clearAllPlayerStates()
    PlayerStateCache = {}
end

local function getPlayerState(plr)
    local char = plr.Character
    if not char then return nil end

    local state = PlayerStateCache[plr]
    if state and state.char ~= char then
        state = nil
    end

    if not state then
        state = {
            char  = char,
            isR15 = char:FindFirstChild("UpperTorso") ~= nil,
        }
        PlayerStateCache[plr] = state
    end

    if not state.hum    or not state.hum.Parent    then state.hum    = char:FindFirstChild("Humanoid") end
    if not state.hrp    or not state.hrp.Parent    then state.hrp    = char:FindFirstChild("HumanoidRootPart") end
    if not state.head   or not state.head.Parent   then state.head   = char:FindFirstChild("Head") end

    if not state.torso or not state.torso.Parent then
        if state.isR15 then
            state.torso = char:FindFirstChild("UpperTorso")
                or char:FindFirstChild("LowerTorso")
                or char:FindFirstChild("HumanoidRootPart")
        else
            state.torso = char:FindFirstChild("Torso")
                or char:FindFirstChild("UpperTorso")
                or char:FindFirstChild("HumanoidRootPart")
        end
    end

    if not state.armorRef or not state.armorRef.Parent then
        local df = plr:FindFirstChild("DataFolder")
        if df then
            local info = df:FindFirstChild("Information")
            if info then state.armorRef = info:FindFirstChild("ArmorSave") end
        end
    end

    return state
end

local function getBones(state)
    if state.bones then return state.bones end
    local char  = state.char
    local head  = state.head
    local upper = char:FindFirstChild("UpperTorso")
    local lower = char:FindFirstChild("LowerTorso")
    local bones

    if upper then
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

        bones = {
            {head, upper}, {upper, lower},
            {upper, lua}, {lua, lla}, {lla, lh},
            {upper, rua}, {rua, rla}, {rla, rh},
            {lower, lul}, {lul, lll}, {lll, lf},
            {lower, rul}, {rul, rll}, {rll, rf},
        }
    else
        local torso = char:FindFirstChild("Torso")
        local la    = char:FindFirstChild("Left Arm")
        local ra    = char:FindFirstChild("Right Arm")
        local ll    = char:FindFirstChild("Left Leg")
        local rl    = char:FindFirstChild("Right Leg")
        bones = {
            {head, torso}, {torso, la}, {torso, ra},
            {torso, ll}, {torso, rl},
        }
    end

    state.bones = bones
    return bones
end

-- ------------------------------------------------------------------
--  Rayfield Window
-- ------------------------------------------------------------------
local Window = Rayfield:CreateWindow({
    Name = "ZHD | Bounty Hunter",
    LoadingTitle = "ZHD by horrorzor.",
    LoadingSubtitle = "by Rayfield",
    ConfigurationSaving = {
        Enabled = true,
        FolderName = "ZHD_BountyHunter",
        FileName = "Config_v2",
        IgnoreList = {
            "SearchPlayerInput",
            "Hide_ShopHover",
            "ESP_ShowHealth",
            "SpamClick_Enabled",
            "SpamClick_Interval"
        }
    },
    KeySystem = false
})

print("[ZHD] Window created")

-- ============================================================
--  TEAM LISTS
-- ============================================================
local FriendsSet         = {}
local EnemiesSet         = {}
local ESPSelectedPlayers = {}
local ESPTargetNames     = {}
local EnemyNames         = {}
local FriendNames        = {}

local function isEnemy(plr)  return EnemiesSet[plr] == true end
local function isFriend(plr) return FriendsSet[plr] == true end

local function rebuildTeamSets()
    ESPSelectedPlayers = {}
    EnemiesSet = {}
    FriendsSet = {}

    for name in pairs(ESPTargetNames) do
        local plr = Players:FindFirstChild(name)
        if plr then table.insert(ESPSelectedPlayers, plr) end
    end
    for name in pairs(EnemyNames) do
        local plr = Players:FindFirstChild(name)
        if plr then EnemiesSet[plr] = true end
    end
    for name in pairs(FriendNames) do
        local plr = Players:FindFirstChild(name)
        if plr then FriendsSet[plr] = true end
    end
end

-- ============================================================
--  TAB 1: ESP & Teleport  —  OPTIMIZED
-- ============================================================
local ESPTab = Window:CreateTab("ESP / Teleport", 4483362458)

local ESPEnabled          = false
local ESPBoxes            = {}
local HitboxEnabled       = false
local searchInputText     = ""
local showInfoEnabled     = true
local showHealthEnabled   = true
local showSkeletonEnabled = true
local showTracersEnabled  = true
local showLookAtEnabled   = true
local showDistanceEnabled = true

-- Performance settings
local espMaxDistance   = 5000
local espUpdateRate    = 60
local perfModeEnabled  = false
local lastESPUpdateTime = 0

-- Precomputed colors
local COLOR_ENEMY    = Color3.fromRGB(255, 45, 45)
local COLOR_FRIEND   = Color3.fromRGB(45, 255, 90)
local COLOR_NEUTRAL  = Color3.fromRGB(190, 110, 255)
local COLOR_HP_HIGH  = Color3.fromRGB(0, 255, 0)
local COLOR_HP_MED   = Color3.fromRGB(255, 255, 0)
local COLOR_HP_LOW   = Color3.fromRGB(255, 0, 0)

-- Dirty-write helper: only writes if the property actually changed
local function sv(obj, prop, value)
    if obj[prop] ~= value then obj[prop] = value end
end

local function getTeamInfo(plr)
    if isEnemy(plr) then
        return COLOR_ENEMY, "[ENEMY] "
    elseif isFriend(plr) then
        return COLOR_FRIEND, "[FRIEND] "
    end
    return COLOR_NEUTRAL, ""
end

local function destroyDrawing(d)
    if d then pcall(function() d:Remove() end) end
end

local function cleanupPlayerESP(plr)
    if ESPBoxes[plr] then
        if ESPBoxes[plr].highlight then ESPBoxes[plr].highlight:Destroy() end
        if ESPBoxes[plr].billboard then ESPBoxes[plr].billboard:Destroy() end
        if ESPBoxes[plr].drawings then
            for _, d in pairs(ESPBoxes[plr].drawings) do
                if type(d) == "table" then
                    for _, sub in pairs(d) do destroyDrawing(sub) end
                else
                    destroyDrawing(d)
                end
            end
        end
        ESPBoxes[plr] = nil
    end
    if Hitboxes[plr] then
        pcall(function() Hitboxes[plr]:Remove() end)
        Hitboxes[plr] = nil
    end
    clearPlayerState(plr)
end

local function createESP_Drawings()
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
    d.hpFill.Color = Color3.fromRGB(0, 255, 0)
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

    d.tracer = Drawing.new("Line")
    d.tracer.Thickness = 1
    d.tracer.Transparency = 0.5

    d.lookLine = Drawing.new("Line")
    d.lookLine.Thickness = 2
    d.lookLine.Color = Color3.fromRGB(255, 60, 200)
    d.lookLine.Transparency = 0.7

    d.skel = {}
    return d
end

local function getSkelLine(drawings, index)
    if not drawings.skel[index] then
        local l = Drawing.new("Line")
        l.Thickness = 1.5
        l.Transparency = 0.9
        drawings.skel[index] = l
    end
    return drawings.skel[index]
end

local function hideAllDrawings(d)
    sv(d.box,        "Visible", false)
    sv(d.boxOutline, "Visible", false)
    sv(d.hpBg,       "Visible", false)
    sv(d.hpFill,     "Visible", false)
    sv(d.apBg,       "Visible", false)
    sv(d.apFill,     "Visible", false)
    sv(d.name,       "Visible", false)
    sv(d.tracer,     "Visible", false)
    sv(d.lookLine,   "Visible", false)
    for _, l in ipairs(d.skel) do sv(l, "Visible", false) end
end

-- Cached viewport projection — each part queried AT MOST once per frame
local function getScreenFromPart(part, camera, cache)
    if not part or not part.Parent then return nil end
    local cached = cache[part]
    if cached ~= nil then return cached or nil end
    local pos, onScreen = camera:WorldToViewportPoint(part.Position)
    if onScreen then
        local v = Vector2.new(pos.X, pos.Y)
        cache[part] = v
        return v
    end
    cache[part] = false
    return nil
end

local function updateSkeleton(drawings, state, camera, color, vpCache)
    local bones = getBones(state)
    for i, pair in ipairs(bones) do
        local line = getSkelLine(drawings, i)
        local p1 = getScreenFromPart(pair[1], camera, vpCache)
        local p2 = getScreenFromPart(pair[2], camera, vpCache)
        if p1 and p2 then
            sv(line, "From",  p1)
            sv(line, "To",    p2)
            sv(line, "Color", color)
            sv(line, "Visible", true)
        else
            sv(line, "Visible", false)
        end
    end
    for i = #bones + 1, #drawings.skel do
        sv(drawings.skel[i], "Visible", false)
    end
end

local function updatePlayerESP(targetPlayer)
    local state = getPlayerState(targetPlayer)
    if not state or not state.hrp or not state.torso then
        cleanupPlayerESP(targetPlayer)
        return
    end

    local Camera = Workspace.CurrentCamera
    if not Camera then return end

    local hrp = state.hrp
    local color, prefix = getTeamInfo(targetPlayer)

    -- Distance culling using squared magnitude (no sqrt)
    local camPos = Camera.CFrame.Position
    local diff = camPos - hrp.Position
    local distSq = diff.X * diff.X + diff.Y * diff.Y + diff.Z * diff.Z
    if espMaxDistance < 5000 and distSq > espMaxDistance * espMaxDistance then
        local b = ESPBoxes[targetPlayer]
        if b then
            if b.drawings then hideAllDrawings(b.drawings) end
            if b.highlight then b.highlight.Enabled = false end
        end
        return
    end

    if not ESPBoxes[targetPlayer] then ESPBoxes[targetPlayer] = {} end
    local box = ESPBoxes[targetPlayer]

    if hasDrawingSquare and hasDrawingText then
        if not box.drawings then box.drawings = createESP_Drawings() end
        local d = box.drawings

        local head = state.head
        if not head then hideAllDrawings(d); return end

        local vpCache = {}
        local headPos = getScreenFromPart(head, Camera, vpCache)
        if not headPos then hideAllDrawings(d); return end

        local feetWorld = hrp.Position - Vector3.new(0, 2.8, 0)
        local feetPos, feetVis = Camera:WorldToViewportPoint(feetWorld)
        if not (feetVis and headPos) then hideAllDrawings(d); return end

        local headScreenY = headPos.Y
        local boxHeight = math.abs(feetPos.Y - headScreenY) * 1.1
        if boxHeight < 2 then hideAllDrawings(d); return end

        local boxWidth = boxHeight * 0.55
        local boxX = headPos.X - boxWidth / 2
        local boxY = math.min(headScreenY, feetPos.Y) - boxHeight * 0.05

        -- Box
        sv(d.boxOutline, "Position", Vector2.new(boxX - 1, boxY - 1))
        sv(d.boxOutline, "Size",     Vector2.new(boxWidth + 2, boxHeight + 2))
        sv(d.boxOutline, "Visible",  true)

        sv(d.box, "Position", Vector2.new(boxX, boxY))
        sv(d.box, "Size",     Vector2.new(boxWidth, boxHeight))
        sv(d.box, "Color",    color)
        sv(d.box, "Visible",  true)

        -- HP / Armor bars (now respects showHealthEnabled in drawing path)
        if showHealthEnabled then
            local hum = state.hum
            local hp = hum and hum.Health or 0
            local maxHp = hum and hum.MaxHealth or 100
            local armorVal = (state.armorRef and state.armorRef.Parent) and state.armorRef.Value or 0

            local hpRatio = math.clamp(hp / maxHp, 0, 1)
            local apRatio = math.clamp(armorVal / 100, 0, 1)

            local barWidth = 3
            local hpX = boxX - 6
            local apX = boxX - 11

            sv(d.hpBg, "Position", Vector2.new(hpX - 1, boxY - 1))
            sv(d.hpBg, "Size",     Vector2.new(barWidth + 2, boxHeight + 2))
            sv(d.hpBg, "Visible",  true)

            local hpFillHeight = boxHeight * hpRatio
            sv(d.hpFill, "Position", Vector2.new(hpX, boxY + boxHeight - hpFillHeight))
            sv(d.hpFill, "Size",     Vector2.new(barWidth, hpFillHeight))
            local hpColor = (hpRatio > 0.5 and COLOR_HP_HIGH)
                or (hpRatio > 0.25 and COLOR_HP_MED)
                or COLOR_HP_LOW
            sv(d.hpFill, "Color",   hpColor)
            sv(d.hpFill, "Visible", true)

            sv(d.apBg, "Position", Vector2.new(apX - 1, boxY - 1))
            sv(d.apBg, "Size",     Vector2.new(barWidth + 2, boxHeight + 2))
            sv(d.apBg, "Visible",  true)

            local apFillHeight = boxHeight * apRatio
            sv(d.apFill, "Position", Vector2.new(apX, boxY + boxHeight - apFillHeight))
            sv(d.apFill, "Size",     Vector2.new(barWidth, apFillHeight))
            sv(d.apFill, "Visible",  (apRatio > 0))
        else
            sv(d.hpBg, "Visible", false)
            sv(d.hpFill, "Visible", false)
            sv(d.apBg, "Visible", false)
            sv(d.apFill, "Visible", false)
        end

        -- Skip expensive text/skeleton/tracer work for tiny distant boxes
        local renderFull = boxHeight >= 25

        -- Name + distance
        if showInfoEnabled and not perfModeEnabled and renderFull then
            local dist = math.floor(math.sqrt(distSq))
            local txt = prefix .. tostring(targetPlayer.Name)
            if showDistanceEnabled then
                txt = txt .. " [" .. dist .. "m]"
            end
            sv(d.name, "Text",     txt)
            sv(d.name, "Position", Vector2.new(headPos.X, boxY - 16))
            sv(d.name, "Color",    color)
            sv(d.name, "Visible",  true)
        else
            sv(d.name, "Visible", false)
        end

        -- Tracer
        if showTracersEnabled and not perfModeEnabled and renderFull then
            local vp = Camera.ViewportSize
            sv(d.tracer, "From",    Vector2.new(vp.X / 2, vp.Y))
            sv(d.tracer, "To",      Vector2.new(boxX + boxWidth / 2, boxY + boxHeight))
            sv(d.tracer, "Color",   color)
            sv(d.tracer, "Visible", true)
        else
            sv(d.tracer, "Visible", false)
        end

        -- Looking-at line
        if showLookAtEnabled and not perfModeEnabled and renderFull then
            local endPos = head.Position + head.CFrame.LookVector * 6
            local sp2, vis2 = Camera:WorldToViewportPoint(endPos)
            if vis2 then
                sv(d.lookLine, "From",    headPos)
                sv(d.lookLine, "To",      Vector2.new(sp2.X, sp2.Y))
                sv(d.lookLine, "Visible", true)
            else
                sv(d.lookLine, "Visible", false)
            end
        else
            sv(d.lookLine, "Visible", false)
        end

        -- Skeleton (shares vpCache so head isn't re-projected)
        if showSkeletonEnabled and not perfModeEnabled and renderFull then
            updateSkeleton(d, state, Camera, color, vpCache)
        else
            for _, l in ipairs(d.skel) do sv(l, "Visible", false) end
        end

        -- Remove fallback visuals if switching paths
        if box.highlight then box.highlight:Destroy(); box.highlight = nil end
        if box.billboard then box.billboard:Destroy(); box.billboard = nil end
        return
    end

    -- ===== FALLBACK: Highlight + Billboard =====
    local char = state.char
    local torso = state.torso

    local currentHighlight = box.highlight
    if not currentHighlight or currentHighlight.Parent ~= char then
        if currentHighlight then currentHighlight:Destroy() end
        local highlight = Instance.new("Highlight")
        highlight.FillColor = color
        highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
        highlight.FillTransparency = 0.5
        highlight.Parent = char
        box.highlight = highlight
    end

    if showHealthEnabled then
        local currentBillboard = box.billboard
        if not currentBillboard or currentBillboard.Parent ~= torso then
            if currentBillboard then currentBillboard:Destroy() end
            local billboard = Instance.new("BillboardGui")
            billboard.Name = "ZHD_ESP_Billboard"
            billboard.Size = UDim2.new(0, 16, 0, 26)
            billboard.StudsOffset = Vector3.new(1.2, 0, 0)
            billboard.AlwaysOnTop = true
            billboard.MaxDistance = 500
            billboard.Parent = torso

            local nameLabel = Instance.new("TextLabel")
            nameLabel.Name = "NameLabel"
            nameLabel.Size = UDim2.new(1, 0, 0.3, 0)
            nameLabel.BackgroundTransparency = 1
            nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
            nameLabel.TextStrokeTransparency = 0
            nameLabel.TextScaled = true
            nameLabel.Font = Enum.Font.SourceSansBold
            nameLabel.Parent = billboard

            local barsContainer = Instance.new("Frame")
            barsContainer.Size = UDim2.new(1, 0, 0.7, 0)
            barsContainer.Position = UDim2.new(0, 0, 0.3, 0)
            barsContainer.BackgroundTransparency = 1
            barsContainer.Parent = billboard

            local hpBg = Instance.new("Frame")
            hpBg.Name = "HPBackground"
            hpBg.Size = UDim2.new(0.45, 0, 1, 0)
            hpBg.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
            hpBg.BorderSizePixel = 0
            hpBg.Parent = barsContainer

            local hpBar = Instance.new("Frame")
            hpBar.Name = "HPBar"
            hpBar.Size = UDim2.new(1, 0, 1, 0)
            hpBar.AnchorPoint = Vector2.new(0, 1)
            hpBar.Position = UDim2.new(0, 0, 1, 0)
            hpBar.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
            hpBar.BorderSizePixel = 0
            hpBar.Parent = hpBg

            local apBg = Instance.new("Frame")
            apBg.Name = "APBackground"
            apBg.Size = UDim2.new(0.45, 0, 1, 0)
            apBg.Position = UDim2.new(0.55, 0, 0, 0)
            apBg.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
            apBg.BorderSizePixel = 0
            apBg.Parent = barsContainer

            local apBar = Instance.new("Frame")
            apBar.Name = "APBar"
            apBar.Size = UDim2.new(1, 0, 1, 0)
            apBar.AnchorPoint = Vector2.new(0, 1)
            apBar.Position = UDim2.new(0, 0, 1, 0)
            apBar.BackgroundColor3 = Color3.fromRGB(0, 150, 255)
            apBar.BorderSizePixel = 0
            apBar.Parent = apBg

            box.billboard = billboard
        end

        local b = box.billboard
        if b then
            local hum = state.hum
            local health = hum and hum.Health or 0
            local maxHealth = hum and hum.MaxHealth or 100
            local armorVal = (state.armorRef and state.armorRef.Parent) and state.armorRef.Value or 0
            local nameLbl = b:FindFirstChild("NameLabel")
            if nameLbl then
                nameLbl.Text = targetPlayer.Name
                nameLbl.Visible = showInfoEnabled
            end
            for _, ch in ipairs(b:GetChildren()) do
                if ch:IsA("Frame") and ch.BackgroundTransparency == 1 then
                    local hpBg = ch:FindFirstChild("HPBackground")
                    if hpBg then
                        hpBg:FindFirstChild("HPBar").Size = UDim2.new(1, 0, math.clamp(health / maxHealth, 0, 1), 0)
                    end
                    local apBg = ch:FindFirstChild("APBackground")
                    if apBg then
                        apBg:FindFirstChild("APBar").Size = UDim2.new(1, 0, math.clamp(armorVal / 100, 0, 1), 0)
                    end
                end
            end
        end
    end
end

local function getESPList()
    local list = {}
    local seen = {}

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            table.insert(list, plr.Name .. " (@" .. tostring(plr.DisplayName) .. ")")
            seen[plr.Name] = true
        end
    end

    local function addSavedNameSet(nameSet)
        for name in pairs(nameSet) do
            if not seen[name] then
                table.insert(list, name .. " (@" .. name .. ")")
                seen[name] = true
            end
        end
    end
    addSavedNameSet(ESPTargetNames)
    addSavedNameSet(EnemyNames)
    addSavedNameSet(FriendNames)

    return list
end

local function parseNameFromOption(str)
    return string.match(str, "^(.-) %(") or str
end

addSection(ESPTab, "Target Selection")

local dropdown = ESPTab:CreateDropdown({
    Name = "Select Target Players (Multi-Select)",
    Options = getESPList(),
    CurrentOption = {},
    MultipleOptions = true,
    Flag = "ESP_TargetDropdown",
    Callback = function(options)
        ESPTargetNames = {}
        for _, selectedStr in ipairs(options) do
            local username = parseNameFromOption(selectedStr)
            if username then ESPTargetNames[username] = true end
        end
        rebuildTeamSets()
        for plr, _ in pairs(ESPBoxes) do
            if not table.find(ESPSelectedPlayers, plr) and not isFriend(plr) and not isEnemy(plr) then
                cleanupPlayerESP(plr)
            end
        end
    end
})

ESPTab:CreateInput({
    Name = "Search Player (name or display)",
    PlaceholderText = "e.g. kek",
    RemoveTextAfterFocusLost = false,
    Callback = function(text) searchInputText = text end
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
        for _, selectedStr in ipairs(options) do
            local username = parseNameFromOption(selectedStr)
            if username then
                EnemyNames[username] = true
                FriendNames[username] = nil
            end
        end
        rebuildTeamSets()
        for plr, _ in pairs(ESPBoxes) do
            if not table.find(ESPSelectedPlayers, plr) and not isFriend(plr) and not isEnemy(plr) then
                cleanupPlayerESP(plr)
            end
        end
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
        for _, selectedStr in ipairs(options) do
            local username = parseNameFromOption(selectedStr)
            if username then
                FriendNames[username] = true
                EnemyNames[username] = nil
            end
        end
        rebuildTeamSets()
        for plr, _ in pairs(ESPBoxes) do
            if not table.find(ESPSelectedPlayers, plr) and not isFriend(plr) and not isEnemy(plr) then
                cleanupPlayerESP(plr)
            end
        end
    end
})

addSection(ESPTab, "ESP Options")

ESPTab:CreateToggle({
    Name = "Enable ESP (Selected / Friends / Enemies)",
    CurrentValue = false,
    Flag = "ESP_Enabled",
    Callback = function(value)
        ESPEnabled = value
        if not value then
            for plr, _ in pairs(ESPBoxes) do cleanupPlayerESP(plr) end
            ESPBoxes = {}
        end
    end
})

ESPTab:CreateToggle({
    Name = "Show Health & Armor Bars",
    CurrentValue = true,
    Flag = "ESP_ShowHealth",
    Callback = function(value) showHealthEnabled = value end
})

ESPTab:CreateToggle({
    Name = "Show Player Name & Distance",
    CurrentValue = true,
    Flag = "ESP_ShowInfo",
    Callback = function(value) showInfoEnabled = value end
})

if hasDrawingSquare then
    ESPTab:CreateToggle({
        Name = "Show Skeleton",
        CurrentValue = true,
        Callback = function(v) showSkeletonEnabled = v end
    })
    ESPTab:CreateToggle({
        Name = "Show Tracers",
        CurrentValue = true,
        Callback = function(v) showTracersEnabled = v end
    })
    ESPTab:CreateToggle({
        Name = "Show 'Looking At' Line (Pink)",
        CurrentValue = true,
        Callback = function(v) showLookAtEnabled = v end
    })
end

ESPTab:CreateToggle({
    Name = "Show Distance [m]",
    CurrentValue = true,
    Callback = function(v) showDistanceEnabled = v end
})

addSection(ESPTab, "ESP Performance")

ESPTab:CreateSlider({
    Name = "Max ESP Distance (5000 = unlimited)",
    Range = {100, 5000},
    Increment = 50,
    Suffix = "studs",
    CurrentValue = 5000,
    Flag = "ESP_MaxDist",
    Callback = function(v) espMaxDistance = v end
})

ESPTab:CreateSlider({
    Name = "ESP Update Rate",
    Range = {15, 60},
    Increment = 5,
    Suffix = "fps",
    CurrentValue = 60,
    Flag = "ESP_UpdateRate",
    Callback = function(v) espUpdateRate = v end
})

ESPTab:CreateToggle({
    Name = "ESP Performance Mode (FPS saver)",
    CurrentValue = false,
    Flag = "ESP_PerfMode",
    Callback = function(v) perfModeEnabled = v end
})
ESPTab:CreateLabel("Perf mode: box + HP bars only (no text / skeleton / tracer).")

if hasDrawingSquare then
    ESPTab:CreateToggle({
        Name = "Enable Hitbox ESP",
        CurrentValue = false,
        Flag = "ESP_Hitboxes",
        Callback = function(value)
            HitboxEnabled = value
            if not value then
                for plr, hitbox in pairs(Hitboxes) do pcall(function() hitbox:Remove() end) end
                Hitboxes = {}
            end
        end
    })
end

addSection(ESPTab, "Teleport")

ESPTab:CreateButton({
    Name = "Teleport to Searched Player",
    Callback = function()
        local searchText = searchInputText
        if not searchText or searchText == "" then
            Rayfield:Notify({Title = "Error", Content = "Enter a name first.", Duration = 3})
            return
        end
        local lowerSearch = string.lower(searchText)
        local bestTarget, bestScore = nil, -1

        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then
                local lowerName, lowerDisplay = string.lower(plr.Name), string.lower(tostring(plr.DisplayName))
                local score = -1
                if lowerName == lowerSearch then score = 5
                elseif lowerDisplay == lowerSearch then score = 4
                elseif string.sub(lowerName, 1, #lowerSearch) == lowerSearch then score = 3
                elseif string.sub(lowerDisplay, 1, #lowerSearch) == lowerSearch then score = 2
                elseif string.find(lowerName, lowerSearch, 1, true) then score = 1
                elseif string.find(lowerDisplay, lowerSearch, 1, true) then score = 0 end
                if score > bestScore then bestScore, bestTarget = score, plr end
            end
        end

        if bestTarget then
            local char, hrp = getCharacter(bestTarget)
            local myChar, myHRP = getCharacter(LocalPlayer)
            if char and hrp and myChar and myHRP then
                myHRP.CFrame = CFrame.lookAt(hrp.Position + Vector3.new(0, 3, 0), hrp.Position)
                Rayfield:Notify({Title = "Teleported", Content = "Moved to " .. bestTarget.Name, Duration = 3})
            end
        else
            Rayfield:Notify({Title = "Not Found", Content = "No player matching '" .. searchText .. "'", Duration = 3})
        end
    end
})

-- ============================================================
--  ESP RENDER LOOP  —  optimized, throttled, guarded
-- ============================================================
trackConnection(RunService.RenderStepped:Connect(function()
    if not ESPEnabled then return end

    local Camera = Workspace.CurrentCamera
    if not Camera then return end

    local now = tick()
    if now - lastESPUpdateTime < (1 / espUpdateRate) then return end
    lastESPUpdateTime = now

    -- Nothing to draw? Skip the whole loop.
    if #ESPSelectedPlayers == 0 and next(FriendsSet) == nil and next(EnemiesSet) == nil then
        for plr, _ in pairs(ESPBoxes) do cleanupPlayerESP(plr) end
        return
    end

    local toDraw = {}
    for _, plr in ipairs(ESPSelectedPlayers) do toDraw[plr] = true end
    for plr, _ in pairs(FriendsSet) do toDraw[plr] = true end
    for plr, _ in pairs(EnemiesSet)  do toDraw[plr] = true end

    for plr, _ in pairs(toDraw) do
        if plr.Parent then updatePlayerESP(plr) end
    end

    for plr, _ in pairs(ESPBoxes) do
        if not toDraw[plr] or not plr.Parent then
            cleanupPlayerESP(plr)
        end
    end
end))

-- ============================================================
--  HITBOX RENDER LOOP  —  independent from ESP, guarded
-- ============================================================
trackConnection(RunService.RenderStepped:Connect(function()
    if not HitboxEnabled or not hasDrawingSquare then return end

    local Camera = Workspace.CurrentCamera
    if not Camera then return end

    if #ESPSelectedPlayers == 0 then return end

    for _, targetPlayer in ipairs(ESPSelectedPlayers) do
        local state = getPlayerState(targetPlayer)
        if state and state.hrp and state.head and not isPlayerKO(targetPlayer) then
            local headPos, headVis = Camera:WorldToViewportPoint(state.head.Position)
            local feetPos, feetVis = Camera:WorldToViewportPoint(state.hrp.Position - Vector3.new(0, 2.5, 0))
            if headVis and feetVis then
                local height  = math.abs(feetPos.Y - headPos.Y)
                local width   = height * 0.6
                local topY    = math.min(headPos.Y, feetPos.Y)
                local centerX = headPos.X
                if not Hitboxes[targetPlayer] then
                    local b = Drawing.new("Square")
                    b.Thickness = 1
                    b.Color = Color3.fromRGB(255, 0, 0)
                    b.Filled = false
                    b.Transparency = 1
                    Hitboxes[targetPlayer] = b
                end
                local b = Hitboxes[targetPlayer]
                sv(b, "Size",     Vector2.new(width, height))
                sv(b, "Position", Vector2.new(centerX - (width / 2), topY))
                sv(b, "Visible",  true)
            else
                if Hitboxes[targetPlayer] then sv(Hitboxes[targetPlayer], "Visible", false) end
            end
        else
            if Hitboxes[targetPlayer] then sv(Hitboxes[targetPlayer], "Visible", false) end
        end
    end
end))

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

CombatTab:CreateLabel("Spam Click uses tool:Activate() (low lag).")
CombatTab:CreateLabel("Only fires while holding RMB (Aim).")
CombatTab:CreateLabel("Enemy list players get aim priority.")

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

CombatTab:CreateLabel("Randomizes lock target between head / torso / arms / legs.")
CombatTab:CreateLabel("Weights: Head 35%, UpperTorso 25%, LowerTorso 15%, Torso 10%, Arms 10%, Legs 5%.")

addSection(CombatTab, "Auto Trigger")

local autoTriggerEnabled  = false
local manualTriggerActive = false
local triggerDelayMs      = 100
local triggerMaxDist      = 500
local onlyWhenCamlock     = true
local lastTriggerTime     = 0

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

CombatTab:CreateLabel("Uses the FOV radius. Always wall-checks.")
CombatTab:CreateLabel("Enemy priority is enabled.")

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

local function findNearestTargetInFOV(Camera, partName)
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local rayParams = RaycastParams.new()
    rayParams.FilterDescendantsInstances = {LocalPlayer.Character, Camera}
    rayParams.FilterType = Enum.RaycastFilterType.Exclude

    local enemyCandidates = {}
    local otherCandidates = {}

    local centerRay = Workspace:Raycast(Camera.CFrame.Position, Camera.CFrame.LookVector * 2000, rayParams)
    local aimedPlayer = nil
    if centerRay and centerRay.Instance then
        local model = centerRay.Instance:FindAncestorOfClass and centerRay.Instance:FindFirstAncestorOfClass("Model")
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
                                    local result = Workspace:Raycast(Camera.CFrame.Position, direction, rayParams)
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

local function isPlayerTriggerable(plr, Camera)
    local char, hrp = getCharacter(plr)
    if not char or not hrp then return false end
    local targetPart = resolveBodyPart(char, hrp, currentAimPart)
    if not targetPart then return false end
    local direction = targetPart.Position - Camera.CFrame.Position
    if direction.Magnitude > triggerMaxDist then return false end
    local rayParams = RaycastParams.new()
    rayParams.FilterDescendantsInstances = {LocalPlayer.Character, Camera}
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    local result = Workspace:Raycast(Camera.CFrame.Position, direction, rayParams)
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

WaypointTab:CreateLabel("Waypoints persist while the executor is running.")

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

PerfTab:CreateLabel("Effects are restored when the toggle is turned off.")

-- ============================================================
--  TAB 9: UI / Disable-Enable
-- ============================================================
local UITab = Window:CreateTab("Disable/Enable", 4483362458)

local hideShopHoverEnabled = false
local aimFrames = {}
local shopHoverFrame = nil
local aimStatusLabel = nil
local lastCacheSearch = 0

local function updateFrameAppearance(frame, isEnabled)
    if not frame or not frame.Parent then return end
    if isEnabled then
        if frame.BackgroundColor3 ~= Color3.fromRGB(21, 255, 0) then
            frame.BackgroundColor3 = Color3.fromRGB(21, 255, 0)
        end
        local stroke = frame:FindFirstChild("ZHD_Stroke")
        if not stroke then
            stroke = Instance.new("UIStroke")
            stroke.Name = "ZHD_Stroke"
            stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            stroke.Thickness = 1
            stroke.Parent = frame
        end
        if stroke.Color ~= Color3.fromRGB(0, 0, 0) then stroke.Color = Color3.fromRGB(0, 0, 0) end
    else
        if frame.BackgroundColor3 ~= Color3.fromRGB(255, 255, 255) then
            frame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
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

local function updateUICache()
    local now = tick()
    if not isCacheValid() or now - lastCacheSearch > 2 then
        aimFrames = findCrosshairFrames()
        for _, f in ipairs(aimFrames) do hookFrame(f) end
        lastCacheSearch = now
    end

    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if playerGui and (not shopHoverFrame or not shopHoverFrame.Parent) then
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

local pg = LocalPlayer:FindFirstChild("PlayerGui")
if pg then
    trackConnection(pg.DescendantAdded:Connect(function(desc)
        if desc.Name == "Aim" then lastCacheSearch = 0 end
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
--  Real-Time Player List Refresh & Rejoin ESP Fix
-- ============================================================
trackConnection(Players.PlayerAdded:Connect(function(plr)
    if dropdown then pcall(function() dropdown:Refresh(getESPList()) end) end
    if enemiesDropdown then pcall(function() enemiesDropdown:Refresh(getESPList()) end) end
    if friendsDropdown then pcall(function() friendsDropdown:Refresh(getESPList()) end) end

    rebuildTeamSets()
    clearPlayerState(plr)

    if plr ~= LocalPlayer then
        plr.CharacterAdded:Connect(function()
            clearPlayerState(plr)
            task.wait(0.5)
            if table.find(ESPSelectedPlayers, plr) or isFriend(plr) or isEnemy(plr) then
                cleanupPlayerESP(plr)
                if ESPEnabled then updatePlayerESP(plr) end
            end
        end)
    end
end))

for _, plr in ipairs(Players:GetPlayers()) do
    if plr ~= LocalPlayer then
        plr.CharacterAdded:Connect(function()
            clearPlayerState(plr)
            task.wait(0.5)
            if table.find(ESPSelectedPlayers, plr) or isFriend(plr) or isEnemy(plr) then
                cleanupPlayerESP(plr)
                if ESPEnabled then updatePlayerESP(plr) end
            end
        end)
    end
end

trackConnection(Players.PlayerRemoving:Connect(function(plr)
    if dropdown then pcall(function() dropdown:Refresh(getESPList()) end) end
    if enemiesDropdown then pcall(function() enemiesDropdown:Refresh(getESPList()) end) end
    if friendsDropdown then pcall(function() friendsDropdown:Refresh(getESPList()) end) end

    cleanupPlayerESP(plr)
    clearPlayerState(plr)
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
    pcall(function()
        if dropdown then dropdown:Refresh(getESPList()) end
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

    for _, conn in ipairs(connections) do pcall(function() conn:Disconnect() end) end
    for _, thread in ipairs(threads) do pcall(function() task.cancel(thread) end) end
    if Window and Window.Destroy then pcall(function() Window:Destroy() end) end

    for plr, data in pairs(ESPBoxes) do
        if data.highlight and data.highlight.Parent then pcall(function() data.highlight:Destroy() end) end
        if data.billboard and data.billboard.Parent then pcall(function() data.billboard:Destroy() end) end
        if data.drawings then
            for _, d in pairs(data.drawings) do
                if type(d) == "table" then
                    for _, sub in pairs(d) do destroyDrawing(sub) end
                else
                    destroyDrawing(d)
                end
            end
        end
    end
    for plr, hitbox in pairs(Hitboxes) do pcall(function() hitbox:Remove() end) end

    ESPBoxes, Hitboxes = {}, {}
    clearAllPlayerStates()
    _G.ZHD_BountyHunter_Cleanup = nil
    _G.AntiStompNotified = nil
end

Rayfield:Notify({
    Title = "ZHD by horrorzor.",
    Content = "Loaded. Q = aim lock. F = force release target.",
    Duration = 5
})

print("[ZHD] Script fully loaded successfully")
