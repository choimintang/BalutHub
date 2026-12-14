local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local PathfindingService = game:GetService("PathfindingService")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer or Players:GetPropertyChangedSignal("LocalPlayer"):Wait() and Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "BalutHubUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999999
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local placed = false
if gethui then
    local ok, hui = pcall(gethui)
    if ok and hui then
        local existing = hui:FindFirstChild("BalutHubUI")
        if existing then
            existing:Destroy()
        end
        placed = pcall(function()
            ScreenGui.Parent = hui
        end)
    end
end
if not placed then
    local existingCore = CoreGui:FindFirstChild("BalutHubUI")
    if existingCore then
        existingCore:Destroy()
    end
    placed = pcall(function()
        ScreenGui.Parent = CoreGui
    end)
end
if not placed then
    local existingPg = PlayerGui:FindFirstChild("BalutHubUI")
    if existingPg then
        existingPg:Destroy()
    end
    ScreenGui.Parent = PlayerGui
end

local function makeCorner(parent, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius or 8)
    c.Parent = parent
    return c
end

local function makeStroke(parent, color, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color or Color3.fromRGB(45, 50, 65)
    s.Thickness = thickness or 1
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = parent
    return s
end

local function makeDraggable(dragHandle, targetFrame)
    local dragging = false
    local dragStart = nil
    local startPos = nil

    dragHandle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = targetFrame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            targetFrame.Position = UDim2.new(
                startPos.X.Scale,
                startPos.X.Offset + delta.X,
                startPos.Y.Scale,
                startPos.Y.Offset + delta.Y
            )
        end
    end)
end

local NotifyHolder = Instance.new("Frame")
NotifyHolder.Name = "NotifyHolder"
NotifyHolder.Size = UDim2.new(0, 240, 1, -24)
NotifyHolder.Position = UDim2.new(1, -252, 0, 12)
NotifyHolder.BackgroundTransparency = 1
NotifyHolder.ZIndex = 50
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

    local card = Instance.new("Frame")
    card.Size = UDim2.new(1, 0, 0, 52)
    card.BackgroundColor3 = Color3.fromRGB(22, 25, 34)
    card.ZIndex = 51
    card.Parent = NotifyHolder
    makeCorner(card, 8)
    makeStroke(card, Color3.fromRGB(59, 130, 246), 1)

    local tLbl = Instance.new("TextLabel")
    tLbl.Size = UDim2.new(1, -16, 0, 18)
    tLbl.Position = UDim2.new(0, 8, 0, 5)
    tLbl.BackgroundTransparency = 1
    tLbl.Text = title
    tLbl.TextColor3 = Color3.fromRGB(240, 244, 255)
    tLbl.Font = Enum.Font.SourceSansBold
    tLbl.TextSize = 15
    tLbl.TextXAlignment = Enum.TextXAlignment.Left
    tLbl.ZIndex = 52
    tLbl.Parent = card

    local cLbl = Instance.new("TextLabel")
    cLbl.Size = UDim2.new(1, -16, 0, 24)
    cLbl.Position = UDim2.new(0, 8, 0, 23)
    cLbl.BackgroundTransparency = 1
    cLbl.Text = content
    cLbl.TextColor3 = Color3.fromRGB(175, 185, 205)
    cLbl.Font = Enum.Font.SourceSans
    cLbl.TextSize = 13
    cLbl.TextWrapped = true
    cLbl.TextXAlignment = Enum.TextXAlignment.Left
    cLbl.ZIndex = 52
    cLbl.Parent = card

    task.delay(duration, function()
        if card and card.Parent then
            card:Destroy()
        end
    end)
end

