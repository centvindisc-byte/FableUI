-------------------------------------------------------------------------------------------------------
-- Window
--
-- Layout: a sidebar on the left (brand, tabs, profile) and a content pane on the right (tab header with
-- search, then two columns of groupboxes). Flat surfaces separated by hairlines, one accent colour.
-------------------------------------------------------------------------------------------------------
Library.Icons = {}

-- Icons come from Lucide (the same sprite sheets Obsidian uses), fetched once on load. Any Lucide name
-- works: "house", "swords", "settings", "eye", ... An rbxassetid works too. If the fetch fails the
-- tab simply shows its initial instead.
do
    local ok, lucide = pcall(function()
        return loadstring(game:HttpGet("https://raw.githubusercontent.com/deividcomsono/lucide-roblox-direct/refs/heads/main/source.lua"))()
    end)
    Fable.Lucide = (ok and typeof(lucide) == "table" and typeof(lucide.GetAsset) == "function") and lucide or nil
end

-- Tabs without an icon get one from their name, so a sidebar is never a column of blanks.
Fable.DefaultIcons = {
    { "home", "house" }, { "main", "house" }, { "general", "house" }, { "dashboard", "layout-dashboard" },
    { "combat", "swords" }, { "aim", "crosshair" }, { "fight", "swords" }, { "pvp", "swords" },
    { "visual", "eye" }, { "esp", "eye" }, { "render", "eye" },
    { "player", "user" }, { "local", "user" }, { "character", "person-standing" },
    { "movement", "move" }, { "teleport", "map-pin" }, { "world", "globe" }, { "map", "map" },
    { "farm", "wheat" }, { "auto", "bot" }, { "economy", "coins" }, { "shop", "shopping-cart" },
    { "misc", "shapes" }, { "extra", "sparkles" }, { "fun", "party-popper" }, { "server", "server" },
    { "config", "sliders-horizontal" }, { "setting", "settings" }, { "ui", "palette" }, { "theme", "palette" },
    { "credit", "heart" }, { "info", "info" }, { "about", "info" }, { "element", "component" },
    { "input", "keyboard" }, { "key", "keyboard" },
}

function Fable.GuessIcon(name)
    local lower = string.lower(tostring(name))
    for _, pair in ipairs(Fable.DefaultIcons) do
        if string.find(lower, pair[1], 1, true) then return pair[2] end
    end
    return "circle-dot"
end

-- Returns { Image, RectOffset, RectSize } for an icon name, asset id or number, or nil.
function Fable.ResolveIcon(icon)
    if icon == nil or icon == "" or icon == false then return nil end
    if typeof(icon) == "number" then return { Image = "rbxassetid://" .. icon } end
    if typeof(icon) ~= "string" then return nil end
    if icon:find("rbxassetid://", 1, true) or icon:find("rbxasset://", 1, true) or icon:find("http", 1, true) then
        return { Image = icon }
    end
    if tonumber(icon) then return { Image = "rbxassetid://" .. icon } end
    local custom = Library.Icons[icon] or Library.Icons[icon:lower()]
    if custom then return typeof(custom) == "table" and custom or { Image = tostring(custom) } end
    if Fable.Lucide then
        local ok, asset = pcall(Fable.Lucide.GetAsset, icon:lower())
        if ok and typeof(asset) == "table" and asset.Url then
            return { Image = asset.Url, RectOffset = asset.ImageRectOffset, RectSize = asset.ImageRectSize }
        end
    end
    return nil
end

function Fable.ApplyIcon(image, resolved)
    image.Image = resolved.Image
    if resolved.RectSize then
        image.ImageRectOffset = resolved.RectOffset
        image.ImageRectSize = resolved.RectSize
    end
end

local SIDEBAR_WIDTH = 210
local HEADER_HEIGHT = 60
local MIN_SIZE = Vector2.new(640, 400)

