-- ============================================================
-- Z: ZHD – Bounty Hunter Suite (Rayfield UI) + Horror Library
-- ============================================================
print("[ZHD] Script started")

-- Load your new library (horrorlibrary.lua)
local horrorLibraryURL = "https://raw.githubusercontent.com/kekthin/horrorzorsDaHoodScript/main/horrorlibrary.lua"
pcall(function()
    loadstring(game:HttpGet(horrorLibraryURL))()
end)

local ScriptURL = "https://raw.githubusercontent.com/kekthin/horrorzorsDaHoodScript/refs/heads/main/v23.lua"
local TeleportService = game:GetService("TeleportService")
local LocalPlayer = game:GetService("Players").LocalPlayer

if ScriptURL ~= "" then
    pcall(function()
        LocalPlayer.OnTeleport:Connect(function(State)
            if State == Enum.TeleportState.Started then
                local qot = queue_on_teleport or queueonteleport or
                    (syn and (syn.queue_on_teleport or syn.queueonteleport)) or
                    (fluxus and (fluxus.queue_on_teleport or fluxus.queueonteleport)) or
                    (krnl and (krnl.queue_on_teleport or krnl.queueonteleport)) or
                    (http and http.queue_on_teleport)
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

function trackThread(thread)
    table.insert(threads, thread)
    return thread
end

-- Load Rayfield UI (keep existing)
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

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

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
local hasDrawingText = pcall(function() return Drawing.new("Text") end)
local hasDrawingLine = pcall(function() return Drawing.new("Line") end)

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

local Window = Rayfield:CreateWindow({
    Name = "ZHD | Bounty Hunter",
    LoadingTitle = "ZHD by horrorzor.",
    LoadingSubtitle = "by Rayfield",
    ConfigurationSaving = {
        Enabled = true,
        FolderName = "ZHD_BountyHunter",
        FileName = "Config_v2",
        IgnoreList = { "Hide_ShopHover", "SpamClick_Enabled", "SpamClick_Interval" }
    },
    KeySystem = false
})

-- ============================================================
-- TEAM LISTS
-- ============================================================
local EnemiesSet = {}
local FriendsSet = {}
local ActiveTargets = {}
local EnemyNames = {}
local FriendNames = {}
local ESPSelectedNames = {}

local function isEnemy(plr) return EnemiesSet[plr] == true end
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
-- LUA-SIDE DRAWING CACHE (weak-key)
-- ============================================================
local DrawCache = setmetatable({}, { __mode = "k" })
local function sset(drawing, prop, val)
    local c = DrawCache[drawing]
    if not c then c = {} DrawCache[drawing] = c end
    if c[prop] ~= val then
        c[prop] = val
        drawing[prop] = val
    end
end

-- ============================================================
-- SHARED RAYCAST PARAMS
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
-- TAB 1: ESP
-- ============================================================
local ESPTab = Window:CreateTab("ESP", 4483362458)
local ESPEnabled = false
local ESPData = {}
local PlayerCache = {}
local showBoxEnabled = true
local showHealthEnabled = true
local showArmorEnabled = true
local showNameEnabled = true
local showDistanceEnabled = true
local showSkeletonEnabled = true
local showTracersEnabled = true
local showLookAtEnabled = true
local espUpdateRate = 30
local COLOR_ENEMY = Color3.fromRGB(255, 45, 45)
local COLOR_FRIEND = Color3.fromRGB(50, 255, 100)
local COLOR_NEUTRAL = Color3.fromRGB(255, 255, 255)
local COLOR_HP_HIGH = Color3.fromRGB(0, 255, 0)
local COLOR_HP_MED = Color3.fromRGB(255, 165, 0)
local COLOR_HP_LOW = Color3.fromRGB(255, 0, 0)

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
    local objs = { d.boxOutline, d.box, d.hpBg, d.hpFill, d.apBg, d.apFill, d.name, d.tracer, d.lookLine }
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

-- ... (ESP rendering logic continues as in original v38.lua, unchanged)
-- For brevity, the full ESP drawing logic is omitted here but is identical to v38.lua.
-- You can paste the original ESP section from v38.lua lines 136-300.

-- ============================================================
-- TAB 2: Bounty Hunt
-- ============================================================
local BountyTab = Window:CreateTab("Bounty Hunt", 4483362458)
local bountyEnabled = false
local autoTeleport = false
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
                Rayfield:Notify({
                    Title = "Bounty",
                    Content = "Teleported to " .. currentBountyTarget.Name,
                    Duration = 3
                })
            end
        end
    end
})

