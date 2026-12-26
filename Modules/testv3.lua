-- ============================================================
--  ZHD | Custom Suite – Standalone Purple UI
--  Base logic: v38 (Da Hood / Bounty Hunter suite)
--  UI: Custom dark/purple desktop-style (reference image)
--  Library: horrorlibrary.lua utilities loaded for helpers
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
--  TRY TO LOAD HORROR LIBRARY (for utilities, optional)
-- ============================================================
local HorrorLib = nil
pcall(function()
    HorrorLib = loadstring(game:HttpGet("https://raw.githubusercontent.com/kekthin/horrorzorsDaHoodScript/main/horrorlibrary.lua"))()
end)

-- ============================================================
--  UI COLORS (reference purple palette)
-- ============================================================
local C = {
    MainBg     = Color3.fromRGB(13, 13, 16),
    PanelBg    = Color3.fromRGB(21, 21, 25),
    ButtonBg   = Color3.fromRGB(28, 28, 34),
    HoverBg    = Color3.fromRGB(41, 35, 50),
    Accent     = Color3.fromRGB(145, 70, 255),
    AccentDark = Color3.fromRGB(84, 42, 153),
    AccentLight= Color3.fromRGB(183, 138, 255),
    Text       = Color3.fromRGB(228, 228, 231),
    SubText    = Color3.fromRGB(161, 161, 170),
    Border     = Color3.fromRGB(48, 38, 63),
}

-- ============================================================
--  UI FRAMEWORK (self-contained, no external dependency)
-- ============================================================
local function getUIParent()
    local ok, hui = pcall(function() return gethui and gethui() or nil end)
    if ok and hui then return hui end
    local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok2 and cg then return cg end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "ZHD_CustomSuiteUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Global
ScreenGui.Parent = getUIParent()

-- Notification toast
local NotifyFrame = Instance.new("Frame", ScreenGui)
NotifyFrame.Size = UDim2.fromOffset(220, 24)
NotifyFrame.AnchorPoint = Vector2.new(0.5, 1)
NotifyFrame.Position = UDim2.new(0.5, 0, 1, -30)
NotifyFrame.BackgroundColor3 = C.MainBg
NotifyFrame.BackgroundTransparency = 0.1
NotifyFrame.BorderSizePixel = 0
NotifyFrame.Visible = false
NotifyFrame.ZIndex = 200
local NS = Instance.new("UIStroke", NotifyFrame); NS.Color = C.Accent; NS.Thickness = 1
local NC = Instance.new("UICorner", NotifyFrame); NC.CornerRadius = UDim.new(0, 3)
local NLbl = Instance.new("TextLabel", NotifyFrame)
NLbl.Size = UDim2.new(1, -12, 1, 0); NLbl.Position = UDim2.fromOffset(6, 0)
NLbl.BackgroundTransparency = 1; NLbl.TextColor3 = C.Text; NLbl.TextSize = 11
NLbl.Font = Enum.Font.GothamMedium; NLbl.Text = ""

local notifyToken = 0
local function notify(msg)
    notifyToken = notifyToken + 1
    local tok = notifyToken
    NLbl.Text = "✓  " .. tostring(msg)
    NotifyFrame.Visible = true
    task.delay(3, function() if notifyToken == tok then NotifyFrame.Visible = false end end)
end

local function setFlag(flag, val)
    if flag then ConfigData[flag] = val; saveConfigDebounced() end
end

-- --- Button ---
local function makeButton(parent, text, callback, flag)
    local b = Instance.new("TextButton", parent)
    b.Size = UDim2.new(1, 0, 0, 18)
    b.BackgroundColor3 = C.ButtonBg
    b.BorderSizePixel = 0
    b.Text = text
    b.TextColor3 = C.Text
    b.Font = Enum.Font.GothamMedium
    b.TextSize = 10
    b.AutoButtonColor = false
    local s = Instance.new("UIStroke", b); s.Color = C.Border; s.Thickness = 1
    b.MouseEnter:Connect(function() b.BackgroundColor3 = C.HoverBg end)
    b.MouseLeave:Connect(function() b.BackgroundColor3 = C.ButtonBg end)
    b.MouseButton1Click:Connect(function()
        if callback then
            local ok, err = pcall(callback)
            if not ok then warn("[ZHD] Button error:", err) end
        end
    end)
    return b
end

-- --- Toggle ---
local function makeToggle(parent, label, default, callback, flag)
    local row = Instance.new("Frame", parent)
    row.Size = UDim2.new(1, 0, 0, 16)
    row.BackgroundTransparency = 1
    row.Active = true

    local box = Instance.new("Frame", row)
    box.Size = UDim2.fromOffset(10, 10)
    box.Position = UDim2.new(0, 2, 0.5, -5)
    box.BackgroundColor3 = default and C.Accent or C.ButtonBg
    box.BorderSizePixel = 0
    local s = Instance.new("UIStroke", box); s.Color = C.Border; s.Thickness = 1

    local chk = Instance.new("Frame", box)
    chk.Size = UDim2.fromScale(0.5, 0.5); chk.Position = UDim2.fromScale(0.25, 0.25)
    chk.BackgroundColor3 = C.Text; chk.BorderSizePixel = 0
    chk.Visible = default

    local lbl = Instance.new("TextLabel", row)
    lbl.Size = UDim2.new(1, -20, 1, 0); lbl.Position = UDim2.fromOffset(18, 0)
    lbl.BackgroundTransparency = 1; lbl.Text = label
    lbl.TextColor3 = C.Text; lbl.TextSize = 10; lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local state = default
    local function setState(v)
        state = v
        box.BackgroundColor3 = v and C.Accent or C.ButtonBg
        chk.Visible = v
        setFlag(flag, v)
        if callback then pcall(callback, v) end
    end

    local hit = Instance.new("TextButton", row)
    hit.Size = UDim2.fromScale(1, 1); hit.BackgroundTransparency = 1; hit.Text = ""
    hit.MouseButton1Click:Connect(function() setState(not state) end)
    hit.MouseEnter:Connect(function() lbl.TextColor3 = C.AccentLight end)
    hit.MouseLeave:Connect(function() lbl.TextColor3 = C.Text end)

    return { Set = setState }
