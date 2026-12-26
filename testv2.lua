-- ============================================================
--  ZHD | Custom Suite – Horror Library Edition
--  Base: v38.lua logic (Bounty Hunter / Da Hood suite)
--  UI: horrorlibrary.lua (compact dark purple menu)
--  Removed: ATM Farm, Waypoints, Auto Trigger / Spam Click
--  Added: Dupe Guns, Rapid Fire, Character Morph, Kill Aura
-- ============================================================

print("[ZHD] Script started")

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

if _G.ZHD_Custom_Cleanup then pcall(_G.ZHD_Custom_Cleanup) end

-- ============================================================
--  CORE STATE
-- ============================================================
local running     = true
local connections = {}
local threads     = {}
local ConfigData  = {}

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
--  CONFIG SAVE / LOAD
-- ============================================================
local CONFIG_FOLDER = "ZHD_CustomSuite"
local CONFIG_FILE   = CONFIG_FOLDER .. "/config.json"

local function ensureFolder()
    if makefolder then pcall(makefolder, CONFIG_FOLDER) end
end

local function saveConfig()
    ensureFolder()
    local ok, encoded = pcall(function() return HttpService:JSONEncode(ConfigData) end)
    if ok and writefile then pcall(writefile, CONFIG_FILE, encoded) end
end

local saveToken = 0
local function saveConfigDebounced()
    saveToken = saveToken + 1
    local tok = saveToken
    task.delay(0.5, function()
        if saveToken == tok then saveConfig() end
    end)
end

local function loadConfig()
    if isfile and isfile(CONFIG_FILE) and readfile then
        local ok, raw = pcall(readfile, CONFIG_FILE)
        if ok and raw and raw ~= "" then
            local ok2, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
            if ok2 and type(decoded) == "table" then
                for k, v in pairs(decoded) do ConfigData[k] = v end
                return true
            end
        end
    end
    return false
end

loadConfig()

-- ============================================================
--  FEATURE STATE
-- ============================================================
-- ESP
local ESPEnabled = false
local showBoxEnabled, showHealthEnabled, showArmorEnabled = true, true, true
local showNameEnabled, showDistanceEnabled, showSkeletonEnabled = true, true, true
local showTracersEnabled, showLookAtEnabled = true, true
local espUpdateRate = 30

-- Combat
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

-- Rapid Fire
local rapidFireEnabled, rapidFireIntervalMs = false, 5

-- Dupe Guns
local dupeGunsEnabled = false
local targetGunName = "[Revolver]"
local dupedTools = {}

-- Kill Aura
local killAuraEnabled = false
local killAuraRange = 80
local killAuraIgnoreWalls = false

-- Movement
local speedEnabled, customSpeed = false, 16
local jumpEnabled, customJump = false, 50
local infJumpEnabled = false
local removeJumpCooldown = false
local removeSlowdowns = false
local noclipEnabled = false
local flyEnabled, flySpeed = false, 50
local voidHideEnabled, savedVoidCFrame = false, nil
local spinEnabled, spinSpeed = false, 180

-- Misc
local antiStompEnabled = false
local chatSpyEnabled = false
local autoTalkEnabled, autoTalkDelay = false, 5
local autoTalkCustom, autoTalkWordSet = "", "Toxic"
local crosshairGreenEnabled = false
local hideShopHoverEnabled = false

-- Bounty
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
--  LOAD HORROR LIBRARY
-- ============================================================
local Library = nil
local libOk, libResult = pcall(function()
    return loadstring(game:HttpGet("https://raw.githubusercontent.com/kekthin/horrorzorsDaHoodScript/main/horrorlibrary.lua"))()
end)
if libOk and libResult then
    Library = libResult
else
    warn("[ZHD] Failed to load horrorlibrary.lua")
    return
end

-- Try to apply purple accents to the library theme
pcall(function()
    if Library.theme then
        local t = Library.theme
        t.Accent = Color3.fromRGB(145, 70, 255)
        t["Window Background"] = Color3.fromRGB(13, 13, 16)
        t["Window Border"] = Color3.fromRGB(48, 38, 63)
        t["Tab Background"] = Color3.fromRGB(21, 21, 25)
        t["Tab Border"] = Color3.fromRGB(48, 38, 63)
        t["Section Background"] = Color3.fromRGB(21, 21, 25)
        t["Section Border"] = Color3.fromRGB(48, 38, 63)
        t["Object Background"] = Color3.fromRGB(28, 28, 34)
        t["Text"] = Color3.fromRGB(228, 228, 231)
    end
    if Library.ChangeThemeOption then
        Library:ChangeThemeOption("Accent", Color3.fromRGB(145, 70, 255))
    end
end)

-- ============================================================
--  UI HELPERS
-- ============================================================
local function getFlag(flag, default)
    local v = ConfigData[flag]
    if v ~= nil then return v end
    return default
end

local function setFlag(flag, val)
    if flag then ConfigData[flag] = val; saveConfigDebounced() end
end

local function safeCall(obj, method, ...)
    if obj and obj[method] then
        return pcall(obj[method], obj, ...)
    end
    return false
end