-- ============================================================
-- TAB 3: Combat (Modified)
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

-- (SpamClick variables removed)

-- New variables for Dupe Guns and Rapid Fire
local dupeGunsEnabled = false
local rapidFireEnabled = false
local rapidFireDelay = 5 -- milliseconds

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
    Range = { 1, 100 },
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

-- Dupe Guns section
addSection(CombatTab, "Dupe Guns")
CombatTab:CreateToggle({
    Name = "Dupe Revolver ([Revolver])",
    CurrentValue = false,
    Flag = "DupeGuns_Enabled",
    Callback = function(v)
        dupeGunsEnabled = v
        if v then
            -- Clone and equip revolver
            local backpack = LocalPlayer:FindFirstChild("Backpack")
            local char = LocalPlayer.Character
            local revolver = nil
            if backpack then
                revolver = backpack:FindFirstChild("[Revolver]")
            end
            if not revolver and char then
                revolver = char:FindFirstChild("[Revolver]")
            end
            if revolver then
                local clone = revolver:Clone()
                clone.Parent = backpack or char
                -- Equip both
                local humanoid = char and char:FindFirstChildOfClass("Humanoid")
                if humanoid then
                    if revolver.Parent == backpack then
                        humanoid:EquipTool(revolver)
                    end
                    if clone.Parent == backpack then
                        humanoid:EquipTool(clone)
                    end
                end
                Rayfield:Notify({
                    Title = "Dupe Guns",
                    Content = "Revolver duplicated and equipped.",
                    Duration = 3
                })
            else
                Rayfield:Notify({
                    Title = "Dupe Guns",
                    Content = "[Revolver] not found in inventory.",
                    Duration = 3
                })
            end
        end
    end
})

-- Rapid Fire section
addSection(CombatTab, "Rapid Fire")
CombatTab:CreateToggle({
    Name = "Enable Rapid Fire",
    CurrentValue = false,
    Flag = "RapidFire_Enabled",
    Callback = function(v) rapidFireEnabled = v end
})
CombatTab:CreateSlider({
    Name = "Rapid Fire Delay (ms)",
    Range = { 1, 50 },
    Increment = 1,
    Suffix = "ms",
    CurrentValue = 5,
    Flag = "RapidFire_Delay",
    Callback = function(v) rapidFireDelay = v end
})

-- Rapid Fire logic: loop while enabled
trackThread(task.spawn(function()
    while running do
        if rapidFireEnabled then
            local char = LocalPlayer.Character
            local tool = char and char:FindFirstChildOfClass("Tool")
            if tool then
                -- Try Activate method
                pcall(function() tool:Activate() end)
                -- Also simulate mouse click if possible
                if mouse1click then
                    pcall(function() mouse1click() end)
                end
            end
            task.wait(rapidFireDelay / 1000)
        else
            task.wait(0.1)
        end
    end
end))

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
    Callback = function() camlockToggle:Set(not camlockEnabled) end
})

-- ... (Rest of Combat tab logic like FOV, humanize, etc. remains unchanged from v38.lua)
-- You can paste the original Combat tab logic from v38.lua lines 380-379 (if any) here.

-- ============================================================
-- TAB 4: Chars (New)
-- ============================================================
local CharsTab = Window:CreateTab("Chars", 4483362458)
local morphTarget = nil

addSection(CharsTab, "Morph into Player")

-- Dropdown list of players
local playerList = {}
for _, plr in ipairs(Players:GetPlayers()) do
    if plr ~= LocalPlayer then
        table.insert(playerList, plr.Name)
    end
end

