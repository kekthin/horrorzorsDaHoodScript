-- ============================================================
--  Z: ZHD – Bounty Hunter Suite (Rayfield UI)
--  Features: ESP/Hitboxes (Health & Armor), Bounty Hunt, 
--            Cam Lock + Sticky Aim Assist, Humanized Aim, 
--            Auto Trigger, Waypoints, Speed/Jump, Anti-Stomp, 
--            Godmode, FPS Boost, Full Chat, Cool Stuff,
--            UI Tweaks (Aim Color & ShopHover Hide).
-- ============================================================

-- ------------------------------------------------------------------
--  AUTO-REJOIN / TP HANDLER
-- ------------------------------------------------------------------
local ScriptURL = "" 
local TeleportService = game:GetService("TeleportService")
local LocalPlayer = game:GetService("Players").LocalPlayer

if ScriptURL ~= "" then
    LocalPlayer.OnTeleport:Connect(function(State)
        if State == Enum.TeleportState.Started then
            local qot = queue_on_teleport or (syn and syn.queue_on_teleport) or (fluxus and fluxus.queue_on_teleport) or (krnl and krnl.queue_on_teleport)
            if qot then
                qot("loadstring(game:HttpGet('" .. ScriptURL .. "'))()")
            end
        end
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
    warn("[ZHD by horrorzor.] Failed to load Rayfield.")
    return
end

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local StarterGui        = game:GetService("StarterGui")
local TextChatService   = game:GetService("TextChatService")
local Workspace         = game:GetService("Workspace")
local Lighting          = game:GetService("Lighting")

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
        if (ko and ko.Value) or (dead and dead.Value) then
            return true
        end
    end
    return false
end

-- Helper to get the Torso (R15/R6) for ESP anchoring
local function getTorso(char)
    if not char then return nil end
    return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or char:FindFirstChild("HumanoidRootPart")
end

-- Helper to get Armor from the specific DataFolder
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

local function addSection(tab, name)
    local ok = pcall(function() tab:CreateSection(name) end)
    if not ok then
        tab:CreateLabel("— " .. name .. " —")
    end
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
            "Hide_ShopHover"
        }
    },
    KeySystem = false
})

-- ============================================================
--  TAB 1: ESP & Teleport
-- ============================================================
local ESPTab = Window:CreateTab("ESP / Teleport", 4483362458)
local ESPEnabled = false
local ESPBoxes    = {}   
local ESPSelectedPlayers = {} 
local HitboxEnabled = false
local searchInputText = ""
local showInfoEnabled = true

local function getESPList()
    local list = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            table.insert(list, plr.Name .. " (@" .. tostring(plr.DisplayName) .. ")")
        end
    end
    return list
end

addSection(ESPTab, "Target Selection")

