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

-- One grid for the sidebar: icons, the brand mark and the avatar sit in a column 16 px from the left
-- edge, 26 px wide; every text label in the sidebar starts at 52 px. Brand, header and profile rows are
-- all 64 px, so the brand and the page title share one axis.
local SIDEBAR_WIDTH = 208
local HEADER_HEIGHT = 64
local MARK = 26
local MIN_SIZE = Vector2.new(640, 400)

-- The Fable wordmark (a trimmed 640x139 PNG). Fetched once into the executor's workspace and loaded
-- with getcustomasset; Fable.LogoAsset caches the resulting content id for every later use.
local LOGO_URL = "https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/assets/fable-logo.png"
local LOGO_PATH = "FableUI/assets/fable-logo.png"
local LOGO_HEIGHT = 24
local LOGO_WIDTH = math.floor(LOGO_HEIGHT * 640 / 139 + 0.5)

local function customAsset()
    if typeof(getcustomasset) == "function" then return getcustomasset end
    if typeof(getsynasset) == "function" then return getsynasset end
    return nil
end

function Fable.LogoId(image)
    if typeof(image) == "number" then return "rbxassetid://" .. tostring(image) end
    image = tostring(image)
    if tonumber(image) then return "rbxassetid://" .. image end
    return image
end

function Fable.LogoCached()
    if not customAsset() or typeof(isfile) ~= "function" then return false end
    local ok, exists = pcall(isfile, LOGO_PATH)
    return ok and exists == true
end

-- Returns the logo's content id, or nil when this executor can't load custom images. Yields on the
-- first run while the PNG downloads.
function Fable.FetchLogo()
    if Fable.LogoAsset then return Fable.LogoAsset end
    local toAsset = customAsset()
    if not toAsset or typeof(writefile) ~= "function" then return nil end
    local ok, asset = pcall(function()
        local cached = false
        if typeof(isfile) == "function" then cached = isfile(LOGO_PATH) end
        if not cached then
            local data = game:HttpGet(LOGO_URL)
            if typeof(data) ~= "string" or #data < 64 or string.sub(data, 2, 4) ~= "PNG" then
                error("logo download did not return a PNG")
            end
            if typeof(makefolder) == "function" then
                for _, folder in ipairs({ "FableUI", "FableUI/assets" }) do
                    if typeof(isfolder) ~= "function" or not isfolder(folder) then pcall(makefolder, folder) end
                end
            end
            writefile(LOGO_PATH, data)
        end
        return toAsset(LOGO_PATH)
    end)
    if ok and typeof(asset) == "string" and asset ~= "" then
        Fable.LogoAsset = asset
        return asset
    end
    return nil