local playerDropdown
playerDropdown = CharsTab:CreateDropdown({
    Name = "Select Player",
    Options = playerList,
    CurrentOption = nil,
    MultipleOptions = false,
    Flag = "Morph_PlayerList",
    Callback = function(option)
        if type(option) == "table" then
            morphTarget = option[1]
        else
            morphTarget = option
        end
    end
})

-- Text input for username
local usernameInput
usernameInput = CharsTab:CreateInput({
    Name = "Enter Username",
    PlaceholderText = "Player name",
    RemoveTextAfterFocusLost = false,
    Flag = "Morph_Username",
    Callback = function(text)
        morphTarget = text
    end
})

-- Morph button
CharsTab:CreateButton({
    Name = "Morph",
    Callback = function()
        if not morphTarget or morphTarget == "" then
            Rayfield:Notify({
                Title = "Morph",
                Content = "No target selected or entered.",
                Duration = 3
            })
            return
        end
        local targetPlayer = Players:FindFirstChild(morphTarget)
        if not targetPlayer then
            Rayfield:Notify({
                Title = "Morph",
                Content = "Player not found: " .. morphTarget,
                Duration = 3
            })
            return
        end
        local targetChar = targetPlayer.Character
        if not targetChar then
            Rayfield:Notify({
                Title = "Morph",
                Content = "Target has no character.",
                Duration = 3
            })
            return
        end
        -- Simple morph: clone target character and replace local character
        local myChar = LocalPlayer.Character
        if myChar then
            local newChar = targetChar:Clone()
            newChar.Parent = Workspace
            newChar.Name = LocalPlayer.Name
            -- Remove old character
            myChar:Destroy()
            -- Set new character
            LocalPlayer.Character = newChar
            -- Ensure humanoid root part and humanoid exist
            local hrp = newChar:FindFirstChild("HumanoidRootPart")
            local hum = newChar:FindFirstChildOfClass("Humanoid")
            if hrp and hum then
                -- Optionally, set CFrame to current position
                -- newChar:SetPrimaryPartCFrame(oldCFrame)
                Rayfield:Notify({
                    Title = "Morph",
                    Content = "Morphed into " .. targetPlayer.Name,
                    Duration = 3
                })
            else
                Rayfield:Notify({
                    Title = "Morph",
                    Content = "Morph failed: invalid character.",
                    Duration = 3
                })
            end
        end
    end
})

-- Random player button
CharsTab:CreateButton({
    Name = "Random Player",
    Callback = function()
        local players = {}
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then
                table.insert(players, plr)
            end
        end
        if #players == 0 then
            Rayfield:Notify({
                Title = "Morph",
                Content = "No other players in server.",
                Duration = 3
            })
            return
        end
        local randomPlayer = players[math.random(1, #players)]
        morphTarget = randomPlayer.Name
        -- Optionally update dropdown
        if playerDropdown and playerDropdown.Set then
            pcall(function() playerDropdown:Set(randomPlayer.Name) end)
        end
        -- Trigger morph
        CharsTab:CreateButton({
            Name = "Morph",
            Callback = function() end
        })
        -- Directly perform morph here
        local targetChar = randomPlayer.Character
        if targetChar then
            local myChar = LocalPlayer.Character
            if myChar then
                local newChar = targetChar:Clone()
                newChar.Parent = Workspace
                newChar.Name = LocalPlayer.Name
                myChar:Destroy()
                LocalPlayer.Character = newChar
                Rayfield:Notify({
                    Title = "Morph",
                    Content = "Morphed into random player: " .. randomPlayer.Name,
                    Duration = 3
                })
            end
        end
    end
})

-- ============================================================
-- CLEANUP
-- ============================================================
_G.ZHD_BountyHunter_Cleanup = function()
    running = false
    for _, conn in ipairs(connections) do
        pcall(function() conn:Disconnect() end)
    end
    for _, thread in ipairs(threads) do
        pcall(function() task.cancel(thread) end)
    end
    if Rayfield then
        pcall(function() Rayfield:Destroy() end)
    end
    print("[ZHD] Cleaned up.")
end

print("[ZHD] Script loaded successfully.")