end

-- --- Input ---
local function makeInput(parent, label, placeholder, default, callback, flag)
    local c = Instance.new("Frame", parent)
    c.Size = UDim2.new(1, 0, 0, 30)
    c.BackgroundTransparency = 1

    local lbl = Instance.new("TextLabel", c)
    lbl.Size = UDim2.new(1, 0, 0, 12); lbl.Position = UDim2.fromOffset(2, 0)
    lbl.BackgroundTransparency = 1; lbl.Text = label
    lbl.TextColor3 = C.SubText; lbl.TextSize = 9; lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local box = Instance.new("TextBox", c)
    box.Size = UDim2.new(1, 0, 0, 16); box.Position = UDim2.fromOffset(0, 14)
    box.BackgroundColor3 = C.ButtonBg; box.BorderSizePixel = 0
    box.Text = tostring(default or "")
    box.PlaceholderText = placeholder or ""
    box.TextColor3 = C.Text; box.PlaceholderColor3 = C.SubText
    box.TextSize = 10; box.Font = Enum.Font.Gotham
    box.TextXAlignment = Enum.TextXAlignment.Left
    box.ClearTextOnFocus = false
    local s = Instance.new("UIStroke", box); s.Color = C.Border; s.Thickness = 1
    local p = Instance.new("UIPadding", box); p.PaddingLeft = UDim.new(0, 4)
    box.FocusLost:Connect(function()
        setFlag(flag, box.Text)
        if callback then pcall(callback, box.Text) end
    end)
    return box
end