local dropdown = ESPTab:CreateDropdown({
    Name = "Select Target Players (Multi-Select)",
    Options = getESPList(),
    CurrentOption = {},
    MultipleOptions = true,
    Flag = "ESP_TargetDropdown",
    Callback = function(options)
        ESPSelectedPlayers = {}
        for _, selectedStr in ipairs(options) do
            local username = string.match(selectedStr, "^(.-) %(") or selectedStr
            local plr = Players:FindFirstChild(username)
            if plr then
                table.insert(ESPSelectedPlayers, plr)
            end
        end
        -- Clean up removed players
        for plr, data in pairs(ESPBoxes) do
            if not table.find(ESPSelectedPlayers, plr) then
                if data.highlight then data.highlight:Destroy() end
                if data.billboard then data.billboard:Destroy() end
                ESPBoxes[plr] = nil
            end
        end
        for plr, hitbox in pairs(Hitboxes) do
            if not table.find(ESPSelectedPlayers, plr) then
                pcall(function() hitbox:Remove() end)
                Hitboxes[plr] = nil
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

addSection(ESPTab, "ESP Options")

ESPTab:CreateToggle({
    Name = "Enable ESP (Selected Players Only)",
    CurrentValue = false,
    Flag = "ESP_Enabled",
    Callback = function(value)
        ESPEnabled = value
        if not value then
            for plr, data in pairs(ESPBoxes) do
                if data.highlight then data.highlight:Destroy() end
                if data.billboard then data.billboard:Destroy() end
            end
            ESPBoxes = {}
        end
    end
})

ESPTab:CreateToggle({
    Name = "Show Avatar & Name",
    CurrentValue = true,
    Flag = "ESP_ShowInfo",
    Callback = function(value) showInfoEnabled = value end
})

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

-- ESP Render Loop
trackConnection(RunService.RenderStepped:Connect(function()
    local Camera = Workspace.CurrentCamera
    if not Camera then return end

    if ESPEnabled then
        for _, targetPlayer in ipairs(ESPSelectedPlayers) do
            local char, hrp = getCharacter(targetPlayer)
            local torso = getTorso(char)
            
            if char and torso then
                if not ESPBoxes[targetPlayer] then ESPBoxes[targetPlayer] = {} end
                
                -- Highlight
                local currentHighlight = ESPBoxes[targetPlayer].highlight
                if not currentHighlight or currentHighlight.Parent ~= char then
                    if currentHighlight then currentHighlight:Destroy() end
                    local highlight = Instance.new("Highlight")
                    highlight.FillColor = Color3.fromRGB(255, 0, 0)
                    highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
                    highlight.FillTransparency = 0.5
                    highlight.Parent = char
                    ESPBoxes[targetPlayer].highlight = highlight
                end

                if showInfoEnabled then
                    local currentBillboard = ESPBoxes[targetPlayer].billboard
                    -- Recreate billboard if missing, destroyed, or parented to an old torso
                    if not currentBillboard or currentBillboard.Parent ~= torso then
                        if currentBillboard then currentBillboard:Destroy() end
                        
                        local billboard = Instance.new("BillboardGui")
                        billboard.Name = "ZHD_ESP_Billboard"
                        billboard.Size = UDim2.new(0, 150, 0, 50)
                        billboard.StudsOffset = Vector3.new(3, 0, 0) -- Side of player
                        billboard.AlwaysOnTop = true
                        billboard.Parent = torso

                        -- Main Container
                        local bg = Instance.new("Frame")
                        bg.Name = "Background"
                        bg.Size = UDim2.new(1, 0, 1, 0)
                        bg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
                        bg.BackgroundTransparency = 0.5
                        bg.Parent = billboard

                        local stroke = Instance.new("UIStroke")
                        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                        stroke.Color = Color3.fromRGB(0, 0, 0)
                        stroke.Thickness = 1
                        stroke.Parent = bg

                        -- Name Label
                        local nameLabel = Instance.new("TextLabel")
                        nameLabel.Name = "NameLabel"
                        nameLabel.Size = UDim2.new(1, 0, 0.4, 0)
                        nameLabel.BackgroundTransparency = 1
                        nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
                        nameLabel.TextStrokeTransparency = 0
                        nameLabel.TextScaled = true
                        nameLabel.Font = Enum.Font.SourceSansBold
                        nameLabel.Parent = bg

                        -- Health Bar Background (Red)
                        local hpBg = Instance.new("Frame")
                        hpBg.Name = "HPBackground"
                        hpBg.Size = UDim2.new(1, -4, 0.2, 0)
                        hpBg.Position = UDim2.new(0, 2, 0.45, 0)
                        hpBg.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
                        hpBg.BorderSizePixel = 0
                        hpBg.Parent = bg
                        
                        local hpBgStroke = Instance.new("UIStroke")
                        hpBgStroke.Color = Color3.fromRGB(0, 0, 0)
                        hpBgStroke.Thickness = 1
                        hpBgStroke.Parent = hpBg

                        -- Health Bar Foreground (Green)
                        local hpBar = Instance.new("Frame")
                        hpBar.Name = "HPBar"
                        hpBar.Size = UDim2.new(1, 0, 1, 0)
                        hpBar.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
                        hpBar.BorderSizePixel = 0
                        hpBar.Parent = hpBg

                        -- Armor Label
                        local armorLabel = Instance.new("TextLabel")
                        armorLabel.Name = "ArmorLabel"
                        armorLabel.Size = UDim2.new(1, 0, 0.3, 0)
                        armorLabel.Position = UDim2.new(0, 0, 0.7, 0)
                        armorLabel.BackgroundTransparency = 1
                        armorLabel.TextColor3 = Color3.fromRGB(0, 200, 255)
                        armorLabel.TextStrokeTransparency = 0
                        armorLabel.TextScaled = true
                        armorLabel.Font = Enum.Font.SourceSansBold
                        armorLabel.Text = "Armor: 0"
                        armorLabel.Parent = bg

                        ESPBoxes[targetPlayer].billboard = billboard
                    end
                    
                    -- Update UI Values
                    local b = ESPBoxes[targetPlayer].billboard
                    local bg = b and b:FindFirstChild("Background")
                    if bg then
                        local hum = char:FindFirstChild("Humanoid")
                        local health = hum and hum.Health or 0
                        local maxHealth = hum and hum.MaxHealth or 100
                        local armorVal = getArmor(targetPlayer)

                        local nameLbl = bg:FindFirstChild("NameLabel")
                        if nameLbl then 
                            nameLbl.Text = tostring(targetPlayer.Name)
                        end

                        local hpBg = bg:FindFirstChild("HPBackground")
                        if hpBg then
                            local hpBar = hpBg:FindFirstChild("HPBar")
                            if hpBar then
                                hpBar.Size = UDim2.new(math.clamp(health / maxHealth, 0, 1), 0, 1, 0)
                            end
                        end

                        local armorLbl = bg:FindFirstChild("ArmorLabel")
                        if armorLbl then
                            armorLbl.Text = "Armor: " .. tostring(armorVal)
                        end
                    end
                else
                    if ESPBoxes[targetPlayer] and ESPBoxes[targetPlayer].billboard then
                        ESPBoxes[targetPlayer].billboard:Destroy()
                        ESPBoxes[targetPlayer].billboard = nil
                    end
                end
            else
                if ESPBoxes[targetPlayer] then
                    if ESPBoxes[targetPlayer].highlight then ESPBoxes[targetPlayer].highlight:Destroy() end
                    if ESPBoxes[targetPlayer].billboard then ESPBoxes[targetPlayer].billboard:Destroy() end
                    ESPBoxes[targetPlayer] = nil
                end
            end
        end
    end

    -- Hitboxes
    for _, targetPlayer in ipairs(ESPSelectedPlayers) do
        local char, hrp = getCharacter(targetPlayer)
        if char and hrp and not isPlayerKO(targetPlayer) then
            local screenPos, onScreen = Camera:WorldToViewportPoint(hrp.Position)
            if HitboxEnabled and hasDrawingSquare then
                local head = char:FindFirstChild("Head")
                if head and onScreen then
                    local headPos, headVis = Camera:WorldToViewportPoint(head.Position)
                    local feetPos, feetVis = Camera:WorldToViewportPoint(hrp.Position - Vector3.new(0, 2.5, 0))
                    if headVis and feetVis then
                        local height = math.abs(feetPos.Y - headPos.Y)
                        local width = height * 0.6
                        local topY = math.min(headPos.Y, feetPos.Y)
                        local centerX = headPos.X
                        if not Hitboxes[targetPlayer] then
                            local box = Drawing.new("Square")
                            box.Thickness = 1
                            box.Color = Color3.fromRGB(255, 0, 0)
                            box.Filled = false
                            box.Transparency = 1
                            Hitboxes[targetPlayer] = box
                        end
                        local box = Hitboxes[targetPlayer]
                        box.Size = Vector2.new(width, height)
                        box.Position = Vector2.new(centerX - (width / 2), topY)
                        box.Visible = true
                    else
                        if Hitboxes[targetPlayer] then Hitboxes[targetPlayer].Visible = false end
                    end
                else
                    if Hitboxes[targetPlayer] then Hitboxes[targetPlayer].Visible = false end
                end
            end
        else
            if Hitboxes[targetPlayer] then Hitboxes[targetPlayer].Visible = false end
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

-- Aim mode configuration
local lockMode = "Cam Lock"
local aimAssistStrength = (50 / 100) ^ 1.2 * 18
local assistRequireAim = true
local assistLockedTarget = nil

-- Helper: force-release the current target (both modes)
local function forceReleaseTarget()
    lockedTarget = nil
    assistLockedTarget = nil
    currentAimPart = lockPartName
end

-- ============================================================
--  AIM MODE
-- ============================================================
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
    Callback = function(v)
        aimAssistStrength = (v / 100) ^ 1.2 * 18
    end
})

CombatTab:CreateToggle({
    Name = "Require Aim (RMB) for Aim Assist",
    CurrentValue = true,
    Flag = "Assist_RequireAim",
    Callback = function(v) assistRequireAim = v end
})

CombatTab:CreateLabel("Both modes stay locked on ONE target until released.")
CombatTab:CreateLabel("Use 'Force Release' below or F key to switch targets.")

-- ============================================================
--  CAMERA LOCK / AIM ASSIST
-- ============================================================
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
        if lockedTarget or assistLockedTarget then
            forceReleaseTarget()
        end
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
        if not humanizeEnabled then
            currentAimPart = lockPartName
        end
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

-- ============================================================
--  HUMANIZED AIM
-- ============================================================
addSection(CombatTab, "Humanized Aim")

local humanizeEnabled = false
local humanizeInterval = 500
local humanizeLastPick = 0
local humanizeStatusLabel
local lastShownPart = nil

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

-- ============================================================
--  AUTO TRIGGER
-- ============================================================
addSection(CombatTab, "Auto Trigger")

local autoTriggerEnabled = false
local triggerDelayMs = 100
local triggerMaxDist = 500
local onlyWhenCamlock = true
local lastTriggerTime = 0

CombatTab:CreateToggle({
    Name = "Enable Auto Trigger (Fire on visible)",
    CurrentValue = false,
    Flag = "AutoTrigger_Enabled",
    Callback = function(v) autoTriggerEnabled = v end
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

local function findNearestTargetInFOV(Camera, partName)
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local rayParams = RaycastParams.new()
    rayParams.FilterDescendantsInstances = {LocalPlayer.Character, Camera}
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    local bestTarget, bestScreenDist = nil, math.huge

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
                            if screenDist <= fovSize and screenDist < bestScreenDist then
                                local visible = ignoreWalls
                                if not visible then
                                    local result = Workspace:Raycast(Camera.CFrame.Position, direction, rayParams)
                                    visible = (result == nil) or result.Instance:IsDescendantOf(char)
                                end
                                if visible then
                                    bestTarget = plr
                                    bestScreenDist = screenDist
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return bestTarget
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

trackConnection(RunService.RenderStepped:Connect(function()
    if not autoTriggerEnabled then return end
    local now = tick()
    if (now - lastTriggerTime) * 1000 < triggerDelayMs then return end
    local Camera = Workspace.CurrentCamera
    if not Camera then return end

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

-- FOV circle loop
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
        FovCircle.Position = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
        FovCircle.Radius = fovSize
        FovCircle.Visible = true
    elseif FovCircle then
        FovCircle.Visible = false
    end
end))

-- ============================================================
--  CAMERA UPDATE LOOP — STICKY BOTH MODES
-- ============================================================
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

    -- Pause on chat focus (but retain the target)
    if UserInputService:GetFocusedTextBox() then
        return
    end

    -- Refresh humanize part regardless of mode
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
        -- ============ CAM LOCK (sticky, hard snap while aiming) ============
        assistLockedTarget = nil  -- not used in this mode

        -- Validate current lock
        if lockedTarget then
            local char, hrp = getCharacter(lockedTarget)
            if not char or not hrp or isPlayerKO(lockedTarget) or lockedTarget.Parent == nil then
                lockedTarget = nil
            end
        end

        -- Acquire new target ONLY if we have none
        if not lockedTarget and isAiming then
            local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
            local bestTarget = nil
            local shortestDist = math.huge
            local rayParams = RaycastParams.new()
            rayParams.FilterDescendantsInstances = {LocalPlayer.Character, Camera}
            rayParams.FilterType = Enum.RaycastFilterType.Exclude

            local centerRay = Workspace:Raycast(Camera.CFrame.Position, Camera.CFrame.LookVector * 2000, rayParams)
            local aimedPlayer = nil
            if centerRay and centerRay.Instance then
                local model = centerRay.Instance:FindFirstAncestorOfClass("Model")
                if model then
                    aimedPlayer = Players:GetPlayerFromCharacter(model)
                end
            end

            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LocalPlayer and not isPlayerKO(plr) then
                    local char, hrp = getCharacter(plr)
                    if char and hrp then
                        local targetPart = resolveBodyPart(char, hrp, lockPartName)
                        if targetPart then
                            local screenPos, onScreen = Camera:WorldToViewportPoint(targetPart.Position)
                            if onScreen then
                                local dist = (Vector2.new(screenPos.X, screenPos.Y) - center).Magnitude
                                if dist <= fovSize then
                                    local isVisible = ignoreWalls
                                    if not isVisible then
                                        local visRay = Workspace:Raycast(Camera.CFrame.Position, (targetPart.Position - Camera.CFrame.Position), rayParams)
                                        if visRay and visRay.Instance:IsDescendantOf(char) then isVisible = true end
                                    end
                                    if isVisible then
                                        if plr == aimedPlayer then
                                            bestTarget = plr
                                            break
                                        end
                                        if dist < shortestDist then
                                            shortestDist = dist
                                            bestTarget = plr
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end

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

        -- Apply snap only when aiming (target is retained otherwise)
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
        -- ============ AIM ASSIST (sticky magnetic pull) ============
        -- Keep `lockedTarget` in sync for auto trigger / labels
        lockedTarget = assistLockedTarget

        -- Validate current lock — keep unless dead/left
        if assistLockedTarget then
            local char, hrp = getCharacter(assistLockedTarget)
            if not char or not hrp or isPlayerKO(assistLockedTarget) or assistLockedTarget.Parent == nil then
                assistLockedTarget = nil
                lockedTarget = nil
            end
        end

        -- Can we apply pull right now?
        local canPull = true
        if assistRequireAim then
            canPull = isAiming
        end

        -- Acquire new target only when we have none AND we're allowed to pull
        if not assistLockedTarget and canPull then
            assistLockedTarget = findNearestTargetInFOV(Camera, currentAimPart)
            lockedTarget = assistLockedTarget
        end

        -- Apply magnetic pull — target is retained even if we're looking away.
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
                        if distance > 250 then
                            maxAssistAngle = maxAssistAngle + math.rad(5)
                        end

                        if angleError > 0.0001 and angleError <= maxAssistAngle then
                            local rangeMultiplier = 1 + math.min(distance / 500, 1.5)
                            local effectiveStrength = aimAssistStrength * rangeMultiplier

                            local correction = angleError * effectiveStrength * dt
                            correction = math.min(
                                correction,
                                angleError * 0.55,
                                math.rad(18)
                            )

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

    -- Update labels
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
--  TAB 4: WAYPOINTS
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
    for name in pairs(wpStorage) do
        table.insert(names, name)
    end
    table.sort(names)
    return names
end

local selectedWaypoint = nil
local waypointInputName = ""

local function getWaypointDropdownOptions()
    local names = getWaypointNames()
    if #names == 0 then
        return { "(No waypoints saved)" }
    end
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
        if option == "(No waypoints saved)" then
            selectedWaypoint = nil
            return
        end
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
    if selectedWaypoint and not wpStorage[selectedWaypoint] then
        selectedWaypoint = nil
    end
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
        if not ok then
            ok = pcall(function() hrp.CFrame = targetCF end)
        end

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
--  TAB 5: Speed & Jump (Anti-Slip)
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
            if not originalFriction[hrp] then
                originalFriction[hrp] = hrp.CustomPhysicalProperties
            end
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
--  TAB 6: Protection (Anti-Stomp + Godmode)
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
--  TAB 7: Performance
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
        if fpsBoostEnabled then
            pcall(function() setfpscap(v) end)
        end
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
                if eff and eff.Parent then
                    pcall(function() eff.Enabled = wasEnabled end)
                end
            end
            disabledEffects = {}
        end
    end
})

PerfTab:CreateLabel("Effects are restored when the toggle is turned off.")

-- ============================================================
--  TAB 8: UI / Disable-Enable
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
        if stroke.Color ~= Color3.fromRGB(0, 0, 0) then
            stroke.Color = Color3.fromRGB(0, 0, 0)
        end
    else
        if frame.BackgroundColor3 ~= Color3.fromRGB(255, 255, 255) then
            frame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        end
        local stroke = frame:FindFirstChild("ZHD_Stroke")
        if stroke then
            stroke:Destroy()
        end
    end
end

local function hookFrame(frame)
    if frame:GetAttribute("ZHD_Hooked") then return end
    frame:SetAttribute("ZHD_Hooked", true)
    
    -- Instantly correct if the game overwrites the color
    trackConnection(frame:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
        updateFrameAppearance(frame, camlockEnabled)
    end))
    
    -- Instantly recreate the stroke if the game removes it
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
    
    -- 1. Try direct known path
    local mainGui = playerGui:FindFirstChild("MainScreenGui")
    if mainGui then
        local helpful = mainGui:FindFirstChild("Helpful")
        if helpful then
            local a = helpful:FindFirstChild("Aim")
            if a then table.insert(aimFolders, a) end
        end
    end
    
    -- 2. Search MainScreenGui for any Frame/Folder named "Aim"
    if mainGui then
        for _, desc in ipairs(mainGui:GetDescendants()) do
            if desc.Name == "Aim" and (desc:IsA("Frame") or desc:IsA("Folder")) then
                if not table.find(aimFolders, desc) then
                    table.insert(aimFolders, desc)
                end
            end
        end
    end

    -- 3. Fallback: search entire PlayerGui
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
            if not table.find(frames, aimFolder) then
                table.insert(frames, aimFolder)
            end
        end
        -- Include all Frame/TextLabel descendants, ignoring Images
        for _, desc in ipairs(aimFolder:GetDescendants()) do
            if (desc:IsA("Frame") or desc:IsA("TextLabel")) and not desc:IsA("ImageLabel") and not desc:IsA("ImageButton") then
                if not table.find(frames, desc) then
                    table.insert(frames, desc)
                end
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
    -- Re-search if cache is invalid or if 2 seconds have passed (safety net)
    if not isCacheValid() or now - lastCacheSearch > 2 then
        aimFrames = findCrosshairFrames()
        for _, f in ipairs(aimFrames) do
            hookFrame(f)
        end
        lastCacheSearch = now
    end

    -- ShopHover cache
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
    Callback = function(v)
        hideShopHoverEnabled = v
    end
})