function UI:CreateWindow(opts)
    local winTitle = tostring(opts.Name or "BalutHub")

    local PillBtn = Instance.new("TextButton")
    PillBtn.Name = "TogglePill"
    PillBtn.Size = UDim2.new(0, 92, 0, 34)
    PillBtn.Position = UDim2.new(0, 16, 0.5, -17)
    PillBtn.BackgroundColor3 = Color3.fromRGB(20, 23, 32)
    PillBtn.Text = "BalutHub"
    PillBtn.TextColor3 = Color3.fromRGB(240, 244, 255)
    PillBtn.Font = Enum.Font.SourceSansBold
    PillBtn.TextSize = 15
    PillBtn.ZIndex = 30
    PillBtn.Parent = ScreenGui
    makeCorner(PillBtn, 17)
    makeStroke(PillBtn, Color3.fromRGB(59, 130, 246), 1.5)
    makeDraggable(PillBtn, PillBtn)

    local Main = Instance.new("Frame")
    Main.Name = "MainFrame"
    Main.Size = UDim2.new(0, 420, 0, 290)
    Main.Position = UDim2.new(0.5, -210, 0.5, -145)
    Main.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
    Main.Active = true
    Main.ZIndex = 10
    Main.Parent = ScreenGui
    makeCorner(Main, 10)
    makeStroke(Main, Color3.fromRGB(48, 54, 72), 1.2)

    local TopBar = Instance.new("Frame")
    TopBar.Name = "TopBar"
    TopBar.Size = UDim2.new(1, 0, 0, 34)
    TopBar.BackgroundColor3 = Color3.fromRGB(24, 27, 38)
    TopBar.ZIndex = 11
    TopBar.Parent = Main
    makeCorner(TopBar, 10)
    makeDraggable(TopBar, Main)

    local TopCover = Instance.new("Frame")
    TopCover.Size = UDim2.new(1, 0, 0, 10)
    TopCover.Position = UDim2.new(0, 0, 1, -10)
    TopCover.BackgroundColor3 = Color3.fromRGB(24, 27, 38)
    TopCover.BorderSizePixel = 0
    TopCover.ZIndex = 11
    TopCover.Parent = TopBar

    local TitleLabel = Instance.new("TextLabel")
    TitleLabel.Size = UDim2.new(1, -90, 1, 0)
    TitleLabel.Position = UDim2.new(0, 12, 0, 0)
    TitleLabel.BackgroundTransparency = 1
    TitleLabel.Text = winTitle
    TitleLabel.TextColor3 = Color3.fromRGB(240, 244, 255)
    TitleLabel.Font = Enum.Font.SourceSansBold
    TitleLabel.TextSize = 17
    TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
    TitleLabel.ZIndex = 12
    TitleLabel.Parent = TopBar

    local MinBtn = Instance.new("TextButton")
    MinBtn.Size = UDim2.new(0, 28, 0, 24)
    MinBtn.Position = UDim2.new(1, -66, 0, 5)
    MinBtn.BackgroundColor3 = Color3.fromRGB(36, 41, 56)
    MinBtn.Text = "-"
    MinBtn.TextColor3 = Color3.fromRGB(220, 225, 240)
    MinBtn.Font = Enum.Font.SourceSansBold
    MinBtn.TextSize = 16
    MinBtn.ZIndex = 12
    MinBtn.Parent = TopBar
    makeCorner(MinBtn, 6)

    local CloseBtn = Instance.new("TextButton")
    CloseBtn.Size = UDim2.new(0, 28, 0, 24)
    CloseBtn.Position = UDim2.new(1, -34, 0, 5)
    CloseBtn.BackgroundColor3 = Color3.fromRGB(185, 55, 65)
    CloseBtn.Text = "X"
    CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    CloseBtn.Font = Enum.Font.SourceSansBold
    CloseBtn.TextSize = 14
    CloseBtn.ZIndex = 12
    CloseBtn.Parent = TopBar
    makeCorner(CloseBtn, 6)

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
    TabBar.Position = UDim2.new(0, 8, 0, 40)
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
    PageHolder.Size = UDim2.new(1, -16, 1, -82)
    PageHolder.Position = UDim2.new(0, 8, 0, 74)
    PageHolder.BackgroundTransparency = 1
    PageHolder.ZIndex = 11
    PageHolder.Parent = Main

    local tabs = {}
    local WindowObj = {}

    function WindowObj:CreateTab(tabName)
        local isFirst = (#tabs == 0)

        local tabBtn = Instance.new("TextButton")
        tabBtn.Size = UDim2.new(0, 96, 0, 26)
        tabBtn.BackgroundColor3 = isFirst and Color3.fromRGB(59, 130, 246) or Color3.fromRGB(28, 32, 44)
        tabBtn.Text = tostring(tabName)
        tabBtn.TextColor3 = isFirst and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(175, 185, 205)
        tabBtn.Font = Enum.Font.SourceSansBold
        tabBtn.TextSize = 13
        tabBtn.ZIndex = 12
        tabBtn.Parent = TabBar
        makeCorner(tabBtn, 6)

        local page = Instance.new("ScrollingFrame")
        page.Name = tostring(tabName) .. "Page"
        page.Size = UDim2.new(1, 0, 1, 0)
        page.BackgroundTransparency = 1
        page.ScrollBarThickness = 4
        page.ScrollBarImageColor3 = Color3.fromRGB(70, 80, 105)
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
                t.btn.BackgroundColor3 = active and Color3.fromRGB(59, 130, 246) or Color3.fromRGB(28, 32, 44)
                t.btn.TextColor3 = active and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(175, 185, 205)
            end
        end)

        local TabObj = {}

        function TabObj:CreateSection(secName)
            local sec = Instance.new("TextLabel")
            sec.Size = UDim2.new(1, 0, 0, 20)
            sec.BackgroundTransparency = 1
            sec.Text = string.upper(tostring(secName))
            sec.TextColor3 = Color3.fromRGB(120, 165, 245)
            sec.Font = Enum.Font.SourceSansBold
            sec.TextSize = 13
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
            row.BackgroundColor3 = Color3.fromRGB(25, 29, 40)
            row.Text = ""
            row.AutoButtonColor = false
            row.ZIndex = 12
            row.Parent = page
            makeCorner(row, 7)
            makeStroke(row, Color3.fromRGB(40, 45, 60), 1)

            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.new(1, -68, 1, 0)
            lbl.Position = UDim2.new(0, 10, 0, 0)
            lbl.BackgroundTransparency = 1
            lbl.Text = tostring(cfg.Name or "Toggle")
            lbl.TextColor3 = Color3.fromRGB(230, 235, 245)
            lbl.Font = Enum.Font.SourceSans
            lbl.TextSize = 14
            lbl.TextXAlignment = Enum.TextXAlignment.Left
            lbl.ZIndex = 13
            lbl.Parent = row

            local pill = Instance.new("Frame")
            pill.Size = UDim2.new(0, 44, 0, 20)
            pill.Position = UDim2.new(1, -54, 0.5, -10)
            pill.BackgroundColor3 = state and Color3.fromRGB(34, 197, 94) or Color3.fromRGB(55, 62, 80)
            pill.ZIndex = 13
            pill.Parent = row
            makeCorner(pill, 10)

            local pillTxt = Instance.new("TextLabel")
            pillTxt.Size = UDim2.new(1, 0, 1, 0)
            pillTxt.BackgroundTransparency = 1
            pillTxt.Text = state and "ON" or "OFF"
            pillTxt.TextColor3 = Color3.fromRGB(255, 255, 255)
            pillTxt.Font = Enum.Font.SourceSansBold
            pillTxt.TextSize = 12
            pillTxt.ZIndex = 14
            pillTxt.Parent = pill

            local function updateVisual()
                pill.BackgroundColor3 = state and Color3.fromRGB(34, 197, 94) or Color3.fromRGB(55, 62, 80)
                pillTxt.Text = state and "ON" or "OFF"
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
            btn.BackgroundColor3 = Color3.fromRGB(34, 48, 74)
            btn.Text = tostring(cfg.Name or "Button")
            btn.TextColor3 = Color3.fromRGB(235, 242, 255)
            btn.Font = Enum.Font.SourceSansBold
            btn.TextSize = 14
            btn.ZIndex = 12
            btn.Parent = page
            makeCorner(btn, 7)
            makeStroke(btn, Color3.fromRGB(59, 130, 246), 1)

            btn.MouseButton1Click:Connect(function()
                btn.BackgroundColor3 = Color3.fromRGB(59, 130, 246)
                task.delay(0.12, function()
                    if btn and btn.Parent then
                        btn.BackgroundColor3 = Color3.fromRGB(34, 48, 74)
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
            box.BackgroundColor3 = Color3.fromRGB(25, 29, 40)
            box.ZIndex = 12
            box.Parent = page
            makeCorner(box, 7)
            makeStroke(box, Color3.fromRGB(40, 45, 60), 1)

            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.new(1, -70, 0, 20)
            lbl.Position = UDim2.new(0, 10, 0, 3)
            lbl.BackgroundTransparency = 1
            lbl.Text = tostring(cfg.Name or "Slider")
            lbl.TextColor3 = Color3.fromRGB(230, 235, 245)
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
            valLbl.TextColor3 = Color3.fromRGB(96, 165, 250)
            valLbl.Font = Enum.Font.SourceSansBold
            valLbl.TextSize = 14
            valLbl.TextXAlignment = Enum.TextXAlignment.Right
            valLbl.ZIndex = 13
            valLbl.Parent = box

            local track = Instance.new("TextButton")
            track.Size = UDim2.new(1, -20, 0, 10)
            track.Position = UDim2.new(0, 10, 0, 26)
            track.BackgroundColor3 = Color3.fromRGB(42, 48, 66)
            track.Text = ""
            track.AutoButtonColor = false
            track.ZIndex = 13
            track.Parent = box
            makeCorner(track, 5)

            local fill = Instance.new("Frame")
            fill.Size = UDim2.new(math.clamp((curVal - minVal) / math.max(maxVal - minVal, 1), 0, 1), 0, 1, 0)
            fill.BackgroundColor3 = Color3.fromRGB(59, 130, 246)
            fill.ZIndex = 14
            fill.Parent = track
            makeCorner(fill, 5)

            local sliding = false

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
                    sliding = true
                    applyX(input.Position.X)
                end
            end)

            UserInputService.InputChanged:Connect(function(input)
                if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                    applyX(input.Position.X)
                end
            end)

            UserInputService.InputEnded:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    sliding = false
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
            container.BackgroundColor3 = Color3.fromRGB(25, 29, 40)
            container.ClipsDescendants = true
            container.ZIndex = 12
            container.Parent = page
            makeCorner(container, 7)
            makeStroke(container, Color3.fromRGB(40, 45, 60), 1)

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
            titleLbl.TextColor3 = Color3.fromRGB(230, 235, 245)
            titleLbl.Font = Enum.Font.SourceSans
            titleLbl.TextSize = 14
            titleLbl.TextXAlignment = Enum.TextXAlignment.Left
            titleLbl.ZIndex = 14
            titleLbl.Parent = header

            local selLbl = Instance.new("TextLabel")
            selLbl.Size = UDim2.new(0.45, -14, 1, 0)
            selLbl.Position = UDim2.new(0.55, 0, 0, 0)
            selLbl.BackgroundTransparency = 1
            selLbl.TextColor3 = Color3.fromRGB(96, 165, 250)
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
                    itemBtn.Size = UDim2.new(1, 0, 0, 26)
                    itemBtn.BackgroundColor3 = selected[opt] and Color3.fromRGB(45, 85, 155) or Color3.fromRGB(33, 38, 52)
                    itemBtn.Text = tostring(opt)
                    itemBtn.TextColor3 = Color3.fromRGB(240, 244, 255)
                    itemBtn.Font = Enum.Font.SourceSans
                    itemBtn.TextSize = 13
                    itemBtn.ZIndex = 14
                    itemBtn.Parent = listHolder
                    makeCorner(itemBtn, 5)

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
                    container.Size = UDim2.new(1, 0, 0, 42 + (#options * 30))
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
    SkipThrowAnim = true,
    AutoGoBack = true,
    AutoBalutRain = false,
    AutoSantaPresents = false,
    AutoSantaGifts = false,
    AutoNightMarket = false,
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
local PET_DATA = {}
local RemoteMap = {}
local RemoteCache = {}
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
            local r = RemoteCache["AutoRollStop"]
            if r and r:IsA("RemoteEvent") then
                pcall(r.FireServer, r)
            end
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
    end
})

EventTab:CreateToggle({
    Name = "Auto Collect Santa Presents (Walk)",
    CurrentValue = false,
    Callback = function(v)
        State.AutoSantaPresents = v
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
    Perfect = true, Good = true, Bad = true, Miss = true, VendorPrompt = true
}

local function parseDecompiledModule(mod)
    if not decompile then
        return
    end
    local ok, src = pcall(decompile, mod)
    if not ok or type(src) ~= "string" then
        return
    end
    local lower = mod.Name:lower()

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
        local interval = tonumber(src:match("MIN_THROW_INTERVAL%s*=%s*([%d%.]+)"))
            or tonumber(src:match("MinThrowInterval%s*=%s*([%d%.]+)"))
            or tonumber(src:match("ThrowInterval%s*=%s*([%d%.]+)"))
        if interval then
            GameConfig.ThrowInterval = interval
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
        local maxLvl = tonumber(src:match("MAX_LEVEL%s*=%s*(%d+)")) or tonumber(src:match("MaxLevel%s*=%s*(%d+)"))
        if maxLvl then
            GameConfig.PullUpMaxLevel = maxLvl
        end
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

local function syncGameData()
    StationCache = {}
    for _, desc in ipairs(ReplicatedStorage:GetDescendants()) do
        if desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then
            RemoteCache[desc.Name] = desc
        elseif desc:IsA("StringValue") then
            local pName = desc.Parent and desc.Parent.Name:lower() or ""
            local dName = desc.Name:lower()
            if pName:find("code") or dName:find("code") then
                local val = desc.Value
                if val and #val >= 3 and not val:find("%s") then
                    GameConfig.DiscoveredCodes[val] = true
                end
            end
        elseif isConfigModule(desc) then
            task.spawn(parseDecompiledModule, desc)
        end
    end
    GameConfig.LastSync = os.clock()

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
        RemoteCache[desc.Name] = desc
    elseif State.AutoSyncGame and isConfigModule(desc) then
        task.spawn(parseDecompiledModule, desc)
    end
end)

local function getRemote(logicalName)
    local targetName = RemoteMap[logicalName] or logicalName
    local cached = RemoteCache[targetName]
    if cached and cached.Parent then
        return cached
    end
    for _, desc in ipairs(ReplicatedStorage:GetDescendants()) do
        if desc.Name == targetName and (desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction")) then
            RemoteCache[targetName] = desc
            return desc
        end
    end
    return nil
end

local function fireRemote(name, ...)
    local remote = getRemote(name)
    if remote and remote:IsA("RemoteEvent") then
        return pcall(remote.FireServer, remote, ...)
    end
    return false
end

local function invokeRemote(name, ...)
    local remote = getRemote(name)
    if remote and remote:IsA("RemoteFunction") then
        return pcall(remote.InvokeServer, remote, ...)
    end
    return false, nil
end

local function redeemDiscoveredCodes()
    syncGameData()
    local count = 0
    for code, _ in pairs(GameConfig.DiscoveredCodes) do
        if not RedeemedCodes[code] then
            RedeemedCodes[code] = true
            invokeRemote("RedeemCode", code)
            fireRemote("RedeemCode", code)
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

local function getCharacter()
    local char = LocalPlayer.Character
    if not char then
        return nil, nil, nil
    end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    return char, hrp, hum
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
    else
        pcall(function()
            prompt:InputHoldBegin()
            task.wait((prompt.HoldDuration or 0) + 0.05)
            prompt:InputHoldEnd()
        end)
    end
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
        local nameLower = desc.Name:lower()
        for _, pat in ipairs(patterns) do
            if nameLower:find(pat, 1, true) then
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

local function clickGuiButton(btn)
    if not btn or not btn:IsA("GuiButton") then
        return
    end
    if firesignal then
        pcall(firesignal, btn.MouseButton1Click)
        pcall(firesignal, btn.Activated)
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
        for _, gui in ipairs(PlayerGui:GetDescendants()) do
            if gui:IsA("GuiButton") and gui.Visible then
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
                if n:find("back") or t:find("go back") or t == "back" or t:find("return") then
                    clickGuiButton(gui)
                end
            end
        end
    end
end

local function triggerSkipGui()
    for _, gui in ipairs(PlayerGui:GetDescendants()) do
        if gui:IsA("GuiButton") and gui.Visible then
            local n = gui.Name:lower()
            local t = gui:IsA("TextButton") and gui.Text:lower() or ""
            if n:find("skip") or t:find("skip") then
                clickGuiButton(gui)
            end
        end
    end
end

task.spawn(function()
    while true do
        task.wait(0.25)
        if State.AutoRoll then
            local stationPos = findStationPosition("RollStation", {"rollstation", "foodroll", "gacha", "rollpad", "balutroll"})
            local _, hrp = getCharacter()
            if stationPos and hrp and (hrp.Position - stationPos).Magnitude > 14 then
                setWalkTarget(stationPos, 2, 8)
            else
                local ok, rolled = invokeRemote("RollFood")
                if ok and rolled ~= nil then
                    if passesRarityFilter(rolled) then
                        invokeRemote("BuyRolledFood")
                    end
                end
                if State.AutoUpgradeRoll then
                    invokeRemote("UpgradeFoodRoll")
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
        task.wait(0.35)
        if State.AutoPullUp then
            wasAutoPulling = true
            local barPos = findStationPosition("PullUpBar", {"pullup", "pull_up", "gym", "barstation"})
            local _, hrp = getCharacter()
            if barPos and hrp and (hrp.Position - barPos).Magnitude > 12 then
                setWalkTarget(barPos, 2, 6, function()
                    local nearestBar = nil
                    local bestDist = 18
                    for _, desc in ipairs(Workspace:GetDescendants()) do
                        if desc:IsA("ProximityPrompt") then
                            local pos = getObjectPosition(desc)
                            if pos and (pos - barPos).Magnitude < bestDist then
                                bestDist = (pos - barPos).Magnitude
                                nearestBar = desc
                            end
                        end
                    end
                    if nearestBar then
                        triggerPrompt(nearestBar)
                    end
                end)
            else
                fireRemote("SetAutoClick", true)
                local now = os.clock()
                local x2Delay = (GameConfig.PullUpX2Interval or 6) + 0.1
                if State.AutoPullUpX2 and (now - lastX2 >= x2Delay) then
                    lastX2 = now
                    invokeRemote("RequestPullUpBarX2Boost")
                end
                if State.AutoPullUpUpgrade and (now - lastUpgrade >= 5) then
                    lastUpgrade = now
                    invokeRemote("RequestPullUpBarUpgrade")
                end
            end
        elseif wasAutoPulling then
            wasAutoPulling = false
            fireRemote("SetAutoClick", false)
            fireRemote("RequestPullUpBarStopTraining")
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
                local throwPos = findStationPosition("ThrowPad", {"throwpad", "throwstation", "throwzone", "arena"})
                local _, hrp = getCharacter()
                if throwPos and hrp and (hrp.Position - throwPos).Magnitude > 14 then
                    setWalkTarget(throwPos, 3, 8)
                else
                    lastThrowTime = now
                    fireRemote("EnterThrow")
                    task.wait(0.1)
                    invokeRemote("RequestThrow", GameConfig.PerfectMultiplier)
                    if State.SkipThrowAnim then
                        task.wait(0.12)
                        fireRemote("FinishThrow")
                        triggerSkipGui()
                        task.wait(0.1)
                        fireRemote("FinishThrow")
                    end
                    task.wait(0.15)
                    handlePostThrowCleanup()
                end
            end
        end
    end
end)

local ActiveUlanDrops = {}

task.spawn(function()
    task.wait(1)
    local dropRemote = getRemote("UlanDrop")
    if dropRemote and dropRemote:IsA("RemoteEvent") then
        dropRemote.OnClientEvent:Connect(function(data)
            if type(data) == "table" then
                local id = rawget(data, "Id") or rawget(data, "DropId") or rawget(data, "id") or tostring(os.clock())
                ActiveUlanDrops[id] = data
            elseif data ~= nil then
                ActiveUlanDrops[tostring(data)] = data
            end
        end)
    end
    local caughtRemote = getRemote("UlanCaught")
    if caughtRemote and caughtRemote:IsA("RemoteEvent") then
        caughtRemote.OnClientEvent:Connect(function(id)
            if id ~= nil then
                ActiveUlanDrops[tostring(id)] = nil
            end
        end)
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
        local n = desc.Name:lower()
        if n:find("ulan") or n:find("balutdrop") or n:find("raindrop") or n:find("rainbalut") then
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
                local ok, drops = invokeRemote("UlanGetDrops")
                if ok and type(drops) == "table" then
                    for k, v in pairs(drops) do
                        local key = (type(v) == "table" and (rawget(v, "Id") or rawget(v, "DropId"))) or k
                        ActiveUlanDrops[tostring(key)] = v
                    end
                end
            end

            for id, data in pairs(ActiveUlanDrops) do
                local dropArg = (type(data) == "table" and (rawget(data, "Id") or rawget(data, "DropId"))) or data
                fireRemote("UlanCatch", dropArg)
                if tostring(dropArg) ~= id then
                    fireRemote("UlanCatch", id)
                end
            end

            local dropObj, dropPos = findNearestUlanDrop()
            if dropPos then
                setWalkTarget(dropPos, 5, 6, function()
                    if typeof(dropObj) == "Instance" then
                        interactWithObject(dropObj)
                        fireRemote("UlanCatch", dropObj.Name)
                        fireRemote("UlanCatch", dropObj)
                    elseif dropObj ~= nil then
                        fireRemote("UlanCatch", dropObj)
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
        if not ClaimedPresents[desc] then
            local n = desc.Name:lower()
            if (n:find("present") or n:find("santagift") or n:find("paskogift") or (n:find("gift") and not n:find("gui"))) then
                if desc:IsA("Model") or desc:IsA("BasePart") then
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
    end
    return bestObj, bestPos
end

task.spawn(function()
    while true do
        task.wait(0.25)
        if State.AutoSantaPresents then
            local present, pos = findNearestSantaPresent()
            if present and pos then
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
    invokeRemote("SimbangGabiStatus")
    task.wait(0.15)
    invokeRemote("SimbangGabiClaim")
    task.wait(0.15)
    invokeRemote("PaskoAguinaldo")
    task.wait(0.15)
    invokeRemote("PaskoCarolerAvatars")
    for name, remote in pairs(RemoteCache) do
        local ln = name:lower()
        if (ln:find("pasko") or ln:find("santa") or ln:find("simbang")) and not ln:find("status") then
            if remote:IsA("RemoteFunction") then
                pcall(remote.InvokeServer, remote)
            elseif remote:IsA("RemoteEvent") then
                pcall(remote.FireServer, remote)
            end
        end
    end
end

claimSantaGiftsBtn.MouseButton1Click:Connect(function()
    task.spawn(claimAllSantaGifts)
end)

stopWalkBtn.MouseButton1Click:Connect(function()
    clearWalkTarget(99)
    handlePostThrowCleanup()
end)

redeemNowBtn.MouseButton1Click:Connect(function()
    task.spawn(function()
        local redeemed = redeemDiscoveredCodes()
        UI:Notify({
            Title = "Game Code Scanner",
            Content = "Redeemed " .. tostring(redeemed) .. " newly discovered codes.",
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
            Content = "Foods: " .. foodCount .. " | Rarities: " .. #RARITY_ORDER .. " | Codes: " .. codeCount,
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
                if desc:IsA("ProximityPrompt") and desc.Enabled and desc.Name == targetPromptName then
                    vendorPrompt = desc
                    break
                end
            end
            if vendorPrompt then
                local vPos = getObjectPosition(vendorPrompt)
                if vPos then
                    setWalkTarget(vPos, 4, 6, function()
                        triggerPrompt(vendorPrompt)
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
        task.wait(5)
        if State.AutoEquipBest then
            fireRemote("EquipBestAnimals")
            invokeRemote("EquipBestAnimals")
        end
        if State.AutoAnimalIndex then
            invokeRemote("ClaimAllAnimalRewards")
        end
        if State.AutoFuse then
            local required = GameConfig.PetsRequired or 3
            local ok, owned = invokeRemote("GetOwnedFoods")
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
                        invokeRemote("FusePets", batch)
                        task.wait(0.5)
                    end
                end
            end
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(4)
        if State.AutoRebirth then
            fireRemote("RequestRebirth")
            invokeRemote("RequestRebirth")
        end
        if State.AutoBaseUpgrade then
            fireRemote("RequestBaseUpgrade")
            invokeRemote("RequestBaseUpgrade")
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(15)
        if State.AutoClaimRewards then
            invokeRemote("ClaimDailyReward")
            task.wait(0.2)
            invokeRemote("ClaimPlaytimeReward")
            task.wait(0.2)
            invokeRemote("ClaimOfflineEarnings")
            task.wait(0.2)
            invokeRemote("OGClaim")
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
    Content = "Tap BalutHub pill on left edge to toggle.",
    Duration = 4
})