-- --- Slider ---
local function makeSlider(parent, label, min, max, default, callback, flag)
    local c = Instance.new("Frame", parent)
    c.Size = UDim2.new(1, 0, 0, 26)
    c.BackgroundTransparency = 1

    local lbl = Instance.new("TextLabel", c)
    lbl.Size = UDim2.new(1, -50, 0, 12); lbl.Position = UDim2.fromOffset(2, 0)
    lbl.BackgroundTransparency = 1; lbl.Text = label
    lbl.TextColor3 = C.SubText; lbl.TextSize = 9; lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local valBox = Instance.new("TextBox", c)
    valBox.Size = UDim2.fromOffset(42, 12); valBox.Position = UDim2.new(1, -44, 0, 0)
    valBox.BackgroundTransparency = 1; valBox.Text = tostring(default)
    valBox.TextColor3 = C.Text; valBox.TextSize = 10; valBox.Font = Enum.Font.Gotham
    valBox.TextXAlignment = Enum.TextXAlignment.Right; valBox.ClearTextOnFocus = false

    local bar = Instance.new("TextButton", c)
    bar.Size = UDim2.new(1, -4, 0, 8); bar.Position = UDim2.fromOffset(2, 14)
    bar.BackgroundColor3 = C.ButtonBg; bar.BorderSizePixel = 0
    bar.Text = ""; bar.AutoButtonColor = false

    local fill = Instance.new("Frame", bar)
    fill.Size = UDim2.new((default - min) / math.max(max - min, 1), 0, 1, 0)
    fill.BackgroundColor3 = C.Accent; fill.BorderSizePixel = 0

    local value = default
    local function setVal(v)
        v = math.clamp(tonumber(v) or min, min, max)
        value = v
        valBox.Text = tostring(math.floor(v * 10 + 0.5) / 10)
        fill.Size = UDim2.new((v - min) / math.max(max - min, 1), 0, 1, 0)
        setFlag(flag, v)
        if callback then pcall(callback, v) end
    end
    valBox.FocusLost:Connect(function() setVal(valBox.Text) end)

    local dragging = false
    local function updateFromInput(input)
        local rel = math.clamp((input.Position.X - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
        setVal(min + rel * (max - min))
    end
    bar.MouseButton1Down:Connect(function()
        dragging = true
        updateFromInput({ Position = UserInputService:GetMouseLocation() })
    end)
    trackConn(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end))
    trackConn(UserInputService.InputChanged:Connect(function(input)
        if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
            updateFromInput(input)
        end
    end))

    return { Set = setVal }
end

-- --- Dropdown ---
local currentOpenDropdown = nil

local function makeDropdown(parent, label, options, default, callback, flag)
    local c = Instance.new("Frame", parent)
    c.Size = UDim2.new(1, 0, 0, 30)
    c.BackgroundTransparency = 1

    local lbl = Instance.new("TextLabel", c)
    lbl.Size = UDim2.new(1, 0, 0, 12); lbl.Position = UDim2.fromOffset(2, 0)
    lbl.BackgroundTransparency = 1; lbl.Text = label
    lbl.TextColor3 = C.SubText; lbl.TextSize = 9; lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local btn = Instance.new("TextButton", c)
    btn.Size = UDim2.new(1, 0, 0, 16); btn.Position = UDim2.fromOffset(0, 14)
    btn.BackgroundColor3 = C.ButtonBg; btn.BorderSizePixel = 0
    btn.Text = ""; btn.AutoButtonColor = false
    local s = Instance.new("UIStroke", btn); s.Color = C.Border; s.Thickness = 1

    local valLbl = Instance.new("TextLabel", btn)
    valLbl.Size = UDim2.new(1, -18, 1, 0); valLbl.Position = UDim2.fromOffset(4, 0)
    valLbl.BackgroundTransparency = 1; valLbl.Text = tostring(default or options[1] or "")
    valLbl.TextColor3 = C.Text; valLbl.TextSize = 10; valLbl.Font = Enum.Font.Gotham
    valLbl.TextXAlignment = Enum.TextXAlignment.Left

    local arrow = Instance.new("TextLabel", btn)
    arrow.Size = UDim2.fromOffset(10, 16); arrow.Position = UDim2.new(1, -14, 0, 0)
    arrow.BackgroundTransparency = 1; arrow.Text = "▾"
    arrow.TextColor3 = C.SubText; arrow.TextSize = 9; arrow.Font = Enum.Font.Gotham

    local list = Instance.new("Frame", btn)
    list.Size = UDim2.new(1, 0, 0, 0); list.AutomaticSize = Enum.AutomaticSize.Y
    list.Position = UDim2.new(0, 0, 1, 2)
    list.BackgroundColor3 = C.PanelBg; list.BorderSizePixel = 0
    list.Visible = false; list.ZIndex = 500
    local ls = Instance.new("UIStroke", list); ls.Color = C.Border; ls.Thickness = 1

    local lLayout = Instance.new("UIListLayout", list)
    lLayout.Padding = UDim.new(0, 1); lLayout.SortOrder = Enum.SortOrder.LayoutOrder

    local current = default or options[1]
    local function refresh(opts)
        for _, ch in ipairs(list:GetChildren()) do
            if ch:IsA("TextButton") then ch:Destroy() end
        end
        for i, opt in ipairs(opts) do
            local it = Instance.new("TextButton", list)
            it.Size = UDim2.new(1, 0, 0, 16); it.LayoutOrder = i; it.ZIndex = 501
            it.BackgroundColor3 = C.ButtonBg; it.BorderSizePixel = 0
            it.Text = "  " .. tostring(opt); it.TextColor3 = C.Text
            it.TextSize = 10; it.Font = Enum.Font.Gotham
            it.TextXAlignment = Enum.TextXAlignment.Left; it.AutoButtonColor = false
            it.MouseEnter:Connect(function() it.BackgroundColor3 = C.HoverBg end)
            it.MouseLeave:Connect(function() it.BackgroundColor3 = C.ButtonBg end)
            it.MouseButton1Click:Connect(function()
                current = opt
                valLbl.Text = tostring(opt)
                list.Visible = false
                if currentOpenDropdown == list then currentOpenDropdown = nil end
                setFlag(flag, opt)
                if callback then pcall(callback, opt) end
            end)
        end
    end
    refresh(options)

    btn.MouseButton1Click:Connect(function()
        if currentOpenDropdown and currentOpenDropdown ~= list then
            currentOpenDropdown.Visible = false
        end
        list.Visible = not list.Visible
        currentOpenDropdown = list.Visible and list or nil
    end)

    return {
        Refresh = refresh,
        Set = function(v)
            current = v; valLbl.Text = tostring(v); setFlag(flag, v)
        end
    }
end

-- --- Section ---
local function makeSection(parent, title)
    local section = Instance.new("Frame", parent)
    section.Size = UDim2.new(1, 0, 0, 0)
    section.AutomaticSize = Enum.AutomaticSize.Y
    section.BackgroundTransparency = 1
    local sLayout = Instance.new("UIListLayout", section)
    sLayout.SortOrder = Enum.SortOrder.LayoutOrder
    sLayout.Padding = UDim.new(0, 1)
    local pad = Instance.new("UIPadding", section)
    pad.PaddingTop = UDim.new(0, 4); pad.PaddingBottom = UDim.new(0, 4)
    pad.PaddingLeft = UDim.new(0, 4); pad.PaddingRight = UDim.new(0, 4)

    local titleLbl = Instance.new("TextLabel", section)
    titleLbl.LayoutOrder = 1
    titleLbl.Size = UDim2.new(1, 0, 0, 12)
    titleLbl.BackgroundTransparency = 1
    titleLbl.Text = title; titleLbl.TextColor3 = C.SubText
    titleLbl.TextSize = 10; titleLbl.Font = Enum.Font.GothamMedium
    titleLbl.TextXAlignment = Enum.TextXAlignment.Left

    local divider = Instance.new("Frame", section)
    divider.LayoutOrder = 2
    divider.Size = UDim2.new(1, 0, 0, 1)
    divider.BackgroundColor3 = C.Border; divider.BorderSizePixel = 0

    local container = Instance.new("Frame", section)
    container.LayoutOrder = 3
    container.Size = UDim2.new(1, 0, 0, 0)
    container.AutomaticSize = Enum.AutomaticSize.Y
    container.BackgroundTransparency = 1
    local cLayout = Instance.new("UIListLayout", container)
    cLayout.SortOrder = Enum.SortOrder.LayoutOrder
    cLayout.Padding = UDim.new(0, 3)

    return container
end

-- ============================================================
--  MAIN WINDOW
-- ============================================================
local MainFrame = Instance.new("Frame", ScreenGui)
MainFrame.Size = UDim2.fromOffset(500, 500)
MainFrame.Position = UDim2.new(0.5, -250, 0.5, -250)
MainFrame.BackgroundColor3 = C.MainBg
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.ZIndex = 1
local ms = Instance.new("UIStroke", MainFrame); ms.Color = C.Border; ms.Thickness = 1

-- Dragging
do
    local dragging, dragInput, dragStart, startPos
    local function bindDrag(handle)
        handle.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 then
                dragging = true; dragStart = input.Position; startPos = MainFrame.Position
                input.Changed:Connect(function()
                    if input.UserInputState == Enum.UserInputState.End then dragging = false end
                end)
            end
        end)
        handle.InputChanged:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseMovement then dragInput = input end
        end)
    end

    local TitleHit = Instance.new("Frame", MainFrame)
    TitleHit.Size = UDim2.new(1, 0, 0, 22)
    TitleHit.Position = UDim2.new(0, 0, 0, 0)
    TitleHit.BackgroundTransparency = 1
    TitleHit.Active = true
    bindDrag(TitleHit)

    trackConn(UserInputService.InputChanged:Connect(function(input)
        if dragging and input == dragInput then
            local delta = input.Position - dragStart
            MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X,
                                           startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end))
