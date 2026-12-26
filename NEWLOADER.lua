-- ============================================================
--  ZHD | Custom Suite (Lockers Hood / GetAccuracy Style)
-- ============================================================

print("[ZHD] Custom Suite loading...")

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local StarterGui        = game:GetService("StarterGui")
local TextChatService   = game:GetService("TextChatService")
local Workspace         = game:GetService("Workspace")
local Lighting          = game:GetService("Lighting")
local TeleportService   = game:GetService("TeleportService")
local HttpService       = game:GetService("HttpService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local LocalPlayer       = Players.LocalPlayer

-- Cleanup previous instance
if _G.ZHD_Custom_Cleanup then
    pcall(_G.ZHD_Custom_Cleanup)
end

-- ============================================================
--  STATE & UTILITY
-- ============================================================
local running = true
local connections = {}
local threads = {}
local ConfigData = {}

local function trackConn(c)
    table.insert(connections, c)
    return c
end

local function trackThread(t)
    table.insert(threads, t)
    return t
end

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
--  CONFIG SAVE / LOAD (Custom Folder)
-- ============================================================
local CONFIG_FOLDER = "ZHD_CustomSuite"
local CONFIG_FILE   = CONFIG_FOLDER .. "/config.json"

local function ensureFolder()
    if makefolder then pcall(makefolder, CONFIG_FOLDER) end
end

local function saveConfig()
    ensureFolder()
    local ok, encoded = pcall(function() return HttpService:JSONEncode(ConfigData) end)
    if ok and writefile then
        pcall(writefile, CONFIG_FILE, encoded)
    end
end

local function loadConfig()
    if isfile and isfile(CONFIG_FILE) and readfile then
        local ok, raw = pcall(readfile, CONFIG_FILE)
        if ok and raw and raw ~= "" then
            local ok2, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
            if ok2 and type(decoded) == "table" then
                for k, v in pairs(decoded) do
                    ConfigData[k] = v
                end
                return true
            end
        end
    end
    return false
end

loadConfig()

-- ============================================================
--  NOTIFICATIONS & HOTKEYS OVERLAY
-- ============================================================
local function getUIContainer()
    local ok, hui = pcall(function() return gethui and gethui() or nil end)
    if ok and hui then return hui end
    local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok2 and cg then return cg end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local ParentGui = getUIContainer()

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "ZHD_CustomUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = ParentGui

-- Notification toast
local NotifyFrame = Instance.new("Frame")
NotifyFrame.Size = UDim2.new(0, 260, 0, 38)
NotifyFrame.Position = UDim2.new(1, -280, 1, -60)
NotifyFrame.BackgroundColor3 = Color3.fromRGB(26, 28, 33)
NotifyFrame.BorderSizePixel = 0
NotifyFrame.Visible = false
NotifyFrame.Parent = ScreenGui
local NotifyStroke = Instance.new("UIStroke", NotifyFrame)
NotifyStroke.Color = Color3.fromRGB(59, 130, 246)
NotifyStroke.Thickness = 1
local NotifyLabel = Instance.new("TextLabel", NotifyFrame)
NotifyLabel.Size = UDim2.new(1, -16, 1, 0)
NotifyLabel.Position = UDim2.new(0, 8, 0, 0)
NotifyLabel.BackgroundTransparency = 1
NotifyLabel.TextColor3 = Color3.fromRGB(235, 238, 245)
NotifyLabel.Font = Enum.Font.GothamMedium
NotifyLabel.TextSize = 13
NotifyLabel.TextXAlignment = Enum.TextXAlignment.Left

local notifyToken = 0
local function notify(msg)
    notifyToken = notifyToken + 1
    local token = notifyToken
    NotifyLabel.Text = tostring(msg)
    NotifyFrame.Visible = true
    task.delay(3, function()
        if notifyToken == token then
            NotifyFrame.Visible = false
        end
    end)
end

-- Hotkeys side panel
local HotkeysFrame = Instance.new("Frame")
HotkeysFrame.Size = UDim2.new(0, 150, 0, 180)
HotkeysFrame.Position = UDim2.new(0, 16, 0, 120)
HotkeysFrame.BackgroundColor3 = Color3.fromRGB(22, 23, 27)
HotkeysFrame.BackgroundTransparency = 0.08
HotkeysFrame.BorderSizePixel = 0
HotkeysFrame.Parent = ScreenGui
local HKStroke = Instance.new("UIStroke", HotkeysFrame)
HKStroke.Color = Color3.fromRGB(45, 48, 56)
HKStroke.Thickness = 1
local HKTitle = Instance.new("TextLabel", HotkeysFrame)
HKTitle.Size = UDim2.new(1, 0, 0, 26)
HKTitle.BackgroundColor3 = Color3.fromRGB(29, 31, 37)
HKTitle.BorderSizePixel = 0
HKTitle.Text = "  Hotkeys"
HKTitle.TextColor3 = Color3.fromRGB(230, 235, 245)
HKTitle.Font = Enum.Font.GothamBold
HKTitle.TextSize = 13
HKTitle.TextXAlignment = Enum.TextXAlignment.Left
local HKList = Instance.new("Frame", HotkeysFrame)
HKList.Size = UDim2.new(1, -8, 1, -34)
HKList.Position = UDim2.new(0, 4, 0, 30)
HKList.BackgroundTransparency = 1
local HKLayout = Instance.new("UIListLayout", HKList)
HKLayout.Padding = UDim.new(0, 4)

local function setHotkeyText(text)
    HKList:ClearAllChildren()
    HKLayout = Instance.new("UIListLayout", HKList)
    HKLayout.Padding = UDim.new(0, 4)
    for line in string.gmatch(text, "[^\n]+") do
        local lbl = Instance.new("TextLabel", HKList)
        lbl.Size = UDim2.new(1, 0, 0, 18)
        lbl.BackgroundTransparency = 1
        lbl.Text = " " .. line
        lbl.TextColor3 = Color3.fromRGB(195, 202, 215)
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 12
        lbl.TextXAlignment = Enum.TextXAlignment.Left
    end
end
setHotkeyText("Q - Aim Lock\nF - Release Target\nK - Kill Aura\nR - Rapid Fire\nV - Void Hide\nRightShift - Menu")

-- ============================================================
--  TEAM LISTS / TARGETS
-- ============================================================
local EnemiesSet, FriendsSet, ActiveTargets = {}, {}, {}
local EnemyNames, FriendNames, ESPSelectedNames = {}, {}, {}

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
        if plr ~= LocalPlayer then
            table.insert(list, plr.Name)
            seen[plr.Name] = true
        end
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
--  SHARED RAYCAST & DRAWING CACHE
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
    if c[prop] ~= val then
        c[prop] = val
        drawing[prop] = val
    end
end

-- ============================================================
--  CUSTOM UI FRAMEWORK
-- ============================================================
local Theme = {
    Bg       = Color3.fromRGB(22, 23, 27),
    Panel    = Color3.fromRGB(27, 29, 35),
    Header   = Color3.fromRGB(29, 31, 37),
    Control  = Color3.fromRGB(38, 41, 49),
    ControlH = Color3.fromRGB(50, 54, 65),
    Border   = Color3.fromRGB(48, 52, 62),
    Accent   = Color3.fromRGB(59, 130, 246),
    Text     = Color3.fromRGB(232, 236, 244),
    SubText  = Color3.fromRGB(150, 158, 172),
    On       = Color3.fromRGB(46, 204, 113),
    Off      = Color3.fromRGB(120, 128, 142),
}

local MainFrame = Instance.new("Frame")
MainFrame.Name = "Main"
MainFrame.Size = UDim2.new(0, 680, 0, 520)
MainFrame.Position = UDim2.new(0.5, -340, 0.5, -260)
MainFrame.BackgroundColor3 = Theme.Bg
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Parent = ScreenGui
local MainStroke = Instance.new("UIStroke", MainFrame)
MainStroke.Color = Theme.Border
MainStroke.Thickness = 1
local MainCorner = Instance.new("UICorner", MainFrame)
MainCorner.CornerRadius = UDim.new(0, 4)

-- Dragging
do
    local dragging, dragInput, dragStart, startPos
    MainFrame.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            dragStart = input.Position
            startPos = MainFrame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    MainFrame.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement then dragInput = input end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and input == dragInput then
            local delta = input.Position - dragStart
            MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
end

-- Title bar
local TitleBar = Instance.new("Frame", MainFrame)
TitleBar.Size = UDim2.new(1, 0, 0, 32)
TitleBar.BackgroundColor3 = Theme.Header
TitleBar.BorderSizePixel = 0
local TitleLabel = Instance.new("TextLabel", TitleBar)
TitleLabel.Size = UDim2.new(1, -16, 1, 0)
TitleLabel.Position = UDim2.new(0, 8, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "ZHD | Lockers Hood / Custom"
TitleLabel.TextColor3 = Theme.Text
TitleLabel.Font = Enum.Font.GothamMedium
TitleLabel.TextSize = 13

-- Tabs bar
local TabsBar = Instance.new("Frame", MainFrame)
TabsBar.Size = UDim2.new(1, 0, 0, 28)
TabsBar.Position = UDim2.new(0, 0, 0, 32)
TabsBar.BackgroundColor3 = Theme.Header
TabsBar.BorderSizePixel = 0
local TabLayout = Instance.new("UIListLayout", TabsBar)
TabLayout.FillDirection = Enum.FillDirection.Horizontal
TabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
TabLayout.Padding = UDim.new(0, 4)

-- Content area
local ContentArea = Instance.new("Frame", MainFrame)
ContentArea.Size = UDim2.new(1, 0, 1, -60)
ContentArea.Position = UDim2.new(0, 0, 0, 60)
ContentArea.BackgroundTransparency = 1

local TabPages = {}
local TabButtons = {}
local ActiveTab = nil

local function switchTab(name)
    for n, page in pairs(TabPages) do
        page.Visible = (n == name)
    end
    for n, btn in pairs(TabButtons) do
        btn.BackgroundColor3 = (n == name) and Theme.Accent or Theme.Control
    end
    ActiveTab = name
end

local function createTab(name)
    local btn = Instance.new("TextButton", TabsBar)
    btn.Size = UDim2.new(0, 82, 0, 22)
    btn.BackgroundColor3 = Theme.Control
    btn.BorderSizePixel = 0
    btn.Text = name
    btn.TextColor3 = Theme.Text
    btn.Font = Enum.Font.GothamMedium
    btn.TextSize = 12
    local corner = Instance.new("UICorner", btn)
    corner.CornerRadius = UDim.new(0, 3)
    btn.MouseButton1Click:Connect(function() switchTab(name) end)
    TabButtons[name] = btn

    local page = Instance.new("Frame", ContentArea)
    page.Size = UDim2.new(1, -12, 1, -12)
    page.Position = UDim2.new(0, 6, 0, 6)
    page.BackgroundTransparency = 1

    local leftCol = Instance.new("Frame", page)
    leftCol.Size = UDim2.new(0.5, -4, 1, 0)
    leftCol.Position = UDim2.new(0, 0, 0, 0)
    leftCol.BackgroundTransparency = 1
    local leftLayout = Instance.new("UIListLayout", leftCol)
    leftLayout.Padding = UDim.new(0, 6)

    local rightCol = Instance.new("Frame", page)
    rightCol.Size = UDim2.new(0.5, -4, 1, 0)
    rightCol.Position = UDim2.new(0.5, 4, 0, 0)
    rightCol.BackgroundTransparency = 1
    local rightLayout = Instance.new("UIListLayout", rightCol)
    rightLayout.Padding = UDim.new(0, 6)

    TabPages[name] = page
    return {
        Page = page,
        Left = leftCol,
        Right = rightCol,
    }
end

local function createGroup(col, title)
    local group = Instance.new("Frame", col)
    group.Size = UDim2.new(1, 0, 0, 30)
    group.AutomaticSize = Enum.AutomaticSize.Y
    group.BackgroundColor3 = Theme.Panel
    group.BorderSizePixel = 0
    local stroke = Instance.new("UIStroke", group)
    stroke.Color = Theme.Border
    stroke.Thickness = 1
    local corner = Instance.new("UICorner", group)
    corner.CornerRadius = UDim.new(0, 3)

    local header = Instance.new("TextLabel", group)
    header.Size = UDim2.new(1, -12, 0, 24)
    header.Position = UDim2.new(0, 8, 0, 2)
    header.BackgroundTransparency = 1
    header.Text = title
    header.TextColor3 = Theme.Text
    header.Font = Enum.Font.GothamBold
    header.TextSize = 12
    header.TextXAlignment = Enum.TextXAlignment.Left

    local body = Instance.new("Frame", group)
    body.Size = UDim2.new(1, -12, 0, 0)
    body.Position = UDim2.new(0, 6, 0, 26)
    body.AutomaticSize = Enum.AutomaticSize.Y
    body.BackgroundTransparency = 1
    local layout = Instance.new("UIListLayout", body)
    layout.Padding = UDim.new(0, 4)

    return body
end

local function setFlag(flag, val)
    if flag then
        ConfigData[flag] = val
    end
end

local function createButton(parent, text, callback, flag)
    local btn = Instance.new("TextButton", parent)
    btn.Size = UDim2.new(1, 0, 0, 24)
    btn.BackgroundColor3 = Theme.Control
    btn.BorderSizePixel = 0
    btn.Text = text
    btn.TextColor3 = Theme.Text
    btn.Font = Enum.Font.GothamMedium
    btn.TextSize = 12
    local corner = Instance.new("UICorner", btn)
    corner.CornerRadius = UDim.new(0, 3)
    btn.MouseEnter:Connect(function() btn.BackgroundColor3 = Theme.ControlH end)
    btn.MouseLeave:Connect(function() btn.BackgroundColor3 = Theme.Control end)
    btn.MouseButton1Click:Connect(function()
        if callback then
            local ok, err = pcall(callback)
            if not ok then warn("[ZHD UI] Button error:", err) end
        end
    end)
    return btn
end

local function createToggle(parent, text, default, callback, flag, extraSlider)
    local row = Instance.new("Frame", parent)
    row.Size = UDim2.new(1, 0, 0, 24)
    row.BackgroundTransparency = 1

    local box = Instance.new("TextButton", row)
    box.Size = UDim2.new(0, 16, 0, 16)
    box.Position = UDim2.new(0, 2, 0.5, -8)
    box.BackgroundColor3 = default and Theme.On or Theme.Control
    box.BorderSizePixel = 0
    box.Text = ""
    local corner = Instance.new("UICorner", box)
    corner.CornerRadius = UDim.new(0, 3)

    local label = Instance.new("TextLabel", row)
    label.Size = UDim2.new(1, -120, 1, 0)
    label.Position = UDim2.new(0, 24, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Theme.Text
    label.Font = Enum.Font.Gotham
    label.TextSize = 12
    label.TextXAlignment = Enum.TextXAlignment.Left

    local state = default
    local function apply(v)
        state = v
        box.BackgroundColor3 = v and Theme.On or Theme.Control
        setFlag(flag, v)
        if callback then pcall(callback, v) end
    end

    if extraSlider then
        -- Inline slider value box
        local valBox = Instance.new("TextBox", row)
        valBox.Size = UDim2.new(0, 46, 0, 20)
        valBox.Position = UDim2.new(1, -50, 0.5, -10)
        valBox.BackgroundColor3 = Theme.Control
        valBox.BorderSizePixel = 0
        valBox.Text = tostring(extraSlider.default or extraSlider.min or 0)
        valBox.TextColor3 = Theme.Text
        valBox.Font = Enum.Font.Gotham
        valBox.TextSize = 11
        local vc = Instance.new("UICorner", valBox)
        vc.CornerRadius = UDim.new(0, 2)

        local function setVal(v)
            v = math.clamp(tonumber(v) or extraSlider.min or 0, extraSlider.min or 0, extraSlider.max or 100)
            valBox.Text = tostring(v)
            setFlag(extraSlider.flag, v)
            if extraSlider.callback then pcall(extraSlider.callback, v) end
        end

        valBox.FocusLost:Connect(function()
            setVal(valBox.Text)
        end)

        box.MouseButton1Click:Connect(function()
            apply(not state)
        end)
        -- Clicking label also toggles
        label.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 then
                apply(not state)
            end
        end)
        return {Set = apply, SetVal = setVal}
    end

    box.MouseButton1Click:Connect(function() apply(not state) end)
    return {Set = apply}
end

local function createSlider(parent, text, min, max, default, callback, flag)
    local row = Instance.new("Frame", parent)
    row.Size = UDim2.new(1, 0, 0, 34)
    row.BackgroundTransparency = 1

    local label = Instance.new("TextLabel", row)
    label.Size = UDim2.new(1, -56, 0, 16)
    label.Position = UDim2.new(0, 2, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Theme.Text
    label.Font = Enum.Font.Gotham
    label.TextSize = 12
    label.TextXAlignment = Enum.TextXAlignment.Left

    local valBox = Instance.new("TextBox", row)
    valBox.Size = UDim2.new(0, 48, 0, 18)
    valBox.Position = UDim2.new(1, -50, 0, 0)
    valBox.BackgroundColor3 = Theme.Control
    valBox.BorderSizePixel = 0
    valBox.Text = tostring(default)
    valBox.TextColor3 = Theme.Text
    valBox.Font = Enum.Font.Gotham
    valBox.TextSize = 11
    local vc = Instance.new("UICorner", valBox)
    vc.CornerRadius = UDim.new(0, 2)

    local bar = Instance.new("Frame", row)
    bar.Size = UDim2.new(1, -4, 0, 8)
    bar.Position = UDim2.new(0, 2, 0, 20)
    bar.BackgroundColor3 = Theme.Control
    bar.BorderSizePixel = 0
    local bc = Instance.new("UICorner", bar)
    bc.CornerRadius = UDim.new(0, 2)

    local fill = Instance.new("Frame", bar)
    fill.Size = UDim2.new((default - min) / math.max(max - min, 1), 0, 1, 0)
    fill.BackgroundColor3 = Theme.Accent
    fill.BorderSizePixel = 0
    local fc = Instance.new("UICorner", fill)
    fc.CornerRadius = UDim.new(0, 2)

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

    bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            updateFromInput(input)
        end
    end)
    trackConn(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end))
    trackConn(UserInputService.InputChanged:Connect(function(input)
        if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
            updateFromInput(input)
        end
    end))

    return {Set = setVal}
end

local function createDropdown(parent, text, options, default, multi, callback, flag)
    local row = Instance.new("Frame", parent)
    row.Size = UDim2.new(1, 0, 0, 24)
    row.BackgroundTransparency = 1

    local btn = Instance.new("TextButton", row)
    btn.Size = UDim2.new(1, 0, 1, 0)
    btn.BackgroundColor3 = Theme.Control
    btn.BorderSizePixel = 0
    btn.Text = text .. ": " .. (multi and "..." or tostring(default or (options[1] or "")))
    btn.TextColor3 = Theme.Text
    btn.Font = Enum.Font.Gotham
    btn.TextSize = 11
    btn.TextXAlignment = Enum.TextXAlignment.Left
    local bc = Instance.new("UICorner", btn)
    bc.CornerRadius = UDim.new(0, 3)
    local pad = Instance.new("UIPadding", btn)
    pad.PaddingLeft = UDim.new(0, 6)

    local current = default
    if multi then
        current = {}
        if type(default) == "table" then
            for i, v in ipairs(default) do current[i] = v end
        end
    end
    setFlag(flag, current)

    local open = false
    local listFrame = Instance.new("Frame", row)
    listFrame.Size = UDim2.new(1, 0, 0, 0)
    listFrame.Position = UDim2.new(0, 0, 1, 2)
    listFrame.AutomaticSize = Enum.AutomaticSize.Y
    listFrame.BackgroundColor3 = Theme.Panel
    listFrame.BorderSizePixel = 0
    listFrame.Visible = false
    listFrame.ZIndex = 10
    local lc = Instance.new("UICorner", listFrame)
    lc.CornerRadius = UDim.new(0, 3)
    local lStroke = Instance.new("UIStroke", listFrame)
    lStroke.Color = Theme.Border
    local lLayout = Instance.new("UIListLayout", listFrame)
    lLayout.Padding = UDim.new(0, 2)

    local function refreshOptions(opts)
        for _, child in ipairs(listFrame:GetChildren()) do
            if child:IsA("TextButton") then child:Destroy() end
        end
        for _, opt in ipairs(opts) do
            local item = Instance.new("TextButton", listFrame)
            item.Size = UDim2.new(1, 0, 0, 22)
            item.BackgroundColor3 = Theme.Control
            item.BorderSizePixel = 0
            item.Text = "  " .. tostring(opt)
            item.TextColor3 = Theme.Text
            item.Font = Enum.Font.Gotham
            item.TextSize = 11
            item.TextXAlignment = Enum.TextXAlignment.Left
            item.MouseButton1Click:Connect(function()
                if multi then
                    local found
                    for i, v in ipairs(current) do
                        if v == opt then found = i; break end
                    end
                    if found then table.remove(current, found) else table.insert(current, opt) end
                    btn.Text = text .. ": " .. (#current > 0 and table.concat(current, ", ") or "...")
                    setFlag(flag, current)
                    if callback then pcall(callback, current) end
                else
                    current = opt
                    btn.Text = text .. ": " .. tostring(opt)
                    setFlag(flag, opt)
                    listFrame.Visible = false
                    open = false
                    if callback then pcall(callback, opt) end
                end
            end)
        end
    end
    refreshOptions(options)

    btn.MouseButton1Click:Connect(function()
        open = not open
        listFrame.Visible = open
        if open and #listFrame:GetChildren() > 60 then
            -- limit rendering
        end
    end)

    return {
        Refresh = refreshOptions,
        Set = function(v)
            current = v
            btn.Text = text .. ": " .. (multi and "..." or tostring(v))
            setFlag(flag, v)
        end
    }
end

local function createInput(parent, placeholder, default, callback, flag)
    local box = Instance.new("TextBox", parent)
    box.Size = UDim2.new(1, 0, 0, 24)
    box.BackgroundColor3 = Theme.Control
    box.BorderSizePixel = 0
    box.Text = tostring(default or "")
    box.PlaceholderText = placeholder
    box.TextColor3 = Theme.Text
    box.PlaceholderColor3 = Theme.SubText
    box.Font = Enum.Font.Gotham
    box.TextSize = 11
    box.TextXAlignment = Enum.TextXAlignment.Left
    local c = Instance.new("UICorner", box)
    c.CornerRadius = UDim.new(0, 3)
    local p = Instance.new("UIPadding", box)
    p.PaddingLeft = UDim.new(0, 6)

    box.FocusLost:Connect(function()
        setFlag(flag, box.Text)
        if callback then pcall(callback, box.Text) end
    end)
    return box
end

-- Create Tabs
local CombatTab   = createTab("Combat")
local RageTab     = createTab("Rage")
local VisualsTab  = createTab("Visuals")
local MovementTab = createTab("Movement")
local MiscTab     = createTab("Misc")
local SettingsTab = createTab("Settings")

-- ============================================================
--  COMBAT VARIABLES & LOGIC
-- ============================================================
local camlockEnabled = false
local lockMode = "Cam Lock"
local lockPartName = "Head"
local currentAimPart = "Head"
local fovEnabled = false
local fovSize = 20
local FovCircle = nil
local ignoreWalls = false
local lockedTarget = nil
local assistLockedTarget = nil
local assistRequireAim = true
local aimAssistStrength = (50 / 100) ^ 1.2 * 18
local humanizeEnabled = false
local humanizeInterval = 500
local humanizeLastPick = 0
local HUMANIZE_PARTS = {
    { name = "Head", weight = 35 },
    { name = "UpperTorso", weight = 25 },
    { name = "LowerTorso", weight = 15 },
    { name = "Torso", weight = 10 },
    { name = "LeftArm", weight = 5 },
    { name = "RightArm", weight = 5 },
    { name = "LeftLeg", weight = 2.5 },
    { name = "RightLeg", weight = 2.5 },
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
    lockedTarget = nil
    assistLockedTarget = nil
    currentAimPart = lockPartName
end

-- Rapid Fire & Dupe Guns
local rapidFireEnabled = false
local rapidFireIntervalMs = 5
local dupeGunsEnabled = false
local targetGunName = "[Revolver]"
local dupedTools = {}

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

local function fireWeaponFast()
    local char = LocalPlayer.Character
    if char then
        local fired = false
        for _, c in ipairs(char:GetChildren()) do
            if c:IsA("Tool") then
                pcall(function() c:Activate() end)
                fired = true
            end
        end
    end
    pcall(function()
        if mouse1click then
            mouse1click()
        elseif mouse1press and mouse1release then
            mouse1press()
            mouse1release()
        else
            local m = LocalPlayer:GetMouse()
            VirtualInputManager:SendMouseButtonEvent(m.X, m.Y, 0, true, game, 0)
            VirtualInputManager:SendMouseButtonEvent(m.X, m.Y, 0, false, game, 0)
        end
    end)
end

local function fireMouseClick()
    pcall(function()
        if mouse1click then
            mouse1click()
        elseif mouse1press and mouse1release then
            mouse1press()
            task.wait(0.005)
            mouse1release()
        else
            local m = LocalPlayer:GetMouse()
            VirtualInputManager:SendMouseButtonEvent(m.X, m.Y, 0, true, game, 0)
            task.wait(0.005)
            VirtualInputManager:SendMouseButtonEvent(m.X, m.Y, 0, false, game, 0)
        end
    end)
end

-- Dupe Loop
trackThread(task.spawn(function()
    while running do
        if dupeGunsEnabled then
            local char = LocalPlayer.Character
            local template = findGunTemplate()
            if char and template and #dupedTools < 60 then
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

-- Rapid Fire Loop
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

-- Combat UI
do
    local g1 = createGroup(CombatTab.Left, "Aim Lock / Assist")
    createDropdown(g1, "Lock Mode", {"Cam Lock", "Aim Assist"}, "Cam Lock", false, function(v) lockMode = v; forceReleaseTarget() end, "Lock_Mode")
    createToggle(g1, "Enable Aim Lock [Q]", false, function(v)
        camlockEnabled = v
        if not v then forceReleaseTarget() end
    end, "Camlock_Enabled")
    createSlider(g1, "Aim Assist Strength %", 1, 100, 50, function(v) aimAssistStrength = (v / 100) ^ 1.2 * 18 end, "Aim_Assist_Strength")
    createToggle(g1, "Require RMB for Aim Assist", true, function(v) assistRequireAim = v end, "Assist_RequireAim")
    createDropdown(g1, "Primary Lock Part", {"Head","HumanoidRootPart","UpperTorso","LowerTorso","Torso","LeftArm","RightArm","LeftLeg","RightLeg"}, "Head", false, function(v)
        lockPartName = v
        if not humanizeEnabled then currentAimPart = lockPartName end
    end, "Camlock_Part")
    createToggle(g1, "Ignore Walls", false, function(v) ignoreWalls = v end, "Ignore_Walls")
    createToggle(g1, "Humanize Aim", false, function(v)
        humanizeEnabled = v
        if v then currentAimPart = pickWeightedPart(); humanizeLastPick = tick() * 1000
        else currentAimPart = lockPartName end
    end, "Humanize_Enabled")
    createSlider(g1, "Humanize Re-pick (ms)", 100, 3000, 500, function(v) humanizeInterval = v end, "Humanize_Interval")
    createButton(g1, "Force Release Target [F]", function()
        forceReleaseTarget()
        notify("Aim lock target released")
    end)

    local g2 = createGroup(CombatTab.Left, "FOV & Rapid Fire")
    createToggle(g2, "Show FOV Circle", false, function(v) fovEnabled = v; if not v and FovCircle then FovCircle.Visible = false end end, "FOV_Toggle")
    createSlider(g2, "FOV Size", 20, 500, 20, function(v) fovSize = v end, "FOV_Slider")
    createToggle(g2, "Rapid Fire [R]", false, function(v) rapidFireEnabled = v end, "RapidFire_Enabled")
    createSlider(g2, "Rapid Fire Interval (ms)", 1, 50, 5, function(v) rapidFireIntervalMs = v end, "RapidFire_Interval")

    local g3 = createGroup(CombatTab.Right, "Dupe Guns")
    createInput(g3, "Gun Name (default [Revolver])", "[Revolver]", function(v) if v ~= "" then targetGunName = v end end, "Dupe_GunName")
    createToggle(g3, "Dupe Guns (Start/Stop)", false, function(v)
        dupeGunsEnabled = v
        notify(v and "Started duping " .. targetGunName or "Stopped duping guns")
    end, "Dupe_Enabled")
    createButton(g3, "Clear Duped Guns", function()
        for _, t in ipairs(dupedTools) do
            if t and t.Parent then pcall(function() t:Destroy() end) end
        end
        dupedTools = {}
        notify("Cleared duped guns")
    end)

    local g4 = createGroup(CombatTab.Right, "Team Lists")
    local enemyDD, friendDD, targetDD
    enemyDD = createDropdown(g4, "Enemies (Red)", getPlayerList(), {}, true, function(opts)
        EnemyNames = {}
        for _, name in ipairs(opts) do EnemyNames[name] = true; FriendNames[name] = nil end
        rebuildTeamSets()
    end, "ESP_Enemies")
    friendDD = createDropdown(g4, "Friends (Green)", getPlayerList(), {}, true, function(opts)
        FriendNames = {}
        for _, name in ipairs(opts) do FriendNames[name] = true; EnemyNames[name] = nil end
        rebuildTeamSets()
    end, "ESP_Friends")
    targetDD = createDropdown(g4, "ESP Selected Targets", getPlayerList(), {}, true, function(opts)
        ESPSelectedNames = {}
        for _, name in ipairs(opts) do ESPSelectedNames[name] = true end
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

-- ============================================================
--  RAGE: KILL AURA & FUN EXPLOITS
-- ============================================================
local killAuraEnabled = false
local killAuraRange = 80
local killAuraIgnoreWalls = false
local lastKillAuraCheck = 0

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

trackConn(RunService.Heartbeat:Connect(function()
    if not killAuraEnabled then return end
    local now = tick()
    if now - lastKillAuraCheck < 0.02 then return end
    lastKillAuraCheck = now

    local target = findNearestTargetInRange(killAuraRange, not killAuraIgnoreWalls)
    if target then
        local Camera = Workspace.CurrentCamera
        if Camera then
            Camera.CFrame = CFrame.lookAt(Camera.CFrame.Position, target.part.Position)
        end
        fireWeaponFast()
    end
end))

-- Apply Muscle / Wanted helpers
local function applyMuscle(val)
    local char = LocalPlayer.Character
    if not char then return end
    local be = char:FindFirstChild("BodyEffects")
    if be then
        local muscle = be:FindFirstChild("Muscle")
        if muscle then pcall(function() muscle.Value = tonumber(val) or 100 end) end
    end
    notify("Muscle set to " .. tostring(val))
end

local function applyWanted(val)
    local char = LocalPlayer.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return end
    -- Da Hood wanted tag spoof / local value
    local hrp = char.HumanoidRootPart
    local tag = hrp:FindFirstChild("WantedTag") or Instance.new("BoolValue", hrp)
    tag.Name = "WantedTag"
    tag.Value = true
    local df = LocalPlayer:FindFirstChild("DataFolder")
    if df then
        local info = df:FindFirstChild("Information")
        if info then
            local w = info:FindFirstChild("Wanted") or Instance.new("NumberValue", info)
            w.Name = "Wanted"
            w.Value = tonumber(val) or 9e9
        end
    end
    notify("Wanted set to " .. tostring(val))
end

do
    local g1 = createGroup(RageTab.Left, "Kill Aura")
    createToggle(g1, "Enable Kill Aura [K]", false, function(v) killAuraEnabled = v end, "KillAura_Enabled")
    createSlider(g1, "Kill Aura Range (studs)", 10, 500, 80, function(v) killAuraRange = v end, "KillAura_Range")
    createToggle(g1, "Ignore Walls", false, function(v) killAuraIgnoreWalls = v end, "KillAura_IgnoreWalls")
    createDropdown(g1, "Target Priority", {"Distance", "Lowest HP"}, "Distance", false, function(v) end, "KillAura_Priority")

    local g2 = createGroup(RageTab.Left, "Fun Exploits")
    local muscleSlider = createSlider(g2, "Muscle Value", 1, 100000, 100, function(v) end, "Muscle_Value")
    createButton(g2, "Apply Muscle", function()
        applyMuscle(ConfigData.Muscle_Value or 100)
    end)
    local wantedInput = createInput(g2, "Wanted Value (e.g. 9e9)", "9e9", function(v) end, "Wanted_Value")
    createButton(g2, "Apply Wanted", function()
        applyWanted(wantedInput.Text)
    end)
    createButton(g2, "Inf Armor / Refill", function()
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

    local g3 = createGroup(RageTab.Right, "Rage Settings")
    createToggle(g3, "Instant Fire (No Delay)", false, function(v) rapidFireIntervalMs = v and 1 or 5 end, "Rage_InstantFire")
    createToggle(g3, "Auto Face Target", true, function(v) end, "Rage_AutoFace")
end

-- ============================================================
--  VISUALS (ESP + CROSSHAIR + FPS)
-- ============================================================
local ESPEnabled = false
local ESPData = {}
local PlayerCache = {}
local showBoxEnabled, showHealthEnabled, showArmorEnabled = true, true, true
local showNameEnabled, showDistanceEnabled, showSkeletonEnabled = true, true, true
local showTracersEnabled, showLookAtEnabled = true, true
local espUpdateRate = 30

local COLOR_ENEMY   = Color3.fromRGB(255, 45, 45)
local COLOR_FRIEND  = Color3.fromRGB(45, 255, 90)
local COLOR_NEUTRAL = Color3.fromRGB(190, 110, 255)
local COLOR_HP_HIGH = Color3.fromRGB(0, 255, 0)
local COLOR_HP_MED  = Color3.fromRGB(255, 255, 0)
local COLOR_HP_LOW  = Color3.fromRGB(255, 0, 0)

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
    if cached ~= nil then return cached or nil end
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
            {head, upper}, {upper, lower},
            {upper, lua}, {lua, lla}, {lla, lh},
            {upper, rua}, {rua, rla}, {rla, rh},
            {lower, lul}, {lul, lll}, {lll, lf},
            {lower, rul}, {rul, rll}, {rll, rf},
        }
    else
        local head, torso = char:FindFirstChild("Head"), char:FindFirstChild("Torso")
        local la, ra = char:FindFirstChild("Left Arm"), char:FindFirstChild("Right Arm")
        local ll, rl = char:FindFirstChild("Left Leg"), char:FindFirstChild("Right Leg")
        if not (head and torso and la and ra and ll and rl) then return nil end
        return {{head, torso}, {torso, la}, {torso, ra}, {torso, ll}, {torso, rl}}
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
    for _, obj in ipairs({d.boxOutline, d.box, d.hpBg, d.hpFill, d.apBg, d.apFill, d.name, d.tracer, d.lookLine}) do
        if obj then pcall(function() obj:Remove() end) end
    end
    for _, line in ipairs(d.skel) do pcall(function() line:Remove() end) end
end

local function hideAllDrawings(d)
    if not d then return end
    for _, obj in ipairs({d.boxOutline, d.box, d.hpBg, d.hpFill, d.apBg, d.apFill, d.name, d.tracer, d.lookLine}) do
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
    if data.lastHeadPos == headPos3 and data.lastCamCF == camCF and data.lastHp == hp and data.lastArmor == armorVal and data.lastVisible ~= nil then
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
    elseif d.tracer then sset(d.tracer, "Visible", false) end

    if showLookAtEnabled and d.lookLine then
        local sp3 = camera:WorldToViewportPoint(head.Position + head.CFrame.LookVector * 6)
        if sp3.Z > 0 then
            sset(d.lookLine, "From", headPos)
            sset(d.lookLine, "To", Vector2.new(sp3.X, sp3.Y))
            sset(d.lookLine, "Visible", true)
        else sset(d.lookLine, "Visible", false) end
    elseif d.lookLine then sset(d.lookLine, "Visible", false) end

    if showSkeletonEnabled and hasDrawingLine and boxHeight >= 40 and c.bones then
        for i, pair in ipairs(c.bones) do
            local line = d.skel[i]
            if not line then
                line = Drawing.new("Line"); line.Thickness = 1.5; line.Transparency = 0.9
                d.skel[i] = line
            end
            local p1, p2 = projectPart(pair[1], camera), projectPart(pair[2], camera)
            if p1 and p2 then
                sset(line, "From", p1); sset(line, "To", p2); sset(line, "Color", color); sset(line, "Visible", true)
            else sset(line, "Visible", false) end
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
end))

-- Visuals UI
do
    local g1 = createGroup(VisualsTab.Left, "ESP Options")
    createToggle(g1, "Enable ESP", false, function(v)
        ESPEnabled = v
        if not v then
            for plr, data in pairs(ESPData) do
                if data.drawings then destroyDrawings(data.drawings) end
            end
            ESPData = {}
        end
    end, "ESP_Enabled")
    createToggle(g1, "Show Box", true, function(v) showBoxEnabled = v end, "ESP_ShowBox")
    createToggle(g1, "Show Health Bar", true, function(v) showHealthEnabled = v end, "ESP_ShowHealth")
    createToggle(g1, "Show Armor Bar", true, function(v) showArmorEnabled = v end, "ESP_ShowArmor")
    createToggle(g1, "Show Name & Distance", true, function(v) showNameEnabled = v; showDistanceEnabled = v end, "ESP_ShowName")
    createToggle(g1, "Show Skeleton", true, function(v) showSkeletonEnabled = v end, "ESP_ShowSkeleton")
    createToggle(g1, "Show Tracers", true, function(v) showTracersEnabled = v end, "ESP_ShowTracers")
    createToggle(g1, "Show Look-At Line", true, function(v) showLookAtEnabled = v end, "ESP_ShowLookAt")
    createSlider(g1, "ESP Update Rate", 15, 60, 30, function(v) espUpdateRate = v end, "ESP_UpdateRate")

    local g2 = createGroup(VisualsTab.Right, "Visual & Performance")
    createToggle(g2, "Color Crosshair Green (AimLock)", false, function(v) end, "Crosshair_Green")
    createToggle(g2, "Hide ShopHover", false, function(v)
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        local sh = pg and pg:FindFirstChild("ShopHover", true)
        if sh and sh:IsA("GuiObject") then sh.Visible = not v end
    end, "Hide_ShopHover")
    local fpsCap = 9999
    local fpsEnabled = false
    createToggle(g2, "FPS Boost", false, function(v)
        fpsEnabled = v
        pcall(function() setfpscap(v and fpsCap or 60) end)
    end, "FPS_Boost")
    createSlider(g2, "FPS Cap", 60, 9999, 9999, function(v)
        fpsCap = v
        if fpsEnabled then pcall(function() setfpscap(v) end) end
    end, "FPS_Cap")
    createToggle(g2, "Disable Heavy Lighting", false, function(v)
        local names = {"BloomEffect","BlurEffect","SunRaysEffect","DepthOfFieldEffect"}
        for _, n in ipairs(names) do
            local eff = Lighting:FindFirstChildOfClass(n)
            if eff then pcall(function() eff.Enabled = not v end) end
        end
    end, "Disable_Lighting")
end

-- ============================================================
--  MOVEMENT
-- ============================================================
local speedEnabled, customSpeed = false, 16
local jumpEnabled, customJump = false, 50
local infJumpEnabled = false
local removeJumpCooldown = false
local removeSlowdowns = false
local noclipEnabled = false
local flyEnabled = false
local flySpeed = 50
local flyConn = nil
local voidHideEnabled = false
local savedVoidCFrame = nil
local spinEnabled = false
local spinSpeed = 180
local highFriction = PhysicalProperties.new(0.7, 5, 0.5, 1, 1)

local function toggleFly(state)
    flyEnabled = state
    local char, hrp = getCharacter(LocalPlayer)
    if not char or not hrp then return end
    if state then
        local bv = hrp:FindFirstChild("ZHD_Fly") or Instance.new("BodyVelocity", hrp)
        bv.Name = "ZHD_Fly"
        bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
        if flyConn then flyConn:Disconnect() end
        flyConn = trackConn(RunService.RenderStepped:Connect(function()
            local c, h = getCharacter(LocalPlayer)
            if not c or not h or not flyEnabled then return end
            local b = h:FindFirstChild("ZHD_Fly")
            if not b then return end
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
        local b = hrp:FindFirstChild("ZHD_Fly")
        if b then b:Destroy() end
    end
end

trackConn(RunService.Heartbeat:Connect(function()
    local char, hrp, hum = getCharacter(LocalPlayer)
    if not char or not hrp or not hum then return end

    if speedEnabled then
        hum.WalkSpeed = customSpeed
        if hrp.CustomPhysicalProperties ~= highFriction then
            hrp.CustomPhysicalProperties = highFriction
        end
    end
    if jumpEnabled then
        if not hum.UseJumpPower then hum.UseJumpPower = true end
        hum.JumpPower = customJump
    end
    if removeSlowdowns then
        local targetSpeed = speedEnabled and customSpeed or 16
        if hum.WalkSpeed < targetSpeed and hum.WalkSpeed > 0 then
            hum.WalkSpeed = targetSpeed
        end
    end
    if spinEnabled then
        local dt = 1 / 60
        hrp.CFrame = hrp.CFrame * CFrame.Angles(0, math.rad(spinSpeed * dt), 0)
    end
end))

-- Void Hide
local function setVoidHide(state)
    voidHideEnabled = state
    local char, hrp, hum = getCharacter(LocalPlayer)
    if not char or not hrp then return end
    if state then
        savedVoidCFrame = hrp.CFrame
        hrp.Anchored = true
        hrp.CanCollide = false
        hrp.CFrame = CFrame.new(0, 45000, 0) -- High void hide, safe from fall damage
        notify("Void Hide ON (safe position)")
    else
        if savedVoidCFrame then
            hrp.CFrame = savedVoidCFrame + Vector3.new(0, 3, 0)
        end
        hrp.Anchored = false
        hrp.CanCollide = true
        notify("Void Hide OFF")
    end
end

-- Noclip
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

-- Infinite Jump & Remove Jump Cooldown
trackConn(UserInputService.JumpRequest:Connect(function()
    if infJumpEnabled or removeJumpCooldown then
        local _, _, hum = getCharacter(LocalPlayer)
        if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
    end
end))

-- Movement UI
do
    local g1 = createGroup(MovementTab.Left, "Speed & Jump")
    createToggle(g1, "Enable Custom Speed (Anti-Slip)", false, function(v) speedEnabled = v end, "Speed_Enabled", {min=16, max=300, default=16, flag="Speed_Value", callback=function(v) customSpeed = v end})
    createToggle(g1, "Enable Custom Jump", false, function(v) jumpEnabled = v end, "Jump_Enabled", {min=50, max=500, default=50, flag="Jump_Value", callback=function(v) customJump = v end})
    createToggle(g1, "Infinite Jump", false, function(v) infJumpEnabled = v end, "InfJump_Enabled")
    createToggle(g1, "Remove Jump Cooldown", false, function(v) removeJumpCooldown = v end, "Remove_JumpCooldown")
    createToggle(g1, "Remove Slowdowns (Reload/Action)", false, function(v) removeSlowdowns = v end, "Remove_Slowdowns")

    local g2 = createGroup(MovementTab.Left, "Void & Spin")
    createToggle(g2, "Void Hide (Safe)", false, function(v) setVoidHide(v) end, "VoidHide_Enabled")
    createToggle(g2, "Spin", false, function(v) spinEnabled = v end, "Spin_Enabled", {min=10, max=1000, default=180, flag="Spin_Speed", callback=function(v) spinSpeed = v end})

    local g3 = createGroup(MovementTab.Right, "Fly & Noclip")
    createToggle(g3, "Enable Fly (WASD + Space/Shift)", false, function(v) toggleFly(v) end, "Fly_Enabled", {min=10, max=250, default=50, flag="Fly_Speed", callback=function(v) flySpeed = v end})
    createToggle(g3, "Noclip", false, function(v) noclipEnabled = v end, "Noclip_Enabled")
    createToggle(g3, "Click Teleport", false, function(v) ConfigData.ClickTP = v end, "ClickTP_Enabled")
end

trackConn(UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 and ConfigData.ClickTP then
        local mouse = LocalPlayer:GetMouse()
        local _, hrp = getCharacter(LocalPlayer)
        if mouse.Hit and hrp then hrp.CFrame = CFrame.new(mouse.Hit.Position + Vector3.new(0, 3, 0)) end
    end
end))

-- ============================================================
--  MISC: SHOP TELEPORTS, CHATSPY, SERVER, PROTECTION
-- ============================================================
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
                local pos
                if desc:IsA("Model") then pos = desc:GetPivot().Position else pos = desc.Position end
                shopItems[name] = pos
            end
        end
    end
end
scanShopItems()

local function tpToShopItem(keyword)
    local bestName, bestPos
    for name, pos in pairs(shopItems) do
        if string.find(string.lower(name), string.lower(keyword), 1, true) then
            bestName, bestPos = name, pos
            break
        end
    end
    if not bestPos then
        scanShopItems()
        for name, pos in pairs(shopItems) do
            if string.find(string.lower(name), string.lower(keyword), 1, true) then
                bestName, bestPos = name, pos
                break
            end
        end
    end
    if bestPos then
        local _, hrp = getCharacter(LocalPlayer)
        if hrp then
            hrp.CFrame = CFrame.new(bestPos + Vector3.new(0, 3, 0))
            notify("Teleported to " .. tostring(bestName))
        end
    else
        notify("Shop item not found: " .. tostring(keyword))
    end
end

-- Auto Talk
local autoTalkEnabled = false
local autoTalkDelay = 5
local autoTalkCustom = ""
local autoTalkWordSet = "Toxic"
trackThread(task.spawn(function()
    local toxicWords = {"ez", "noob", "gg", "trash", "stop crying"}
    while running do
        if autoTalkEnabled and LocalPlayer.Character then
            local msg = autoTalkWordSet == "Custom" and autoTalkCustom or toxicWords[math.random(#toxicWords)]
            if msg and msg ~= "" then
                pcall(function()
                    local chat = TextChatService.ChatVersion == Enum.ChatVersion.TextChatService
                    if chat then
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

-- Chat Spy
local chatSpyEnabled = false
local chatSpyLog = {}
trackConn(Players.PlayerAdded:Connect(function(plr)
    plr.Chatted:Connect(function(msg)
        if chatSpyEnabled then
            local line = plr.Name .. ": " .. tostring(msg)
            table.insert(chatSpyLog, line)
            if #chatSpyLog > 100 then table.remove(chatSpyLog, 1) end
            print("[ChatSpy] " .. line)
        end
    end)
end))
for _, plr in ipairs(Players:GetPlayers()) do
    plr.Chatted:Connect(function(msg)
        if chatSpyEnabled then
            local line = plr.Name .. ": " .. tostring(msg)
            table.insert(chatSpyLog, line)
            if #chatSpyLog > 100 then table.remove(chatSpyLog, 1) end
            print("[ChatSpy] " .. line)
        end
    end)
end

-- Anti-Stomp (starts OFF)
local antiStompEnabled = false
trackConn(RunService.Heartbeat:Connect(function()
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
    end
end))

-- Godmode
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

-- Misc UI
do
    local g1 = createGroup(MiscTab.Left, "Shop Teleports (Ignored -> Shop)")
    local shopDD
    shopDD = createDropdown(g1, "Shop Items", {"(Click Refresh)"}, "(Click Refresh)", false, function(v) end, "Shop_Selected")
    createButton(g1, "Refresh Shop Items", function()
        scanShopItems()
        local names = {}
        for name in pairs(shopItems) do table.insert(names, name) end
        table.sort(names)
        if #names == 0 then names = {"(No items found)"} end
        shopDD.Refresh(names)
        notify("Found " .. #names .. " shop items")
    end)
    createButton(g1, "Teleport to Selected Shop Item", function()
        local sel = ConfigData.Shop_Selected
        if sel and shopItems[sel] then
            local _, hrp = getCharacter(LocalPlayer)
            if hrp then hrp.CFrame = CFrame.new(shopItems[sel] + Vector3.new(0, 3, 0)); notify("Teleported to " .. sel) end
        else
            notify("Select a shop item first")
        end
    end)
    createButton(g1, "TP Surgeon Mask", function() tpToShopItem("Surgeon Mask") end)
    createButton(g1, "TP Stim", function() tpToShopItem("Stim") end)
    createButton(g1, "TP Armor", function() tpToShopItem("Armor") end)

    local g2 = createGroup(MiscTab.Left, "Auto Talk")
    createToggle(g2, "Auto Talk", false, function(v) autoTalkEnabled = v end, "AutoTalk_Enabled")
    createDropdown(g2, "Word Set", {"Toxic", "Custom"}, "Toxic", false, function(v) autoTalkWordSet = v end, "AutoTalk_Set")
    createInput(g2, "Custom Message", "", function(v) autoTalkCustom = v end, "AutoTalk_Custom")
    createSlider(g2, "Delay (s)", 1, 60, 5, function(v) autoTalkDelay = v end, "AutoTalk_Delay")

    local g3 = createGroup(MiscTab.Right, "Server Manager")
    createButton(g3, "Rejoin Server", function()
        notify("Rejoining server...")
        task.wait(0.5)
        pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer) end)
    end)
    createButton(g3, "Server Hop", function()
        notify("Searching for new server...")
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
    createButton(g3, "Server Info", function()
        local ping = math.floor(LocalPlayer:GetNetworkPing() * 1000)
        notify("PlaceId: " .. game.PlaceId .. " | JobId: " .. tostring(game.JobId):sub(1, 8) .. " | Ping: " .. ping .. "ms")
    end)
    local srvInput = createInput(g3, "Server JobId", "", function(v) end, "Server_JobId")
    createButton(g3, "Join Server ID", function()
        local id = ConfigData.Server_JobId
        if id and #id > 5 then
            pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, id, LocalPlayer) end)
        else notify("Enter a valid JobId") end
    end)
    createButton(g3, "Copy Server ID", function()
        if setclipboard then pcall(setclipboard, game.JobId); notify("Copied JobId") end
    end)

    local g4 = createGroup(MiscTab.Right, "Chat & Protection")
    createToggle(g4, "Chat Spy (Console Log)", false, function(v) chatSpyEnabled = v end, "ChatSpy_Enabled")
    createToggle(g4, "Anti-Stomp (Toggle)", false, function(v) antiStompEnabled = v end, "AntiStomp_Enabled")
    createButton(g4, "Godmode (Da Hood Style)", function() applyGodmode() end)
end

-- ============================================================
--  SETTINGS
-- ============================================================
do
    local g1 = createGroup(SettingsTab.Left, "Menu & Hotkeys")
    createToggle(g1, "Show Hotkeys Panel", true, function(v) HotkeysFrame.Visible = v end, "UI_Hotkeys")
    createButton(g1, "Save Config", function() saveConfig(); notify("Config saved") end)
    createButton(g1, "Load Config", function()
        if loadConfig() then notify("Config loaded (rejoin/restart script to apply all UI states)") else notify("No config found") end
    end)
    createButton(g1, "Reset Config", function()
        ConfigData = {}
        saveConfig()
        notify("Config reset")
    end)

    local g2 = createGroup(SettingsTab.Right, "Info")
    createButton(g2, "Unload / Destroy UI", function()
        if _G.ZHD_Custom_Cleanup then _G.ZHD_Custom_Cleanup() end
    end)
end

-- ============================================================
--  CAMERA UPDATE & FOV CIRCLE & KEYBINDS
-- ============================================================
trackConn(RunService.RenderStepped:Connect(function()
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
    elseif FovCircle and FovCircle.Visible then
        FovCircle.Visible = false
    end
end))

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
            local best = findNearestTargetInRange(fovSize > 0 and 500 or 500, not ignoreWalls)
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

-- Global Keybinds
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
        forceReleaseTarget()
        notify("Released target")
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

-- Switch to Combat by default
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

notify("ZHD Custom loaded! RightShift = Toggle Menu | Q = Aim Lock | K = Kill Aura")
print("[ZHD] Custom Suite fully loaded")