local function makeGroup(tab, side, title)
    local fn = side == "left" and "AddLeftGroupbox" or "AddRightGroupbox"
    local ok, gb = safeCall(tab, fn, title)
    if ok and gb then return gb end
    -- fallback
    for _, name in ipairs({"AddGroupbox", "AddSection", "CreateSection"}) do
        local ok2, gb2 = safeCall(tab, name, title)
        if ok2 and gb2 then return gb2 end
    end
    return nil
end

local function makeButton(group, name, callback, flag)
    if not group then return nil end
    local ok, btn = safeCall(group, "CreateButton", {
        Name = name,
        Flag = flag,
        Callback = function()
            local ok2, err = pcall(callback)
            if not ok2 then warn("[ZHD] Button error:", err) end
        end
    })
    return ok and btn or nil
end

local function makeToggle(group, name, default, callback, flag)
    if not group then return nil end
    local ok, toggle = safeCall(group, "CreateToggle", {
        Name = name,
        CurrentValue = getFlag(flag, default),
        Flag = flag,
        Callback = function(v)
            setFlag(flag, v)
            local ok2, err = pcall(callback, v)
            if not ok2 then warn("[ZHD] Toggle error:", err) end
        end
    })
    return ok and toggle or nil
end

local function makeSlider(group, name, min, max, default, callback, flag, suffix)
    if not group then return nil end
    local ok, slider = safeCall(group, "CreateSlider", {
        Name = name,
        Range = { min, max },
        Increment = 1,
        Suffix = suffix or "",
        CurrentValue = getFlag(flag, default),
        Flag = flag,
        Callback = function(v)
            setFlag(flag, v)
            local ok2, err = pcall(callback, v)
            if not ok2 then warn("[ZHD] Slider error:", err) end
        end
    })
    return ok and slider or nil
end

local function makeDropdown(group, name, options, default, callback, flag, multiple)
    if not group then return nil end
    local ok, dd = safeCall(group, "CreateDropdown", {
        Name = name,
        Options = options,
        CurrentOption = getFlag(flag, default),
        MultipleOptions = multiple == true,
        Flag = flag,
        Callback = function(v)
            setFlag(flag, v)
            local ok2, err = pcall(callback, v)
            if not ok2 then warn("[ZHD] Dropdown error:", err) end
        end
    })
    return ok and dd or nil
end

local function makeInput(group, name, placeholder, default, callback, flag)
    if not group then return nil end
    local ok, inp = safeCall(group, "CreateInput", {
        Name = name,
        PlaceholderText = placeholder or "",
        RemoveTextAfterFocusLost = false,
        CurrentValue = getFlag(flag, default),
        Flag = flag,
        Callback = function(v)
            setFlag(flag, v)
            local ok2, err = pcall(callback, v)
            if not ok2 then warn("[ZHD] Input error:", err) end
        end
    })
    return ok and inp or nil
end

local function makeLabel(group, text)
    if not group then return nil end
    local ok, lbl = safeCall(group, "CreateLabel", text)
    return ok and lbl or nil
end

-- ============================================================
--  CREATE WINDOW & TABS
-- ============================================================
local Window = nil
local winOk, winResult = pcall(function()
    return Library:CreateWindow({
        Title = "ZHD | Lockers Hood / Custom",
        Center = true,
        AutoShow = true,
        TabPadding = 8,
    })
end)
if winOk and winResult then
    Window = winResult
else
    warn("[ZHD] Failed to create window. Library API may differ.")
    return
end

local CombatTab   = Window:AddTab("Combat", "crosshair")
local RageTab     = Window:AddTab("Rage", "skull")
local VisualsTab  = Window:AddTab("Visuals", "eye")
local MovementTab = Window:AddTab("Movement", "move")
local MiscTab     = Window:AddTab("Misc", "settings")
local SettingsTab = Window:AddTab("Settings", "sliders-horizontal")