function Library:CreateWindow(info)
    info = info or {}
    if self.Window then return self.Window end

    local Window = {
        Tabs = {},
        TabOrder = {},
        ActiveTab = nil,
        Title = info.Title or "FableUI",
        Footer = info.Footer or "",
        Brand = info.Brand,
    }
    self.Window = Window

    if info.NotifySide then self.NotifySide = info.NotifySide end
    if info.ShowCustomCursor ~= nil then self.ShowCustomCursor = info.ShowCustomCursor end
    self.IsMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
    if info.DPIScale then self.DPIScale = info.DPIScale end
    if self.IsMobile and not info.DPIScale then self.DPIScale = 0.8 end
    Fable.WindowScale.Scale, Fable.OverlayScale.Scale, Fable.NotifyScale.Scale = self.DPIScale, self.DPIScale, self.DPIScale
    if info.Font then
        if typeof(info.Font) == "EnumItem" then
            U.SetFamily(Font.fromEnum(info.Font).Family)
        elseif typeof(info.Font) == "Font" then
            U.SetFamily(info.Font.Family)
        end
    end

    local size = info.Size or UDim2.fromOffset(880, 540)
    local radius = info.CornerRadius or 10

    -- Root ------------------------------------------------------------------------------------------
    local root = Create("Frame", {
        Name = "Window",
        AnchorPoint = Vector2.new(0, 0),
        Size = size,
        BorderSizePixel = 0,
        Visible = false,
        Parent = Fable.WindowLayer,
    })
    Theme.Bind(root, { BackgroundColor3 = "Background" })
    local rootCorner = Corner(root, radius)
    Stroke(root, "Border")
    U.Shadow(root, 34, 0)
    local popScale = Create("UIScale", { Scale = 1, Parent = root })

    if info.Position then
        root.Position = info.Position
    end
    if info.Center ~= false or not info.Position then
        local viewport = Fable.WindowLayer.AbsoluteSize
        if viewport.X <= 0 then
            local camera = workspace.CurrentCamera
            viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
        end
        viewport = viewport / self.DPIScale
        local w, h = size.X.Offset, size.Y.Offset
        root.Position = UDim2.fromOffset(math.floor((viewport.X - w) / 2), math.floor((viewport.Y - h) / 2))
    end

    -- Sidebar ---------------------------------------------------------------------------------------
    local sidebar = Create("Frame", {
        Name = "Sidebar",
        Size = UDim2.new(0, SIDEBAR_WIDTH, 1, 0),
        BorderSizePixel = 0,
        Parent = root,
    })
    Theme.Bind(sidebar, { BackgroundColor3 = "Surface" })
    Corner(sidebar, radius)
    -- Square off the sidebar's right edge where it meets the content pane.
    local sidebarJoin = Create("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, radius, 1, 0),
        BorderSizePixel = 0,
        Parent = sidebar,
    })
    Theme.Bind(sidebarJoin, { BackgroundColor3 = "Surface" })
    local divider = Create("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, 1, 1, 0),
        BorderSizePixel = 0,
        Parent = sidebar,
    })
    Theme.Bind(divider, { BackgroundColor3 = "Border" })

    -- Brand: a small accent mark with the title's initial, the title, and a subtitle.
    local brand = Box({ Name = "Brand", Size = UDim2.new(1, 0, 0, 64), Parent = sidebar })
    Padding(brand, 0, 16, 0, 16)
    local mark = Create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(30, 30),
        BorderSizePixel = 0,
        Parent = brand,
    })
    Theme.Bind(mark, { BackgroundColor3 = "Accent" })
    Corner(mark, 8)
    Create("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.18) }),
        Parent = mark,
    })
    local markLetter = Text({
        Size = UDim2.fromScale(1, 1),
        Text = string.upper(string.sub(Window.Title, 1, 1)),
        TextSize = 15,
        Weight = "Bold",
        Color = "OnAccent",
        TextXAlignment = Enum.TextXAlignment.Center,
        Parent = mark,
    })
    local titleLabel = Text({
        Position = UDim2.new(0, 42, 0.5, -16),
        Size = UDim2.new(1, -42, 0, 18),
        Text = Window.Title,
        TextSize = 15,
        Weight = "SemiBold",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = brand,
    })
    local brandLabel = Text({
        Position = UDim2.new(0, 42, 0.5, 2),
        Size = UDim2.new(1, -42, 0, 15),
        Text = info.Brand or "Fishy Studios",
        TextSize = 12,
        Color = "TextFaint",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = brand,
    })
    if info.Brand == "" then
        brandLabel.Visible = false
        titleLabel.Position = UDim2.new(0, 42, 0.5, -9)
    end

    local tabList = Create("ScrollingFrame", {
        Name = "Tabs",
        Position = UDim2.fromOffset(0, 64),
        Size = UDim2.new(1, 0, 1, -64 - 64),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 0,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Parent = sidebar,
    })
    Padding(tabList, 4, 10, 8, 10)
    List(tabList, 2)

    -- Profile: the local player's headshot and name, with the footer under it.
    local profile = Box({
        Name = "Profile",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 64),
        Parent = sidebar,
    })
    local profileRule = Create("Frame", { Size = UDim2.new(1, -1, 0, 1), BorderSizePixel = 0, Parent = profile })
    Theme.Bind(profileRule, { BackgroundColor3 = "Border" })
    Padding(profile, 0, 16, 0, 16)
    local avatar = Create("ImageLabel", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(30, 30),
        BorderSizePixel = 0,
        Image = "",
        Parent = profile,
    })
    Theme.Bind(avatar, { BackgroundColor3 = "Elevated" })
    Corner(avatar, 15)
    if LocalPlayer then
        task.spawn(function()
            local ok, image = pcall(function()
                return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
            end)
            if ok and image then avatar.Image = image end
        end)
    end
    local playerName = Text({
        Position = UDim2.new(0, 42, 0.5, -16),
        Size = UDim2.new(1, -42, 0, 17),
        Text = LocalPlayer and LocalPlayer.DisplayName or "Player",
        TextSize = 13,
        Weight = "Medium",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = profile,
    })
    local footerLabel = Text({
        Position = UDim2.new(0, 42, 0.5, 2),
        Size = UDim2.new(1, -42, 0, 15),
        Text = Window.Footer ~= "" and Window.Footer or ("@" .. (LocalPlayer and LocalPlayer.Name or "player")),
        TextSize = 12,
        Color = "TextFaint",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = profile,
    })
    if info.ShowProfile == false then
        avatar.Visible = false
        playerName.Visible = false
        footerLabel.Position = UDim2.new(0, 0, 0.5, -8)
        footerLabel.Size = UDim2.new(1, 0, 0, 16)
    end

    -- Content pane ----------------------------------------------------------------------------------
    local content = Box({
        Name = "Content",
        Position = UDim2.fromOffset(SIDEBAR_WIDTH, 0),
        Size = UDim2.new(1, -SIDEBAR_WIDTH, 1, 0),
        Parent = root,
    })

    local header = Box({ Name = "Header", Size = UDim2.new(1, 0, 0, HEADER_HEIGHT), Parent = content })
    Padding(header, 0, 16, 0, 20)
    local headerRule = Create("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, -20, 1, 0),
        Size = UDim2.new(1, 36, 0, 1),
        BorderSizePixel = 0,
        Parent = header,
    })
    Theme.Bind(headerRule, { BackgroundColor3 = "Border" })

    local tabTitle = Text({
        Position = UDim2.new(0, 0, 0.5, -18),
        Size = UDim2.new(1, -260, 0, 20),
        Text = "",
        TextSize = 17,
        Weight = "SemiBold",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = header,
    })
    local tabDescription = Text({
        Position = UDim2.new(0, 0, 0.5, 3),
        Size = UDim2.new(1, -260, 0, 16),
        Text = "",
        TextSize = 13,
        Color = "TextMuted",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = header,
    })

    -- Window controls: minimise to hide. Built right to left.
    local controls = Box({
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(250, 30),
        Parent = header,
    })
    local closeButton = Create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(30, 30),
        BorderSizePixel = 0,
        Parent = controls,
    })
    Corner(closeButton, 7)
    local minimiseBar = Create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(10, 2),
        BorderSizePixel = 0,
        Parent = closeButton,
    })
    Corner(minimiseBar, 1)
    Theme.Bind(minimiseBar, { BackgroundColor3 = "TextMuted" })
    local closeHit = Hitbox(closeButton)
    U.HoverFill(closeButton, closeHit, { "Background", "Elevated", "Hover" })
    closeHit.MouseButton1Click:Connect(function() Library:Toggle(false) end)
    Tooltip.Attach(closeHit, function()
        local key = Library.ToggleKeybind
        local name = key and (typeof(key) == "EnumItem" and key.Name or key.Value) or nil
        return name and ("Hide  ·  " .. tostring(name)) or "Hide"
    end)

    -- Search: filters the current tab's elements by their label.
    local search = Create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -38, 0.5, 0),
        Size = UDim2.fromOffset(196, 30),
        BorderSizePixel = 0,
        Parent = controls,
    })
    Theme.Bind(search, { BackgroundColor3 = "Elevated" })
    Corner(search, 7)
    local searchStroke = Stroke(search, "Border")
    -- Magnifier drawn from a ring and a short handle.
    local lens = Box({ Position = UDim2.fromOffset(10, 8), Size = UDim2.fromOffset(14, 14), Parent = search })
    local ring = Box({ Size = UDim2.fromOffset(10, 10), Parent = lens })
    Corner(ring, 5)
    local ringStroke = Create("UIStroke", { Thickness = 1.5, Parent = ring })
    Theme.Bind(ringStroke, { Color = "TextFaint" })
    local handle = Create("Frame", {
        Position = UDim2.fromOffset(8, 10),
        Size = UDim2.fromOffset(5, 1.5),
        Rotation = 45,
        BorderSizePixel = 0,
        Parent = lens,
    })
    Theme.Bind(handle, { BackgroundColor3 = "TextFaint" })
    local searchBox = Text({
        Class = "TextBox",
        Position = UDim2.fromOffset(30, 0),
        Size = UDim2.new(1, -38, 1, 0),
        Text = "",
        PlaceholderText = "Search",
        ClearTextOnFocus = false,
        TextSize = 13,
        Parent = search,
    })
    Theme.Bind(searchBox, { PlaceholderColor3 = "TextFaint" })
    searchBox.Focused:Connect(function() Theme.Bind(searchStroke, { Color = "Accent" }) end)
    searchBox.FocusLost:Connect(function() Theme.Bind(searchStroke, { Color = "Border" }) end)
    searchBox:GetPropertyChangedSignal("Text"):Connect(function()
        if Window.ActiveTab then Window.ActiveTab:ApplySearch(searchBox.Text) end
    end)

    local pages = Box({
        Name = "Pages",
        Position = UDim2.fromOffset(0, HEADER_HEIGHT),
        Size = UDim2.new(1, 0, 1, -HEADER_HEIGHT),
        ClipsDescendants = true,
        Parent = content,
    })

    -- Resize grip in the bottom-right corner: three dots on a diagonal.
    local grip = Box({
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -4, 1, -4),
        Size = UDim2.fromOffset(14, 14),
        ZIndex = 5,
        Parent = root,
    })
    for index, offset in ipairs({ { 10, 4 }, { 10, 10 }, { 4, 10 } }) do
        local dot = Create("Frame", {
            Position = UDim2.fromOffset(offset[1] - 1, offset[2] - 1),
            Size = UDim2.fromOffset(2, 2),
            BorderSizePixel = 0,
            ZIndex = 5,
            Name = "Dot" .. index,
            Parent = grip,
        })
        Corner(dot, 1)
        Theme.Bind(dot, { BackgroundColor3 = "TextFaint" })
    end
    local gripHit = Hitbox(grip, 6)

    -- Dragging (brand area and header) and resizing --------------------------------------------------
    U.Draggable(root, Hitbox(brand, 2))
    local headerHit = Hitbox(header, 0)
    headerHit.Size = UDim2.new(1, -260, 1, 0)
    U.Draggable(root, headerHit)

    do
        local resizing, startPoint, startSize
        gripHit.InputBegan:Connect(function(input)
            if not U.IsPointer(input) then return end
            resizing = true
            startPoint = Vector2.new(input.Position.X, input.Position.Y)
            startSize = root.AbsoluteSize / Library.DPIScale
        end)
        U.Connect(UserInputService.InputChanged, function(input)
            if not resizing or not U.IsMove(input) then return end
            local delta = (Vector2.new(input.Position.X, input.Position.Y) - startPoint) / Library.DPIScale
            local w = math.max(MIN_SIZE.X, startSize.X + delta.X)
            local h = math.max(MIN_SIZE.Y, startSize.Y + delta.Y)
            root.Size = UDim2.fromOffset(math.floor(w), math.floor(h))
        end)
        U.Connect(UserInputService.InputEnded, function(input)
            if U.IsPointer(input) then resizing = false end
        end)
    end
    if info.Resizable == false then grip.Visible = false end

    Window.Root, Window.Sidebar, Window.TabList, Window.Pages = root, sidebar, tabList, pages
    Window.SearchBox = searchBox
    Window._Labels = {
        Title = titleLabel, Brand = brandLabel, Footer = footerLabel, Mark = markLetter,
        TabTitle = tabTitle, TabDescription = tabDescription,
    }
    Window._Corner = rootCorner
    Window._PopScale = popScale

    -- Window API -------------------------------------------------------------------------------------
    function Window:SetTitle(text)
        self.Title = tostring(text)
        titleLabel.Text = self.Title
        markLetter.Text = string.upper(string.sub(self.Title, 1, 1))
    end

    function Window:SetFooter(text)
        self.Footer = tostring(text)
        footerLabel.Text = self.Footer
    end

    function Window:SetCornerRadius(value)
        rootCorner.CornerRadius = UDim.new(0, value)
    end

    function Window:SetAlwaysOnTop(value)
        ScreenGui.DisplayOrder = value and 9999 or 100
    end

    function Window:SetSize(value)
        root.Size = value
    end

    function Window:AddTab(name, icon, description)
        return Fable.NewTab(self, name, icon, description)
    end

    function Window:GetTabOrder()
        local order = {}
        for _, tab in ipairs(self.TabOrder) do table.insert(order, tab.Name) end
        return order
    end

    function Window:SetTabOrder(order)
        for index, name in ipairs(order) do
            local tab = self.Tabs[name]
            if tab then tab.Button.LayoutOrder = index end
        end
        table.sort(self.TabOrder, function(a, b) return a.Button.LayoutOrder < b.Button.LayoutOrder end)
        if self.OnTabOrderChanged then Library:SafeCallback(self.OnTabOrderChanged, self:GetTabOrder()) end
    end

    function Window:SelectTab(name)
        local tab = typeof(name) == "table" and name or self.Tabs[name]
        if tab then tab:Show() end
    end

    function Window:_setVisible(visible)
        Fable.Popup.Close()
        Fable.Tooltip.Frame.Visible = false
        if visible then
            root.Visible = true
            popScale.Scale = 0.97
            U.Tween(popScale, { Scale = 1 }, "Base")
        else
            local tween = U.Tween(popScale, { Scale = 0.97 }, "Fast")
            tween.Completed:Connect(function()
                if not Library.Toggled then root.Visible = false end
            end)
        end
        if Fable.MobileButton then Fable.MobileButton.Visible = not visible end
    end

    function Window:_rescale()
        local scale = Library.DPIScale
        Fable.WindowScale.Scale, Fable.OverlayScale.Scale, Fable.NotifyScale.Scale = scale, scale, scale
    end

    -- Header text follows the active tab.
    function Window:_showHeader(tab)
        tabTitle.Text = tab.Name
        tabDescription.Text = tab.Description or ""
        tabTitle.Position = (tab.Description and tab.Description ~= "") and UDim2.new(0, 0, 0.5, -18) or UDim2.new(0, 0, 0.5, -10)
    end

    if self.IsMobile then Fable.CreateMobileButton() end

    -- The toggle keybind. Library.ToggleKeybind can be swapped for a KeyPicker (Options.MenuKeybind)
    -- the Obsidian way; either form is honoured.
    self.ToggleKeybind = info.ToggleKeybind or Enum.KeyCode.RightControl
    U.Connect(UserInputService.InputBegan, function(input, processed)
        if Library.Unloaded then return end
        local bind = Library.ToggleKeybind
        local keyName
        if typeof(bind) == "EnumItem" then
            keyName = bind.Name
        elseif typeof(bind) == "table" then
            keyName = bind.Value
        end
        if not keyName or keyName == "None" then return end
        if processed and UserInputService:GetFocusedTextBox() then return end
        if Fable.KeyMatches(input, keyName) then Library:Toggle() end
    end)

    if info.AutoShow ~= false then
        task.defer(function() Library:Toggle(true) end)
    end
    return Window
