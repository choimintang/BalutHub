local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local PathfindingService = game:GetService("PathfindingService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local VirtualUser = game:GetService("VirtualUser")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait()
    LocalPlayer = Players.LocalPlayer
end
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "BalutHubNeon"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999999
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local uiMounted = false
if gethui then
    local ok, hui = pcall(gethui)
    if ok and hui then
        local old = hui:FindFirstChild("BalutHubNeon")
        if old then
            old:Destroy()
        end
        uiMounted = pcall(function()
            ScreenGui.Parent = hui
        end)
    end
end
if not uiMounted then
    local oldCore = CoreGui:FindFirstChild("BalutHubNeon")
    if oldCore then
        oldCore:Destroy()
    end
    uiMounted = pcall(function()
        ScreenGui.Parent = CoreGui
    end)
end
if not uiMounted then
    local oldPg = PlayerGui:FindFirstChild("BalutHubNeon")
    if oldPg then
        oldPg:Destroy()
    end
    ScreenGui.Parent = PlayerGui
end

local Theme = {
    Bg = Color3.fromRGB(13, 16, 24),
    Surface = Color3.fromRGB(20, 24, 36),
    Card = Color3.fromRGB(26, 31, 46),
    CardHover = Color3.fromRGB(33, 40, 58),
    Accent = Color3.fromRGB(56, 189, 248),
    AccentAlt = Color3.fromRGB(129, 140, 248),
    Success = Color3.fromRGB(34, 197, 94),
    Warning = Color3.fromRGB(250, 204, 21),
    Danger = Color3.fromRGB(244, 63, 94),
    Text = Color3.fromRGB(241, 245, 249),
    Muted = Color3.fromRGB(148, 163, 184),
    Border = Color3.fromRGB(45, 55, 78)
}

local function addCorner(obj, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 8)
    c.Parent = obj
    return c
end

local function addStroke(obj, color, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color or Theme.Border
    s.Thickness = thickness or 1
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = obj
    return s
end

local function addGradient(obj, c1, c2, rot)
    local g = Instance.new("UIGradient")
    g.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, c1),
        ColorSequenceKeypoint.new(1, c2)
    })
    g.Rotation = rot or 0
    g.Parent = obj
    return g
end