-- Force cache update immediately if a new Aim is added
trackConnection(LocalPlayer:WaitForChild("PlayerGui").DescendantAdded:Connect(function(desc)
    if desc.Name == "Aim" then
        lastCacheSearch = 0
    end
end))

trackConnection(RunService.RenderStepped:Connect(function()
    updateUICache()

    -- Update aim status label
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

    -- Enforce crosshair appearance every frame
    if #aimFrames > 0 then
        for _, frame in ipairs(aimFrames) do
            updateFrameAppearance(frame, camlockEnabled)
        end
    end

    -- Update ShopHover visibility
    if shopHoverFrame and shopHoverFrame.Parent then
        local shouldBeVisible = not hideShopHoverEnabled
        if shopHoverFrame.Visible ~= shouldBeVisible then
            shopHoverFrame.Visible = shouldBeVisible
        end
    end
end))

-- ============================================================
--  TAB 9: Cool Stuff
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
            local moveDir = Vector3.new(0,0,0)
            local cam = Workspace.CurrentCamera
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir = moveDir + cam.CFrame.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir = moveDir - cam.CFrame.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir = moveDir - cam.CFrame.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir = moveDir + cam.CFrame.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDir = moveDir + Vector3.new(0,1,0) end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then moveDir = moveDir - Vector3.new(0,1,0) end
            if moveDir.Magnitude > 0 then b.Velocity = moveDir.Unit * flySpeed else b.Velocity = Vector3.new(0,0,0) end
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
--  Real-Time Player List Refresh
-- ============================================================
trackConnection(Players.PlayerAdded:Connect(function(plr)
    if dropdown then pcall(function() dropdown:Refresh(getESPList()) end) end
    -- If this player joins and is already a target, re-update their ESP immediately
    plr.CharacterAdded:Connect(function()
        task.wait(1) -- wait for character to load
        if table.find(ESPSelectedPlayers, plr) then
            if ESPBoxes[plr] then
                if ESPBoxes[plr].highlight then ESPBoxes[plr].highlight:Destroy() end
                if ESPBoxes[plr].billboard then ESPBoxes[plr].billboard:Destroy() end
                ESPBoxes[plr] = nil
            end
        end
    end)
end))