end

-- A floating round button for touch devices: tap to open the window, drag to move.
function Fable.CreateMobileButton()
    if Fable.MobileButton then return end
    local button = Create("TextButton", {
        Name = "FableToggle",
        Position = UDim2.fromOffset(18, 90),
        Size = UDim2.fromOffset(46, 46),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 90,
        Visible = false,
        Parent = Fable.OverlayLayer,
    })
    Theme.Bind(button, { BackgroundColor3 = "Accent" })
    Corner(button, 23)
    Stroke(button, "AccentHover", 1, 0.4)
    local letter = Text({
        Size = UDim2.fromScale(1, 1),
        Text = string.upper(string.sub(Library.Window and Library.Window.Title or "F", 1, 1)),
        TextSize = 18,
        Weight = "Bold",
        Color = "OnAccent",
        TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 91,
        Parent = button,
    })
    local moved = false
    local startPoint
    button.InputBegan:Connect(function(input)
        if U.IsPointer(input) then
            moved = false
            startPoint = Vector2.new(input.Position.X, input.Position.Y)
        end
    end)
    button.InputChanged:Connect(function(input)
        if startPoint and U.IsMove(input) then
            if (Vector2.new(input.Position.X, input.Position.Y) - startPoint).Magnitude > 6 then moved = true end
        end
    end)
    U.Draggable(button, button)
    button.MouseButton1Click:Connect(function()
        if not moved then Library:Toggle(true) end
    end)
    Fable.MobileButton = button
    Fable.MobileLetter = letter
end