end

local TitleLabel = Instance.new("TextLabel", MainFrame)
TitleLabel.Size = UDim2.new(1, 0, 0, 22); TitleLabel.Position = UDim2.new(0, 0, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "ZHD | Lockers Hood / Custom"
TitleLabel.TextColor3 = C.Text; TitleLabel.TextSize = 11
TitleLabel.Font = Enum.Font.GothamMedium

local TitleDiv = Instance.new("Frame", MainFrame)
TitleDiv.Size = UDim2.new(1, 0, 0, 1); TitleDiv.Position = UDim2.new(0, 0, 0, 22)
TitleDiv.BackgroundColor3 = C.Border; TitleDiv.BorderSizePixel = 0

-- Tabs bar
local TabsBar = Instance.new("Frame", MainFrame)
TabsBar.Size = UDim2.new(1, 0, 0, 22); TabsBar.Position = UDim2.new(0, 0, 0, 23)
TabsBar.BackgroundColor3 = C.PanelBg; TabsBar.BorderSizePixel = 0

local TabsDiv = Instance.new("Frame", MainFrame)
TabsDiv.Size = UDim2.new(1, 0, 0, 1); TabsDiv.Position = UDim2.new(0, 0, 0, 45)
TabsDiv.BackgroundColor3 = C.Border; TabsDiv.BorderSizePixel = 0

local TabLayout = Instance.new("UIListLayout", TabsBar)
TabLayout.FillDirection = Enum.FillDirection.Horizontal
TabLayout.SortOrder = Enum.SortOrder.LayoutOrder
TabLayout.Padding = UDim.new(0, 2)

local ContentArea = Instance.new("Frame", MainFrame)
ContentArea.Size = UDim2.new(1, 0, 1, -46)
ContentArea.Position = UDim2.new(0, 0, 0, 46)
ContentArea.BackgroundTransparency = 1

local TabPages, TabButtons = {}, {}
local function switchTab(name)
    for n, page in pairs(TabPages) do page.Visible = (n == name) end
    for n, btn in pairs(TabButtons) do
        btn.BackgroundColor3 = (n == name) and C.Accent or C.ButtonBg
    end
end

local function createTab(name, order)
    local btn = Instance.new("TextButton", TabsBar)
    btn.LayoutOrder = order
    btn.Size = UDim2.new(1/6, -1, 1, -4)
    btn.BackgroundColor3 = C.ButtonBg
    btn.BorderSizePixel = 0
    btn.Text = name; btn.TextColor3 = C.Text
    btn.TextSize = 10; btn.Font = Enum.Font.GothamMedium
    btn.AutoButtonColor = false
    btn.MouseEnter:Connect(function()
        if btn.BackgroundColor3 ~= C.Accent then btn.BackgroundColor3 = C.HoverBg end
    end)
    btn.MouseLeave:Connect(function()
        if btn.BackgroundColor3 ~= C.Accent then btn.BackgroundColor3 = C.ButtonBg end
    end)
    btn.MouseButton1Click:Connect(function() switchTab(name) end)
    TabButtons[name] = btn

    local page = Instance.new("Frame", ContentArea)
    page.Size = UDim2.new(1, -8, 1, -8)
    page.Position = UDim2.new(0, 4, 0, 4)
    page.BackgroundTransparency = 1
    page.Visible = false
    TabPages[name] = page

    local lc = Instance.new("Frame", page)
    lc.Size = UDim2.new(0.5, -3, 1, 0); lc.Position = UDim2.new(0, 0, 0, 0)
    lc.BackgroundTransparency = 1
    local ll = Instance.new("UIListLayout", lc); ll.SortOrder = Enum.SortOrder.LayoutOrder; ll.Padding = UDim.new(0, 4)

    local rc = Instance.new("Frame", page)
    rc.Size = UDim2.new(0.5, -3, 1, 0); rc.Position = UDim2.new(0.5, 3, 0, 0)
    rc.BackgroundTransparency = 1
    local rl = Instance.new("UIListLayout", rc); rl.SortOrder = Enum.SortOrder.LayoutOrder; rl.Padding = UDim.new(0, 4)

    return { Left = lc, Right = rc }
end

-- ============================================================
--  HOTKEYS PANEL
-- ============================================================
local HotkeysPanel = Instance.new("Frame", ScreenGui)
HotkeysPanel.Size = UDim2.fromOffset(96, 22)
HotkeysPanel.Position = UDim2.new(0, 20, 0.5, -100)
HotkeysPanel.BackgroundColor3 = C.MainBg
HotkeysPanel.BackgroundTransparency = 0.15
HotkeysPanel.BorderSizePixel = 0
HotkeysPanel.ZIndex = 100
local hks = Instance.new("UIStroke", HotkeysPanel); hks.Color = C.Border; hks.Thickness = 1
local hkc = Instance.new("UICorner", HotkeysPanel); hkc.CornerRadius = UDim.new(0, 3)

local HKIcon = Instance.new("TextLabel", HotkeysPanel)
HKIcon.Size = UDim2.fromOffset(22, 22); HKIcon.Position = UDim2.fromOffset(4, 0)
HKIcon.BackgroundTransparency = 1; HKIcon.Text = "⌨"
HKIcon.TextColor3 = C.AccentLight; HKIcon.TextSize = 12
HKIcon.Font = Enum.Font.Gotham

local HKTitle = Instance.new("TextLabel", HotkeysPanel)
HKTitle.Size = UDim2.new(1, -26, 1, 0); HKTitle.Position = UDim2.fromOffset(24, 0)
HKTitle.BackgroundTransparency = 1; HKTitle.Text = "hotkeys"
HKTitle.TextColor3 = C.Text; HKTitle.TextSize = 10
HKTitle.Font = Enum.Font.GothamMedium
HKTitle.TextXAlignment = Enum.TextXAlignment.Left

local HKList = Instance.new("Frame", HotkeysPanel)
HKList.Size = UDim2.new(1, 0, 0, 0); HKList.Position = UDim2.new(0, 0, 1, 2)
HKList.AutomaticSize = Enum.AutomaticSize.Y
HKList.BackgroundColor3 = C.MainBg; HKList.BackgroundTransparency = 0.15
HKList.BorderSizePixel = 0; HKList.Visible = false; HKList.ZIndex = 100
local hkls = Instance.new("UIStroke", HKList); hkls.Color = C.Border; hkls.Thickness = 1
local hklc = Instance.new("UICorner", HKList); hklc.CornerRadius = UDim.new(0, 3)
local hkll = Instance.new("UIListLayout", HKList); hkll.Padding = UDim.new(0, 2); hkll.SortOrder = Enum.SortOrder.LayoutOrder
local hklp = Instance.new("UIPadding", HKList)
hklp.PaddingTop = UDim.new(0, 3); hklp.PaddingBottom = UDim.new(0, 3)
hklp.PaddingLeft = UDim.new(0, 4); hklp.PaddingRight = UDim.new(0, 4)

local function addHotkeyRow(order, key, name)
    local row = Instance.new("Frame", HKList)
    row.LayoutOrder = order
    row.Size = UDim2.new(1, 0, 0, 14); row.BackgroundTransparency = 1

    local kl = Instance.new("TextLabel", row)
    kl.Size = UDim2.fromOffset(38, 14); kl.Position = UDim2.fromOffset(0, 0)
    kl.BackgroundTransparency = 1; kl.Text = key
    kl.TextColor3 = C.AccentLight; kl.TextSize = 9; kl.Font = Enum.Font.GothamBold
    kl.TextXAlignment = Enum.TextXAlignment.Left

    local nl = Instance.new("TextLabel", row)
    nl.Size = UDim2.new(1, -40, 1, 0); nl.Position = UDim2.fromOffset(40, 0)
    nl.BackgroundTransparency = 1; nl.Text = name
    nl.TextColor3 = C.Text; nl.TextSize = 9; nl.Font = Enum.Font.Gotham
    nl.TextXAlignment = Enum.TextXAlignment.Left
end
addHotkeyRow(1, "Q",   "Aim Lock")
addHotkeyRow(2, "F",   "Release Target")
addHotkeyRow(3, "K",   "Kill Aura")
addHotkeyRow(4, "R",   "Rapid Fire")
addHotkeyRow(5, "V",   "Void Hide")
addHotkeyRow(6, "RS",  "Toggle Menu")

local HKHit = Instance.new("TextButton", HotkeysPanel)
HKHit.Size = UDim2.fromScale(1, 1); HKHit.BackgroundTransparency = 1; HKHit.Text = ""
HKHit.MouseButton1Click:Connect(function() HKList.Visible = not HKList.Visible end)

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
--  BUILD TABS & UI CONTENT
-- ============================================================
local CombatTab   = createTab("Combat", 1)
local RageTab     = createTab("Rage", 2)
local VisualsTab  = createTab("Visuals", 3)
local MovementTab = createTab("Movement", 4)
local MiscTab     = createTab("Misc", 5)
local SettingsTab = createTab("Settings", 6)

-- COMBAT
do
    local g = makeSection(CombatTab.Left, "Aim Lock")
    makeDropdown(g, "Lock Mode", {"Cam Lock", "Aim Assist"}, lockMode, function(v) lockMode = v; forceReleaseTarget() end, "Lock_Mode")
    makeToggle(g, "Enable Aim Lock [Q]", camlockEnabled, function(v) camlockEnabled = v; if not v then forceReleaseTarget() end end, "Camlock_Enabled")
    makeSlider(g, "Aim Assist Strength %", 1, 100, 50, function(v) aimAssistStrength = (v / 100) ^ 1.2 * 18 end, "Aim_Assist_Strength")
    makeToggle(g, "Require RMB for Assist", assistRequireAim, function(v) assistRequireAim = v end, "Assist_RequireAim")
    makeDropdown(g, "Primary Lock Part", {"Head","HumanoidRootPart","UpperTorso","LowerTorso","Torso","LeftArm","RightArm","LeftLeg","RightLeg"}, lockPartName, function(v)
        lockPartName = v; if not humanizeEnabled then currentAimPart = lockPartName end
    end, "Camlock_Part")
    makeToggle(g, "Ignore Walls", ignoreWalls, function(v) ignoreWalls = v end, "Ignore_Walls")
    makeToggle(g, "Humanize Aim", humanizeEnabled, function(v)
        humanizeEnabled = v
        if v then currentAimPart = pickWeightedPart(); humanizeLastPick = tick() * 1000
        else currentAimPart = lockPartName end
    end, "Humanize_Enabled")
    makeSlider(g, "Humanize Re-pick (ms)", 100, 3000, humanizeInterval, function(v) humanizeInterval = v end, "Humanize_Interval")
    makeButton(g, "Force Release Target [F]", function() forceReleaseTarget(); notify("Target released") end)

    local g2 = makeSection(CombatTab.Left, "FOV & Rapid Fire")
    makeToggle(g2, "Show FOV Circle", fovEnabled, function(v) fovEnabled = v; if not v and FovCircle then FovCircle.Visible = false end end, "FOV_Toggle")
    makeSlider(g2, "FOV Size (Radius)", 20, 500, fovSize, function(v) fovSize = v end, "FOV_Slider")
    makeToggle(g2, "Rapid Fire [R]", rapidFireEnabled, function(v) rapidFireEnabled = v; notify(v and "Rapid Fire ON" or "Rapid Fire OFF") end, "RapidFire_Enabled")
    makeSlider(g2, "Rapid Fire Interval (ms)", 1, 50, rapidFireIntervalMs, function(v) rapidFireIntervalMs = v end, "RapidFire_Interval")

    local g3 = makeSection(CombatTab.Right, "Dupe Guns")
    makeInput(g3, "Gun Name", "[Revolver]", targetGunName, function(v) if v ~= "" then targetGunName = v end end, "Dupe_GunName")
    makeToggle(g3, "Dupe Guns (Start/Stop)", dupeGunsEnabled, function(v)
        dupeGunsEnabled = v
        notify(v and ("Duping " .. targetGunName) or "Stopped duping")
    end, "Dupe_Enabled")
    makeButton(g3, "Clear Duped Guns", function()
        for _, t in ipairs(dupedTools) do
            if t and t.Parent then pcall(function() t:Destroy() end) end
        end
        dupedTools = {}; notify("Cleared duped guns")
    end)

    local g4 = makeSection(CombatTab.Right, "Team Lists")
    local enemyDD, friendDD, targetDD
    enemyDD = makeDropdown(g4, "Enemies (Red ESP + Aim Priority)", getPlayerList(), {}, function(opt)
        EnemyNames = {}
        if type(opt) == "table" then for _, n in ipairs(opt) do EnemyNames[n] = true; FriendNames[n] = nil end end
        rebuildTeamSets()
    end, "ESP_Enemies")
    friendDD = makeDropdown(g4, "Friends (Green ESP)", getPlayerList(), {}, function(opt)
        FriendNames = {}
        if type(opt) == "table" then for _, n in ipairs(opt) do FriendNames[n] = true; EnemyNames[n] = nil end end
        rebuildTeamSets()
    end, "ESP_Friends")
    targetDD = makeDropdown(g4, "ESP Selected Targets", getPlayerList(), {}, function(opt)
        ESPSelectedNames = {}
        if type(opt) == "table" then for _, n in ipairs(opt) do ESPSelectedNames[n] = true end end
        rebuildTeamSets()
    end, "ESP_Targets")

    trackConn(Players.PlayerAdded:Connect(function()
        local list = getPlayerList()
        enemyDD.Refresh(list); friendDD.Refresh(list); targetDD.Refresh(list)
    end))
    trackConn(Players.PlayerRemoving:Connect(function()
        local list = getPlayerList()
        enemyDD.Refresh(list); friendDD.Refresh(list); targetDD.Refresh(list)
    end))
end

-- RAGE
do
    local g = makeSection(RageTab.Left, "Kill Aura")
    makeToggle(g, "Enable Kill Aura [K]", killAuraEnabled, function(v) killAuraEnabled = v; notify(v and "Kill Aura ON" or "Kill Aura OFF") end, "KillAura_Enabled")
    makeSlider(g, "Kill Aura Range", 10, 500, killAuraRange, function(v) killAuraRange = v end, "KillAura_Range")
    makeToggle(g, "Ignore Walls", killAuraIgnoreWalls, function(v) killAuraIgnoreWalls = v end, "KillAura_IgnoreWalls")
    makeDropdown(g, "Target Priority", {"Distance", "Lowest HP"}, "Distance", function(v) end, "KillAura_Priority")

    local g2 = makeSection(RageTab.Left, "Fun Exploits")
    makeSlider(g2, "Muscle Value", 1, 100000, 100, function(v) end, "Muscle_Value")
    makeButton(g2, "Apply Muscle", function() applyMuscle(ConfigData.Muscle_Value or 100) end)
    makeInput(g2, "Wanted Value", "9e9", "9e9", function(v) end, "Wanted_Value")
    makeButton(g2, "Apply Wanted", function() applyWanted(ConfigData.Wanted_Value or "9e9") end)
    makeButton(g2, "Inf Armor / Refill", function()
        local char = LocalPlayer.Character
        if char then
            local be = char:FindFirstChild("BodyEffects")
            if be then
                for _, name in ipairs({"Armor", "ArmorSave"}) do
                    local v = be:FindFirstChild(name)
                    if v and v:IsA("ValueBase") then pcall(function() v.Value = 100 end) end
                end
            end
        end
        notify("Armor refilled")
    end)

    local g3 = makeSection(RageTab.Right, "Rage Settings")
    makeToggle(g3, "Instant Fire (No Delay)", false, function(v) rapidFireIntervalMs = v and 1 or 5 end, "Rage_InstantFire")
    makeToggle(g3, "Auto Face Target", true, function(v) end, "Rage_AutoFace")
end

-- VISUALS
do
    local g = makeSection(VisualsTab.Left, "ESP")
    makeToggle(g, "Enable ESP", ESPEnabled, function(v)
        ESPEnabled = v
        if not v then
            for plr, data in pairs(ESPData) do
                if data.drawings then destroyDrawings(data.drawings) end
            end
            ESPData = {}
        end
    end, "ESP_Enabled")
    makeToggle(g, "Show Box", showBoxEnabled, function(v) showBoxEnabled = v end, "ESP_ShowBox")
    makeToggle(g, "Show Health Bar", showHealthEnabled, function(v) showHealthEnabled = v end, "ESP_ShowHealth")
    makeToggle(g, "Show Armor Bar", showArmorEnabled, function(v) showArmorEnabled = v end, "ESP_ShowArmor")
    makeToggle(g, "Show Name & Distance", showNameEnabled, function(v) showNameEnabled = v; showDistanceEnabled = v end, "ESP_ShowName")
    makeToggle(g, "Show Skeleton", showSkeletonEnabled, function(v) showSkeletonEnabled = v end, "ESP_ShowSkeleton")
    makeToggle(g, "Show Tracers", showTracersEnabled, function(v) showTracersEnabled = v end, "ESP_ShowTracers")
    makeToggle(g, "Show Look-At Line", showLookAtEnabled, function(v) showLookAtEnabled = v end, "ESP_ShowLookAt")
    makeSlider(g, "Update Rate (fps)", 15, 60, espUpdateRate, function(v) espUpdateRate = v end, "ESP_UpdateRate")

    local g2 = makeSection(VisualsTab.Right, "Visual & UI")
    makeToggle(g2, "Color Crosshair Green (AimLock)", crosshairGreenEnabled, function(v) crosshairGreenEnabled = v end, "Crosshair_Green")
    makeToggle(g2, "Hide ShopHover", hideShopHoverEnabled, function(v)
        hideShopHoverEnabled = v
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        local sh = pg and pg:FindFirstChild("ShopHover", true)
        if sh and sh:IsA("GuiObject") then sh.Visible = not v end
    end, "Hide_ShopHover")

    local g3 = makeSection(VisualsTab.Right, "Performance")
    local fpsEnabled, fpsCap = false, 9999
    makeToggle(g3, "FPS Boost", false, function(v) fpsEnabled = v; pcall(function() setfpscap(v and fpsCap or 60) end) end, "FPS_Boost")
    makeSlider(g3, "FPS Cap", 60, 9999, 9999, function(v) fpsCap = v; if fpsEnabled then pcall(function() setfpscap(v) end) end end, "FPS_Cap")
    makeToggle(g3, "Disable Heavy Lighting", false, function(v)
        local names = {"BloomEffect","BlurEffect","SunRaysEffect","DepthOfFieldEffect"}
        for _, n in ipairs(names) do
            local eff = Lighting:FindFirstChildOfClass(n)
            if eff then pcall(function() eff.Enabled = not v end) end
        end
    end, "Disable_Lighting")
end

-- MOVEMENT
do
    local g = makeSection(MovementTab.Left, "Speed & Jump")
    makeToggle(g, "Enable Custom Speed", speedEnabled, function(v) speedEnabled = v end, "Speed_Enabled")
    makeSlider(g, "Walk Speed", 16, 300, customSpeed, function(v) customSpeed = v end, "Speed_Value")
    makeToggle(g, "Enable Custom Jump", jumpEnabled, function(v) jumpEnabled = v end, "Jump_Enabled")
    makeSlider(g, "Jump Power", 50, 500, customJump, function(v) customJump = v end, "Jump_Value")
    makeToggle(g, "Infinite Jump", infJumpEnabled, function(v) infJumpEnabled = v end, "InfJump_Enabled")
    makeToggle(g, "Remove Jump Cooldown", removeJumpCooldown, function(v) removeJumpCooldown = v end, "Remove_JumpCooldown")
    makeToggle(g, "Remove Slowdowns", removeSlowdowns, function(v) removeSlowdowns = v end, "Remove_Slowdowns")

    local g2 = makeSection(MovementTab.Left, "Void & Spin")
    makeToggle(g2, "Void Hide (Safe) [V]", voidHideEnabled, function(v) setVoidHide(v) end, "VoidHide_Enabled")
    makeToggle(g2, "Spin", spinEnabled, function(v) spinEnabled = v end, "Spin_Enabled")
    makeSlider(g2, "Spin Speed", 10, 1000, spinSpeed, function(v) spinSpeed = v end, "Spin_Speed")

    local g3 = makeSection(MovementTab.Right, "Fly & Noclip")
    makeToggle(g3, "Enable Fly (WASD + Space/Shift)", flyEnabled, function(v) toggleFly(v) end, "Fly_Enabled")
    makeSlider(g3, "Fly Speed", 10, 250, flySpeed, function(v) flySpeed = v end, "Fly_Speed")
    makeToggle(g3, "Noclip", noclipEnabled, function(v) noclipEnabled = v end, "Noclip_Enabled")
    makeToggle(g3, "Click Teleport", false, function(v) ConfigData.ClickTP = v end, "ClickTP_Enabled")
end

trackConn(UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 and ConfigData.ClickTP then
        local mouse = LocalPlayer:GetMouse()
        local _, hrp = getCharacter(LocalPlayer)
        if mouse.Hit and hrp then hrp.CFrame = CFrame.new(mouse.Hit.Position + Vector3.new(0, 3, 0)) end
    end
end))