trackConnection(Players.PlayerRemoving:Connect(function(plr)
    if dropdown then pcall(function() dropdown:Refresh(getESPList()) end) end
    if ESPBoxes[plr] then
        if ESPBoxes[plr].highlight then ESPBoxes[plr].highlight:Destroy() end
        if ESPBoxes[plr].billboard then ESPBoxes[plr].billboard:Destroy() end
        ESPBoxes[plr] = nil
    end
    if Hitboxes[plr] then pcall(function() Hitboxes[plr]:Remove() end); Hitboxes[plr] = nil end
    local espIndex = table.find(ESPSelectedPlayers, plr)
    if espIndex then table.remove(ESPSelectedPlayers, espIndex) end

    if assistLockedTarget == plr then
        assistLockedTarget = nil
        lockedTarget = nil
    end
    if lockedTarget == plr then
        lockedTarget = nil
    end
end))

trackThread(task.spawn(function()
    while running do
        task.wait(1)
        pcall(function()
            if dropdown then dropdown:Refresh(getESPList()) end
        end)
    end
end))

-- ============================================================
--  LOAD CONFIGURATION & CLEANUP
-- ============================================================
pcall(function() Rayfield:LoadConfiguration() end)

_G.ZHD_BountyHunter_Cleanup = function()
    running = false
    toggleFly(false)
    toggleFullChat(false)
    if FovCircle then pcall(function() FovCircle:Remove() end) end

    pcall(function() RunService:UnbindFromRenderStep("ZHD_Camlock") end)

    if fpsBoostEnabled then
        pcall(function() setfpscap(oldFpsCap or 60) end)
    end

    if lightingEffectsDisabled then
        for eff, wasEnabled in pairs(disabledEffects) do
            if eff and eff.Parent then
                pcall(function() eff.Enabled = wasEnabled end)
            end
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
    end
    for plr, hitbox in pairs(Hitboxes) do pcall(function() hitbox:Remove() end) end

    ESPBoxes, Hitboxes = {}, {}
    _G.ZHD_BountyHunter_Cleanup = nil
    _G.AntiStompNotified = nil
end

Rayfield:Notify({
    Title = "ZHD by horrorzor.",
    Content = "Loaded. Q = aim lock. F = force release target.",
    Duration = 5
})