-- ============================================================
--  COMBAT TAB
-- ============================================================
do
    local left = makeGroup(CombatTab, "left", "Aim Lock")
    makeDropdown(left, "Lock Mode", { "Cam Lock", "Aim Assist" }, lockMode, function(v)
        lockMode = type(v) == "table" and (v[1] or "Cam Lock") or v
        forceReleaseTarget()
    end, "Lock_Mode")

    makeToggle(left, "Enable Aim Lock [Q]", camlockEnabled, function(v)
        camlockEnabled = v
        if not v then forceReleaseTarget() end
    end, "Camlock_Enabled")

    makeSlider(left, "Aim Assist Strength", 1, 100, 50, function(v)
        aimAssistStrength = (v / 100) ^ 1.2 * 18
    end, "Aim_Assist_Strength", "%")

    makeToggle(left, "Require RMB for Aim Assist", assistRequireAim, function(v)
        assistRequireAim = v
    end, "Assist_RequireAim")

    makeDropdown(left, "Primary Lock Part", {
        "Head","HumanoidRootPart","UpperTorso","LowerTorso","Torso",
        "LeftArm","RightArm","LeftLeg","RightLeg"
    }, lockPartName, function(v)
        lockPartName = type(v) == "table" and (v[1] or "Head") or v
        if not humanizeEnabled then currentAimPart = lockPartName end
    end, "Camlock_Part")

    makeToggle(left, "Ignore Walls", ignoreWalls, function(v) ignoreWalls = v end, "Ignore_Walls")

    makeToggle(left, "Humanize Aim", humanizeEnabled, function(v)
        humanizeEnabled = v
        if v then
            currentAimPart = pickWeightedPart()
            humanizeLastPick = tick() * 1000
        else
            currentAimPart = lockPartName
        end
    end, "Humanize_Enabled")

    makeSlider(left, "Humanize Re-pick", 100, 3000, humanizeInterval, function(v)
        humanizeInterval = v
    end, "Humanize_Interval", "ms")

    makeButton(left, "Force Release Target [F]", function()
        forceReleaseTarget(); notify("Target released")
    end)

    local left2 = makeGroup(CombatTab, "left", "FOV & Rapid Fire")
    makeToggle(left2, "Show FOV Circle", fovEnabled, function(v)
        fovEnabled = v
        if not v and FovCircle then FovCircle.Visible = false end
    end, "FOV_Toggle")

    makeSlider(left2, "FOV Size", 20, 500, fovSize, function(v) fovSize = v end, "FOV_Slider", "px")

    makeToggle(left2, "Rapid Fire [R]", rapidFireEnabled, function(v)
        rapidFireEnabled = v
        notify(v and "Rapid Fire ON" or "Rapid Fire OFF")
    end, "RapidFire_Enabled")

    makeSlider(left2, "Rapid Fire Interval", 1, 50, rapidFireIntervalMs, function(v)
        rapidFireIntervalMs = v
    end, "RapidFire_Interval", "ms")

    local right = makeGroup(CombatTab, "right", "Dupe Guns")
    makeInput(right, "Gun Name", "[Revolver]", targetGunName, function(v)
        if v and v ~= "" then targetGunName = v end
    end, "Dupe_GunName")

    makeToggle(right, "Dupe Guns (Start/Stop)", dupeGunsEnabled, function(v)
        dupeGunsEnabled = v
        notify(v and ("Duping " .. targetGunName) or "Stopped duping")
    end, "Dupe_Enabled")

    makeButton(right, "Clear Duped Guns", function()
        for _, t in ipairs(dupedTools) do
            if t and t.Parent then pcall(function() t:Destroy() end) end
        end
        dupedTools = {}
        notify("Cleared duped guns")
    end)

    local right2 = makeGroup(CombatTab, "right", "Team Lists")
    local enemyDD, friendDD, targetDD
    enemyDD = makeDropdown(right2, "Enemies (Red ESP + Aim Priority)", getPlayerList(), {}, function(opts)
        EnemyNames = {}
        if type(opts) == "table" then
            for _, name in ipairs(opts) do EnemyNames[name] = true; FriendNames[name] = nil end
        end
        rebuildTeamSets()
    end, "ESP_Enemies", true)

    friendDD = makeDropdown(right2, "Friends (Green ESP)", getPlayerList(), {}, function(opts)
        FriendNames = {}
        if type(opts) == "table" then
            for _, name in ipairs(opts) do FriendNames[name] = true; EnemyNames[name] = nil end
        end
        rebuildTeamSets()
    end, "ESP_Friends", true)

    targetDD = makeDropdown(right2, "ESP Selected Targets", getPlayerList(), {}, function(opts)
        ESPSelectedNames = {}
        if type(opts) == "table" then
            for _, name in ipairs(opts) do ESPSelectedNames[name] = true end
        end
        rebuildTeamSets()
    end, "ESP_Targets", true)

    trackConn(Players.PlayerAdded:Connect(function()
        local list = getPlayerList()
        if enemyDD then safeCall(enemyDD, "Refresh", list) end
        if friendDD then safeCall(friendDD, "Refresh", list) end
        if targetDD then safeCall(targetDD, "Refresh", list) end
    end))
    trackConn(Players.PlayerRemoving:Connect(function()
        local list = getPlayerList()
        if enemyDD then safeCall(enemyDD, "Refresh", list) end
        if friendDD then safeCall(friendDD, "Refresh", list) end
        if targetDD then safeCall(targetDD, "Refresh", list) end
    end))
end

-- ============================================================
--  RAGE TAB
-- ============================================================
do
    local left = makeGroup(RageTab, "left", "Kill Aura")
    makeToggle(left, "Enable Kill Aura [K]", killAuraEnabled, function(v)
        killAuraEnabled = v
        notify(v and "Kill Aura ON" or "Kill Aura OFF")
    end, "KillAura_Enabled")

    makeSlider(left, "Kill Aura Range", 10, 500, killAuraRange, function(v)
        killAuraRange = v
    end, "KillAura_Range", "studs")

    makeToggle(left, "Ignore Walls", killAuraIgnoreWalls, function(v)
        killAuraIgnoreWalls = v
    end, "KillAura_IgnoreWalls")

    makeDropdown(left, "Target Priority", { "Distance", "Lowest HP" }, "Distance", function(v)
    end, "KillAura_Priority")

    local left2 = makeGroup(RageTab, "left", "Fun Exploits")
    makeSlider(left2, "Muscle Value", 1, 100000, 100, function(v) end, "Muscle_Value")
    makeButton(left2, "Apply Muscle", function()
        applyMuscle(ConfigData.Muscle_Value or 100)
    end)
    makeInput(left2, "Wanted Value", "9e9", "9e9", function(v) end, "Wanted_Value")
    makeButton(left2, "Apply Wanted", function()
        applyWanted(ConfigData.Wanted_Value or "9e9")
    end)
    makeButton(left2, "Inf Armor / Refill", function()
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
        notify("Armor refilled")
    end)

    local right = makeGroup(RageTab, "right", "Rage Settings")
    makeToggle(right, "Instant Fire (No Delay)", false, function(v)
        rapidFireIntervalMs = v and 1 or 5
    end, "Rage_InstantFire")
    makeToggle(right, "Auto Face Target", true, function(v) end, "Rage_AutoFace")