local function tweenObj(obj, time, props)
    local t = TweenService:Create(obj, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
    t:Play()
    return t
end

local function makeDraggable(handle, target)
    local activeTouch = nil
    local startInputPos = nil
    local startFramePos = nil

    handle.InputBegan:Connect(function(input)
        if activeTouch then
            return
        end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            activeTouch = input
            startInputPos = input.Position
            startFramePos = target.Position
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if activeTouch and input == activeTouch then
            local delta = input.Position - startInputPos
            target.Position = UDim2.new(
                startFramePos.X.Scale,
                startFramePos.X.Offset + delta.X,
                startFramePos.Y.Scale,
                startFramePos.Y.Offset + delta.Y
            )
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if activeTouch and input == activeTouch then
            activeTouch = nil
        end
    end)
end

local NotifyHolder = Instance.new("Frame")
NotifyHolder.Name = "NotifyHolder"
NotifyHolder.Size = UDim2.new(0, 245, 1, -24)
NotifyHolder.Position = UDim2.new(1, -257, 0, 12)
NotifyHolder.BackgroundTransparency = 1
NotifyHolder.ZIndex = 60
NotifyHolder.Parent = ScreenGui

local NotifyLayout = Instance.new("UIListLayout")
NotifyLayout.SortOrder = Enum.SortOrder.LayoutOrder
NotifyLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
NotifyLayout.Padding = UDim.new(0, 6)
NotifyLayout.Parent = NotifyHolder

local UI = {}

function UI:Notify(opts)
    local title = tostring(opts.Title or "BalutHub")
    local content = tostring(opts.Content or "")
    local duration = tonumber(opts.Duration) or 3
    local accentCol = opts.Color or Theme.Accent

    local card = Instance.new("Frame")
    card.Size = UDim2.new(1, 0, 0, 54)
    card.BackgroundColor3 = Theme.Surface
    card.ZIndex = 61
    card.Parent = NotifyHolder
    addCorner(card, 8)
    addStroke(card, accentCol, 1.2)

    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(0, 3, 1, -12)
    bar.Position = UDim2.new(0, 6, 0, 6)
    bar.BackgroundColor3 = accentCol
    bar.BorderSizePixel = 0
    bar.ZIndex = 62
    bar.Parent = card
    addCorner(bar, 2)

    local tLbl = Instance.new("TextLabel")
    tLbl.Size = UDim2.new(1, -22, 0, 18)
    tLbl.Position = UDim2.new(0, 15, 0, 5)
    tLbl.BackgroundTransparency = 1
    tLbl.Text = title
    tLbl.TextColor3 = Theme.Text
    tLbl.Font = Enum.Font.SourceSansBold
    tLbl.TextSize = 15
    tLbl.TextXAlignment = Enum.TextXAlignment.Left
    tLbl.ZIndex = 62
    tLbl.Parent = card

    local cLbl = Instance.new("TextLabel")
    cLbl.Size = UDim2.new(1, -22, 0, 24)
    cLbl.Position = UDim2.new(0, 15, 0, 23)
    cLbl.BackgroundTransparency = 1
    cLbl.Text = content
    cLbl.TextColor3 = Theme.Muted
    cLbl.Font = Enum.Font.SourceSans
    cLbl.TextSize = 13
    cLbl.TextWrapped = true
    cLbl.TextXAlignment = Enum.TextXAlignment.Left
    cLbl.ZIndex = 62
    cLbl.Parent = card

    task.delay(duration, function()
        if card and card.Parent then
            card:Destroy()
        end
    end)
end

local StatusTextLabel = nil
local TelemetryTextLabel = nil

local function setStatus(text)
    if StatusTextLabel then
        StatusTextLabel.Text = tostring(text)
    end
end

local function setTelemetry(text)
    if TelemetryTextLabel then
        TelemetryTextLabel.Text = tostring(text)
    end
end

function UI:CreateWindow(opts)
    local winTitle = tostring(opts.Name or "BalutHub")

    local PillBtn = Instance.new("TextButton")
    PillBtn.Name = "TogglePill"
    PillBtn.Size = UDim2.new(0, 102, 0, 34)
    PillBtn.Position = UDim2.new(0, 14, 0.5, -17)
    PillBtn.BackgroundColor3 = Theme.Surface
    PillBtn.Text = "  BalutHub"
    PillBtn.TextColor3 = Theme.Text
    PillBtn.Font = Enum.Font.SourceSansBold
    PillBtn.TextSize = 15
    PillBtn.ZIndex = 40
    PillBtn.Parent = ScreenGui
    addCorner(PillBtn, 17)
    addStroke(PillBtn, Theme.Accent, 1.5)
    makeDraggable(PillBtn, PillBtn)

    local PillDot = Instance.new("Frame")
    PillDot.Size = UDim2.new(0, 8, 0, 8)
    PillDot.Position = UDim2.new(0, 11, 0.5, -4)
    PillDot.BackgroundColor3 = Theme.Success
    PillDot.BorderSizePixel = 0
    PillDot.ZIndex = 41
    PillDot.Parent = PillBtn
    addCorner(PillDot, 4)

    local Main = Instance.new("Frame")
    Main.Name = "MainFrame"
    Main.Size = UDim2.new(0, 446, 0, 304)
    Main.Position = UDim2.new(0.5, -223, 0.5, -152)
    Main.BackgroundColor3 = Theme.Bg
    Main.Active = true
    Main.ZIndex = 10
    Main.Parent = ScreenGui
    addCorner(Main, 12)
    addStroke(Main, Theme.Border, 1.4)

    local TopGlow = Instance.new("Frame")
    TopGlow.Size = UDim2.new(1, -24, 0, 2)
    TopGlow.Position = UDim2.new(0, 12, 0, 0)
    TopGlow.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    TopGlow.BorderSizePixel = 0
    TopGlow.ZIndex = 15
    TopGlow.Parent = Main
    addGradient(TopGlow, Theme.Accent, Theme.AccentAlt, 0)

    local TopBar = Instance.new("Frame")
    TopBar.Name = "TopBar"
    TopBar.Size = UDim2.new(1, 0, 0, 36)
    TopBar.BackgroundColor3 = Theme.Surface
    TopBar.ZIndex = 11
    TopBar.Parent = Main
    addCorner(TopBar, 12)
    makeDraggable(TopBar, Main)

    local TopFlat = Instance.new("Frame")
    TopFlat.Size = UDim2.new(1, 0, 0, 12)
    TopFlat.Position = UDim2.new(0, 0, 1, -12)
    TopFlat.BackgroundColor3 = Theme.Surface
    TopFlat.BorderSizePixel = 0
    TopFlat.ZIndex = 11
    TopFlat.Parent = TopBar

    local Badge = Instance.new("TextLabel")
    Badge.Size = UDim2.new(0, 44, 0, 18)
    Badge.Position = UDim2.new(0, 88, 0.5, -9)
    Badge.BackgroundColor3 = Color3.fromRGB(22, 46, 74)
    Badge.Text = "LIVE"
    Badge.TextColor3 = Theme.Accent
    Badge.Font = Enum.Font.SourceSansBold
    Badge.TextSize = 11
    Badge.ZIndex = 12
    Badge.Parent = TopBar
    addCorner(Badge, 5)
    addStroke(Badge, Theme.Accent, 1)

    local TitleLabel = Instance.new("TextLabel")
    TitleLabel.Size = UDim2.new(0, 80, 1, 0)
    TitleLabel.Position = UDim2.new(0, 12, 0, 0)
    TitleLabel.BackgroundTransparency = 1
    TitleLabel.Text = winTitle
    TitleLabel.TextColor3 = Theme.Text
    TitleLabel.Font = Enum.Font.SourceSansBold
    TitleLabel.TextSize = 18
    TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
    TitleLabel.ZIndex = 12
    TitleLabel.Parent = TopBar

    TelemetryTextLabel = Instance.new("TextLabel")
    TelemetryTextLabel.Size = UDim2.new(1, -210, 1, 0)
    TelemetryTextLabel.Position = UDim2.new(0, 138, 0, 0)
    TelemetryTextLabel.BackgroundTransparency = 1
    TelemetryTextLabel.Text = "Syncing game..."
    TelemetryTextLabel.TextColor3 = Theme.Muted
    TelemetryTextLabel.Font = Enum.Font.Code
    TelemetryTextLabel.TextSize = 11
    TelemetryTextLabel.TextTruncate = Enum.TextTruncate.AtEnd
    TelemetryTextLabel.TextXAlignment = Enum.TextXAlignment.Left
    TelemetryTextLabel.ZIndex = 12
    TelemetryTextLabel.Parent = TopBar

    local MinBtn = Instance.new("TextButton")
    MinBtn.Size = UDim2.new(0, 28, 0, 24)
    MinBtn.Position = UDim2.new(1, -66, 0, 6)
    MinBtn.BackgroundColor3 = Theme.Card
    MinBtn.Text = "-"
    MinBtn.TextColor3 = Theme.Text
    MinBtn.Font = Enum.Font.SourceSansBold
    MinBtn.TextSize = 16
    MinBtn.ZIndex = 12
    MinBtn.Parent = TopBar
    addCorner(MinBtn, 6)

    local CloseBtn = Instance.new("TextButton")
    CloseBtn.Size = UDim2.new(0, 28, 0, 24)
    CloseBtn.Position = UDim2.new(1, -34, 0, 6)
    CloseBtn.BackgroundColor3 = Theme.Danger
    CloseBtn.Text = "X"
    CloseBtn.TextColor3 = Theme.Text
    CloseBtn.Font = Enum.Font.SourceSansBold
    CloseBtn.TextSize = 13
    CloseBtn.ZIndex = 12
    CloseBtn.Parent = TopBar
    addCorner(CloseBtn, 6)

    PillBtn.MouseButton1Click:Connect(function()
        Main.Visible = not Main.Visible
    end)

    MinBtn.MouseButton1Click:Connect(function()
        Main.Visible = false
    end)

    CloseBtn.MouseButton1Click:Connect(function()
        Main.Visible = false
    end)

    local TabBar = Instance.new("ScrollingFrame")
    TabBar.Name = "TabBar"
    TabBar.Size = UDim2.new(1, -16, 0, 30)
    TabBar.Position = UDim2.new(0, 8, 0, 42)
    TabBar.BackgroundTransparency = 1
    TabBar.ScrollBarThickness = 0
    TabBar.ScrollingDirection = Enum.ScrollingDirection.X
    TabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
    TabBar.CanvasSize = UDim2.new(0, 0, 0, 0)
    TabBar.ZIndex = 11
    TabBar.Parent = Main

    local TabBarLayout = Instance.new("UIListLayout")
    TabBarLayout.FillDirection = Enum.FillDirection.Horizontal
    TabBarLayout.SortOrder = Enum.SortOrder.LayoutOrder
    TabBarLayout.Padding = UDim.new(0, 6)
    TabBarLayout.Parent = TabBar

    local PageHolder = Instance.new("Frame")
    PageHolder.Name = "PageHolder"
    PageHolder.Size = UDim2.new(1, -16, 1, -104)
    PageHolder.Position = UDim2.new(0, 8, 0, 76)
    PageHolder.BackgroundTransparency = 1
    PageHolder.ZIndex = 11
    PageHolder.Parent = Main

    local StatusBar = Instance.new("Frame")
    StatusBar.Name = "StatusBar"
    StatusBar.Size = UDim2.new(1, -16, 0, 20)
    StatusBar.Position = UDim2.new(0, 8, 1, -24)
    StatusBar.BackgroundColor3 = Theme.Surface
    StatusBar.ZIndex = 12
    StatusBar.Parent = Main
    addCorner(StatusBar, 6)
    addStroke(StatusBar, Theme.Border, 1)

    local StatusDot = Instance.new("Frame")
    StatusDot.Size = UDim2.new(0, 6, 0, 6)
    StatusDot.Position = UDim2.new(0, 8, 0.5, -3)
    StatusDot.BackgroundColor3 = Theme.Accent
    StatusDot.BorderSizePixel = 0
    StatusDot.ZIndex = 13
    StatusDot.Parent = StatusBar
    addCorner(StatusDot, 3)

    StatusTextLabel = Instance.new("TextLabel")
    StatusTextLabel.Size = UDim2.new(1, -24, 1, 0)
    StatusTextLabel.Position = UDim2.new(0, 20, 0, 0)
    StatusTextLabel.BackgroundTransparency = 1
    StatusTextLabel.Text = "Ready"
    StatusTextLabel.TextColor3 = Theme.Muted
    StatusTextLabel.Font = Enum.Font.Code
    StatusTextLabel.TextSize = 11
    StatusTextLabel.TextTruncate = Enum.TextTruncate.AtEnd
    StatusTextLabel.TextXAlignment = Enum.TextXAlignment.Left
    StatusTextLabel.ZIndex = 13
    StatusTextLabel.Parent = StatusBar

    local tabs = {}
    local WindowObj = {}

    function WindowObj:CreateTab(tabName)
        local isFirst = (#tabs == 0)

        local tabBtn = Instance.new("TextButton")
        tabBtn.Size = UDim2.new(0, 102, 0, 26)
        tabBtn.BackgroundColor3 = isFirst and Theme.Accent or Theme.Card
        tabBtn.Text = tostring(tabName)
        tabBtn.TextColor3 = isFirst and Color3.fromRGB(10, 15, 25) or Theme.Muted
        tabBtn.Font = Enum.Font.SourceSansBold
        tabBtn.TextSize = 13
        tabBtn.ZIndex = 12
        tabBtn.Parent = TabBar
        addCorner(tabBtn, 7)

        local page = Instance.new("ScrollingFrame")
        page.Name = tostring(tabName) .. "Page"
        page.Size = UDim2.new(1, 0, 1, 0)
        page.BackgroundTransparency = 1
        page.ScrollBarThickness = 4
        page.ScrollBarImageColor3 = Theme.Accent
        page.AutomaticCanvasSize = Enum.AutomaticSize.Y
        page.CanvasSize = UDim2.new(0, 0, 0, 0)
        page.Visible = isFirst
        page.ZIndex = 11
        page.Parent = PageHolder

        local pageLayout = Instance.new("UIListLayout")
        pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
        pageLayout.Padding = UDim.new(0, 6)
        pageLayout.Parent = page

        local pagePad = Instance.new("UIPadding")
        pagePad.PaddingRight = UDim.new(0, 6)
        pagePad.PaddingBottom = UDim.new(0, 8)
        pagePad.Parent = page

        local tabRecord = { btn = tabBtn, page = page }
        table.insert(tabs, tabRecord)

        tabBtn.MouseButton1Click:Connect(function()
            for _, t in ipairs(tabs) do
                local active = (t == tabRecord)
                t.page.Visible = active
                tweenObj(t.btn, 0.15, {
                    BackgroundColor3 = active and Theme.Accent or Theme.Card,
                    TextColor3 = active and Color3.fromRGB(10, 15, 25) or Theme.Muted
                })
            end
        end)

        local TabObj = {}

        function TabObj:CreateSection(secName)
            local sec = Instance.new("TextLabel")
            sec.Size = UDim2.new(1, 0, 0, 20)
            sec.BackgroundTransparency = 1
            sec.Text = string.upper(tostring(secName))
            sec.TextColor3 = Theme.Accent
            sec.Font = Enum.Font.SourceSansBold
            sec.TextSize = 12
            sec.TextXAlignment = Enum.TextXAlignment.Left
            sec.ZIndex = 12
            sec.Parent = page
            return sec
        end

        function TabObj:CreateToggle(cfg)
            local state = cfg.CurrentValue == true
            local cb = cfg.Callback

            local row = Instance.new("TextButton")
            row.Size = UDim2.new(1, 0, 0, 32)
            row.BackgroundColor3 = Theme.Card
            row.Text = ""
            row.AutoButtonColor = false
            row.ZIndex = 12
            row.Parent = page
            addCorner(row, 8)
            local stroke = addStroke(row, state and Theme.Accent or Theme.Border, 1)

            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.new(1, -66, 1, 0)
            lbl.Position = UDim2.new(0, 10, 0, 0)
            lbl.BackgroundTransparency = 1
            lbl.Text = tostring(cfg.Name or "Toggle")
            lbl.TextColor3 = Theme.Text
            lbl.Font = Enum.Font.SourceSans
            lbl.TextSize = 14
            lbl.TextXAlignment = Enum.TextXAlignment.Left
            lbl.ZIndex = 13
            lbl.Parent = row

            local track = Instance.new("Frame")
            track.Size = UDim2.new(0, 42, 0, 20)
            track.Position = UDim2.new(1, -52, 0.5, -10)
            track.BackgroundColor3 = state and Theme.Success or Color3.fromRGB(48, 56, 76)
            track.ZIndex = 13
            track.Parent = row
            addCorner(track, 10)

            local knob = Instance.new("Frame")
            knob.Size = UDim2.new(0, 14, 0, 14)
            knob.Position = state and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7)
            knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            knob.BorderSizePixel = 0
            knob.ZIndex = 14
            knob.Parent = track
            addCorner(knob, 7)

            local function updateVisual()
                tweenObj(track, 0.14, {
                    BackgroundColor3 = state and Theme.Success or Color3.fromRGB(48, 56, 76)
                })
                tweenObj(knob, 0.14, {
                    Position = state and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7)
                })
                stroke.Color = state and Theme.Accent or Theme.Border
            end

            row.MouseButton1Click:Connect(function()
                state = not state
                updateVisual()
                if cb then
                    task.spawn(cb, state)
                end
            end)

            local ToggleObj = {}
            function ToggleObj:Set(val)
                state = val == true
                updateVisual()
                if cb then
                    task.spawn(cb, state)
                end
            end
            return ToggleObj
        end

        function TabObj:CreateButton(cfg)
            local cb = cfg.Callback

            local btn = Instance.new("TextButton")
            btn.Size = UDim2.new(1, 0, 0, 32)
            btn.BackgroundColor3 = Color3.fromRGB(24, 42, 68)
            btn.Text = tostring(cfg.Name or "Button")
            btn.TextColor3 = Theme.Accent
            btn.Font = Enum.Font.SourceSansBold
            btn.TextSize = 14
            btn.ZIndex = 12
            btn.Parent = page
            addCorner(btn, 8)
            addStroke(btn, Theme.Accent, 1)

            btn.MouseButton1Click:Connect(function()
                tweenObj(btn, 0.1, { BackgroundColor3 = Color3.fromRGB(38, 72, 115) })
                task.delay(0.14, function()
                    if btn and btn.Parent then
                        tweenObj(btn, 0.14, { BackgroundColor3 = Color3.fromRGB(24, 42, 68) })
                    end
                end)
                if cb then
                    task.spawn(cb)
                end
            end)

            return btn
        end

        function TabObj:CreateSlider(cfg)
            local minVal = cfg.Range and cfg.Range[1] or 0
            local maxVal = cfg.Range and cfg.Range[2] or 100
            local inc = cfg.Increment or 1
            local curVal = cfg.CurrentValue or minVal
            local cb = cfg.Callback

            local box = Instance.new("Frame")
            box.Size = UDim2.new(1, 0, 0, 44)
            box.BackgroundColor3 = Theme.Card
            box.ZIndex = 12
            box.Parent = page
            addCorner(box, 8)
            addStroke(box, Theme.Border, 1)

            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.new(1, -70, 0, 20)
            lbl.Position = UDim2.new(0, 10, 0, 3)
            lbl.BackgroundTransparency = 1
            lbl.Text = tostring(cfg.Name or "Slider")
            lbl.TextColor3 = Theme.Text
            lbl.Font = Enum.Font.SourceSans
            lbl.TextSize = 14
            lbl.TextXAlignment = Enum.TextXAlignment.Left
            lbl.ZIndex = 13
            lbl.Parent = box

            local valLbl = Instance.new("TextLabel")
            valLbl.Size = UDim2.new(0, 56, 0, 20)
            valLbl.Position = UDim2.new(1, -66, 0, 3)
            valLbl.BackgroundTransparency = 1
            valLbl.Text = tostring(curVal)
            valLbl.TextColor3 = Theme.Accent
            valLbl.Font = Enum.Font.SourceSansBold
            valLbl.TextSize = 14
            valLbl.TextXAlignment = Enum.TextXAlignment.Right
            valLbl.ZIndex = 13
            valLbl.Parent = box

            local track = Instance.new("TextButton")
            track.Size = UDim2.new(1, -20, 0, 10)
            track.Position = UDim2.new(0, 10, 0, 26)
            track.BackgroundColor3 = Color3.fromRGB(40, 48, 68)
            track.Text = ""
            track.AutoButtonColor = false
            track.ZIndex = 13
            track.Parent = box
            addCorner(track, 5)

            local fill = Instance.new("Frame")
            fill.Size = UDim2.new(math.clamp((curVal - minVal) / math.max(maxVal - minVal, 1), 0, 1), 0, 1, 0)
            fill.BackgroundColor3 = Theme.Accent
            fill.ZIndex = 14
            fill.Parent = track
            addCorner(fill, 5)

            local activeSlide = nil

            local function applyX(posX)
                local rel = math.clamp((posX - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
                local raw = minVal + (maxVal - minVal) * rel
                local snapped = math.floor((raw / inc) + 0.5) * inc
                snapped = math.clamp(snapped, minVal, maxVal)
                curVal = snapped
                valLbl.Text = tostring(curVal)
                fill.Size = UDim2.new((curVal - minVal) / math.max(maxVal - minVal, 1), 0, 1, 0)
                if cb then
                    task.spawn(cb, curVal)
                end
            end

            track.InputBegan:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    activeSlide = input
                    applyX(input.Position.X)
                end
            end)

            UserInputService.InputChanged:Connect(function(input)
                if activeSlide and input == activeSlide then
                    applyX(input.Position.X)
                end
            end)

            UserInputService.InputEnded:Connect(function(input)
                if activeSlide and input == activeSlide then
                    activeSlide = nil
                end
            end)

            return box
        end

        function TabObj:CreateDropdown(cfg)
            local options = cfg.Options or {}
            local multi = cfg.MultipleOptions == true
            local selected = {}
            local cb = cfg.Callback
            local expanded = false

            if type(cfg.CurrentOption) == "table" then
                for _, v in ipairs(cfg.CurrentOption) do
                    selected[v] = true
                end
            elseif type(cfg.CurrentOption) == "string" then
                selected[cfg.CurrentOption] = true
            end

            local container = Instance.new("Frame")
            container.Size = UDim2.new(1, 0, 0, 34)
            container.BackgroundColor3 = Theme.Card
            container.ClipsDescendants = true
            container.ZIndex = 12
            container.Parent = page
            addCorner(container, 8)
            addStroke(container, Theme.Border, 1)

            local header = Instance.new("TextButton")
            header.Size = UDim2.new(1, 0, 0, 34)
            header.BackgroundTransparency = 1
            header.Text = ""
            header.ZIndex = 13
            header.Parent = container

            local titleLbl = Instance.new("TextLabel")
            titleLbl.Size = UDim2.new(0.55, -8, 1, 0)
            titleLbl.Position = UDim2.new(0, 10, 0, 0)
            titleLbl.BackgroundTransparency = 1
            titleLbl.Text = tostring(cfg.Name or "Dropdown")
            titleLbl.TextColor3 = Theme.Text
            titleLbl.Font = Enum.Font.SourceSans
            titleLbl.TextSize = 14
            titleLbl.TextXAlignment = Enum.TextXAlignment.Left
            titleLbl.ZIndex = 14
            titleLbl.Parent = header

            local selLbl = Instance.new("TextLabel")
            selLbl.Size = UDim2.new(0.45, -14, 1, 0)
            selLbl.Position = UDim2.new(0.55, 0, 0, 0)
            selLbl.BackgroundTransparency = 1
            selLbl.TextColor3 = Theme.Accent
            selLbl.Font = Enum.Font.SourceSansBold
            selLbl.TextSize = 13
            selLbl.TextTruncate = Enum.TextTruncate.AtEnd
            selLbl.TextXAlignment = Enum.TextXAlignment.Right
            selLbl.ZIndex = 14
            selLbl.Parent = header

            local listHolder = Instance.new("Frame")
            listHolder.Size = UDim2.new(1, -16, 0, 0)
            listHolder.Position = UDim2.new(0, 8, 0, 36)
            listHolder.BackgroundTransparency = 1
            listHolder.ZIndex = 13
            listHolder.Parent = container

            local listLayout = Instance.new("UIListLayout")
            listLayout.SortOrder = Enum.SortOrder.LayoutOrder
            listLayout.Padding = UDim.new(0, 4)
            listLayout.Parent = listHolder

            local function getSelectedList()
                local out = {}
                for _, opt in ipairs(options) do
                    if selected[opt] then
                        table.insert(out, opt)
                    end
                end
                return out
            end

            local function updateHeaderText()
                local list = getSelectedList()
                if #list == 0 then
                    selLbl.Text = "None v"
                elseif #list <= 2 then
                    selLbl.Text = table.concat(list, ", ") .. " v"
                else
                    selLbl.Text = tostring(#list) .. " selected v"
                end
            end

            local function rebuildItems()
                for _, child in ipairs(listHolder:GetChildren()) do
                    if child:IsA("TextButton") then
                        child:Destroy()
                    end
                end
                for _, opt in ipairs(options) do
                    local itemBtn = Instance.new("TextButton")
                    itemBtn.Size = UDim2.new(1, 0, 0, 24)
                    itemBtn.BackgroundColor3 = selected[opt] and Color3.fromRGB(32, 74, 128) or Color3.fromRGB(33, 39, 56)
                    itemBtn.Text = tostring(opt)
                    itemBtn.TextColor3 = Theme.Text
                    itemBtn.Font = Enum.Font.SourceSans
                    itemBtn.TextSize = 13
                    itemBtn.ZIndex = 14
                    itemBtn.Parent = listHolder
                    addCorner(itemBtn, 5)

                    itemBtn.MouseButton1Click:Connect(function()
                        if multi then
                            selected[opt] = not selected[opt]
                        else
                            selected = { [opt] = true }
                            expanded = false
                            container.Size = UDim2.new(1, 0, 0, 34)
                        end
                        updateHeaderText()
                        rebuildItems()
                        if cb then
                            task.spawn(cb, getSelectedList())
                        end
                    end)
                end
                if expanded then
                    container.Size = UDim2.new(1, 0, 0, 42 + (#options * 28))
                else
                    container.Size = UDim2.new(1, 0, 0, 34)
                end
            end

            updateHeaderText()
            rebuildItems()

            header.MouseButton1Click:Connect(function()
                expanded = not expanded
                rebuildItems()
            end)

            local DropObj = {}
            function DropObj:Refresh(newOpts)
                if type(newOpts) == "table" then
                    options = newOpts
                    updateHeaderText()
                    rebuildItems()
                end
            end
            return DropObj
        end

        return TabObj
    end

    return WindowObj
end

local GameConfig = {
    PerfectMultiplier = 1.05,
    ThrowInterval = 3,
    PullUpMaxLevel = 19,
    PullUpX2Interval = 6,
    PetsRequired = 3,
    VendorPromptName = "VendorPrompt",
    NightMarketPositions = {},
    DiscoveredCodes = {},
    LastSync = 0
}

local State = {
    AutoSyncGame = true,
    AutoRoll = false,
    AutoUpgradeRoll = false,
    MinRarity = "Mythic",
    RarityMode = "Hierarchy",
    SelectedRarities = {
        Mythic = true,
        Divine = true,
        Cosmic = true,
        Eternal = true,
        Secret = true,
        Limited = true
    },
    AutoPullUp = false,
    AutoPullUpX2 = true,
    AutoPullUpUpgrade = false,
    AutoThrow = false,
    AutoEquipBalut = true,
    DayNightSmart = true,
    SkipThrowAnim = true,
    AutoGoBack = true,
    AutoBalutRain = false,
    AutoSantaPresents = false,
    AutoSantaGifts = false,
    AutoNightMarket = false,
    AutoBuyNightMarket = false,
    AutoEquipBest = false,
    AutoFuse = false,
    AutoAnimalIndex = false,
    AutoRebirth = false,
    AutoBaseUpgrade = false,
    AutoClaimRewards = false,
    AutoRedeemCodes = false,
    AntiAFK = true,
    TeleportFallback = false,
    WalkSpeed = 24,
    JumpPower = 50
}

local RARITY_ORDER = {
    "Common",
    "UnCommon",
    "Rare",
    "Epic",
    "Legendary",
    "Mythic",
    "Divine",
    "Cosmic",
    "Eternal",
    "Secret",
    "Limited"
}

local RARITY_RANK = {}
local FOOD_RARITY = {}
local FOOD_POWER = {}
local PET_DATA = {}
local AllRemotes = {}
local RemoteCache = {}
local FuzzyRemoteCache = {}
local StationCache = {}
local RedeemedCodes = {}

local MinRarityDropdown = nil
local SpecificRaritiesDropdown = nil

local function rebuildRarityRanks()
    RARITY_RANK = {}
    for i, r in ipairs(RARITY_ORDER) do
        RARITY_RANK[r] = i
    end
end

rebuildRarityRanks()

local Window = UI:CreateWindow({
    Name = "BalutHub"
})

local FarmTab = Window:CreateTab("Auto Farm")

FarmTab:CreateSection("Balut Rolling & Rarity Hierarchy")

FarmTab:CreateToggle({
    Name = "Auto Roll & Buy Balut",
    CurrentValue = false,
    Callback = function(v)
        State.AutoRoll = v
        if not v then
            setStatus("Auto Roll stopped")
        end
    end
})

FarmTab:CreateToggle({
    Name = "Auto Upgrade Food Roll",
    CurrentValue = false,
    Callback = function(v)
        State.AutoUpgradeRoll = v
    end
})

FarmTab:CreateDropdown({
    Name = "Rarity Filter Mode",
    Options = { "Hierarchy", "Specific" },
    CurrentOption = { "Hierarchy" },
    MultipleOptions = false,
    Callback = function(opt)
        State.RarityMode = opt[1] or "Hierarchy"
    end
})

MinRarityDropdown = FarmTab:CreateDropdown({
    Name = "Minimum Rarity (Hierarchy)",
    Options = RARITY_ORDER,
    CurrentOption = { "Mythic" },
    MultipleOptions = false,
    Callback = function(opt)
        State.MinRarity = opt[1] or "Mythic"
    end
})

SpecificRaritiesDropdown = FarmTab:CreateDropdown({
    Name = "Specific Rarities (Specific Mode)",
    Options = RARITY_ORDER,
    CurrentOption = { "Mythic", "Divine", "Cosmic", "Eternal", "Secret", "Limited" },
    MultipleOptions = true,
    Callback = function(opts)
        for _, r in ipairs(RARITY_ORDER) do
            State.SelectedRarities[r] = false
        end
        for _, r in ipairs(opts) do
            State.SelectedRarities[r] = true
        end
    end
})

FarmTab:CreateSection("Training & Throwing")

FarmTab:CreateToggle({
    Name = "Auto Pull-Up Bar Training",
    CurrentValue = false,
    Callback = function(v)
        State.AutoPullUp = v
        if not v then
            setStatus("Auto Pull-Up stopped")
        end
    end
})

FarmTab:CreateToggle({
    Name = "Auto Claim X2 Boost Orb",
    CurrentValue = true,
    Callback = function(v)
        State.AutoPullUpX2 = v
    end
})

FarmTab:CreateToggle({
    Name = "Auto Upgrade Pull-Up Bar",
    CurrentValue = false,
    Callback = function(v)
        State.AutoPullUpUpgrade = v
    end
})

FarmTab:CreateToggle({
    Name = "Auto Perfect Throw",
    CurrentValue = false,
    Callback = function(v)
        State.AutoThrow = v
        if not v then
            setStatus("Auto Throw stopped")
        end
    end
})

FarmTab:CreateToggle({
    Name = "Auto Equip Best Balut Before Throw",
    CurrentValue = true,
    Callback = function(v)
        State.AutoEquipBalut = v
    end
})

FarmTab:CreateToggle({
    Name = "Day/Night Smart Balut Selection",
    CurrentValue = true,
    Callback = function(v)
        State.DayNightSmart = v
    end
})

FarmTab:CreateToggle({
    Name = "Actual Skip Throw Animation",
    CurrentValue = true,
    Callback = function(v)
        State.SkipThrowAnim = v
    end
})

FarmTab:CreateToggle({
    Name = "Auto Click Go Back After Throw",
    CurrentValue = true,
    Callback = function(v)
        State.AutoGoBack = v
    end
})

local EventTab = Window:CreateTab("Events & Market")

EventTab:CreateSection("Balut Rain & Pasko Events")

EventTab:CreateToggle({
    Name = "Auto Catch Balut Rain (Ulan ng Balut)",
    CurrentValue = false,
    Callback = function(v)
        State.AutoBalutRain = v
        if not v then
            setStatus("Auto Balut Rain stopped")
        end
    end
})

EventTab:CreateToggle({
    Name = "Auto Collect Santa Presents (Walk)",
    CurrentValue = false,
    Callback = function(v)
        State.AutoSantaPresents = v
        if not v then
            setStatus("Auto Santa Presents stopped")
        end
    end
})

EventTab:CreateToggle({
    Name = "Auto Claim Santa Gifts (Simbang Gabi / Aguinaldo)",
    CurrentValue = false,
    Callback = function(v)
        State.AutoSantaGifts = v
    end
})

local claimSantaGiftsBtn = EventTab:CreateButton({
    Name = "Claim Santa Gifts Now",
    Callback = function() end
})

EventTab:CreateSection("Night Market")

EventTab:CreateToggle({
    Name = "Auto Walk to Night Market Vendor",
    CurrentValue = false,
    Callback = function(v)
        State.AutoNightMarket = v
        if not v then
            setStatus("Auto Night Market stopped")
        end
    end
})

EventTab:CreateToggle({
    Name = "Auto Buy Night Market Stock",
    CurrentValue = false,
    Callback = function(v)
        State.AutoBuyNightMarket = v
    end
})

local PetsTab = Window:CreateTab("Pets & Base")

PetsTab:CreateSection("Pet Automation")

PetsTab:CreateToggle({
    Name = "Auto Equip Best Animals",
    CurrentValue = false,
    Callback = function(v)
        State.AutoEquipBest = v
    end
})

PetsTab:CreateToggle({
    Name = "Auto Fuse Pets",
    CurrentValue = false,
    Callback = function(v)
        State.AutoFuse = v
    end
})

PetsTab:CreateToggle({
    Name = "Auto Claim Animal Index Rewards",
    CurrentValue = false,
    Callback = function(v)
        State.AutoAnimalIndex = v
    end
})

PetsTab:CreateSection("Progression")

PetsTab:CreateToggle({
    Name = "Auto Rebirth",
    CurrentValue = false,
    Callback = function(v)
        State.AutoRebirth = v
    end
})

PetsTab:CreateToggle({
    Name = "Auto Base Upgrade",
    CurrentValue = false,
    Callback = function(v)
        State.AutoBaseUpgrade = v
    end
})

local MiscTab = Window:CreateTab("Movement & Misc")

MiscTab:CreateSection("20Hz Pathfinder Movement")

MiscTab:CreateSlider({
    Name = "WalkSpeed",
    Range = { 16, 100 },
    Increment = 1,
    CurrentValue = 24,
    Callback = function(v)
        State.WalkSpeed = v
    end
})

MiscTab:CreateSlider({
    Name = "JumpPower",
    Range = { 50, 150 },
    Increment = 5,
    CurrentValue = 50,
    Callback = function(v)
        State.JumpPower = v
    end
})

MiscTab:CreateToggle({
    Name = "Teleport Fallback If Stuck > 6s",
    CurrentValue = false,
    Callback = function(v)
        State.TeleportFallback = v
    end
})

local stopWalkBtn = MiscTab:CreateButton({
    Name = "Stop Current Walk / Unstick",
    Callback = function() end
})

MiscTab:CreateSection("Rewards, Live Game Sync & Codes")

MiscTab:CreateToggle({
    Name = "Auto Claim Daily / Playtime / Offline / OG",
    CurrentValue = false,
    Callback = function(v)
        State.AutoClaimRewards = v
    end
})

MiscTab:CreateToggle({
    Name = "Auto Discover & Redeem Game Codes",
    CurrentValue = false,
    Callback = function(v)
        State.AutoRedeemCodes = v
    end
})

local redeemNowBtn = MiscTab:CreateButton({
    Name = "Redeem All Discovered Game Codes Now",
    Callback = function() end
})

MiscTab:CreateToggle({
    Name = "Auto-Sync Configs & Remotes From Game",
    CurrentValue = true,
    Callback = function(v)
        State.AutoSyncGame = v
    end
})

local syncNowBtn = MiscTab:CreateButton({
    Name = "Sync Game Configs & Remotes Now",
    Callback = function() end
})

MiscTab:CreateToggle({
    Name = "Anti-AFK",
    CurrentValue = true,
    Callback = function(v)
        State.AntiAFK = v
    end
})

local CODE_IGNORE = {
    Common = true, UnCommon = true, Rare = true, Epic = true, Legendary = true,
    Mythic = true, Divine = true, Cosmic = true, Eternal = true, Secret = true,
    Limited = true, Name = true, Rarity = true, Money = true, Coins = true,
    Gems = true, Cash = true, Reward = true, Amount = true, Type = true,
    Expired = true, Active = true, Enabled = true, Description = true,
    Title = true, Code = true, Value = true, Currency = true, Multiplier = true,
    Perfect = true, Good = true, Bad = true, Miss = true, VendorPrompt = true,
    Default = true, None = true, True = true, False = true, String = true,
    Number = true, Table = true, Function = true, Nil = true
}

local function registerRemote(inst)
    if inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") then
        RemoteCache[inst.Name] = inst
        for i = #AllRemotes, 1, -1 do
            if AllRemotes[i] == inst or not AllRemotes[i].Parent then
                table.remove(AllRemotes, i)
            end
        end
        table.insert(AllRemotes, inst)
        FuzzyRemoteCache = {}
    end
end

local function extractTableData(modName, data)
    if type(data) ~= "table" or getmetatable(data) ~= nil then
        return
    end
    local lower = modName:lower()

    for k, v in pairs(data) do
        if type(v) == "table" and getmetatable(v) == nil then
            local name = rawget(v, "Name") or rawget(v, "FoodName") or rawget(v, "Id") or (type(k) == "string" and k or nil)
            local rarity = rawget(v, "Rarity") or rawget(v, "Tier") or rawget(v, "RarityName")
            local power = rawget(v, "Power") or rawget(v, "ThrowPower") or rawget(v, "Multiplier") or rawget(v, "Strength")
            if name and type(rarity) == "string" then
                if lower:find("animal") or lower:find("pet") then
                    PET_DATA[name] = v
                else
                    FOOD_RARITY[name] = rarity
                    if type(power) == "number" then
                        FOOD_POWER[name] = power
                    end
                    if not RARITY_RANK[rarity] then
                        table.insert(RARITY_ORDER, rarity)
                        rebuildRarityRanks()
                    end
                end
            end
        end
    end

    if lower:find("throw") then
        local iv = rawget(data, "MIN_THROW_INTERVAL") or rawget(data, "MinThrowInterval") or rawget(data, "ThrowInterval")
        if type(iv) == "number" then
            GameConfig.ThrowInterval = iv
        end
    end

    if lower:find("pullup") or lower:find("pull_up") then
        local ml = rawget(data, "MAX_LEVEL") or rawget(data, "MaxLevel")
        if type(ml) == "number" then
            GameConfig.PullUpMaxLevel = ml
        end
        local x2 = rawget(data, "X2_INTERVAL") or rawget(data, "OrbInterval") or rawget(data, "BoostInterval")
        if type(x2) == "number" then
            GameConfig.PullUpX2Interval = x2
        end
    end

    if lower:find("fuse") then
        local req = rawget(data, "PETS_REQUIRED") or rawget(data, "PetsRequired") or rawget(data, "RequiredPets")
        if type(req) == "number" then
            GameConfig.PetsRequired = req
        end
    end

    if lower:find("night") then
        local vp = rawget(data, "VendorPrompt") or rawget(data, "PromptName")
        if type(vp) == "string" then
            GameConfig.VendorPromptName = vp
        end
        for _, v in pairs(data) do
            if typeof(v) == "Vector3" then
                table.insert(GameConfig.NightMarketPositions, v)
            end
        end
    end

    if lower:find("code") or lower:find("redeem") then
        for k, v in pairs(data) do
            if type(k) == "string" and #k >= 4 and not CODE_IGNORE[k] and not k:find("%s") then
                if type(v) == "table" then
                    if rawget(v, "Expired") ~= true and rawget(v, "Active") ~= false then
                        GameConfig.DiscoveredCodes[k] = true
                    end
                elseif v ~= false then
                    GameConfig.DiscoveredCodes[k] = true
                end
            elseif type(v) == "string" and #v >= 4 and not CODE_IGNORE[v] and not v:find("%s") then
                GameConfig.DiscoveredCodes[v] = true
            end
        end
    end
end

local function parseModuleSafe(mod)
    local lower = mod.Name:lower()

    if decompile then
        local ok, src = pcall(decompile, mod)
        if ok and type(src) == "string" then
            for name, rarity in src:gmatch('Name%s*=%s*"([^"]+)".-Rarity%s*=%s*"([^"]+)"') do
                if lower:find("animal") or lower:find("pet") then
                    PET_DATA[name] = { Name = name, Rarity = rarity }
                else
                    FOOD_RARITY[name] = rarity
                    if not RARITY_RANK[rarity] then
                        table.insert(RARITY_ORDER, rarity)
                        rebuildRarityRanks()
                    end
                end
            end

            if lower:find("throw") then
                local iv = tonumber(src:match("MIN_THROW_INTERVAL%s*=%s*([%d%.]+)"))
                    or tonumber(src:match("MinThrowInterval%s*=%s*([%d%.]+)"))
                if iv then
                    GameConfig.ThrowInterval = iv
                end
                local bestMult = GameConfig.PerfectMultiplier
                for m in src:gmatch("Multiplier%s*=%s*([%d%.]+)") do
                    local num = tonumber(m)
                    if num and num > bestMult and num <= 5 then
                        bestMult = num
                    end
                end
                GameConfig.PerfectMultiplier = bestMult
            end

            if lower:find("pullup") or lower:find("pull_up") then
                local x2 = tonumber(src:match("X2_INTERVAL%s*=%s*([%d%.]+)")) or tonumber(src:match("OrbInterval%s*=%s*([%d%.]+)"))
                if x2 then
                    GameConfig.PullUpX2Interval = x2
                end
            end

            if lower:find("fuse") then
                local req = tonumber(src:match("PETS_REQUIRED%s*=%s*(%d+)")) or tonumber(src:match("PetsRequired%s*=%s*(%d+)"))
                if req then
                    GameConfig.PetsRequired = req
                end
            end

            if lower:find("night") then
                local vp = src:match('VendorPrompt%s*=%s*"([^"]+)"') or src:match('PromptName%s*=%s*"([^"]+)"')
                if vp then
                    GameConfig.VendorPromptName = vp
                end
            end

            if lower:find("code") or lower:find("redeem") then
                for str in src:gmatch('"([%w_%-]+)"') do
                    if #str >= 4 and not CODE_IGNORE[str] then
                        GameConfig.DiscoveredCodes[str] = true
                    end
                end
            end
        end
    end

    if mod.Name ~= "AreaEnds" and mod.Name ~= "AnimalsConfig" then
        task.spawn(function()
            local ok, res = pcall(require, mod)
            if ok and type(res) == "table" then
                pcall(extractTableData, mod.Name, res)
            end
        end)
    end
end

local function isConfigModule(inst)
    if not inst:IsA("ModuleScript") then
        return false
    end
    if inst:FindFirstAncestor("Packages") or inst:FindFirstAncestor("topbarplus") then
        return false
    end
    if inst:FindFirstAncestor("ZZ_Cfg") or inst:FindFirstAncestor("Configs") or inst:FindFirstAncestor("Data") then
        return true
    end
    local n = inst.Name:lower()
    local keywords = {
        "config", "food", "balut", "throw", "pullup", "pull_up",
        "fuse", "night", "market", "code", "redeem", "remote",
        "animal", "pet", "pasko", "santa", "ulan", "rain", "rarity"
    }
    for _, kw in ipairs(keywords) do
        if n:find(kw, 1, true) then
            return true
        end
    end
    return false
end

local function updateTelemetryDisplay()
    local foodCnt = 0
    for _ in pairs(FOOD_RARITY) do
        foodCnt = foodCnt + 1
    end
    local codeCnt = 0
    for _ in pairs(GameConfig.DiscoveredCodes) do
        codeCnt = codeCnt + 1
    end
    setTelemetry("R:" .. tostring(#AllRemotes) .. " F:" .. tostring(foodCnt) .. " C:" .. tostring(codeCnt))
end

local function syncGameData()
    StationCache = {}
    for _, desc in ipairs(ReplicatedStorage:GetDescendants()) do
        if desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then
            registerRemote(desc)
        elseif desc:IsA("StringValue") then
            local pName = desc.Parent and desc.Parent.Name:lower() or ""
            local dName = desc.Name:lower()
            if pName:find("code") or dName:find("code") then
                local val = desc.Value
                if val and #val >= 4 and not val:find("%s") and not CODE_IGNORE[val] then
                    GameConfig.DiscoveredCodes[val] = true
                end
            end
        elseif isConfigModule(desc) then
            task.spawn(parseModuleSafe, desc)
        end
    end
    for _, desc in ipairs(Workspace:GetDescendants()) do
        if desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then
            registerRemote(desc)
        end
    end
    GameConfig.LastSync = os.clock()
    updateTelemetryDisplay()

    if MinRarityDropdown then
        pcall(function()
            MinRarityDropdown:Refresh(RARITY_ORDER)
        end)
    end
    if SpecificRaritiesDropdown then
        pcall(function()
            SpecificRaritiesDropdown:Refresh(RARITY_ORDER)
        end)
    end
end

task.spawn(syncGameData)

ReplicatedStorage.DescendantAdded:Connect(function(desc)
    if desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then
        registerRemote(desc)
        updateTelemetryDisplay()
    elseif State.AutoSyncGame and isConfigModule(desc) then
        task.spawn(parseModuleSafe, desc)
    end
end)

local BLOCKED_REMOTE_TERMS = {
    "sell", "delete", "remove", "reset", "wipe", "kick", "ban", "report"
}

local function isBlockedRemoteName(lowerName)
    for _, bad in ipairs(BLOCKED_REMOTE_TERMS) do
        if lowerName:find(bad, 1, true) then
            return true
        end
    end
    return false
end

local function getMatchingRemotes(exactName, keywordGroups)
    local cacheKey = exactName or tostring(keywordGroups)
    if FuzzyRemoteCache[cacheKey] then
        return FuzzyRemoteCache[cacheKey]
    end

    local results = {}
    local seen = {}

    if exactName and RemoteCache[exactName] and RemoteCache[exactName].Parent then
        results[1] = RemoteCache[exactName]
        seen[RemoteCache[exactName]] = true
    end

    if keywordGroups then
        for _, remote in ipairs(AllRemotes) do
            if remote and remote.Parent and not seen[remote] then
                local ln = remote.Name:lower()
                if not isBlockedRemoteName(ln) then
                    for _, group in ipairs(keywordGroups) do
                        local matchedAll = true
                        for _, kw in ipairs(group) do
                            if not ln:find(kw, 1, true) then
                                matchedAll = false
                                break
                            end
                        end
                        if matchedAll then
                            seen[remote] = true
                            table.insert(results, remote)
                            break
                        end
                    end
                end
            end
        end
    end

    FuzzyRemoteCache[cacheKey] = results
    return results
end

local function triggerRemotes(exactName, keywordGroups, ...)
    local list = getMatchingRemotes(exactName, keywordGroups)
    local firedAny = false
    local lastReturn = nil
    for _, remote in ipairs(list) do
        if remote:IsA("RemoteEvent") then
            local ok = pcall(remote.FireServer, remote, ...)
            if ok then
                firedAny = true
            end
        elseif remote:IsA("RemoteFunction") then
            local ok, res = pcall(remote.InvokeServer, remote, ...)
            if ok then
                firedAny = true
                if res ~= nil then
                    lastReturn = res
                end
            end
        end
    end
    return firedAny, lastReturn
end

local function clickGuiButton(btn)
    if not btn or not btn:IsA("GuiButton") then
        return
    end
    if getconnections then
        for _, sigName in ipairs({ "Activated", "MouseButton1Click", "MouseButton1Down", "MouseButton1Up" }) do
            local ok, conns = pcall(getconnections, btn[sigName])
            if ok and type(conns) == "table" then
                for _, conn in ipairs(conns) do
                    pcall(function()
                        conn:Fire()
                    end)
                end
            end
        end
    end
    if firesignal then
        pcall(firesignal, btn.Activated)
        pcall(firesignal, btn.MouseButton1Click)
        pcall(firesignal, btn.MouseButton1Down)
        pcall(firesignal, btn.MouseButton1Up)
    end
end

local function clickGuiByKeywords(keywords, requireVisible)
    local clicked = false
    for _, gui in ipairs(PlayerGui:GetDescendants()) do
        if gui:IsA("GuiButton") and (not requireVisible or gui.Visible) then
            local n = gui.Name:lower()
            local t = ""
            if gui:IsA("TextButton") then
                t = gui.Text:lower()
            else
                local lbl = gui:FindFirstChildWhichIsA("TextLabel", true)
                if lbl then
                    t = lbl.Text:lower()
                end
            end
            for _, kw in ipairs(keywords) do
                if n:find(kw, 1, true) or t:find(kw, 1, true) then
                    clickGuiButton(gui)
                    clicked = true
                    break
                end
            end
        end
    end
    return clicked
end

local function redeemDiscoveredCodes()
    syncGameData()
    local count = 0
    for code, _ in pairs(GameConfig.DiscoveredCodes) do
        if not RedeemedCodes[code] then
            RedeemedCodes[code] = true
            triggerRemotes("RedeemCode", { { "code" }, { "redeem" } }, code)
            count = count + 1
            task.wait(0.15)
        end
    end
    return count
end

local function resolveRarity(item)
    if type(item) == "string" then
        if RARITY_RANK[item] then
            return item
        end
        if FOOD_RARITY[item] then
            return FOOD_RARITY[item]
        end
        for foodName, rarity in pairs(FOOD_RARITY) do
            if item:find(foodName, 1, true) then
                return rarity
            end
        end
    elseif type(item) == "table" then
        local explicit = rawget(item, "Rarity") or rawget(item, "Tier") or rawget(item, "RarityName")
        if explicit and RARITY_RANK[explicit] then
            return explicit
        end
        local name = rawget(item, "Name") or rawget(item, "Food") or rawget(item, "FoodName") or rawget(item, "Id") or rawget(item, "Item")
        if name then
            return resolveRarity(name)
        end
    end
    return RARITY_ORDER[1] or "Common"
end

local function passesRarityFilter(item)
    local rarity = resolveRarity(item)
    local rank = RARITY_RANK[rarity] or 1
    if State.RarityMode == "Hierarchy" then
        local minRank = RARITY_RANK[State.MinRarity] or 6
        return rank >= minRank
    else
        return State.SelectedRarities[rarity] == true
    end
end

local function isNightTime()
    local clock = Lighting.ClockTime
    return clock >= 18 or clock < 6
end

local function getCharacter()
    local char = LocalPlayer.Character
    if not char then
        return nil, nil, nil
    end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    return char, hrp, hum
end

local function equipBestBalutTool()
    local char, _, hum = getCharacter()
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    if not char or not hum or not backpack then
        return
    end

    local candidates = {}
    for _, tool in ipairs(backpack:GetChildren()) do
        if tool:IsA("Tool") then
            table.insert(candidates, tool)
        end
    end
    for _, tool in ipairs(char:GetChildren()) do
        if tool:IsA("Tool") then
            table.insert(candidates, tool)
        end
    end

    if #candidates == 0 then
        return
    end

    local night = isNightTime()
    local bestTool = nil
    local bestScore = -1

    for _, tool in ipairs(candidates) do
        local rarity = resolveRarity(tool.Name)
        local rank = RARITY_RANK[rarity] or 1
        local power = FOOD_POWER[tool.Name] or (rank * 10)
        local score = power + (rank * 100)

        if State.DayNightSmart then
            if night then
                score = score * 2
            else
                if rank >= 6 then
                    score = score - 500
                end
            end
        end

        if score > bestScore then
            bestScore = score
            bestTool = tool
        end
    end

    if bestTool and bestTool.Parent == backpack then
        pcall(hum.EquipTool, hum, bestTool)
    end
end

local WalkTask = {
    Target = nil,
    Priority = 0,
    ArrivalDist = 5,
    OnArrive = nil,
    Waypoints = {},
    WaypointIndex = 1,
    LastPathTime = 0,
    LastTargetPos = nil,
    StuckTimer = 0,
    LastPos = nil
}

local function setWalkTarget(pos, priority, arrivalDist, onArrive)
    if not pos then
        return
    end
    if WalkTask.Target and WalkTask.Priority > priority then
        return
    end
    WalkTask.Target = pos
    WalkTask.Priority = priority
    WalkTask.ArrivalDist = arrivalDist or 5
    WalkTask.OnArrive = onArrive
end

local function clearWalkTarget(priority)
    if not priority or WalkTask.Priority <= priority then
        WalkTask.Target = nil
        WalkTask.Priority = 0
        WalkTask.OnArrive = nil
        WalkTask.Waypoints = {}
        WalkTask.WaypointIndex = 1
        WalkTask.StuckTimer = 0
    end
end

local function computePath(startPos, goalPos)
    local path = PathfindingService:CreatePath({
        AgentRadius = 2,
        AgentHeight = 5,
        AgentCanJump = true,
        WaypointSpacing = 4
    })
    local ok = pcall(function()
        path:ComputeAsync(startPos, goalPos)
    end)
    if ok and path.Status == Enum.PathStatus.Success then
        return path:GetWaypoints()
    end
    return nil
end

task.spawn(function()
    while true do
        task.wait(0.05)
        local _, hrp, hum = getCharacter()
        if hrp and hum and hum.Health > 0 then
            hum.WalkSpeed = State.WalkSpeed
            if hum.UseJumpPower then
                hum.JumpPower = State.JumpPower
            end

            local target = WalkTask.Target
            if target then
                local flatDist = (Vector3.new(target.X, hrp.Position.Y, target.Z) - hrp.Position).Magnitude
                local fullDist = (target - hrp.Position).Magnitude

                if flatDist <= WalkTask.ArrivalDist or fullDist <= WalkTask.ArrivalDist + 1.5 then
                    local cb = WalkTask.OnArrive
                    clearWalkTarget(WalkTask.Priority)
                    if cb then
                        task.spawn(cb)
                    end
                else
                    local now = os.clock()
                    local needRecompute = (#WalkTask.Waypoints == 0)
                        or (now - WalkTask.LastPathTime >= 0.75)
                        or (WalkTask.LastTargetPos and (WalkTask.LastTargetPos - target).Magnitude > 4)

                    if needRecompute then
                        local wps = computePath(hrp.Position, target)
                        WalkTask.LastPathTime = now
                        WalkTask.LastTargetPos = target
                        if wps and #wps > 1 then
                            WalkTask.Waypoints = wps
                            WalkTask.WaypointIndex = 2
                        else
                            WalkTask.Waypoints = {}
                            WalkTask.WaypointIndex = 1
                        end
                    end

                    local moveDest = target
                    if #WalkTask.Waypoints > 0 then
                        local wp = WalkTask.Waypoints[WalkTask.WaypointIndex]
                        if wp then
                            local wpDist = (Vector3.new(wp.Position.X, hrp.Position.Y, wp.Position.Z) - hrp.Position).Magnitude
                            if wpDist < 3.2 and WalkTask.WaypointIndex < #WalkTask.Waypoints then
                                WalkTask.WaypointIndex = WalkTask.WaypointIndex + 1
                                wp = WalkTask.Waypoints[WalkTask.WaypointIndex]
                            end
                            if wp then
                                moveDest = wp.Position
                                if wp.Action == Enum.PathWaypointAction.Jump then
                                    hum.Jump = true
                                end
                            end
                        end
                    end

                    hum:MoveTo(moveDest)

                    if WalkTask.LastPos then
                        local moved = (hrp.Position - WalkTask.LastPos).Magnitude
                        if moved < 0.15 then
                            WalkTask.StuckTimer = WalkTask.StuckTimer + 0.05
                            if WalkTask.StuckTimer >= 0.45 and math.floor(WalkTask.StuckTimer * 20) % 8 == 0 then
                                hum.Jump = true
                                WalkTask.Waypoints = {}
                            end
                            if State.TeleportFallback and WalkTask.StuckTimer >= 6 then
                                hrp.CFrame = CFrame.new(target + Vector3.new(0, 3, 0))
                                WalkTask.StuckTimer = 0
                            end
                        else
                            WalkTask.StuckTimer = 0
                        end
                    end
                    WalkTask.LastPos = hrp.Position
                end
            else
                WalkTask.LastPos = nil
                WalkTask.StuckTimer = 0
            end
        end
    end
end)

local function triggerPrompt(prompt)
    if not prompt or not prompt:IsA("ProximityPrompt") then
        return
    end
    if fireproximityprompt then
        pcall(fireproximityprompt, prompt)
    end
    pcall(function()
        prompt:InputHoldBegin()
        task.wait((prompt.HoldDuration or 0) + 0.05)
        prompt:InputHoldEnd()
    end)
end

local function triggerClick(detector)
    if not detector or not detector:IsA("ClickDetector") then
        return
    end
    if fireclickdetector then
        pcall(fireclickdetector, detector)
    end
end

local function triggerTouch(part)
    local _, hrp = getCharacter()
    if hrp and part and part:IsA("BasePart") and firetouchinterest then
        pcall(firetouchinterest, hrp, part, 0)
        task.wait(0.05)
        pcall(firetouchinterest, hrp, part, 1)
    end
end

local function interactWithObject(obj)
    if not obj or not obj.Parent then
        return
    end
    local prompt = obj:IsA("ProximityPrompt") and obj or obj:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt then
        triggerPrompt(prompt)
    end
    local click = obj:IsA("ClickDetector") and obj or obj:FindFirstChildWhichIsA("ClickDetector", true)
    if click then
        triggerClick(click)
    end
    if obj:IsA("BasePart") then
        if obj:FindFirstChildOfClass("TouchTransmitter") then
            triggerTouch(obj)
        end
    else
        for _, child in ipairs(obj:GetDescendants()) do
            if child:IsA("BasePart") and child:FindFirstChildOfClass("TouchTransmitter") then
                triggerTouch(child)
            end
        end
    end
end

local function getObjectPosition(obj)
    if not obj or not obj.Parent then
        return nil
    end
    if obj:IsA("BasePart") then
        return obj.Position
    elseif obj:IsA("Model") then
        if obj.PrimaryPart then
            return obj.PrimaryPart.Position
        end
        local part = obj:FindFirstChildWhichIsA("BasePart", true)
        if part then
            return part.Position
        end
    else
        local parent = obj.Parent
        if parent and parent:IsA("BasePart") then
            return parent.Position
        elseif parent and parent:IsA("Model") then
            return getObjectPosition(parent)
        end
    end
    return nil
end

local function findStationPosition(key, patterns)
    if StationCache[key] then
        return StationCache[key]
    end
    for _, desc in ipairs(Workspace:GetDescendants()) do
        local searchStr = desc.Name:lower()
        if desc:IsA("ProximityPrompt") then
            searchStr = searchStr .. " " .. tostring(desc.ActionText):lower() .. " " .. tostring(desc.ObjectText):lower()
        end
        for _, pat in ipairs(patterns) do
            if searchStr:find(pat, 1, true) then
                local pos = getObjectPosition(desc)
                if pos then
                    StationCache[key] = pos
                    return pos
                end
            end
        end
    end
    return nil
end

local function triggerNearbyPrompts(pos, radius)
    for _, desc in ipairs(Workspace:GetDescendants()) do
        if desc:IsA("ProximityPrompt") and desc.Enabled then
            local pPos = getObjectPosition(desc)
            if pPos and (pPos - pos).Magnitude <= (radius or 16) then
                triggerPrompt(desc)
            end
        end
    end
end

local function handlePostThrowCleanup()
    local cam = Workspace.CurrentCamera
    local _, hrp, hum = getCharacter()
    if cam and hum then
        cam.CameraType = Enum.CameraType.Custom
        cam.CameraSubject = hum
    end
    if hum then
        hum.PlatformStand = false
        for _, track in ipairs(hum:GetPlayingAnimationTracks()) do
            local animName = track.Name:lower()
            if animName:find("throw") or animName:find("windup") or animName:find("release") then
                pcall(track.Stop, track, 0)
            end
        end
    end
    if hrp then
        hrp.Anchored = false
    end
    if State.AutoGoBack then
        clickGuiByKeywords({ "go back", "back", "return", "lobby", "continue", "done", "next" }, true)
    end
end

local function triggerSkipGui()
    clickGuiByKeywords({ "skip" }, true)
end

task.spawn(function()
    while true do
        task.wait(0.25)
        if State.AutoRoll then
            local stationPos = findStationPosition("RollStation", {
                "rollstation", "foodroll", "gacha", "rollpad", "balutroll", "roll balut", "roll food", "foodshop"
            })
            local _, hrp = getCharacter()
            if stationPos and hrp and (hrp.Position - stationPos).Magnitude > 14 then
                setStatus("Walking -> Roll Station")
                setWalkTarget(stationPos, 2, 8, function()
                    triggerNearbyPrompts(stationPos, 16)
                end)
            else
                setStatus("Rolling Balut...")
                local ok, rolled = triggerRemotes("RollFood", { { "roll", "food" }, { "roll", "balut" }, { "roll" }, { "gacha" } })
                clickGuiByKeywords({ "roll" }, true)
                if ok and rolled ~= nil then
                    if passesRarityFilter(rolled) then
                        triggerRemotes("BuyRolledFood", { { "buy", "roll" }, { "buy", "food" }, { "keep" }, { "accept" } }, rolled)
                        clickGuiByKeywords({ "buy", "keep", "accept" }, true)
                    end
                else
                    triggerRemotes("BuyRolledFood", { { "buy", "roll" }, { "keep" } })
                end
                if State.AutoUpgradeRoll then
                    triggerRemotes("UpgradeFoodRoll", { { "upgrade", "roll" }, { "upgrade", "food" } })
                end
            end
        end
    end
end)

task.spawn(function()
    local lastX2 = 0
    local lastUpgrade = 0
    local wasAutoPulling = false
    while true do
        task.wait(0.3)
        if State.AutoPullUp then
            wasAutoPulling = true
            local barPos = findStationPosition("PullUpBar", {
                "pullup", "pull_up", "pull up", "gym", "barstation", "workout", "train"
            })
            local _, hrp = getCharacter()
            if barPos and hrp and (hrp.Position - barPos).Magnitude > 12 then
                setStatus("Walking -> Pull-Up Bar")
                setWalkTarget(barPos, 2, 6, function()
                    triggerNearbyPrompts(barPos, 18)
                end)
            else
                setStatus("Training Pull-Up Bar...")
                if barPos then
                    triggerNearbyPrompts(barPos, 14)
                end
                triggerRemotes("SetAutoClick", { { "autoclick" }, { "pullup" }, { "pull_up" }, { "train" }, { "workout" } }, true)
                triggerRemotes("DoPullUp", { { "pullup" }, { "pull_up" }, { "lift" }, { "gain" } })

                local char = LocalPlayer.Character
                if char then
                    local tool = char:FindFirstChildOfClass("Tool")
                    if tool then
                        pcall(tool.Activate, tool)
                    end
                end

                local now = os.clock()
                local x2Delay = (GameConfig.PullUpX2Interval or 6) + 0.1
                if State.AutoPullUpX2 and (now - lastX2 >= x2Delay) then
                    lastX2 = now
                    triggerRemotes("RequestPullUpBarX2Boost", { { "x2" }, { "boost", "orb" }, { "pullup", "boost" } })
                    clickGuiByKeywords({ "x2", "2x", "boost" }, true)
                end
                if State.AutoPullUpUpgrade and (now - lastUpgrade >= 5) then
                    lastUpgrade = now
                    triggerRemotes("RequestPullUpBarUpgrade", { { "pullup", "upgrade" }, { "bar", "upgrade" } })
                end
            end
        elseif wasAutoPulling then
            wasAutoPulling = false
            triggerRemotes("SetAutoClick", { { "autoclick" }, { "stop", "train" } }, false)
            triggerRemotes("RequestPullUpBarStopTraining", { { "stop", "pullup" }, { "stop", "train" } })
            clearWalkTarget(2)
        end
    end
end)

task.spawn(function()
    local lastThrowTime = 0
    while true do
        task.wait(0.25)
        if State.AutoThrow then
            local now = os.clock()
            local interval = (GameConfig.ThrowInterval or 3) + 0.15
            if now - lastThrowTime >= interval then
                local throwPos = findStationPosition("ThrowPad", {
                    "throwpad", "throwstation", "throwzone", "throw", "arena", "launch"
                })
                local _, hrp = getCharacter()
                if throwPos and hrp and (hrp.Position - throwPos).Magnitude > 14 then
                    setStatus("Walking -> Throw Zone")
                    setWalkTarget(throwPos, 3, 8, function()
                        triggerNearbyPrompts(throwPos, 16)
                    end)
                else
                    lastThrowTime = now
                    setStatus("Executing Perfect Throw...")
                    if State.AutoEquipBalut then
                        equipBestBalutTool()
                    end
                    if throwPos then
                        triggerNearbyPrompts(throwPos, 14)
                    end
                    triggerRemotes("EnterThrow", { { "enter", "throw" }, { "start", "throw" } })
                    task.wait(0.08)
                    triggerRemotes("RequestThrow", { { "request", "throw" }, { "throw" }, { "launch" } }, GameConfig.PerfectMultiplier)
                    clickGuiByKeywords({ "throw", "release", "stop" }, true)

                    if State.SkipThrowAnim then
                        task.wait(0.1)
                        triggerRemotes("FinishThrow", { { "finish", "throw" }, { "skip", "throw" }, { "end", "throw" } })
                        triggerSkipGui()
                        task.wait(0.08)
                        triggerRemotes("FinishThrow", { { "finish", "throw" } })
                    end
                    task.wait(0.12)
                    handlePostThrowCleanup()
                end
            end
        end
    end
end)

local ActiveUlanDrops = {}

task.spawn(function()
    task.wait(1)
    for _, remote in ipairs(AllRemotes) do
        local ln = remote.Name:lower()
        if remote:IsA("RemoteEvent") and (ln:find("ulan") or ln:find("rain")) then
            if ln:find("drop") or ln:find("spawn") or ln:find("start") then
                remote.OnClientEvent:Connect(function(data)
                    if type(data) == "table" then
                        local id = rawget(data, "Id") or rawget(data, "DropId") or rawget(data, "id") or tostring(os.clock())
                        ActiveUlanDrops[id] = data
                    elseif data ~= nil then
                        ActiveUlanDrops[tostring(data)] = data
                    end
                end)
            elseif ln:find("caught") or ln:find("collect") or ln:find("despawn") then
                remote.OnClientEvent:Connect(function(id)
                    if id ~= nil then
                        ActiveUlanDrops[tostring(id)] = nil
                    end
                end)
            end
        end
    end
end)

local function findNearestUlanDrop()
    local _, hrp = getCharacter()
    if not hrp then
        return nil, nil
    end
    local bestObj = nil
    local bestPos = nil
    local bestDist = math.huge

    for _, desc in ipairs(Workspace:GetDescendants()) do
        if desc:IsA("Model") or desc:IsA("BasePart") then
            local full = desc:GetFullName():lower()
            if full:find("ulan") or full:find("balutdrop") or full:find("raindrop") or full:find("rainbalut") or full:find("balutrain") then
                local pos = getObjectPosition(desc)
                if pos then
                    local d = (pos - hrp.Position).Magnitude
                    if d < bestDist then
                        bestDist = d
                        bestObj = desc
                        bestPos = pos
                    end
                end
            end
        end
    end

    for id, data in pairs(ActiveUlanDrops) do
        if type(data) == "Instance" and data.Parent then
            local pos = getObjectPosition(data)
            if pos then
                local d = (pos - hrp.Position).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestObj = data
                    bestPos = pos
                end
            end
        elseif type(data) == "table" then
            local pos = rawget(data, "Position") or rawget(data, "Pos") or rawget(data, "TargetPos")
            if typeof(pos) == "Vector3" then
                local d = (pos - hrp.Position).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestObj = rawget(data, "Id") or rawget(data, "DropId") or id
                    bestPos = pos
                end
            end
        end
    end

    return bestObj, bestPos
end

task.spawn(function()
    local lastPoll = 0
    while true do
        task.wait(0.2)
        if State.AutoBalutRain then
            local now = os.clock()
            if now - lastPoll >= 2 then
                lastPoll = now
                local ok, drops = triggerRemotes("UlanGetDrops", { { "ulan", "get" }, { "rain", "get" }, { "ulan", "drop" } })
                if ok and type(drops) == "table" then
                    for k, v in pairs(drops) do
                        local key = (type(v) == "table" and (rawget(v, "Id") or rawget(v, "DropId"))) or k
                        ActiveUlanDrops[tostring(key)] = v
                    end
                end
            end

            for id, data in pairs(ActiveUlanDrops) do
                local dropArg = (type(data) == "table" and (rawget(data, "Id") or rawget(data, "DropId"))) or data
                triggerRemotes("UlanCatch", { { "ulan", "catch" }, { "rain", "catch" }, { "ulan", "collect" } }, dropArg)
                if tostring(dropArg) ~= id then
                    triggerRemotes("UlanCatch", { { "ulan", "catch" }, { "rain", "catch" } }, id)
                end
            end

            local dropObj, dropPos = findNearestUlanDrop()
            if dropPos then
                setStatus("Catching Balut Rain...")
                setWalkTarget(dropPos, 5, 6, function()
                    if typeof(dropObj) == "Instance" then
                        interactWithObject(dropObj)
                        triggerRemotes("UlanCatch", { { "ulan", "catch" }, { "rain", "catch" } }, dropObj.Name)
                        triggerRemotes("UlanCatch", { { "ulan", "catch" }, { "rain", "catch" } }, dropObj)
                    elseif dropObj ~= nil then
                        triggerRemotes("UlanCatch", { { "ulan", "catch" }, { "rain", "catch" } }, dropObj)
                    end
                end)
            end
        end
    end
end)

local ClaimedPresents = setmetatable({}, { __mode = "k" })

local function findNearestSantaPresent()
    local _, hrp = getCharacter()
    if not hrp then
        return nil, nil
    end
    local bestObj = nil
    local bestPos = nil
    local bestDist = math.huge

    for _, desc in ipairs(Workspace:GetDescendants()) do
        if not ClaimedPresents[desc] and (desc:IsA("Model") or desc:IsA("BasePart")) then
            local full = desc:GetFullName():lower()
            if full:find("present") or full:find("santagift") or full:find("paskogift") or (full:find("gift") and not full:find("gui")) then
                local hasInteract = desc:FindFirstChildWhichIsA("ProximityPrompt", true)
                    or desc:FindFirstChildWhichIsA("ClickDetector", true)
                    or desc:FindFirstChildWhichIsA("TouchTransmitter", true)
                if hasInteract then
                    local pos = getObjectPosition(desc)
                    if pos then
                        local d = (pos - hrp.Position).Magnitude
                        if d < bestDist then
                            bestDist = d
                            bestObj = desc
                            bestPos = pos
                        end
                    end
                end
            end
        end
    end
    return bestObj, bestPos
end

task.spawn(function()
    while true do
        task.wait(0.25)
        if State.AutoSantaPresents then
            local present, pos = findNearestSantaPresent()
            if present and pos then
                setStatus("Walking -> Santa Present")
                setWalkTarget(pos, 6, 5, function()
                    if present and present.Parent then
                        interactWithObject(present)
                        ClaimedPresents[present] = true
                    end
                end)
            end
        end
    end
end)

local function claimAllSantaGifts()
    setStatus("Claiming Santa Gifts...")
    triggerRemotes("SimbangGabiStatus", { { "simbang", "status" } })
    task.wait(0.1)
    triggerRemotes("SimbangGabiClaim", { { "simbang" }, { "pasko" }, { "santa" }, { "aguinaldo" }, { "christmas" }, { "xmas" }, { "advent" } })
    clickGuiByKeywords({ "claim", "simbang", "aguinaldo", "gift" }, true)
end

claimSantaGiftsBtn.MouseButton1Click:Connect(function()
    task.spawn(claimAllSantaGifts)
end)

stopWalkBtn.MouseButton1Click:Connect(function()
    clearWalkTarget(99)
    handlePostThrowCleanup()
    setStatus("Walk cleared & unstuck")
end)

redeemNowBtn.MouseButton1Click:Connect(function()
    task.spawn(function()
        local redeemed = redeemDiscoveredCodes()
        UI:Notify({
            Title = "Game Code Scanner",
            Content = "Redeemed " .. tostring(redeemed) .. " discovered codes.",
            Duration = 3
        })
    end)
end)

syncNowBtn.MouseButton1Click:Connect(function()
    task.spawn(function()
        syncGameData()
        local foodCount = 0
        for _ in pairs(FOOD_RARITY) do
            foodCount = foodCount + 1
        end
        local codeCount = 0
        for _ in pairs(GameConfig.DiscoveredCodes) do
            codeCount = codeCount + 1
        end
        UI:Notify({
            Title = "Game Sync Complete",
            Content = "Remotes: " .. #AllRemotes .. " | Foods: " .. foodCount .. " | Codes: " .. codeCount,
            Duration = 4
        })
    end)
end)

task.spawn(function()
    while true do
        task.wait(10)
        if State.AutoSantaGifts then
            claimAllSantaGifts()
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(2)
        if State.AutoNightMarket then
            local vendorPrompt = nil
            local targetPromptName = GameConfig.VendorPromptName or "VendorPrompt"
            for _, desc in ipairs(Workspace:GetDescendants()) do
                if desc:IsA("ProximityPrompt") and desc.Enabled then
                    local full = desc:GetFullName():lower()
                    local act = tostring(desc.ActionText):lower() .. " " .. tostring(desc.ObjectText):lower()
                    if desc.Name == targetPromptName or full:find("nightmarket") or full:find("night_market") or full:find("merchant") or act:find("market") or act:find("vendor") then
                        vendorPrompt = desc
                        break
                    end
                end
            end
            if vendorPrompt then
                local vPos = getObjectPosition(vendorPrompt)
                if vPos then
                    setStatus("Walking -> Night Market")
                    setWalkTarget(vPos, 4, 6, function()
                        triggerPrompt(vendorPrompt)
                        if State.AutoBuyNightMarket then
                            task.wait(0.25)
                            triggerRemotes("BuyNightMarket", { { "night", "buy" }, { "market", "buy" }, { "vendor", "buy" } })
                            clickGuiByKeywords({ "buy" }, true)
                        end
                    end)
                end
            elseif #GameConfig.NightMarketPositions > 0 then
                setWalkTarget(GameConfig.NightMarketPositions[1], 4, 6)
            end
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(4)
        if State.AutoEquipBest then
            triggerRemotes("EquipBestAnimals", { { "equip", "best" }, { "equipbest" } })
            clickGuiByKeywords({ "equip best" }, true)
        end
        if State.AutoAnimalIndex then
            triggerRemotes("ClaimAllAnimalRewards", { { "index", "claim" }, { "animal", "reward" }, { "pet", "index" } })
        end
        if State.AutoFuse then
            local required = GameConfig.PetsRequired or 3
            local ok, owned = triggerRemotes("GetOwnedFoods", { { "get", "owned" }, { "get", "food" }, { "get", "pet" }, { "get", "animal" } })
            if ok and type(owned) == "table" then
                local counts = {}
                for _, entry in ipairs(owned) do
                    if type(entry) == "table" and not rawget(entry, "Equipped") then
                        local key = rawget(entry, "Name") or rawget(entry, "Id")
                        if key then
                            counts[key] = counts[key] or {}
                            table.insert(counts[key], rawget(entry, "UniqueId") or rawget(entry, "Id") or key)
                        end
                    end
                end
                for _, ids in pairs(counts) do
                    if #ids >= required then
                        local batch = {}
                        for i = 1, required do
                            table.insert(batch, ids[i])
                        end
                        triggerRemotes("FusePets", { { "fuse" } }, batch)
                        task.wait(0.4)
                    end
                end
            else
                triggerRemotes("FuseAllPets", { { "fuse", "all" }, { "auto", "fuse" } })
            end
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(4)
        if State.AutoRebirth then
            triggerRemotes("RequestRebirth", { { "rebirth" } })
        end
        if State.AutoBaseUpgrade then
            triggerRemotes("RequestBaseUpgrade", { { "base", "upgrade" }, { "upgrade", "base" } })
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(15)
        if State.AutoClaimRewards then
            triggerRemotes("ClaimDailyReward", { { "daily" }, { "playtime" }, { "offline" }, { "ogclaim" }, { "reward", "claim" } })
        end
        if State.AutoRedeemCodes then
            redeemDiscoveredCodes()
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(30)
        if State.AutoSyncGame then
            syncGameData()
        end
    end
end)

LocalPlayer.Idled:Connect(function()
    if State.AntiAFK then
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end
end)

UI:Notify({
    Title = "BalutHub Loaded",
    Content = "Neon UI active. Tap BalutHub pill on left edge to toggle.",
    Duration = 4
})