end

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
    -- The sidebar has no fill of its own: it sits on the window background, and a single hairline
    -- separates it from the content pane. Groupboxes (Surface) then read as the raised layer.
    local sidebar = Create("Frame", {
        Name = "Sidebar",
        Size = UDim2.new(0, SIDEBAR_WIDTH, 1, 0),
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        Parent = root,
    })
    local divider = Create("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, 1, 1, 0),
        BorderSizePixel = 0,
        Parent = sidebar,
    })
    Theme.Bind(divider, { BackgroundColor3 = "Border" })

    -- Brand: the Fable wordmark alone, vertically centred in the 64 px row and lined up with the tab
    -- icon tiles below it. Until the image is ready (or if it can't load) the window title stands in,
    -- so the corner is never blank.
    local brand = Box({ Name = "Brand", Size = UDim2.new(1, 0, 0, HEADER_HEIGHT), Parent = sidebar })
    Padding(brand, 0, 16, 0, 16)
    local logoImage = Create("ImageLabel", {
        Name = "Logo",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 2, 0.5, 0),
        Size = UDim2.fromOffset(LOGO_WIDTH, LOGO_HEIGHT),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Image = "",
        ScaleType = Enum.ScaleType.Fit,
        Visible = false,
        Parent = brand,
    })
    local titleLabel = Text({
        Position = UDim2.new(0, 2, 0.5, -10),
        Size = UDim2.new(1, -2, 0, 20),
        Text = Window.Title,
        TextSize = 16,
        Weight = "SemiBold",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = brand,
    })
    Window._LogoTargets = {}
    local function showLogo(image)
        Window.Logo = image
        local has = typeof(image) == "string" and image ~= ""
        logoImage.Image = has and image or ""
        logoImage.Visible = has
        titleLabel.Visible = not has
        for _, fn in ipairs(Window._LogoTargets) do fn(has and image or nil) end
    end
    Window._ShowLogo = showLogo
    if info.Logo ~= nil and info.Logo ~= "" then
        showLogo(info.Logo ~= false and Fable.LogoId(info.Logo) or nil)
    elseif Fable.LogoAsset or Fable.LogoCached() then
        showLogo(Fable.FetchLogo())
    else
        task.spawn(function()
            local asset = Fable.FetchLogo()
            if asset and not Window._LogoOverridden and not Library.Unloaded then showLogo(asset) end
        end)
    end

    local tabList = Create("ScrollingFrame", {
        Name = "Tabs",
        Position = UDim2.fromOffset(0, HEADER_HEIGHT),
        Size = UDim2.new(1, 0, 1, -HEADER_HEIGHT * 2),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 0,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Parent = sidebar,
    })
    Padding(tabList, 4, 10, 8, 10)
    List(tabList, 2)

    -- Footer: the game being played, its icon on the left, the game's name, and the script's footer
    -- text as a faint second line when there is one.
    local profile = Box({
        Name = "Profile",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
        Parent = sidebar,
    })
    local profileRule = Create("Frame", { Size = UDim2.new(1, -1, 0, 1), BorderSizePixel = 0, Parent = profile })
    Theme.Bind(profileRule, { BackgroundColor3 = "Border" })
    Padding(profile, 0, 16, 0, 16)
    local avatar = Create("ImageLabel", {
        Name = "GameIcon",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(MARK, MARK),
        BorderSizePixel = 0,
        Image = "",
        ScaleType = Enum.ScaleType.Crop,
        Parent = profile,
    })
    Theme.Bind(avatar, { BackgroundColor3 = "Elevated" })
    Corner(avatar, 7)
    Stroke(avatar, "Border")
    local universe = 0
    pcall(function() universe = game.GameId end)
    if typeof(universe) == "number" and universe > 0 then
        avatar.Image = "rbxthumb://type=GameIcon&id=" .. tostring(universe) .. "&w=150&h=150"
    elseif LocalPlayer then
        task.spawn(function()
            local ok, image = pcall(function()
                return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
            end)
            if ok and image then avatar.Image = image end
        end)
    end
    local fallbackName = "Roblox"
    pcall(function()
        if typeof(game.Name) == "string" and game.Name ~= "" then fallbackName = game.Name end
    end)
    Window.GameName = fallbackName
    local playerName = Text({
        Name = "GameName",
        Position = UDim2.new(0, MARK + 10, 0.5, -17),
        Size = UDim2.new(1, -(MARK + 10), 0, 17),
        Text = fallbackName,
        TextSize = 13,
        Weight = "Medium",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = profile,
    })
    local footerLabel = Text({
        Position = UDim2.new(0, MARK + 10, 0.5, 1),
        Size = UDim2.new(1, -(MARK + 10), 0, 15),
        Text = Window.Footer,
        TextSize = 12,
        Color = "TextFaint",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = profile,
    })
    local showIcon = info.ShowProfile ~= false
    local function layoutFooter()
        local left = showIcon and (MARK + 10) or 0
        local twoLines = Window.Footer ~= ""
        footerLabel.Visible = twoLines
        playerName.Position = UDim2.new(0, left, 0.5, twoLines and -17 or -9)
        playerName.Size = UDim2.new(1, -left, 0, 17)
        footerLabel.Position = UDim2.new(0, left, 0.5, 1)
        footerLabel.Size = UDim2.new(1, -left, 0, 15)
    end
    avatar.Visible = showIcon
    layoutFooter()
    task.spawn(function()
        local ok, product = pcall(function()
            return cloneref(game:GetService("MarketplaceService")):GetProductInfo(game.PlaceId)
        end)
        if ok and typeof(product) == "table" and typeof(product.Name) == "string" and product.Name ~= "" then
            Window.GameName = product.Name
            playerName.Text = product.Name
        end
    end)

    -- Content pane ----------------------------------------------------------------------------------
    local content = Box({
        Name = "Content",
        Position = UDim2.fromOffset(SIDEBAR_WIDTH, 0),
        Size = UDim2.new(1, -SIDEBAR_WIDTH, 1, 0),
        Parent = root,
    })

    local header = Box({ Name = "Header", Size = UDim2.new(1, 0, 0, HEADER_HEIGHT), Parent = content })
    -- Same 16 px inset as the page padding, so the title lines up with the groupboxes below it.
    Padding(header, 0, 16, 0, 16)
    local headerRule = Create("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, -16, 1, 0),
        Size = UDim2.new(1, 32, 0, 1),
        BorderSizePixel = 0,
        Parent = header,
    })
    Theme.Bind(headerRule, { BackgroundColor3 = "Border" })

    local tabTitle = Text({
        Position = UDim2.new(0, 0, 0.5, -19),
        Size = UDim2.new(1, -260, 0, 20),
        Text = "",
        TextSize = 16,
        Weight = "SemiBold",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = header,
    })
    local tabDescription = Text({
        Position = UDim2.new(0, 0, 0.5, 2),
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
    local closeStroke = Stroke(closeButton, "Border", 1, 1)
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
    closeHit.MouseEnter:Connect(function()
        Tween(closeStroke, { Transparency = 0 }, "Fast")
        Theme.Bind(minimiseBar, { BackgroundColor3 = "Text" })
    end)
    closeHit.MouseLeave:Connect(function()
        Tween(closeStroke, { Transparency = 1 }, "Fast")
        Theme.Bind(minimiseBar, { BackgroundColor3 = "TextMuted" })
    end)
    closeHit.MouseButton1Click:Connect(function() Window:Minimize() end)
    Tooltip.Attach(closeHit, function() return "Minimise" end)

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
    local searchIcon = Fable.ResolveIcon("search")
    if searchIcon then
        local lensImage = Create("ImageLabel", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 10, 0.5, 0),
            Size = UDim2.fromOffset(14, 14),
            BackgroundTransparency = 1,
            Parent = search,
        })
        Fable.ApplyIcon(lensImage, searchIcon)
        Theme.Bind(lensImage, { ImageColor3 = "TextFaint" })
    else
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
    end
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
    local searchHovered = false
    local function paintSearch()
        local token = searchBox:IsFocused() and "Accent" or (searchHovered and "BorderStrong" or "Border")
        Theme.Bind(searchStroke, { Color = token })
    end
    search.MouseEnter:Connect(function() searchHovered = true paintSearch() end)
    search.MouseLeave:Connect(function() searchHovered = false paintSearch() end)
    searchBox.Focused:Connect(paintSearch)
    searchBox.FocusLost:Connect(paintSearch)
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

    -- Minimise: the window folds into a small floating pill that carries the logo ---------------------
    -- Sequence: a veil in the window's own colour fades the content out, a plain capsule then morphs
    -- from the window's rectangle into the pill (size, corner, fill and shadow together), and the pill
    -- takes its place. Restoring plays the same steps backwards.
    local PILL_W, PILL_H = 168, 44
    local PILL_LOGO_H = 20
    local PILL_LOGO_W = math.floor(PILL_LOGO_H * 640 / 139 + 0.5)
    local MORPH = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
    local VEIL_IN = TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local VEIL_OUT = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local MARK_IN = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, 0.1)
    local MARK_OUT = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

    local veil = Create("Frame", {
        Name = "Veil",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 60,
        Visible = false,
        Parent = root,
    })
    Theme.Bind(veil, { BackgroundColor3 = "Background" })
    local veilCorner = Corner(veil, radius)

    -- A capsule: a shadow behind a filled, stroked face, as siblings so the shadow never tints the fill.
    local function capsule(zindex)
        local holder = Box({ ZIndex = zindex, Parent = Fable.WindowLayer })
        local shadow = U.Shadow(holder, 20, zindex)
        local face = Create("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ZIndex = zindex + 1, Parent = holder })
        local corner = Corner(face, PILL_H / 2)
        local stroke = Stroke(face, "Border")
        return holder, face, shadow, corner, stroke
    end

    -- The logo (or the title, when there is no logo) centred in a capsule face.
    local function pillMark(face, zindex)
        if Window.Logo then
            local image = Create("ImageLabel", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(PILL_LOGO_W, PILL_LOGO_H),
                BackgroundTransparency = 1,
                Image = Window.Logo,
                ScaleType = Enum.ScaleType.Fit,
                ZIndex = zindex,
                Parent = face,
            })
            return image, "ImageTransparency"
        end
        local label = Text({
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(PILL_W - 64, 20),
            Text = Window.Title,
            TextSize = 14,
            Weight = "SemiBold",
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = zindex,
            Parent = face,
        })
        return label, "TextTransparency"
    end

    -- The pill itself. Anchored at its centre so it pops in and out around its middle.
    local pillHolder, pillFace, _, _, pillStroke = capsule(20)
    pillHolder.Name = "Pill"
    pillHolder.AnchorPoint = Vector2.new(0.5, 0.5)
    pillHolder.Size = UDim2.fromOffset(PILL_W, PILL_H)
    pillHolder.Visible = false
    Theme.Bind(pillFace, { BackgroundColor3 = "Surface" })
    local pillScale = Create("UIScale", { Scale = 1, Parent = pillHolder })
    local pillMarkHolder = Box({ Size = UDim2.fromScale(1, 1), ZIndex = 22, Parent = pillFace })
    local pillMarkObject, pillMarkProp
    local function buildPillMark()
        if pillMarkObject then pillMarkObject:Destroy() end
        pillMarkObject, pillMarkProp = pillMark(pillMarkHolder, 22)
    end
    buildPillMark()
    table.insert(Window._LogoTargets, function() buildPillMark() end)

    -- Restore affordance on the right: a small expand glyph.
    local expandIcon
    local expandResolved = Fable.ResolveIcon("maximize-2")
    if expandResolved then
        expandIcon = Create("ImageLabel", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -15, 0.5, 0),
            Size = UDim2.fromOffset(13, 13),
            BackgroundTransparency = 1,
            ZIndex = 22,
            Parent = pillFace,
        })
        Fable.ApplyIcon(expandIcon, expandResolved)
        Theme.Bind(expandIcon, { ImageColor3 = "TextFaint" })
    else
        local chevron = U.Chevron(pillFace, 7, "TextFaint")
        chevron.AnchorPoint = Vector2.new(1, 0.5)
        chevron.Position = UDim2.new(1, -14, 0.5, 0)
        chevron.Rotation = 180
        chevron.ZIndex = 22
        for _, bar in ipairs(chevron:GetChildren()) do
            if bar:IsA("GuiObject") then bar.ZIndex = 22 end
        end
    end
    local pillHit = Hitbox(pillFace, 25)
    pillHit.Name = "PillHit"

    local pillHovered = false
    local function paintPill()
        Theme.Bind(pillStroke, { Color = pillHovered and "BorderStrong" or "Border" })
        Theme.Bind(pillFace, { BackgroundColor3 = pillHovered and "Elevated" or "Surface" })
        if expandIcon then Theme.Bind(expandIcon, { ImageColor3 = pillHovered and "Text" or "TextFaint" }) end
    end
    pillHit.MouseEnter:Connect(function() pillHovered = true paintPill() end)
    pillHit.MouseLeave:Connect(function() pillHovered = false paintPill() end)

    -- Drag to move; a press that barely moves is a click and restores the window.
    local pillMoved = false
    local pressPosition
    pillHit.InputBegan:Connect(function(input)
        if U.IsPointer(input) then pressPosition = pillHolder.Position end
    end)
    U.Draggable(pillHolder, pillHit)
    pillHit.MouseButton1Click:Connect(function()
        local now = pillHolder.Position
        if pressPosition and (math.abs(now.X.Offset - pressPosition.X.Offset) > 3 or math.abs(now.Y.Offset - pressPosition.Y.Offset) > 3) then
            pillMoved = true
            return
        end
        Window:Restore()
    end)

    local function layerSize()
        local viewport = Fable.WindowLayer.AbsoluteSize
        if viewport.X <= 0 then
            local camera = workspace.CurrentCamera
            viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
        end
        return viewport / Library.DPIScale
    end

    local function windowRect()
        local layer = layerSize()
        local p, s = root.Position, root.Size
        return {
            X = math.floor(p.X.Scale * layer.X + p.X.Offset), Y = math.floor(p.Y.Scale * layer.Y + p.Y.Offset),
            W = math.floor(s.X.Scale * layer.X + s.X.Offset), H = math.floor(s.Y.Scale * layer.Y + s.Y.Offset),
            Fill = "Background", Radius = rootCorner.CornerRadius.Offset, Spread = 34,
        }
    end

    local function pillRect()
        local p = pillHolder.Position
        return {
            X = p.X.Offset - PILL_W / 2, Y = p.Y.Offset - PILL_H / 2, W = PILL_W, H = PILL_H,
            Fill = "Surface", Radius = PILL_H / 2, Spread = 20,
        }
    end

    -- First minimise: the pill sits centred on the window's top edge. After that it stays wherever it
    -- was dragged, kept on screen.
    local function placePill(win)
        local layer = layerSize()
        local x, y
        if pillMoved then
            x, y = pillHolder.Position.X.Offset - PILL_W / 2, pillHolder.Position.Y.Offset - PILL_H / 2
        else
            x, y = win.X + math.floor((win.W - PILL_W) / 2), win.Y
        end
        x = math.floor(math.clamp(x, 8, math.max(8, layer.X - PILL_W - 8)))
        y = math.floor(math.clamp(y, 8, math.max(8, layer.Y - PILL_H - 8)))
        pillHolder.Position = UDim2.fromOffset(x + PILL_W / 2, y + PILL_H / 2)
    end

    local animToken = 0
    local ghost
    local function clearGhost()
        if ghost then ghost:Destroy() ghost = nil end
    end

    -- Morphs a bare capsule from one rectangle to another, then calls done (unless superseded).
    local function morph(a, b, markIn, done)
        clearGhost()
        local token = animToken
        local holder, face, shadow, corner = capsule(18)
        holder.Name = "FableMorph"
        holder.Position = UDim2.fromOffset(a.X, a.Y)
        holder.Size = UDim2.fromOffset(a.W, a.H)
        face.BackgroundColor3 = Theme.Get(a.Fill)
        corner.CornerRadius = UDim.new(0, a.Radius)
        shadow.Size = UDim2.new(1, a.Spread * 2, 1, a.Spread * 2)
        ghost = holder
        local mark, prop = pillMark(face, 20)
        mark[prop] = markIn and 1 or 0
        U.Tween(mark, { [prop] = markIn and 0 or 1 }, markIn and MARK_IN or MARK_OUT)
        U.Tween(holder, { Position = UDim2.fromOffset(b.X, b.Y), Size = UDim2.fromOffset(b.W, b.H) }, MORPH)
        U.Tween(face, { BackgroundColor3 = Theme.Get(b.Fill) }, MORPH)
        U.Tween(corner, { CornerRadius = UDim.new(0, b.Radius) }, MORPH)
        local last = U.Tween(shadow, { Size = UDim2.new(1, b.Spread * 2, 1, b.Spread * 2) }, MORPH)
        last.Completed:Connect(function()
            if token == animToken then done() end
        end)
    end

    local function settleHidden()
        animToken = animToken + 1
        clearGhost()
        veil.Visible = false
        veil.BackgroundTransparency = 1
    end

    function Window:Minimize()
        if self.Minimized or Library.Unloaded then return end
        self.Minimized = true
        Fable.Popup.Close()
        Fable.Tooltip.Frame.Visible = false
        pcall(function() searchBox:ReleaseFocus() end)
        local from = windowRect()
        placePill(from)
        settleHidden()
        pillHovered = false
        paintPill()
        if not Library.Toggled then
            root.Visible = false
            pillHolder.Visible = false
            return
        end
        local token = animToken
        popScale.Scale = 1
        veil.Visible = true
        U.Tween(veil, { BackgroundTransparency = 0 }, VEIL_IN).Completed:Connect(function()
            if token ~= animToken then return end
            root.Visible = false
            veil.Visible = false
            veil.BackgroundTransparency = 1
            morph(from, pillRect(), true, function()
                pillScale.Scale = 1
                pillHolder.Visible = true
                clearGhost()
            end)
        end)
    end

    function Window:Restore()
        if not self.Minimized or Library.Unloaded then return end
        self.Minimized = false
        settleHidden()
        local from, to = pillRect(), windowRect()
        pillHolder.Visible = false
        root.Visible = false
        if not Library.Toggled then
            root.Visible = false
            return
        end
        local token = animToken
        morph(from, to, false, function()
            popScale.Scale = 1
            veil.BackgroundTransparency = 0
            veil.Visible = true
            root.Visible = true
            clearGhost()
            U.Tween(veil, { BackgroundTransparency = 1 }, VEIL_OUT).Completed:Connect(function()
                if token == animToken then veil.Visible = false end
            end)
        end)
    end

    function Window:IsMinimized()
        return self.Minimized == true
    end

    Window.Pill = pillHolder
    Window._PillHit = pillHit

    Window.Root, Window.Sidebar, Window.TabList, Window.Pages = root, sidebar, tabList, pages
    Window.SearchBox = searchBox
    Window._Labels = {
        Title = titleLabel, Footer = footerLabel, GameName = playerName, Logo = logoImage,
        TabTitle = tabTitle, TabDescription = tabDescription,
    }
    Window._Corner = rootCorner
    Window._PopScale = popScale

    -- Window API -------------------------------------------------------------------------------------
    function Window:SetTitle(text)
        self.Title = tostring(text)
        titleLabel.Text = self.Title
    end

    function Window:SetFooter(text)
        self.Footer = text and tostring(text) or ""
        footerLabel.Text = self.Footer
        layoutFooter()
    end

    -- Swaps the brand image: an rbxassetid, a number, a getcustomasset path, or false for the title text.
    function Window:SetLogo(image)
        self._LogoOverridden = true
        showLogo(image and Fable.LogoId(image) or nil)
    end

    function Window:SetCornerRadius(value)
        rootCorner.CornerRadius = UDim.new(0, value)
        veilCorner.CornerRadius = UDim.new(0, value)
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
        settleHidden()
        if self.Minimized then
            -- Minimised: the menu key shows and hides the pill instead of the window.
            root.Visible = false
            if visible then
                pillHolder.Visible = true
                pillScale.Scale = 0.94
                U.Tween(pillScale, { Scale = 1 }, "Base")
            else
                U.Tween(pillScale, { Scale = 0.94 }, "Fast").Completed:Connect(function()
                    if not Library.Toggled then pillHolder.Visible = false end
                end)
            end
        else
            pillHolder.Visible = false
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
        tabTitle.Position = (tab.Description and tab.Description ~= "") and UDim2.new(0, 0, 0.5, -19) or UDim2.new(0, 0, 0.5, -10)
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