end

-- ============================================================
--  VISUALS TAB
-- ============================================================
do
    local left = makeGroup(VisualsTab, "left", "ESP")
    makeToggle(left, "Enable ESP", ESPEnabled, function(v)
        ESPEnabled = v
        if not v then
            for plr, data in pairs(ESPData) do
                if data.drawings then destroyDrawings(data.drawings) end
            end
            ESPData = {}
        end
    end, "ESP_Enabled")

    makeToggle(left, "Show Box", showBoxEnabled, function(v) showBoxEnabled = v end, "ESP_ShowBox")
    makeToggle(left, "Show Health Bar", showHealthEnabled, function(v) showHealthEnabled = v end, "ESP_ShowHealth")
    makeToggle(left, "Show Armor Bar", showArmorEnabled, function(v) showArmorEnabled = v end, "ESP_ShowArmor")
    makeToggle(left, "Show Name & Distance", showNameEnabled, function(v)
        showNameEnabled = v; showDistanceEnabled = v
    end, "ESP_ShowName")
    makeToggle(left, "Show Skeleton", showSkeletonEnabled, function(v) showSkeletonEnabled = v end, "ESP_ShowSkeleton")
    makeToggle(left, "Show Tracers", showTracersEnabled, function(v) showTracersEnabled = v end, "ESP_ShowTracers")
    makeToggle(left, "Show Look-At Line", showLookAtEnabled, function(v) showLookAtEnabled = v end, "ESP_ShowLookAt")
    makeSlider(left, "ESP Update Rate", 15, 60, espUpdateRate, function(v) espUpdateRate = v end, "ESP_UpdateRate", "fps")

    local right = makeGroup(VisualsTab, "right", "Visual & Performance")
    makeToggle(right, "Color Crosshair Green (AimLock)", crosshairGreenEnabled, function(v)
        crosshairGreenEnabled = v
    end, "Crosshair_Green")

    makeToggle(right, "Hide ShopHover", hideShopHoverEnabled, function(v)
        hideShopHoverEnabled = v
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        local sh = pg and pg:FindFirstChild("ShopHover", true)
        if sh and sh:IsA("GuiObject") then sh.Visible = not v end
    end, "Hide_ShopHover")

    local fpsEnabled, fpsCap = false, 9999
    makeToggle(right, "FPS Boost", false, function(v)
        fpsEnabled = v
        pcall(function() setfpscap(v and fpsCap or 60) end)
    end, "FPS_Boost")

    makeSlider(right, "FPS Cap", 60, 9999, 9999, function(v)
        fpsCap = v
        if fpsEnabled then pcall(function() setfpscap(v) end) end
    end, "FPS_Cap", "fps")

    makeToggle(right, "Disable Heavy Lighting", false, function(v)
        local names = { "BloomEffect", "BlurEffect", "SunRaysEffect", "DepthOfFieldEffect" }
        for _, n in ipairs(names) do
            local eff = Lighting:FindFirstChildOfClass(n)
            if eff then pcall(function() eff.Enabled = not v end) end
        end
    end, "Disable_Lighting")
end

-- ============================================================
--  MOVEMENT TAB
-- ============================================================
do
    local left = makeGroup(MovementTab, "left", "Speed & Jump")
    makeToggle(left, "Enable Custom Speed", speedEnabled, function(v) speedEnabled = v end, "Speed_Enabled")
    makeSlider(left, "Walk Speed", 16, 300, customSpeed, function(v) customSpeed = v end, "Speed_Value", "studs/s")
    makeToggle(left, "Enable Custom Jump", jumpEnabled, function(v) jumpEnabled = v end, "Jump_Enabled")
    makeSlider(left, "Jump Power", 50, 500, customJump, function(v) customJump = v end, "Jump_Value")
    makeToggle(left, "Infinite Jump", infJumpEnabled, function(v) infJumpEnabled = v end, "InfJump_Enabled")
    makeToggle(left, "Remove Jump Cooldown", removeJumpCooldown, function(v) removeJumpCooldown = v end, "Remove_JumpCooldown")
    makeToggle(left, "Remove Slowdowns", removeSlowdowns, function(v) removeSlowdowns = v end, "Remove_Slowdowns")

    local left2 = makeGroup(MovementTab, "left", "Void & Spin")
    makeToggle(left2, "Void Hide (Safe) [V]", voidHideEnabled, function(v) setVoidHide(v) end, "VoidHide_Enabled")
    makeToggle(left2, "Spin", spinEnabled, function(v) spinEnabled = v end, "Spin_Enabled")
    makeSlider(left2, "Spin Speed", 10, 1000, spinSpeed, function(v) spinSpeed = v end, "Spin_Speed", "deg/s")

    local right = makeGroup(MovementTab, "right", "Fly & Noclip")
    makeToggle(right, "Enable Fly (WASD + Space/Shift)", flyEnabled, function(v) toggleFly(v) end, "Fly_Enabled")
    makeSlider(right, "Fly Speed", 10, 250, flySpeed, function(v) flySpeed = v end, "Fly_Speed")
    makeToggle(right, "Noclip", noclipEnabled, function(v) noclipEnabled = v end, "Noclip_Enabled")
    makeToggle(right, "Click Teleport", false, function(v) ConfigData.ClickTP = v end, "ClickTP_Enabled")