-- MISC
do
    local g = makeSection(MiscTab.Left, "Character Morph")
    local morphTargetName = nil
    local playerList = getPlayerList()
    local morphDD = makeDropdown(g, "Select Player", playerList, playerList[1] or "", function(v)
        morphTargetName = type(v) == "table" and v[1] or v
    end, "Morph_Selected")
    makeInput(g, "Or Type Username", "Player name", "", function(v) morphTargetName = v end, "Morph_Username")
    makeButton(g, "Refresh Player List", function()
        local list = getPlayerList()
        if morphDD then morphDD.Refresh(list) end
        notify("Player list refreshed")
    end)
    makeButton(g, "Morph Into Selected / Typed Player", function()
        local name = morphTargetName
        if not name or name == "" then notify("Select a player or type a username"); return end
        local target = Players:FindFirstChild(name)
        if target and target ~= LocalPlayer then morphToPlayer(target)
        else notify("Player not found: " .. tostring(name)) end
    end)
    makeButton(g, "Morph Into Random Player", function()
        local candidates = {}
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and not isPlayerKO(plr) then table.insert(candidates, plr) end
        end
        if #candidates == 0 then notify("No other players available"); return end
        local target = candidates[math.random(#candidates)]
        morphToPlayer(target)
    end)

    local g2 = makeSection(MiscTab.Left, "Shop Teleports")
    local shopDD = makeDropdown(g2, "Shop Items", {"(Click Refresh)"}, "(Click Refresh)", function(v) end, "Shop_Selected")
    makeButton(g2, "Refresh Shop Items", function()
        scanShopItems()
        local names = {}
        for name in pairs(shopItems) do table.insert(names, name) end
        table.sort(names)
        if #names == 0 then names = {"(No items found)"} end
        shopDD.Refresh(names); notify("Found " .. #names .. " shop items")
    end)
    makeButton(g2, "Teleport to Selected", function()
        local sel = ConfigData.Shop_Selected
        if sel and shopItems[sel] then
            local _, hrp = getCharacter(LocalPlayer)
            if hrp then hrp.CFrame = CFrame.new(shopItems[sel] + Vector3.new(0, 3, 0)); notify("TP: " .. sel) end
        else notify("Select a shop item first") end
    end)
    makeButton(g2, "TP Surgeon Mask", function() tpToShopItem("Surgeon Mask") end)
    makeButton(g2, "TP Stim", function() tpToShopItem("Stim") end)
    makeButton(g2, "TP Armor", function() tpToShopItem("Armor") end)

    local g3 = makeSection(MiscTab.Left, "Auto Talk")
    makeToggle(g3, "Auto Talk", autoTalkEnabled, function(v) autoTalkEnabled = v end, "AutoTalk_Enabled")
    makeDropdown(g3, "Word Set", {"Toxic", "Custom"}, autoTalkWordSet, function(v) autoTalkWordSet = v end, "AutoTalk_Set")
    makeInput(g3, "Custom Message", "used when Word Set = Custom", autoTalkCustom, function(v) autoTalkCustom = v end, "AutoTalk_Custom")
    makeSlider(g3, "Delay (s)", 1, 60, autoTalkDelay, function(v) autoTalkDelay = v end, "AutoTalk_Delay")

    local g4 = makeSection(MiscTab.Right, "Server Manager")
    makeButton(g4, "Rejoin Server", function()
        notify("Rejoining server...")
        task.wait(0.5)
        pcall(function()
            TeleportService:Teleport(game.PlaceId, LocalPlayer)
        end)
    end)
    makeButton(g4, "Server Hop", function()
        notify("Searching server...")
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
        notify("No server found")
    end)
    makeButton(g4, "Server Info", function()
        local ping = math.floor(LocalPlayer:GetNetworkPing() * 1000)
        notify("Ping: " .. ping .. "ms | Job: " .. tostring(game.JobId):sub(1, 8))
    end)
    makeInput(g4, "Server ID", "", "", function(v) end, "Server_JobId")
    makeButton(g4, "Join Server ID", function()
        local id = ConfigData.Server_JobId
        if id and #id > 5 then pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, id, LocalPlayer) end)
        else notify("Enter a valid JobId") end
    end)
    makeButton(g4, "Copy Server ID", function()
        if setclipboard then pcall(setclipboard, game.JobId); notify("Copied JobId") end
    end)

    local g5 = makeSection(MiscTab.Right, "Protection & Chat")
    makeToggle(g5, "Chat Spy (Console)", chatSpyEnabled, function(v) chatSpyEnabled = v end, "ChatSpy_Enabled")
    makeToggle(g5, "Anti-Stomp (Toggle)", antiStompEnabled, function(v) antiStompEnabled = v; notify(v and "Anti-Stomp ON" or "Anti-Stomp OFF") end, "AntiStomp_Enabled")
    makeButton(g5, "Godmode (Da Hood Style)", function() applyGodmode() end)

    local g6 = makeSection(MiscTab.Right, "Bounty Hunter")
    makeToggle(g6, "Enable Bounty Scanner", bountyEnabled, function(v) bountyEnabled = v end, "Bounty_Scan")
    makeToggle(g6, "Aggressive Auto-Teleport", autoTeleportBounty, function(v) autoTeleportBounty = v end, "Bounty_AutoTP")
    makeButton(g6, "Teleport to Current Bounty Target", function()
        if currentBountyTarget then
            local myChar, myHRP = getCharacter(LocalPlayer)
            local targetChar, targetHRP = getCharacter(currentBountyTarget)
            if myChar and myHRP and targetChar and targetHRP then
                myHRP.CFrame = CFrame.lookAt(targetHRP.Position + Vector3.new(0, 3, 0), targetHRP.Position)
                notify("Teleported to " .. currentBountyTarget.Name)
            end
        else notify("No bounty target found") end
    end)
end

-- SETTINGS
do
    local g = makeSection(SettingsTab.Left, "Config")
    makeButton(g, "Save Config", function() saveConfig(); notify("Config saved") end)
    makeButton(g, "Load Config", function()
        if loadConfig() then notify("Config loaded. Some UI values may require reopening.")
        else notify("No config found") end
    end)
    makeButton(g, "Reset Config", function()
        ConfigData = {}; saveConfig(); notify("Config reset")
    end)

    local g2 = makeSection(SettingsTab.Right, "Info")
    makeButton(g2, "Unload / Destroy UI", function()
        if _G.ZHD_Custom_Cleanup then _G.ZHD_Custom_Cleanup() end
    end)
end

-- ============================================================
--  KEYBINDS
-- ============================================================
local menuVisible = true
trackConn(UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        menuVisible = not menuVisible
        MainFrame.Visible = menuVisible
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

switchTab("Combat")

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
    if ScreenGui then pcall(function() ScreenGui:Destroy() end) end
    _G.ZHD_Custom_Cleanup = nil
end

notify("ZHD Custom loaded | RightShift = Menu | Q Aim | K Aura | R Rapid")
print("[ZHD] Custom Suite fully loaded")