end

-- ============================================================
--  MISC TAB
-- ============================================================
do
    local left = makeGroup(MiscTab, "left", "Character Morph")
    local morphTargetName = nil

    local playerList = getPlayerList()
    local morphDD = makeDropdown(left, "Select Player", playerList, playerList[1] or "", function(v)
        morphTargetName = type(v) == "table" and v[1] or v
    end, "Morph_Selected")

    makeInput(left, "Or Type Username", "Player name", "", function(v)
        morphTargetName = v
    end, "Morph_Username")

    makeButton(left, "Refresh Player List", function()
        local list = getPlayerList()
        if morphDD then safeCall(morphDD, "Refresh", list) end
        notify("Player list refreshed")
    end)

    makeButton(left, "Morph Into Selected / Typed Player", function()
        local name = morphTargetName
        if not name or name == "" then
            notify("Select a player or type a username")
            return
        end
        local target = Players:FindFirstChild(name)
        if target and target ~= LocalPlayer then
            morphToPlayer(target)
        else
            notify("Player not found: " .. tostring(name))
        end
    end)

    makeButton(left, "Morph Into Random Player", function()
        local candidates = {}
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and not isPlayerKO(plr) then
                table.insert(candidates, plr)
            end
        end
        if #candidates == 0 then
            notify("No other players available")
            return
        end
        local target = candidates[math.random(#candidates)]
        morphToPlayer(target)
    end)

    local left2 = makeGroup(MiscTab, "left", "Shop Teleports (Ignored / Shop)")
    local shopDD = makeDropdown(left2, "Shop Items", { "(Click Refresh)" }, "(Click Refresh)", function(v)
    end, "Shop_Selected")

    makeButton(left2, "Refresh Shop Items", function()
        scanShopItems()
        local names = {}
        for name in pairs(shopItems) do table.insert(names, name) end
        table.sort(names)
        if #names == 0 then names = { "(No items found)" } end
        if shopDD then safeCall(shopDD, "Refresh", names) end
        notify("Found " .. #names .. " shop items")
    end)

    makeButton(left2, "Teleport to Selected", function()
        local sel = ConfigData.Shop_Selected
        if sel and shopItems[sel] then
            local _, hrp = getCharacter(LocalPlayer)
            if hrp then
                hrp.CFrame = CFrame.new(shopItems[sel] + Vector3.new(0, 3, 0))
                notify("TP: " .. sel)
            end
        else
            notify("Select a shop item first")
        end
    end)

    makeButton(left2, "TP Surgeon Mask", function() tpToShopItem("Surgeon Mask") end)
    makeButton(left2, "TP Stim", function() tpToShopItem("Stim") end)
    makeButton(left2, "TP Armor", function() tpToShopItem("Armor") end)

    local left3 = makeGroup(MiscTab, "left", "Auto Talk")
    makeToggle(left3, "Auto Talk", autoTalkEnabled, function(v) autoTalkEnabled = v end, "AutoTalk_Enabled")
    makeDropdown(left3, "Word Set", { "Toxic", "Custom" }, autoTalkWordSet, function(v)
        autoTalkWordSet = type(v) == "table" and v[1] or v
    end, "AutoTalk_Set")
    makeInput(left3, "Custom Message", "used when Word Set = Custom", autoTalkCustom, function(v)
        autoTalkCustom = v
    end, "AutoTalk_Custom")
    makeSlider(left3, "Delay", 1, 60, autoTalkDelay, function(v) autoTalkDelay = v end, "AutoTalk_Delay", "s")

    local right = makeGroup(MiscTab, "right", "Server Manager")
    makeButton(right, "Rejoin Server", function()
        notify("Rejoining server...")
        task.wait(0.5)
        pcall(function()
            TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
        end)
    end)

    makeButton(right, "Server Hop", function()
        notify("Searching server...")
        local ok, res = pcall(function()
            return HttpService:JSONDecode(game:HttpGet(
                "https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100"
            ))
        end)
        if ok and res and res.data then
            for _, srv in ipairs(res.data) do
                if srv.id ~= game.JobId and srv.playing < srv.maxPlayers then
                    pcall(function()
                        TeleportService:TeleportToPlaceInstance(game.PlaceId, srv.id, LocalPlayer)
                    end)
                    return
                end
            end
        end
        notify("No server found")
    end)

    makeButton(right, "Server Info", function()
        local ping = math.floor(LocalPlayer:GetNetworkPing() * 1000)
        notify("Ping: " .. ping .. "ms | Job: " .. tostring(game.JobId):sub(1, 8))
    end)

    makeInput(right, "Server ID", "", "", function(v) end, "Server_JobId")
    makeButton(right, "Join Server ID", function()
        local id = ConfigData.Server_JobId
        if id and #id > 5 then
            pcall(function()
                TeleportService:TeleportToPlaceInstance(game.PlaceId, id, LocalPlayer)
            end)
        else
            notify("Enter a valid JobId")
        end
    end)

    makeButton(right, "Copy Server ID", function()
        if setclipboard then
            pcall(setclipboard, game.JobId)
            notify("Copied JobId")
        end
    end)

    local right2 = makeGroup(MiscTab, "right", "Protection & Chat")
    makeToggle(right2, "Chat Spy (Console)", chatSpyEnabled, function(v)
        chatSpyEnabled = v
    end, "ChatSpy_Enabled")

    makeToggle(right2, "Anti-Stomp (Toggle)", antiStompEnabled, function(v)
        antiStompEnabled = v
        notify(v and "Anti-Stomp ON" or "Anti-Stomp OFF")
    end, "AntiStomp_Enabled")

    makeButton(right2, "Godmode (Da Hood Style)", function()
        applyGodmode()
    end)

    local right3 = makeGroup(MiscTab, "right", "Bounty Hunter")
    makeToggle(right3, "Enable Bounty Scanner", bountyEnabled, function(v)
        bountyEnabled = v
    end, "Bounty_Scan")

    makeToggle(right3, "Aggressive Auto-Teleport", autoTeleportBounty, function(v)
        autoTeleportBounty = v
    end, "Bounty_AutoTP")

    local bountyLabel = makeLabel(right3, "Current Target: None")

    makeButton(right3, "Teleport to Current Bounty Target", function()
        if currentBountyTarget then
            local myChar, myHRP = getCharacter(LocalPlayer)
            local targetChar, targetHRP = getCharacter(currentBountyTarget)
            if myChar and myHRP and targetChar and targetHRP then
                myHRP.CFrame = CFrame.lookAt(targetHRP.Position + Vector3.new(0, 3, 0), targetHRP.Position)
                notify("Teleported to " .. currentBountyTarget.Name)
            end
        else
            notify("No bounty target found")
        end
    end)
end

-- ============================================================
--  SETTINGS TAB
-- ============================================================
do
    local left = makeGroup(SettingsTab, "left", "Config")
    makeButton(left, "Save Config", function() saveConfig(); notify("Config saved") end)
    makeButton(left, "Load Config", function()
        if loadConfig() then
            notify("Config loaded. Some UI values may require reopening.")
        else
            notify("No config found")
        end
    end)
    makeButton(left, "Reset Config", function()
        ConfigData = {}
        saveConfig()
        notify("Config reset")
    end)

    local right = makeGroup(SettingsTab, "right", "Info")
    makeButton(right, "Unload / Destroy UI", function()
        if _G.ZHD_Custom_Cleanup then _G.ZHD_Custom_Cleanup() end
    end)
    makeLabel(right, "ZHD by horrorzor.")
end

-- ============================================================
--  FLOATING HOTKEYS PANEL (custom, small)
-- ============================================================
local function buildHotkeysPanel()
    local ok, hui = pcall(function() return gethui and gethui() or nil end)
    if not ok or not hui then
        ok, hui = pcall(function() return game:GetService("CoreGui") end)
    end
    if not ok or not hui then hui = LocalPlayer:WaitForChild("PlayerGui") end

    local sg = Instance.new("ScreenGui")
    sg.Name = "ZHD_HotkeysPanel"
    sg.ResetOnSpawn = false
    sg.ZIndexBehavior = Enum.ZIndexBehavior.Global
    sg.Parent = hui

    local panel = Instance.new("Frame", sg)
    panel.Size = UDim2.fromOffset(96, 22)
    panel.Position = UDim2.new(0, 20, 0.5, -100)
    panel.BackgroundColor3 = Color3.fromRGB(13, 13, 16)
    panel.BackgroundTransparency = 0.15
    panel.BorderSizePixel = 0
    local ps = Instance.new("UIStroke", panel); ps.Color = Color3.fromRGB(48, 38, 63); ps.Thickness = 1
    local pc = Instance.new("UICorner", panel); pc.CornerRadius = UDim.new(0, 3)

    local icon = Instance.new("TextLabel", panel)
    icon.Size = UDim2.fromOffset(22, 22); icon.Position = UDim2.fromOffset(4, 0)
    icon.BackgroundTransparency = 1; icon.Text = "⌨"
    icon.TextColor3 = Color3.fromRGB(183, 138, 255); icon.TextSize = 12
    icon.Font = Enum.Font.Gotham

    local title = Instance.new("TextLabel", panel)
    title.Size = UDim2.new(1, -26, 1, 0); title.Position = UDim2.fromOffset(24, 0)
    title.BackgroundTransparency = 1; title.Text = "hotkeys"
    title.TextColor3 = Color3.fromRGB(228, 228, 231); title.TextSize = 10
    title.Font = Enum.Font.GothamMedium
    title.TextXAlignment = Enum.TextXAlignment.Left

    local list = Instance.new("Frame", panel)
    list.Size = UDim2.new(1, 0, 0, 0); list.Position = UDim2.new(0, 0, 1, 2)
    list.AutomaticSize = Enum.AutomaticSize.Y
    list.BackgroundColor3 = Color3.fromRGB(13, 13, 16)
    list.BackgroundTransparency = 0.15
    list.BorderSizePixel = 0; list.Visible = false
    local ls = Instance.new("UIStroke", list); ls.Color = Color3.fromRGB(48, 38, 63); ls.Thickness = 1
    local lc = Instance.new("UICorner", list); lc.CornerRadius = UDim.new(0, 3)
    local ll = Instance.new("UIListLayout", list); ll.Padding = UDim.new(0, 2); ll.SortOrder = Enum.SortOrder.LayoutOrder
    local lp = Instance.new("UIPadding", list)
    lp.PaddingTop = UDim.new(0, 3); lp.PaddingBottom = UDim.new(0, 3)
    lp.PaddingLeft = UDim.new(0, 4); lp.PaddingRight = UDim.new(0, 4)

    local function addRow(order, key, name)
        local row = Instance.new("Frame", list)
        row.LayoutOrder = order
        row.Size = UDim2.new(1, 0, 0, 14); row.BackgroundTransparency = 1
        local kl = Instance.new("TextLabel", row)
        kl.Size = UDim2.fromOffset(38, 14)
        kl.BackgroundTransparency = 1; kl.Text = key
        kl.TextColor3 = Color3.fromRGB(183, 138, 255); kl.TextSize = 9
        kl.Font = Enum.Font.GothamBold
        kl.TextXAlignment = Enum.TextXAlignment.Left
        local nl = Instance.new("TextLabel", row)
        nl.Size = UDim2.new(1, -40, 1, 0); nl.Position = UDim2.fromOffset(40, 0)
        nl.BackgroundTransparency = 1; nl.Text = name
        nl.TextColor3 = Color3.fromRGB(228, 228, 231); nl.TextSize = 9
        nl.Font = Enum.Font.Gotham
        nl.TextXAlignment = Enum.TextXAlignment.Left
    end

    addRow(1, "Q", "Aim Lock")
    addRow(2, "F", "Release Target")
    addRow(3, "K", "Kill Aura")
    addRow(4, "R", "Rapid Fire")
    addRow(5, "V", "Void Hide")
    addRow(6, "RS", "Toggle Menu")

    local hit = Instance.new("TextButton", panel)
    hit.Size = UDim2.fromScale(1, 1); hit.BackgroundTransparency = 1; hit.Text = ""
    hit.MouseButton1Click:Connect(function() list.Visible = not list.Visible end)

    return sg, panel, list
end

local HotkeysGui, HotkeysPanel, HotkeysList = buildHotkeysPanel()

-- ============================================================
--  LOGIC: NOTIFICATIONS
-- ============================================================
local notifyToken = 0
local function notify(msg)
    notifyToken = notifyToken + 1
    local tok = notifyToken
    if Library.Notify then
        pcall(function() Library:Notify(tostring(msg), 3) end)
    elseif Library.Notify then
        pcall(function() Library:Notify(tostring(msg)) end)
    else
        print("[ZHD] " .. tostring(msg))
    end
    task.delay(0.1, function()
        if notifyToken == tok then end
    end)
end

-- ============================================================
--  LOGIC: ESP (same as v38)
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
--  LOGIC: COMBAT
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
RunService:BindToRenderStep("ZHD_Camlock_Custom", Enum.RenderPriority.Camera.Value + 1, updateCamera)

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
--  LOGIC: MOVEMENT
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
        notify("Void Hide ON (safe position)")
    else
        if savedVoidCFrame then hrp.CFrame = savedVoidCFrame + Vector3.new(0, 3, 0) end
        hrp.Anchored = false; hrp.CanCollide = true
        notify("Void Hide OFF")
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
--  LOGIC: MISC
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
    if not char then notify("No character"); return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    pcall(function() hum.Health = 0 end)
    local newChar = LocalPlayer.CharacterAdded:Wait()
    task.wait(0.3)
    local rc = newChar:FindFirstChild("RagdollConstraints")
    if rc then rc:Destroy() end
    local spoof = Instance.new("Folder", newChar)
    spoof.Name = "FULLY_LOADED_CHAR"
    notify("Godmode attempted")
end

-- Chat Spy
local function hookChatted(plr)
    plr.Chatted:Connect(function(msg)
        if chatSpyEnabled then
            print("[ChatSpy] " .. plr.Name .. ": " .. tostring(msg))
        end
    end)
end
for _, plr in ipairs(Players:GetPlayers()) do hookChatted(plr) end
trackConn(Players.PlayerAdded:Connect(hookChatted))

-- Auto Talk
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
            notify("TP: " .. tostring(bestName))
        end
    else
        notify("Shop item not found: " .. tostring(keyword))
    end
end

-- Muscle / Wanted
local function applyMuscle(val)
    local char = LocalPlayer.Character; if not char then return end
    local be = char:FindFirstChild("BodyEffects")
    local muscle = be and be:FindFirstChild("Muscle")
    if muscle then pcall(function() muscle.Value = tonumber(val) or 100 end) end
    notify("Muscle set to " .. tostring(val))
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
    notify("Wanted set to: " .. tostring(val))
end

-- Bounty scanner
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
        notify("Character not ready")
        return
    end

    clearAppearance(localChar)

    -- Body colors
    local targetColors = targetChar:FindFirstChildOfClass("BodyColors")
    if targetColors then
        local clone = targetColors:Clone()
        clone.Parent = localChar
    end

    -- Clothing + accessories
    for _, v in ipairs(targetChar:GetChildren()) do
        if v:IsA("Accessory") or v:IsA("Shirt") or v:IsA("Pants") or v:IsA("ShirtGraphic") then
            local clone = v:Clone()
            clone.Parent = localChar
        end
    end

    -- Body part colors / materials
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

    -- Head mesh / face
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

    notify("Morphed into " .. target.Name)
end

-- ============================================================
--  CROSSHAIR GREEN + SHOPHOVER
-- ============================================================
local aimFrames = {}
local function updateFrameAppearance(frame, isEnabled)
    if not frame or not frame.Parent then return end
    if isEnabled then
        frame.BackgroundColor3 = Color3.fromRGB(21, 255, 0)
        local stroke = frame:FindFirstChild("ZHD_Stroke")
        if not stroke then
            stroke = Instance.new("UIStroke", frame)
            stroke.Name = "ZHD_Stroke"
            stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            stroke.Thickness = 1; stroke.Parent = frame
        end
        stroke.Color = Color3.fromRGB(0, 0, 0)
    else
        frame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        local stroke = frame:FindFirstChild("ZHD_Stroke")
        if stroke then stroke:Destroy() end
    end
end

local function findCrosshairFrames()
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if not playerGui then return {} end
    local frames = {}
    local mainGui = playerGui:FindFirstChild("MainScreenGui")
    if mainGui then
        local helpful = mainGui:FindFirstChild("Helpful")
        if helpful then
            local aim = helpful:FindFirstChild("Aim")
            if aim then
                for _, d in ipairs(aim:GetDescendants()) do
                    if d:IsA("Frame") and not d:IsA("ImageLabel") and not d:IsA("ImageButton") then
                        table.insert(frames, d)
                    end
                end
            end
        end
    end
    return frames
end

local lastCrosshairSearch = 0
trackConn(RunService.RenderStepped:Connect(function()
    if not crosshairGreenEnabled then return end
    local now = tick()
    if now - lastCrosshairSearch > 2 then
        lastCrosshairSearch = now
        aimFrames = findCrosshairFrames()
    end
    if #aimFrames > 0 then
        for _, f in ipairs(aimFrames) do
            updateFrameAppearance(f, camlockEnabled)
        end
    end
end))

-- ============================================================
--  PLAYER JOIN / LEAVE
-- ============================================================
trackConn(Players.PlayerAdded:Connect(function(plr)
    rebuildTeamSets()
    PlayerCache[plr] = nil
    if plr ~= LocalPlayer then
        trackConn(plr.CharacterAdded:Connect(function() PlayerCache[plr] = nil end))
    end
end))
for _, plr in ipairs(Players:GetPlayers()) do
    if plr ~= LocalPlayer then
        trackConn(plr.CharacterAdded:Connect(function() PlayerCache[plr] = nil end))
    end
end
trackConn(Players.PlayerRemoving:Connect(function(plr)
    local data = ESPData[plr]
    if data and data.drawings then destroyDrawings(data.drawings) end
    ESPData[plr] = nil; PlayerCache[plr] = nil
    ActiveTargets[plr] = nil
    rebuildTeamSets()
    if assistLockedTarget == plr then assistLockedTarget = nil; lockedTarget = nil end
    if lockedTarget == plr then lockedTarget = nil end
end))

-- ============================================================
--  KEYBINDS
-- ============================================================
trackConn(UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        if Window.Toggle then pcall(function() Window:Toggle() end) end
    elseif input.KeyCode == Enum.KeyCode.Q then
        camlockEnabled = not camlockEnabled
        if not camlockEnabled then forceReleaseTarget() end
        notify("Aim Lock: " .. (camlockEnabled and "ON" or "OFF"))
    elseif input.KeyCode == Enum.KeyCode.F then
        forceReleaseTarget(); notify("Target released")
    elseif input.KeyCode == Enum.KeyCode.K then
        killAuraEnabled = not killAuraEnabled
        notify("Kill Aura: " .. (killAuraEnabled and "ON" or "OFF"))
    elseif input.KeyCode == Enum.KeyCode.R then
        rapidFireEnabled = not rapidFireEnabled
        notify("Rapid Fire: " .. (rapidFireEnabled and "ON" or "OFF"))
    elseif input.KeyCode == Enum.KeyCode.V then
        setVoidHide(not voidHideEnabled)
    end
end))

-- ============================================================
--  CLEANUP
-- ============================================================
_G.ZHD_Custom_Cleanup = function()
    running = false
    dupeGunsEnabled = false
    rapidFireEnabled = false
    killAuraEnabled = false
    toggleFly(false)
    if FovCircle then pcall(function() FovCircle:Remove() end) end
    pcall(function() RunService:UnbindFromRenderStep("ZHD_Camlock_Custom") end)
    for plr, data in pairs(ESPData) do
        if data.drawings then destroyDrawings(data.drawings) end
    end
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    for _, t in ipairs(threads) do pcall(function() task.cancel(t) end) end
    if HotkeysGui then pcall(function() HotkeysGui:Destroy() end) end
    if Library and Library.Destroy then pcall(function() Library:Destroy() end) end
    _G.ZHD_Custom_Cleanup = nil
end

notify("ZHD Custom loaded | Q Aim | K Aura | R Rapid | RightShift Menu")
print("[ZHD] Custom Suite fully loaded")
