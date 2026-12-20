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

-- One grid for the sidebar: tab icon tiles and the game icon share one centre line 29 px from the left
-- edge, and every text label in the sidebar starts at 52 px. The brand block and the page header are
-- the same height, so their hairlines meet in one line across the whole window. The sidebar's visible
-- width is 207 px (its last pixel is the divider), and everything centred in it is laid out on that.
-- Layout constants live in one table: the library is a single chunk and Luau caps it at 200 locals.
local WC = {
    SIDEBAR_WIDTH = 208,
    SIDE_W = 207,
    HEADER_HEIGHT = 80,
    PROFILE_HEIGHT = 64,
    MARK = 30,
    TEXT_X = 52,
    DISCORD_TEXT = "discord.gg/fablehub",
    MIN_SIZE = Vector2.new(640, 400),
    -- The Fable wordmark (a trimmed 640x139 PNG). Fetched once into the executor's workspace and loaded
    -- with getcustomasset; Fable.LogoAsset caches the resulting content id for every later use.
    LOGO_URL = "https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/assets/fable-logo.png",
    LOGO_PATH = "FableUI/assets/fable-logo.png",
    -- 149 x 32 keeps the 640x139 aspect (Fit trims under a pixel) and leaves exactly 29 px on both sides.
    LOGO_WIDTH = 149,
    LOGO_HEIGHT = 32,
    -- Brand block: 14 px padding, logo, 6 px gap, the 14 px discord line, 14 px padding = 80 px.
    BRAND_PAD = 14,
    BRAND_GAP = 6,
    BRAND_LINE = 14,
    -- Window shadow: 30 px spread, dropped 10 px, so only a faint 20 px of it shows above the header.
    SHADOW_SPREAD = 30,
    SHADOW_DROP = 10,
}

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
    local ok, exists = pcall(isfile, WC.LOGO_PATH)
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
        if typeof(isfile) == "function" then cached = isfile(WC.LOGO_PATH) end
        if not cached then
            local data = game:HttpGet(WC.LOGO_URL)
            if typeof(data) ~= "string" or #data < 64 or string.sub(data, 2, 4) ~= "PNG" then
                error("logo download did not return a PNG")
            end
            if typeof(makefolder) == "function" then
                for _, folder in ipairs({ "FableUI", "FableUI/assets" }) do
                    if typeof(isfolder) ~= "function" or not isfolder(folder) then pcall(makefolder, folder) end
                end
            end
            writefile(WC.LOGO_PATH, data)
        end
        return toAsset(WC.LOGO_PATH)
    end)
    if ok and typeof(asset) == "string" and asset ~= "" then
        Fable.LogoAsset = asset
        return asset
    end
    return nil
end

-- Sets a themed property with a short tween instead of a jump, keeping the theme binding.
function Fable.TweenToken(instance, property, token, tweenInfo)
    local before = instance[property]
    Theme.Bind(instance, { [property] = token })
    instance[property] = before
    return U.Tween(instance, { [property] = Theme.Get(token) }, tweenInfo or U.Ease.Fast)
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
        Discord = info.Discord,
    }
    if Window.Discord == nil then Window.Discord = WC.DISCORD_TEXT end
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
    local rootStroke = Stroke(root, "Border")
    -- The shadow lives behind the window as a sibling in the window layer (a child would draw over the
    -- window's own fill) and follows its position, size, scale and visibility. It falls mostly below
    -- the window, so the top edge reads clean instead of carrying a dark band.
    local rootShadow = Fable.TrackShadow(root, Fable.WindowLayer, WC.SHADOW_SPREAD, 0, WC.SHADOW_DROP)
    local popScale = Create("UIScale", { Scale = 1, Parent = root })

    -- Liquid glass ------------------------------------------------------------------------------------
    -- Roblox can't blur what sits behind one frame, so the glass is built in layers: the window's fill is
    -- translucent (through a transparency gradient, so the open/close fade keeps working on the plain
    -- BackgroundTransparency), the sidebar half a step more solid; a soft light falls from the top edge;
    -- a 1 px specular line runs along the top just inside the rim, brightest left of centre; and the rim
    -- itself is lit from above (a gradient on the window's hairline). Behind it, a gentle BlurEffect in
    -- Lighting ("FableUIBlur") frosts the game while the window is open, fading with the window.
    -- CreateWindow{ Glass = false } keeps the solid window, GlassBlur = false skips the blur, and
    -- Library:SetGlass(enabled) switches it at any time. Everything lives in one table (local limit).
    local Glass = {
        Enabled = info.Glass ~= false,
        BlurEnabled = info.GlassBlur ~= false,
        BlurIn = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
        BlurOut = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        Token = 0, Fraction = -1, Gradients = {}, Fades = {},
    }
    Glass.Fill = Create("UIGradient", { Name = "Glass", Parent = root })
    Glass.Gradients[1] = Glass.Fill
    -- Light from above: white, fading out by just past mid-height. Under the sidebar and content.
    Glass.Sheen = Create("Frame", {
        Name = "GlassSheen",
        Size = UDim2.fromScale(1, 1),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 1,
        ZIndex = 0,
        Parent = root,
    })
    Glass.SheenCorner = Corner(Glass.Sheen, radius)
    Create("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.18, 0.55),
            NumberSequenceKeypoint.new(0.6, 1),
            NumberSequenceKeypoint.new(1, 1),
        }),
        Parent = Glass.Sheen,
    })
    -- The specular top edge: 1 px, inside the rim, between the rounded corners.
    Glass.Specular = Create("Frame", {
        Name = "GlassSpecular",
        Position = UDim2.fromOffset(radius, 0),
        Size = UDim2.new(1, -radius * 2, 0, 1),
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        ZIndex = 8,
        Parent = root,
    })
    Create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.22, 0.25),
            NumberSequenceKeypoint.new(0.42, 0),
            NumberSequenceKeypoint.new(0.75, 0.45),
            NumberSequenceKeypoint.new(1, 1),
        }),
        Parent = Glass.Specular,
    })
    -- The rim: the window's hairline, lit at the top and settling into the border colour below.
    Glass.Rim = Create("UIGradient", { Name = "GlassRim", Rotation = 90, Parent = rootStroke })

    -- Where the sidebar ends, as a share of the window's width (unscaled, so UIScale doesn't matter).
    function Glass.SidebarFraction()
        local width = root.Size.X.Offset
        if root.Size.X.Scale ~= 0 or width <= 0 then
            local scale = Library.DPIScale * popScale.Scale
            if root.AbsoluteSize.X > 0 and scale > 0 then width = root.AbsoluteSize.X / scale end
        end
        if width <= WC.SIDEBAR_WIDTH + 1 then return 0.3 end
        return WC.SIDEBAR_WIDTH / width
    end

    -- Transparency across the window: the sidebar, a hard step at its hairline, then the content.
    function Glass.FillSequence()
        local side = tonumber(Theme.Get("GlassSidebarTransparency")) or 0.08
        local main = tonumber(Theme.Get("GlassTransparency")) or 0.16
        local f = Glass.Fraction
        return NumberSequence.new({
            NumberSequenceKeypoint.new(0, side),
            NumberSequenceKeypoint.new(f, side),
            NumberSequenceKeypoint.new(math.min(f + 0.0005, 0.9999), main),
            NumberSequenceKeypoint.new(1, main),
        })
    end

    function Glass.Paint()
        local on = Glass.Enabled
        if Fable.PaintGlassBoxes then Fable.PaintGlassBoxes(on) end
        Glass.Fraction = Glass.SidebarFraction()
        local sequence = Glass.FillSequence()
        for _, gradient in ipairs(Glass.Gradients) do
            gradient.Enabled = on
            if on then gradient.Transparency = sequence end
        end
        Glass.Sheen.Visible = on
        Glass.Specular.Visible = on
        Glass.Rim.Enabled = on
        if on then
            Glass.Sheen.BackgroundTransparency = tonumber(Theme.Get("GlassSheenTransparency")) or 0.95
            Glass.Specular.BackgroundColor3 = Theme.Get("GlassHighlight")
            Glass.Specular.BackgroundTransparency = tonumber(Theme.Get("GlassHighlightTransparency")) or 0.6
            -- The stroke's colour is multiplied by the gradient, so it goes white and the gradient carries it.
            Theme.Unbind(rootStroke, "Color")
            rootStroke.Color = Color3.new(1, 1, 1)
            Glass.Rim.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Theme.Get("GlassRim")),
                ColorSequenceKeypoint.new(0.35, Theme.Get("Border")),
                ColorSequenceKeypoint.new(1, Theme.Get("Border")),
            })
        else
            Theme.Bind(rootStroke, { Color = "Border" })
        end
        -- A solid shadow would show through the glass as a dark film; under glass it stays lighter.
        if rootShadow then
            local hidden = rootShadow.ImageTransparency >= 1
            Glass.ShadowToken = on and "GlassShadowTransparency" or "ShadowTransparency"
            Theme.Bind(rootShadow, { ImageTransparency = Glass.ShadowToken })
            if hidden then rootShadow.ImageTransparency = 1 end
        end
        -- The game name's soft edges fade from the sidebar's own glass, not from a solid fill.
        local side = on and (tonumber(Theme.Get("GlassSidebarTransparency")) or 0) or 0
        for _, fade in ipairs(Glass.Fades) do
            fade[1].Transparency = fade[2] and NumberSequence.new(1, side) or NumberSequence.new(side, 1)
        end
    end

    function Glass.Refit()
        local fraction = Glass.SidebarFraction()
        if Glass.Enabled and math.abs(fraction - Glass.Fraction) > 0.0004 then
            Glass.Fraction = fraction
            local sequence = Glass.FillSequence()
            for _, gradient in ipairs(Glass.Gradients) do gradient.Transparency = sequence end
        end
    end
    root:GetPropertyChangedSignal("Size"):Connect(Glass.Refit)
    root:GetPropertyChangedSignal("AbsoluteSize"):Connect(Glass.Refit)

    -- The resting shadow transparency for the current glass state.
    function Glass.ShadowRest()
        return Theme.Get(Glass.ShadowToken or "ShadowTransparency")
    end

    -- The frosted game view behind the window. Created on open, faded out and removed on close,
    -- minimise and Unload; never touches any blur the game itself uses.
    function Glass.SetBlur(on)
        local want = on and Glass.Enabled and Glass.BlurEnabled and not Library.Unloaded
        Glass.Token = Glass.Token + 1
        local token = Glass.Token
        local effect = Glass.Effect
        if effect and effect.Parent == nil then effect, Glass.Effect = nil, nil end
        if want then
            if not effect then
                local ok, created = pcall(function()
                    Glass.Lighting = Glass.Lighting or cloneref(game:GetService("Lighting"))
                    local blur = Instance.new("BlurEffect")
                    blur.Name = "FableUIBlur"
                    blur.Size = 0
                    blur.Parent = Glass.Lighting
                    return blur
                end)
                if not ok or not created then return end
                effect = created
                Glass.Effect = effect
            end
            U.Tween(effect, { Size = tonumber(Theme.Get("GlassBlurSize")) or 12 }, Glass.BlurIn)
        elseif effect then
            U.Tween(effect, { Size = 0 }, Glass.BlurOut).Completed:Connect(function()
                if token == Glass.Token and Glass.Effect == effect then
                    Glass.Effect = nil
                    pcall(function() effect:Destroy() end)
                end
            end)
        end
    end
    function Glass.DropBlur()
        Glass.Token = Glass.Token + 1
        if Glass.Effect then pcall(function() Glass.Effect:Destroy() end) end
        Glass.Effect = nil
    end
    Library:OnUnload(Glass.DropBlur)
    Theme.OnRefresh(function() Glass.Paint() end)
    Window._Glass = Glass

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
        -- Centred on the screen, but never with its header under Roblox's top bar: when centring would
        -- reach into the bar, the window is centred in the space below it instead (or pinned just under
        -- it on a screen too short for the whole window), so the header and its drag handle stay usable.
        local top = math.ceil(Fable.TopInset() / self.DPIScale)
        local y = math.floor((viewport.Y - h) / 2)
        if y < top + 8 then y = top + math.max(0, math.floor((viewport.Y - top - h) / 2)) end
        root.Position = UDim2.fromOffset(math.floor((viewport.X - w) / 2), y)
    end

    -- Sidebar ---------------------------------------------------------------------------------------
    -- The sidebar has no fill of its own: it sits on the window background, and a single hairline
    -- separates it from the content pane. Groupboxes (Surface) then read as the raised layer.
    local sidebar = Create("Frame", {
        Name = "Sidebar",
        Size = UDim2.new(0, WC.SIDEBAR_WIDTH, 1, 0),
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

    -- Brand: the Fable wordmark centred in the sidebar with "discord.gg/fablehub" centred under it, and
    -- a hairline below that lines up with the page header's. Until the image is ready (or if it can't
    -- load) the window title stands in, centred in the logo's place, so the corner is never blank.
    local function discordText()
        local value = Window.Discord
        if value == false or value == nil then return nil end
        value = tostring(value)
        return value ~= "" and value or nil
    end

    local brand = Box({ Name = "Brand", Size = UDim2.fromOffset(WC.SIDE_W, WC.HEADER_HEIGHT), Parent = sidebar })
    local brandRule = Create("Frame", {
        Name = "Rule",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 1),
        BorderSizePixel = 0,
        Parent = brand,
    })
    Theme.Bind(brandRule, { BackgroundColor3 = "Border" })
    -- Anchored at its centre so the hover scale grows evenly; (207 - 149) / 2 = 29 px each side.
    local logoImage = Create("ImageLabel", {
        Name = "Logo",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, WC.BRAND_PAD + WC.LOGO_HEIGHT / 2),
        Size = UDim2.fromOffset(WC.LOGO_WIDTH, WC.LOGO_HEIGHT),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Image = "",
        ScaleType = Enum.ScaleType.Fit,
        Visible = false,
        Parent = brand,
    })
    local titleLabel = Text({
        Name = "Title",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, WC.BRAND_PAD + WC.LOGO_HEIGHT / 2),
        Size = UDim2.new(1, -32, 0, 22),
        Text = Window.Title,
        TextSize = 17,
        Weight = "Bold",
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = brand,
    })
    local brandDiscord = Text({
        Name = "Discord",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, WC.BRAND_PAD + WC.LOGO_HEIGHT + WC.BRAND_GAP),
        Size = UDim2.new(1, -32, 0, WC.BRAND_LINE),
        Text = "",
        TextSize = 11,
        Weight = "Bold",
        Color = "TextMuted",
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = brand,
    })
    -- With no discord line the mark sits in the middle of the block.
    local function layoutBrand()
        local text = discordText()
        brandDiscord.Text = text or ""
        brandDiscord.Visible = text ~= nil
        local y = text and (WC.BRAND_PAD + WC.LOGO_HEIGHT / 2) or (WC.HEADER_HEIGHT / 2)
        logoImage.Position = UDim2.new(0.5, 0, 0, y)
        titleLabel.Position = UDim2.new(0.5, 0, 0, y)
    end
    layoutBrand()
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
        Position = UDim2.fromOffset(0, WC.HEADER_HEIGHT),
        Size = UDim2.new(1, 0, 1, -(WC.HEADER_HEIGHT + WC.PROFILE_HEIGHT)),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 0,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Parent = sidebar,
    })
    Padding(tabList, 10, 10, 10, 10)
    List(tabList, 2)

    -- Footer: the game being played. Its icon (a 30 px rounded square on the tab icons' centre line),
    -- the game's name, and the discord line under it. A name too long for the row glides slowly to its
    -- end and back, pausing at each end, clipped with soft fades at the edges, so it never reads as
    -- cut off. Hovering the name shows it in full (plus the script's Footer text, when there is one).
    local NAME_W = WC.SIDE_W - WC.TEXT_X - 14
    local NAME_H = 18
    local FADE_W = 14
    local profile = Box({
        Name = "Profile",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.fromOffset(WC.SIDE_W, WC.PROFILE_HEIGHT),
        Parent = sidebar,
    })
    local profileRule = Create("Frame", { Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, Parent = profile })
    Theme.Bind(profileRule, { BackgroundColor3 = "Border" })
    local avatar = Create("ImageLabel", {
        Name = "GameIcon",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 29 - WC.MARK / 2, 0.5, 0),
        Size = UDim2.fromOffset(WC.MARK, WC.MARK),
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        Image = "",
        ScaleType = Enum.ScaleType.Crop,
        Parent = profile,
    })
    -- Rounded corners on the icon itself; no backing square or outline behind it.
    Corner(avatar, 8)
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

    local nameClip = Box({
        Name = "GameNameClip",
        Position = UDim2.new(0, WC.TEXT_X, 0.5, -17),
        Size = UDim2.fromOffset(NAME_W, NAME_H),
        ClipsDescendants = true,
        Parent = profile,
    })
    local playerName = Text({
        Name = "GameName",
        Size = UDim2.new(0, NAME_W, 1, 0),
        Text = fallbackName,
        TextSize = 13,
        Weight = "Bold",
        -- Game names are shown as typed: "<3" or "&" must not be read as markup.
        RichText = false,
        Parent = nameClip,
    })
    -- Soft edges in the window's own colour, faded in only while text runs past that edge.
    local function edgeFade(name, flip)
        local fade = Create("Frame", {
            Name = name,
            Size = UDim2.fromOffset(FADE_W, NAME_H),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 2,
            Parent = profile,
        })
        Theme.Bind(fade, { BackgroundColor3 = "Background" })
        local gradient = Create("UIGradient", {
            Transparency = flip and NumberSequence.new(1, 0) or NumberSequence.new(0, 1),
            Parent = fade,
        })
        table.insert(Glass.Fades, { gradient, flip })
        return fade
    end
    local fadeLeft = edgeFade("FadeLeft", false)
    local fadeRight = edgeFade("FadeRight", true)

    local footerLabel = Text({
        Name = "Discord",
        Position = UDim2.new(0, WC.TEXT_X, 0.5, 2),
        Size = UDim2.fromOffset(NAME_W, 14),
        Text = "",
        TextSize = 11,
        Weight = "Bold",
        Color = "TextFaint",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = profile,
    })
    local showIcon = info.ShowProfile ~= false
    local nameWidth = NAME_W
    local marquee = { Overflow = 0, Elapsed = 0, X = 0 }
    -- Places the name, the fades and the discord line; one line is vertically centred on the icon.
    local function layoutFooter()
        local left = showIcon and WC.TEXT_X or 16
        local width = WC.SIDE_W - left - 14
        local text = discordText()
        footerLabel.Text = text or ""
        footerLabel.Visible = text ~= nil
        local nameY = text and -17 or -(NAME_H / 2)
        nameClip.Position = UDim2.new(0, left, 0.5, nameY)
        nameClip.Size = UDim2.fromOffset(width, NAME_H)
        fadeLeft.Position = UDim2.new(0, left, 0.5, nameY)
        fadeRight.Position = UDim2.new(0, left + width - FADE_W, 0.5, nameY)
        footerLabel.Position = UDim2.new(0, left, 0.5, 2)
        footerLabel.Size = UDim2.fromOffset(width, 14)
        local measured = math.ceil(U.TextWidth(playerName.Text, 14, Fable.Fonts.Bold)) + 2
        nameWidth = math.max(width, measured)
        marquee.Overflow = math.max(0, nameWidth - width)
        marquee.Elapsed, marquee.X = 0, 0
        playerName.Size = UDim2.new(0, nameWidth, 1, 0)
        playerName.Position = UDim2.fromOffset(0, 0)
        fadeLeft.BackgroundTransparency = 1
        fadeRight.BackgroundTransparency = marquee.Overflow > 0 and 0 or 1
    end
    avatar.Visible = showIcon
    layoutFooter()

    -- The marquee: hold 2.4 s, glide to the end at 24 px/s (eased in and out), hold 1.6 s, glide back.
    -- Runs only while the window is on screen and the name actually overflows.
    local HOLD_START, HOLD_END, GLIDE_SPEED = 2.4, 1.6, 24
    U.Connect(RunService.Heartbeat, function(dt)
        if Library.Unloaded or marquee.Overflow <= 0 or not root.Visible or Window.Minimized then return end
        marquee.Elapsed = marquee.Elapsed + (typeof(dt) == "number" and dt or 0)
        local overflow = marquee.Overflow
        local glide = math.max(0.8, overflow / GLIDE_SPEED)
        local cycle = HOLD_START + glide + HOLD_END + glide
        local t = marquee.Elapsed % cycle
        local progress
        if t < HOLD_START then
            progress = 0
        elseif t < HOLD_START + glide then
            progress = (t - HOLD_START) / glide
        elseif t < HOLD_START + glide + HOLD_END then
            progress = 1
        else
            progress = 1 - (t - HOLD_START - glide - HOLD_END) / glide
        end
        local eased = 0.5 - 0.5 * math.cos(math.pi * progress)
        local x = -math.floor(overflow * eased + 0.5)
        if x == marquee.X then return end
        marquee.X = x
        playerName.Position = UDim2.fromOffset(x, 0)
        fadeLeft.BackgroundTransparency = 1 - math.clamp(-x / FADE_W, 0, 1)
        fadeRight.BackgroundTransparency = 1 - math.clamp((overflow + x) / FADE_W, 0, 1)
    end)

    local nameHit = Hitbox(nameClip, 3)
    nameHit.Name = "GameNameHit"
    Tooltip.Attach(nameHit, function()
        local text = Window.GameName or ""
        if Window.Footer and Window.Footer ~= "" then text = text .. "  ·  " .. Window.Footer end
        return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
    end)

    function Window:_SetGameName(name)
        self.GameName = tostring(name)
        playerName.Text = self.GameName
        layoutFooter()
    end
    task.spawn(function()
        local ok, product = pcall(function()
            return cloneref(game:GetService("MarketplaceService")):GetProductInfo(game.PlaceId)
        end)
        if ok and typeof(product) == "table" and typeof(product.Name) == "string" and product.Name ~= "" then
            if not Library.Unloaded then Window:_SetGameName(product.Name) end
        end
    end)

    -- Content pane ----------------------------------------------------------------------------------
    local content = Box({
        Name = "Content",
        Position = UDim2.fromOffset(WC.SIDEBAR_WIDTH, 0),
        Size = UDim2.new(1, -WC.SIDEBAR_WIDTH, 1, 0),
        Parent = root,
    })

    local header = Box({ Name = "Header", Size = UDim2.new(1, 0, 0, WC.HEADER_HEIGHT), Parent = content })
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

    -- Title (18 px rendered, 22 px line) over the description (14 px, 16 px line) with a 4 px gap: the
    -- 42 px block sits exactly in the middle of the header, -21 .. +21 around its centre line.
    local TITLE_Y, TITLE_ALONE_Y, DESCRIPTION_Y = -21, -11, 5
    local tabTitle = Text({
        Position = UDim2.new(0, 0, 0.5, TITLE_Y),
        Size = UDim2.new(1, -260, 0, 22),
        Text = "",
        TextSize = 17,
        Weight = "SemiBold",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = header,
    })
    local tabDescription = Text({
        Position = UDim2.new(0, 0, 0.5, DESCRIPTION_Y),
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
    -- Same fill, hairline and radius as the search field beside it, so the two read as one set.
    local closeStroke = Stroke(closeButton, "Border")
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
    U.HoverFill(closeButton, closeHit, { "Elevated", "Hover", "Pressed" })
    -- Hover: the fill lifts, the hairline brightens and the bar brightens and stretches; press: it sinks.
    local closeScale = Create("UIScale", { Scale = 1, Parent = closeButton })
    local PRESS = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    closeHit.MouseEnter:Connect(function()
        Fable.TweenToken(closeStroke, "Color", "BorderStrong")
        Fable.TweenToken(minimiseBar, "BackgroundColor3", "Text")
        Tween(minimiseBar, { Size = UDim2.fromOffset(12, 2) }, "Fast")
    end)
    closeHit.MouseLeave:Connect(function()
        Fable.TweenToken(closeStroke, "Color", "Border")
        Fable.TweenToken(minimiseBar, "BackgroundColor3", "TextMuted")
        Tween(minimiseBar, { Size = UDim2.fromOffset(10, 2) }, "Fast")
        Tween(closeScale, { Scale = 1 }, PRESS)
    end)
    closeHit.MouseButton1Down:Connect(function() Tween(closeScale, { Scale = 0.9 }, PRESS) end)
    closeHit.MouseButton1Up:Connect(function() Tween(closeScale, { Scale = 1 }, "Base") end)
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
    local searchLens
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
        searchLens = lensImage
    else
        -- Magnifier drawn from a ring and a short handle.
        local lens = Box({ Position = UDim2.fromOffset(10, 8), Size = UDim2.fromOffset(14, 14), Parent = search })
        local ring = Box({ Size = UDim2.fromOffset(10, 10), Parent = lens })
        Corner(ring, 5)
        local ringStroke = Create("UIStroke", { Thickness = 1.5, Parent = ring })
        Theme.Bind(ringStroke, { Color = "TextFaint" })
        local handle = Create("Frame", {
            Position = UDim2.fromOffset(8, 9),
            Size = UDim2.fromOffset(5, 2),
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
    -- Hover brightens the hairline; focus turns it accent, lights the lens and widens the field a little
    -- to the left (the controls box has exactly that much room).
    local function paintSearch()
        local focused = searchBox:IsFocused()
        Fable.TweenToken(searchStroke, "Color", focused and "Accent" or (searchHovered and "BorderStrong" or "Border"))
        if searchLens then
            Fable.TweenToken(searchLens, "ImageColor3", focused and "Text" or (searchHovered and "TextMuted" or "TextFaint"))
        end
        Tween(search, { Size = UDim2.fromOffset(focused and 212 or 196, 30) }, "Base")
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
        Position = UDim2.fromOffset(0, WC.HEADER_HEIGHT),
        Size = UDim2.new(1, 0, 1, -WC.HEADER_HEIGHT),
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
    local gripDots = {}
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
        gripDots[index] = dot
    end
    local gripHit = Hitbox(grip, 6)
    -- The dots brighten while the grip is hovered or held.
    local gripHovered, gripHeld = false, false
    local function paintGrip()
        local token = (gripHovered or gripHeld) and "Text" or "TextFaint"
        for _, dot in ipairs(gripDots) do Fable.TweenToken(dot, "BackgroundColor3", token, Fable.Motion.Hover) end
    end
    gripHit.MouseEnter:Connect(function() gripHovered = true paintGrip() end)
    gripHit.MouseLeave:Connect(function() gripHovered = false paintGrip() end)

    -- Dragging (brand area and header) and resizing --------------------------------------------------
    local brandHit = Hitbox(brand, 2)
    U.Draggable(root, brandHit)
    -- The brand mark leans in slightly on hover.
    local logoScale = Create("UIScale", { Scale = 1, Parent = logoImage })
    local titleScale = Create("UIScale", { Scale = 1, Parent = titleLabel })
    brandHit.MouseEnter:Connect(function()
        Tween(logoScale, { Scale = 1.03 }, "Base")
        Tween(titleScale, { Scale = 1.03 }, "Base")
        Fable.TweenToken(brandDiscord, "TextColor3", "Text")
    end)
    brandHit.MouseLeave:Connect(function()
        Tween(logoScale, { Scale = 1 }, "Base")
        Tween(titleScale, { Scale = 1 }, "Base")
        Fable.TweenToken(brandDiscord, "TextColor3", "TextMuted")
    end)
    local headerHit = Hitbox(header, 0)
    headerHit.Size = UDim2.new(1, -260, 1, 0)
    U.Draggable(root, headerHit)

    do
        local resizing, startPoint, startSize
        gripHit.InputBegan:Connect(function(input)
            if not U.IsPointer(input) then return end
            resizing = true
            gripHeld = true
            paintGrip()
            startPoint = Vector2.new(input.Position.X, input.Position.Y)
            startSize = root.AbsoluteSize / Library.DPIScale
        end)
        U.Connect(UserInputService.InputChanged, function(input)
            if not resizing or not U.IsMove(input) then return end
            local delta = (Vector2.new(input.Position.X, input.Position.Y) - startPoint) / Library.DPIScale
            local w = math.max(WC.MIN_SIZE.X, startSize.X + delta.X)
            local h = math.max(WC.MIN_SIZE.Y, startSize.Y + delta.Y)
            root.Size = UDim2.fromOffset(math.floor(w), math.floor(h))
        end)
        U.Connect(UserInputService.InputEnded, function(input)
            if U.IsPointer(input) and resizing then
                resizing = false
                gripHeld = false
                paintGrip()
            end
        end)
    end
    if info.Resizable == false then grip.Visible = false end

    -- Minimise: the window folds into a floating gradient pill ---------------------------------------
    -- The pill wears the slider's fill: a flowing violet gradient under a crisp pixel grid, a soft
    -- highlight sweeping through it and a faint light from above. On top, left to right: the Fable logo,
    -- a hairline, live ping, a hairline, then the pill text ("KEYLESS | discord.gg/fablehub" by default,
    -- CreateWindow{ PillText = ... } to change), all in white.
    -- Sequence: a veil in the window's own colour fades the content out, a plain capsule morphs from the
    -- window's rectangle into the pill (size, corner, fill and shadow together), then the pill's
    -- contents fade and slide in one column after another. Restoring plays it backwards.
    local PILL_H = 44
    local PILL_PAD, PILL_GAP = 14, 12
    local PILL_LOGO_H = 18
    local PILL_LOGO_W = math.floor(PILL_LOGO_H * 640 / 139 + 0.5)
    local PILL_TEXT = 13
    local MORPH = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
    local VEIL_IN = TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local VEIL_OUT = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local ITEM_OUT = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local PILL_HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local PILL_PRESS = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local pillW = 240

    Window.PillText = info.PillText
    if Window.PillText == nil then Window.PillText = "KEYLESS | discord.gg/fablehub" end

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
    -- The veil wears the same glass, so the window's tint holds steady while it covers the contents.
    Glass.Gradients[2] = Create("UIGradient", { Name = "Glass", Parent = veil })
    Glass.Paint()

    -- A capsule: a shadow behind a filled, stroked face, as siblings so the shadow never tints the fill.
    local function capsule(zindex)
        local holder = Box({ ZIndex = zindex, Parent = Fable.WindowLayer })
        local shadow = U.Shadow(holder, 20, zindex)
        local face = Create("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ZIndex = zindex + 1, Parent = holder })
        local corner = Corner(face, PILL_H / 2)
        local stroke = Stroke(face, "Border")
        return holder, face, shadow, corner, stroke
    end

    local function hexOf(token)
        local c = Theme.Get(token) or Color3.new(1, 1, 1)
        return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
    end

    local function escapeRich(text)
        return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
    end

    -- The pill itself. Anchored at its centre so it pops in and out around its middle.
    local pillHolder, pillFace, pillShadow, _, pillStroke = capsule(20)
    pillHolder.Name = "Pill"
    -- The pill's shadow: no image. A small, round 44 px bar never sat well on the 9-slice shadow image
    -- (its borders squeeze or its corners go square), so the shadow is drawn from the capsule's own
    -- shape: a few rounded layers, each a little larger and fainter than the last, dropped 3 px. Every
    -- layer is a true capsule (corner radius = half its height), so the shadow follows the pill's ends
    -- exactly at any width, including mid-slide.
    pillShadow.Visible = false
    local PillShadow = {
        Drop = 3,
        -- { how far a layer reaches past the pill, its opacity at full strength }
        Steps = { { 1, 0.1 }, { 3, 0.075 }, { 5, 0.055 }, { 8, 0.035 } },
        Layers = {},
    }
    -- How strong the shadow is on this theme (lighter themes cast a lighter shadow).
    function PillShadow.Strength()
        local base = tonumber(Theme.Get("ShadowTransparency")) or 0.55
        return U.Clamp((1 - base) / 0.45, 0.2, 1)
    end
    for index, step in ipairs(PillShadow.Steps) do
        local layer = Create("Frame", {
            Name = "ShadowLayer",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, PillShadow.Drop),
            Size = UDim2.new(1, step[1] * 2, 1, step[1] * 2),
            BackgroundColor3 = Color3.new(0, 0, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 20,
            Parent = pillHolder,
        })
        Corner(layer, PILL_H / 2 + step[1])
        PillShadow.Layers[index] = { Frame = layer, Opacity = step[2] }
    end
    -- Each layer's resting transparency; alpha 1 hides them all.
    function PillShadow.Goals(alpha)
        local goals = {}
        local strength = PillShadow.Strength()
        for _, layer in ipairs(PillShadow.Layers) do
            table.insert(goals, { layer.Frame, "BackgroundTransparency", alpha >= 1 and 1 or (1 - layer.Opacity * strength) })
        end
        return goals
    end
    Theme.OnRefresh(function()
        if PillShadow.Layers[1].Frame.BackgroundTransparency < 1 then
            for _, goal in ipairs(PillShadow.Goals(0)) do goal[1][goal[2]] = goal[3] end
        end
    end)
    pillHolder.AnchorPoint = Vector2.new(0.5, 0.5)
    pillHolder.Size = UDim2.fromOffset(pillW, PILL_H)
    pillHolder.Visible = false
    Theme.Bind(pillFace, { BackgroundColor3 = "PillBase" })
    local pillScale = Create("UIScale", { Scale = 1, Parent = pillHolder })
    -- A white rim instead of the themed hairline: it reads as a lit edge on the gradient.
    Theme.Unbind(pillStroke, "Color")
    pillStroke.Color = Color3.new(1, 1, 1)

    -- The gradient fill (everything for it lives in one table: CreateWindow is near Luau's local limit).
    -- A CanvasGroup clips the gradient, pixels and highlights to the capsule. The gradient is twice the
    -- pill's width and repeats every pill width, so sliding its Offset by half a turn loops seamlessly.
    local PillFX = {
        -- Calm by default: a deep, near-black capsule with the slider's violet as a soft moving glow
        -- (the gradient layer is mostly see-through), a barely-there pixel grid, no twinkles and a
        -- quiet rim. GlowRest is the gradient layer's transparency; PixelsRest / PixelsHover the grid's.
        Pitch = 4, GroupRows = 7, Cycle = 5.5, Sweep = 0.45, SparkCount = 0,
        StrokeRest = 0.88, StrokeHover = 0.76, ShineRest = 0.94, ShineHover = 0.88,
        SheenRest = 0.95, SheenHover = 0.92, Scrim = 1, GlowRest = 0.72,
        PixelsRest = 0.95, PixelsHover = 0.92,
        Groups = {}, Sparks = {}, Width = -1, Hovered = false,
    }
    PillFX.Rest = { Stroke = PillFX.StrokeRest }
    function PillFX.Canvas(props)
        local ok, group = pcall(Instance.new, "CanvasGroup")
        local isGroup = ok and group ~= nil
        if not isGroup then group = Instance.new("Frame") end
        group.BackgroundTransparency = 1
        group.BorderSizePixel = 0
        for key, value in pairs(props) do group[key] = value end
        return group, isGroup
    end
    function PillFX.Layer(name, zindex, transparency, parent)
        return Create("Frame", {
            Name = name,
            Size = UDim2.fromScale(1, 1),
            BorderSizePixel = 0,
            BackgroundColor3 = Color3.new(1, 1, 1),
            BackgroundTransparency = transparency,
            ZIndex = zindex,
            Parent = parent,
        })
    end
    function PillFX.Sequence(points)
        local list = {}
        for _, point in ipairs(points) do table.insert(list, NumberSequenceKeypoint.new(point[1], point[2])) end
        return NumberSequence.new(list)
    end
    do
        local fill, isGroup = PillFX.Canvas({ Name = "Fill", Size = UDim2.fromScale(1, 1), ZIndex = 21, Parent = pillFace })
        PillFX.Fill, PillFX.IsGroup = fill, isGroup
        if isGroup then
            Corner(fill, PILL_H / 2)
            PillFX.Base = PillFX.Layer("Gradient", 1, PillFX.GlowRest, fill)
            PillFX.Gradient = Create("UIGradient", { Parent = PillFX.Base })
        else
            -- No CanvasGroup: the gradient goes on the face itself (still rounded), without the extras.
            fill.Visible = false
            pillFace.BackgroundColor3 = Color3.new(1, 1, 1)
            Theme.Unbind(pillFace, "BackgroundColor3")
            PillFX.Gradient = Create("UIGradient", { Parent = pillFace })
        end
        -- A faint dark scrim, a touch deeper at the bottom, so the white text stays crisp on the light end.
        local scrim = PillFX.Layer("Scrim", 2, PillFX.Scrim, fill)
        scrim.BackgroundColor3 = Color3.new(0, 0, 0)
        Create("UIGradient", { Rotation = 90, Transparency = PillFX.Sequence({ { 0, 0.35 }, { 1, 0 } }), Parent = scrim })
        -- The pixel grid: columns of white cells cut into rows by a hard-banded mask. A mask takes at most
        -- seven rows, so the grid is stacked from bands of up to seven rows.
        local pixels, pixelsIsGroup = PillFX.Canvas({ Name = "Pixels", Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = fill })
        Create("UIGradient", {
            Transparency = PillFX.Sequence({ { 0, 0 }, { 0.28, 0.45 }, { 0.72, 0.45 }, { 1, 0 } }),
            Parent = pixels,
        })
        pixels.Visible = isGroup and pixelsIsGroup
        PillFX.Pixels = pixels
        -- Twinkling cells on the same grid (positioned by the loop).
        for index = 1, PillFX.SparkCount do
            local spark = Create("Frame", {
                Name = "Spark",
                Size = UDim2.fromOffset(PillFX.Pitch - 1, PillFX.Pitch - 1),
                BorderSizePixel = 0,
                BackgroundColor3 = Color3.new(1, 1, 1),
                BackgroundTransparency = 1,
                ZIndex = 4,
                Parent = fill,
            })
            PillFX.Sparks[index] = { Frame = spark, Start = 0, Length = 1, Column = -1, Row = 0 }
        end
        -- The highlight band: a soft white slash that sweeps across once per cycle.
        PillFX.Shine = PillFX.Layer("Shine", 5, PillFX.ShineRest, fill)
        PillFX.ShineGradient = Create("UIGradient", {
            Rotation = 14,
            Offset = Vector2.new(-1, 0),
            Transparency = PillFX.Sequence({
                { 0, 1 }, { 0.36, 1 }, { 0.47, 0.25 }, { 0.5, 0 }, { 0.53, 0.25 }, { 0.64, 1 }, { 1, 1 },
            }),
            Parent = PillFX.Shine,
        })
        -- A faint light from above, fading out by mid-height.
        PillFX.Sheen = PillFX.Layer("Sheen", 6, PillFX.SheenRest, fill)
        Create("UIGradient", { Rotation = 90, Transparency = PillFX.Sequence({ { 0, 0 }, { 0.55, 1 }, { 1, 1 } }), Parent = PillFX.Sheen })
    end

    -- Colours: start -> cool violet -> end -> warm orchid -> start, twice over the double-width gradient.
    function PillFX.Paint()
        -- The light end is pulled a little toward the deep end so white text keeps its contrast.
        local a = Theme.Get("SliderStart")
        local b = Theme.Get("SliderEnd"):Lerp(a, 0.28)
        local h, sat, v = a:Lerp(b, 0.5):ToHSV()
        local cool = Color3.fromHSV((h - 0.04) % 1, sat, math.min(1, v * 1.04))
        local warm = Color3.fromHSV((h + 0.05) % 1, sat, math.min(1, v * 1.08))
        local points = {}
        for index, color in ipairs({ a, cool, b, warm, a, cool, b, warm, a }) do
            points[index] = ColorSequenceKeypoint.new((index - 1) / 8, color)
        end
        if not PillFX.IsGroup then
            -- No glow layer to see through: the face wears the gradient itself, so mix it into the dark base.
            local base = Theme.Get("PillBase")
            for index, point in ipairs(points) do
                points[index] = ColorSequenceKeypoint.new(point.Time, base:Lerp(point.Value, 1 - PillFX.GlowRest))
            end
        end
        PillFX.Gradient.Color = ColorSequence.new(points)
        if PillFX.IsGroup then PillFX.Pixels.GroupTransparency = PillFX.Hovered and PillFX.PixelsHover or PillFX.PixelsRest end
    end
    PillFX.Paint()
    Theme.OnRefresh(function() PillFX.Paint() end)

    -- Hard-edged bands for one stack of pixel rows: opaque on cell rows, clear on the 1 px gaps.
    function PillFX.RowMask(rows, pitch)
        local span = rows * pitch - 1
        local points = { { 0, 0 } }
        for g = 1, rows - 1 do
            local gap = g * pitch - 1
            table.insert(points, { (gap - 0.5) / span, 0 })
            table.insert(points, { (gap + 0.5) / span, 1 })
            table.insert(points, { (gap + 1.5) / span, 0 })
        end
        table.insert(points, { 1, 0 })
        return PillFX.Sequence(points)
    end

    -- Lays the gradient and the pixel grid out for the pill's width (whole local pixels).
    function PillFX.Layout(width)
        if width == PillFX.Width then return end
        PillFX.Width = width
        if PillFX.Base then PillFX.Base.Size = UDim2.new(0, width * 2, 1, 0) end
        if not PillFX.Pixels.Visible then return end
        local pitch = PillFX.Pitch
        local rows = math.floor((PILL_H + 1) / pitch)
        local span = rows * pitch - 1
        PillFX.Top = math.floor((PILL_H - span) / 2)
        PillFX.RowCount = rows
        PillFX.ColumnCount = math.ceil(width / pitch)
        local y, stack = PillFX.Top, 1
        local remaining = rows
        while remaining > 0 do
            local count = math.min(PillFX.GroupRows, remaining)
            local group = PillFX.Groups[stack]
            if not group then
                local frame = PillFX.Canvas({ Name = "Rows", Parent = PillFX.Pixels })
                group = { Frame = frame, Mask = Create("UIGradient", { Rotation = 90, Parent = frame }), Columns = {}, Count = 0 }
                PillFX.Groups[stack] = group
            end
            if group.Count ~= count then
                group.Count = count
                group.Mask.Transparency = PillFX.RowMask(count, pitch)
            end
            group.Frame.Visible = true
            group.Frame.Position = UDim2.fromOffset(0, y)
            group.Frame.Size = UDim2.fromOffset(width, count * pitch - 1)
            for index = #group.Columns + 1, PillFX.ColumnCount do
                group.Columns[index] = Create("Frame", {
                    Position = UDim2.fromOffset((index - 1) * pitch, 0),
                    Size = UDim2.new(0, pitch - 1, 1, 0),
                    BorderSizePixel = 0,
                    BackgroundColor3 = Color3.new(1, 1, 1),
                    Parent = group.Frame,
                })
            end
            for index, column in ipairs(group.Columns) do column.Visible = index <= PillFX.ColumnCount end
            y = y + count * pitch
            remaining = remaining - count
            stack = stack + 1
        end
        for index = stack, #PillFX.Groups do PillFX.Groups[index].Frame.Visible = false end
    end

    -- One animation frame: colours flow, the highlight sweeps, a few cells twinkle.
    function PillFX.Step(t)
        local phase = (t % PillFX.Cycle) / PillFX.Cycle
        if PillFX.Base then PillFX.Gradient.Offset = Vector2.new(phase * 0.5 - 0.5, 0) end
        if not PillFX.IsGroup then return end
        local sweep = phase / PillFX.Sweep
        if sweep <= 1 then
            local eased = sweep * sweep * (3 - 2 * sweep)
            PillFX.ShineGradient.Offset = Vector2.new(eased * 1.3 - 0.65, 0)
        else
            PillFX.ShineGradient.Offset = Vector2.new(-1, 0)
        end
        local columns, rows = PillFX.ColumnCount or 0, PillFX.RowCount or 0
        if columns < 12 or rows <= 0 or not PillFX.Pixels.Visible then return end
        local pitch = PillFX.Pitch
        for _, spark in ipairs(PillFX.Sparks) do
            local age = (t - spark.Start) / spark.Length
            if age >= 1 or age < 0 or spark.Column < 0 then
                local first = spark.Column < 0
                -- Keep clear of the rounded ends, where the corner would clip a cell.
                spark.Column = math.random(5, columns - 6)
                spark.Row = math.random(0, rows - 1)
                spark.Length = 0.8 + math.random() * 0.9
                spark.Start = first and (t - math.random() * spark.Length) or t
                spark.Frame.Position = UDim2.fromOffset(spark.Column * pitch, PillFX.Top + spark.Row * pitch)
                age = (t - spark.Start) / spark.Length
            end
            local pulse = math.sin(math.pi * U.Clamp(age, 0, 1))
            spark.Frame.BackgroundTransparency = 1 - 0.5 * pulse * pulse
        end
    end

    -- Each column of the pill lives in its own holder so it can slide in on its own beat.
    -- fades: { instance, property, resting value } for everything that fades with the column.
    local pillColumns = {}
    local function column(name, width, height)
        local frame = Box({
            Name = name,
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(width, height),
            ZIndex = 22,
            Parent = pillFace,
        })
        local entry = { Frame = frame, X = 0, Width = width, Fades = {}, Shown = true }
        table.insert(pillColumns, entry)
        return entry
    end

    -- Text on the gradient. Plain flat white read as cheap against the moving violet, so pill text is
    -- drawn like lettering on glass: a soft top-lit tint (white fading to a pale shade of the slider's
    -- light end) over a faint drop shadow in a deep shade of the gradient, which keeps it crisp on the
    -- bright parts of the fill. PillUI holds the pill's newer parts (CreateWindow is near Luau's local
    -- limit, so they live in one table).
    local PillUI = { Token = 0, Hinted = false, Tints = setmetatable({}, { __mode = "k" }) }
    -- One theme refresher repaints every lettering tint; a rebuilt title drops out with its label.
    function PillUI.PaintTint(tint)
        tint.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(0.45, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(1, Theme.Get("OnGradientSoft")),
        })
    end
    Theme.OnRefresh(function()
        for tint in pairs(PillUI.Tints) do
            if tint.Parent and tint.Parent.Parent then PillUI.PaintTint(tint) else PillUI.Tints[tint] = nil end
        end
    end)
    function PillUI.Lettering(props, fades, rest)
        local shadow = Text({
            Name = (props.Name or "Text") .. "Shadow",
            AnchorPoint = props.AnchorPoint,
            Position = props.Position and (props.Position + UDim2.fromOffset(0, 1)) or UDim2.fromOffset(0, 1),
            Size = props.Size,
            Text = "",
            TextSize = props.TextSize,
            Weight = props.Weight,
            Color = "OnGradientShadow",
            TextXAlignment = props.TextXAlignment,
            TextTruncate = props.TextTruncate,
            RichText = false,
            ZIndex = (props.ZIndex or 23) - 1,
            Parent = props.Parent,
        })
        local label = Text(props)
        local tint = Create("UIGradient", { Rotation = 90, Parent = label })
        PillUI.Tints[tint] = true
        PillUI.PaintTint(tint)
        table.insert(fades, { label, "TextTransparency", rest or 0 })
        table.insert(fades, { shadow, "TextTransparency", 0.5 })
        return label, shadow
    end

    -- 1. The logo (or the title, when there is no logo).
    local logoColumn = column("Mark", PILL_LOGO_W, 22)
    local pillMarkObject
    local function buildPillMark()
        if pillMarkObject then pillMarkObject:Destroy() end
        logoColumn.Fades = {}
        if Window.Logo then
            pillMarkObject = Create("ImageLabel", {
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.fromScale(0, 0.5),
                Size = UDim2.fromOffset(PILL_LOGO_W, PILL_LOGO_H),
                BackgroundTransparency = 1,
                Image = Window.Logo,
                ScaleType = Enum.ScaleType.Fit,
                ZIndex = 23,
                Parent = logoColumn.Frame,
            })
            logoColumn.Width = PILL_LOGO_W
            table.insert(logoColumn.Fades, { pillMarkObject, "ImageTransparency", 0 })
        else
            local width = math.min(160, math.ceil(U.TextWidth(Window.Title, 15, Fable.Fonts.SemiBold)) + 2)
            -- Title lettering and its shadow share one holder, so a rebuild removes both.
            pillMarkObject = Box({ Size = UDim2.fromScale(1, 1), ZIndex = 23, Parent = logoColumn.Frame })
            local _, markShadow = PillUI.Lettering({
                Name = "Title",
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.fromScale(0, 0.5),
                Size = UDim2.fromOffset(width, 20),
                Text = Window.Title,
                TextSize = 14,
                Weight = "SemiBold",
                Color = "OnGradient",
                TextTruncate = Enum.TextTruncate.AtEnd,
                RichText = false,
                ZIndex = 24,
                Parent = pillMarkObject,
            }, logoColumn.Fades)
            markShadow.Text = Window.Title
            logoColumn.Width = width
        end
    end

    local function hairline(name)
        local entry = column(name, 1, 18)
        local line = Create("Frame", {
            Size = UDim2.fromScale(1, 1),
            BorderSizePixel = 0,
            ZIndex = 23,
            Parent = entry.Frame,
        })
        Theme.Bind(line, { BackgroundColor3 = "OnGradient" })
        table.insert(entry.Fades, { line, "BackgroundTransparency", 0.7 })
        return entry
    end

    -- 2. The pill text: the part before the first "|" (like "KEYLESS") and the rest, both as lettering
    -- straight on the pill with no backing, split by a short faint rule; the rest a shade softer.
    local textDivider = hairline("TextRule")
    local textColumn = column("Text", 10, 22)
    PillUI.Chip = Box({
        Name = "Chip",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromScale(0, 0.5),
        Size = UDim2.fromOffset(10, 20),
        ZIndex = 23,
        Parent = textColumn.Frame,
    })
    PillUI.ChipLabel = PillUI.Lettering({
        Name = "ChipLabel",
        Size = UDim2.fromScale(1, 1),
        Text = "",
        TextSize = PILL_TEXT,
        Weight = "Bold",
        Color = "OnGradient",
        RichText = false,
        ZIndex = 24,
        Parent = PillUI.Chip,
    }, textColumn.Fades)
    PillUI.Split = Create("Frame", {
        Name = "Split",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromScale(0, 0.5),
        Size = UDim2.fromOffset(1, 12),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.6,
        BorderSizePixel = 0,
        ZIndex = 24,
        Parent = textColumn.Frame,
    })
    table.insert(textColumn.Fades, { PillUI.Split, "BackgroundTransparency", 0.6 })
    local pillLabel
    pillLabel, PillUI.TextShadow = PillUI.Lettering({
        Name = "PillLabel",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromScale(0, 0.5),
        Size = UDim2.fromOffset(10, 20),
        Text = "",
        TextSize = PILL_TEXT,
        Weight = "Bold",
        Color = "OnGradient",
        RichText = false,
        ZIndex = 24,
        Parent = textColumn.Frame,
    }, textColumn.Fades, 0.12)
    local function paintPillText()
        local text = Window.PillText
        if text == false or text == nil then text = "" end
        text = tostring(text)
        local lead, rest = string.match(text, "^%s*(.-)%s*|%s*(.-)%s*$")
        if not lead or lead == "" then lead, rest = nil, (string.gsub(text, "^%s+", "")) end
        local x = 0
        PillUI.Chip.Visible = lead ~= nil
        PillUI.Split.Visible = lead ~= nil and rest ~= ""
        if lead then
            local leadW = math.ceil(U.TextWidth(lead, PILL_TEXT + 1, Fable.Fonts.Bold)) + 4
            PillUI.Chip.Size = UDim2.fromOffset(leadW, 20)
            PillUI.ChipLabel.Text = lead
            PillUI.Chip:FindFirstChild("ChipLabelShadow").Text = lead
            x = leadW
            if rest ~= "" then
                PillUI.Split.Position = UDim2.new(0, x + 8, 0.5, 0)
                x = x + 17
            end
        end
        local restW = rest ~= "" and (math.ceil(U.TextWidth(rest, PILL_TEXT + 1, Fable.Fonts.Bold)) + 4) or 0
        for _, label in ipairs({ pillLabel, PillUI.TextShadow }) do
            label.Text = rest
            label.Visible = rest ~= ""
            label.Size = UDim2.fromOffset(restW, 20)
        end
        pillLabel.Position = UDim2.new(0, x, 0.5, 0)
        PillUI.TextShadow.Position = UDim2.new(0, x, 0.5, 1)
        textColumn.Width = x + restW
        local shown = text ~= ""
        textColumn.Shown, textDivider.Shown = shown, shown
    end

    -- 3. Two icon buttons on the right end, bare glyphs with no backing: search (opens the window with
    -- the search box ready) and hide (slides the pill shut; the menu key or the mobile button brings it
    -- back). A glyph brightens on hover and sinks a little when pressed.
    local BUTTON = 26
    PillUI.Actions = column("Actions", BUTTON * 2 + 6, BUTTON)
    -- Above the pill's own click area (PillHit, ZIndex 25, a sibling of the columns): with Sibling
    -- ZIndex behaviour the buttons would otherwise sit under it and never get a click.
    PillUI.Actions.Frame.ZIndex = 26
    hairline("ActionsRule")
    -- The hairline goes before the buttons: swap the two columns just added.
    pillColumns[#pillColumns], pillColumns[#pillColumns - 1] = pillColumns[#pillColumns - 1], pillColumns[#pillColumns]
    PillUI.Buttons = {}
    function PillUI.Button(name, x, tip, onClick)
        local face = Box({
            Name = name,
            Position = UDim2.fromOffset(x, 0),
            Size = UDim2.fromOffset(BUTTON, BUTTON),
            ZIndex = 23,
            Parent = PillUI.Actions.Frame,
        })
        local scale = Create("UIScale", { Scale = 1, Parent = face })
        local hit = Hitbox(face, 27)
        hit.Name = name .. "Hit"
        -- Glyphs: { instance, property } pairs, filled in by PillUI.Bar / the ring below.
        local entry = { Face = face, Hit = hit, Hovered = false, Glyphs = {} }
        local function paint()
            for _, glyph in ipairs(entry.Glyphs) do
                U.Tween(glyph[1], { [glyph[2]] = entry.Hovered and 0 or PillUI.GlyphRest }, PILL_HOVER)
            end
        end
        hit.MouseEnter:Connect(function() entry.Hovered = true paint() end)
        hit.MouseLeave:Connect(function()
            entry.Hovered = false
            paint()
            U.Tween(scale, { Scale = 1 }, PILL_PRESS)
        end)
        hit.MouseButton1Down:Connect(function() U.Tween(scale, { Scale = 0.88 }, PILL_PRESS) end)
        hit.MouseButton1Up:Connect(function() U.Tween(scale, { Scale = 1 }, PILL_HOVER) end)
        hit.MouseButton1Click:Connect(function()
            if Library.Unloaded or not Window.Minimized or not Library.Toggled then return end
            onClick()
        end)
        Tooltip.Attach(hit, function() return type(tip) == "function" and tip() or tip end)
        PillUI.Buttons[name] = entry
        return entry
    end
    -- How see-through a glyph is at rest (0 on hover).
    PillUI.GlyphRest = 0.12
    function PillUI.Glyph(button, instance, property)
        instance[property] = PillUI.GlyphRest
        table.insert(button.Glyphs, { instance, property })
        table.insert(PillUI.Actions.Fades, { instance, property, PillUI.GlyphRest })
    end
    -- A glyph stroke: a small white bar, faded with the buttons.
    function PillUI.Bar(button, props)
        props.BackgroundColor3 = Color3.new(1, 1, 1)
        props.BorderSizePixel = 0
        props.ZIndex = 24
        props.Parent = button.Face
        local bar = Create("Frame", props)
        Corner(bar, 1)
        PillUI.Glyph(button, bar, "BackgroundTransparency")
        return bar
    end

    function PillUI.KeyName()
        local bind = Library.ToggleKeybind
        local name = typeof(bind) == "EnumItem" and bind.Name or (typeof(bind) == "table" and bind.Value) or nil
        if name == nil or name == "" or name == "None" then return nil end
        return (tostring(name):gsub("(%l)(%u)", "%1 %2"))
    end

    local searchButton = PillUI.Button("Search", 0, "Search", function()
        Window:Restore(function()
            pcall(function() searchBox:CaptureFocus() end)
        end)
    end)
    -- Magnifier: a ring and a short handle at 45 degrees.
    local ring = Create("Frame", {
        Name = "Ring",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, -1, 0.5, -1),
        Size = UDim2.fromOffset(9, 9),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 24,
        Parent = searchButton.Face,
    })
    Corner(ring, 5)
    local ringStroke = Create("UIStroke", {
        Color = Color3.new(1, 1, 1), Thickness = 1.75, Transparency = 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = ring,
    })
    PillUI.Glyph(searchButton, ringStroke, "Transparency")
    PillUI.Bar(searchButton, {
        Name = "Handle",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 4, 0.5, 4),
        Size = UDim2.fromOffset(2, 5),
        Rotation = -45,
    })

    local hideButton = PillUI.Button("Hide", BUTTON + 6, function()
        local key = PillUI.KeyName()
        return key and ("Hide (" .. key .. " brings it back)") or "Hide"
    end, function()
        Library:Toggle(false)
        -- The first time, say how to get it back.
        if not PillUI.Hinted then
            PillUI.Hinted = true
            local key = PillUI.KeyName()
            local how = Fable.MobileButton and "Tap the round button to bring it back."
                or (key and ("Press " .. key .. " to bring it back.") or "Call Library:Toggle(true) to bring it back.")
            Library:Notify({ Title = "Hidden", Description = how, Time = 4 })
        end
    end)
    PillUI.Bar(hideButton, {
        Name = "Minus",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(10, 2),
    })

    -- Lays the columns out left to right and sizes the pill to fit, keeping its centre where it is.
    -- The round buttons sit as far from the right end as from the top, so their curve follows the
    -- pill's. The width is kept even so the pill's edges land on whole pixels.
    local function layoutPill()
        local x = PILL_PAD
        local first = true
        local last
        for _, entry in ipairs(pillColumns) do
            entry.Frame.Visible = entry.Shown
            if entry.Shown then
                if not first then x = x + PILL_GAP end
                first = false
                entry.X = x
                entry.Frame.Size = UDim2.fromOffset(entry.Width, entry.Frame.Size.Y.Offset)
                entry.Frame.Position = UDim2.new(0, x, 0.5, 0)
                x = x + entry.Width
                last = entry
            end
        end
        local pad = last == PillUI.Actions and math.floor((PILL_H - BUTTON) / 2) or PILL_PAD
        pillW = math.floor(x + pad + 0.5)
        if pillW % 2 == 1 then pillW = pillW + 1 end
        pillHolder.Size = UDim2.fromOffset(pillW, PILL_H)
        PillFX.Layout(pillW)
    end

    buildPillMark()
    paintPillText()
    layoutPill()
    table.insert(Window._LogoTargets, function()
        buildPillMark()
        layoutPill()
    end)

    -- Contents: fade and slide each column in, one after another.
    local function revealPill()
        for index, entry in ipairs(pillColumns) do
            local delay = (index - 1) * 0.035
            local tweenInfo = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, delay)
            entry.Frame.Position = UDim2.new(0, entry.X - 6, 0.5, 0)
            U.Tween(entry.Frame, { Position = UDim2.new(0, entry.X, 0.5, 0) }, tweenInfo)
            for _, fade in ipairs(entry.Fades) do
                fade[1][fade[2]] = 1
                U.Tween(fade[1], { [fade[2]] = fade[3] }, tweenInfo)
            end
        end
    end
    local function fadePillContents(tweenInfo)
        local last
        for _, entry in ipairs(pillColumns) do
            for _, fade in ipairs(entry.Fades) do
                last = U.Tween(fade[1], { [fade[2]] = 1 }, tweenInfo or ITEM_OUT)
            end
        end
        return last
    end
    -- The pill's own face, stroke and shadow: 0 shows them, 1 hides them.
    local function pillChrome(alpha, tweenInfo)
        local goals = {
            { pillFace, "BackgroundTransparency", alpha },
            { pillStroke, "Transparency", alpha >= 1 and 1 or (PillFX.Hovered and PillFX.StrokeHover or PillFX.StrokeRest) },
            { PillFX.Fill, "GroupTransparency", alpha },
        }
        for _, goal in ipairs(PillShadow.Goals(alpha)) do table.insert(goals, goal) end
        if not PillFX.IsGroup then table.remove(goals, 3) end
        for _, goal in ipairs(goals) do
            if tweenInfo then
                U.Tween(goal[1], { [goal[2]] = goal[3] }, tweenInfo)
            else
                goal[1][goal[2]] = goal[3]
            end
        end
    end

    -- One loop drives the gradient, every frame, only while the pill shows.
    U.Connect(RunService.Heartbeat, function()
        if Library.Unloaded or not pillHolder.Visible then return end
        PillFX.Step(os.clock())
    end)

    local pillHit = Hitbox(pillFace, 25)
    pillHit.Name = "PillHit"
    Tooltip.Attach(pillHit, function() return "Click to restore" end)

    -- Hover: the rim, the sweeping highlight, the top light and the pixels all lift a little.
    local pillHovered = false
    local function paintPill(animate)
        PillFX.Hovered = pillHovered
        local goals = {
            { pillStroke, { Transparency = pillHovered and PillFX.StrokeHover or PillFX.StrokeRest } },
            { PillFX.Shine, { BackgroundTransparency = pillHovered and PillFX.ShineHover or PillFX.ShineRest } },
            { PillFX.Sheen, { BackgroundTransparency = pillHovered and PillFX.SheenHover or PillFX.SheenRest } },
        }
        if PillFX.IsGroup then
            table.insert(goals, { PillFX.Pixels, { GroupTransparency = pillHovered and PillFX.PixelsHover or PillFX.PixelsRest } })
            table.insert(goals, { PillFX.Base, { BackgroundTransparency = pillHovered and PillFX.GlowRest - 0.08 or PillFX.GlowRest } })
        end
        for _, goal in ipairs(goals) do
            if goal[1] then
                if animate then
                    U.Tween(goal[1], goal[2], PILL_HOVER)
                else
                    for key, value in pairs(goal[2]) do goal[1][key] = value end
                end
            end
        end
    end
    pillHit.MouseEnter:Connect(function() pillHovered = true paintPill(true) end)
    pillHit.MouseLeave:Connect(function()
        pillHovered = false
        paintPill(true)
        U.Tween(pillScale, { Scale = 1 }, PILL_PRESS)
    end)
    pillHit.MouseButton1Down:Connect(function() U.Tween(pillScale, { Scale = 0.97 }, PILL_PRESS) end)
    pillHit.MouseButton1Up:Connect(function() U.Tween(pillScale, { Scale = 1 }, PILL_HOVER) end)

    local function layerSize()
        local viewport = Fable.WindowLayer.AbsoluteSize
        if viewport.X <= 0 then
            local camera = workspace.CurrentCamera
            viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
        end
        return viewport / Library.DPIScale
    end

    -- Keeps the pill fully on screen. Dragged, it goes all the way into any edge or corner, the top
    -- one included (over Roblox's top bar, if that's where it's put). Placed automatically (the first
    -- minimise), it keeps 8 px from the edges and sits below the top bar so it never covers its buttons.
    local function clampPill(keepClear)
        -- Mid-slide the pill is anchored at its left edge; PillUI.Settle re-centres it first.
        if pillHolder.AnchorPoint.X ~= 0.5 then return end
        -- The window layer's UIScale scales it from the top-left, so the screen spans
        -- screen size / DPIScale of its local space (not the layer's own unscaled size).
        local layer = layerSize()
        local screen = Library.ScreenGui and Library.ScreenGui.AbsoluteSize
        if screen and screen.X > 0 then layer = screen / Library.DPIScale end
        local p = pillHolder.Position
        local halfW, halfH = math.floor(pillW / 2), PILL_H / 2
        local margin = keepClear == true and 8 or 0
        local top = keepClear == true and (math.ceil(Fable.TopInset() / Library.DPIScale) + 8) or 0
        local right = math.floor(layer.X) - (pillW - halfW) - margin
        local bottom = math.floor(layer.Y) - halfH - margin
        local x = math.clamp(p.X.Offset, margin + halfW, math.max(margin + halfW, right))
        local y = math.clamp(p.Y.Offset, top + halfH, math.max(top + halfH, bottom))
        if x ~= p.X.Offset or y ~= p.Y.Offset then pillHolder.Position = UDim2.fromOffset(x, y) end
    end

    -- Drag to move; a press that barely moves is a click and restores the window.
    local pillMoved = false
    local pressPosition
    pillHit.InputBegan:Connect(function(input)
        if U.IsPointer(input) then pressPosition = pillHolder.Position end
    end)
    U.Draggable(pillHolder, pillHit, function() clampPill() end)
    pillHit.MouseButton1Click:Connect(function()
        local now = pillHolder.Position
        if pressPosition and (math.abs(now.X.Offset - pressPosition.X.Offset) > 3 or math.abs(now.Y.Offset - pressPosition.Y.Offset) > 3) then
            pillMoved = true
            return
        end
        -- Not while it slides shut after a hide (the menu is closed then).
        if not Library.Toggled then return end
        Window:Restore()
    end)

    local function windowRect()
        local layer = layerSize()
        local p, s = root.Position, root.Size
        return {
            X = math.floor(p.X.Scale * layer.X + p.X.Offset), Y = math.floor(p.Y.Scale * layer.Y + p.Y.Offset),
            W = math.floor(s.X.Scale * layer.X + s.X.Offset), H = math.floor(s.Y.Scale * layer.Y + s.Y.Offset),
            Fill = "Background", Radius = rootCorner.CornerRadius.Offset, Spread = WC.SHADOW_SPREAD, Drop = WC.SHADOW_DROP, ShadowAlpha = Glass.ShadowRest(),
            Alpha = Glass.Enabled and (tonumber(Theme.Get("GlassTransparency")) or 0) or 0,
        }
    end

    local function pillRect()
        local p = pillHolder.Position
        return {
            X = math.floor(p.X.Offset - pillW / 2 + 0.5), Y = math.floor(p.Y.Offset - PILL_H / 2 + 0.5), W = pillW, H = PILL_H,
            Fill = Theme.Get("PillBase"):Lerp(Theme.Get("SliderStart"), 1 - PillFX.GlowRest), Radius = PILL_H / 2,
            Spread = 8, Drop = PillShadow.Drop, Slice = 8 / 49, ShadowAlpha = 1,
        }
    end

    -- First minimise: the pill sits centred on the window's top edge. After that it stays wherever it
    -- was dragged, kept on screen.
    local function placePill(win)
        if not pillMoved then
            pillHolder.Position = UDim2.fromOffset(win.X + math.floor(win.W / 2), win.Y + PILL_H / 2)
            clampPill(true)
        else
            clampPill()
        end
    end

    local animToken = 0
    local ghost
    local function clearGhost()
        if ghost then ghost:Destroy() ghost = nil end
    end

    -- Morphs a bare capsule from one rectangle to another, then calls done (unless superseded).
    local function morph(a, b, done)
        clearGhost()
        local token = animToken
        local holder, face, shadow, corner = capsule(18)
        holder.Name = "FableMorph"
        holder.Position = UDim2.fromOffset(a.X, a.Y)
        holder.Size = UDim2.fromOffset(a.W, a.H)
        local function fillOf(value) return typeof(value) == "Color3" and value or Theme.Get(value) end
        face.BackgroundColor3 = fillOf(a.Fill)
        corner.CornerRadius = UDim.new(0, a.Radius)
        face.BackgroundTransparency = a.Alpha or 0
        shadow.Size = UDim2.new(1, a.Spread * 2, 1, a.Spread * 2)
        shadow.Position = UDim2.new(0.5, 0, 0.5, a.Drop)
        shadow.SliceScale = a.Slice or 1
        Theme.Unbind(shadow, "ImageTransparency")
        shadow.ImageTransparency = a.ShadowAlpha or Theme.Get("ShadowTransparency")
        ghost = holder
        U.Tween(holder, { Position = UDim2.fromOffset(b.X, b.Y), Size = UDim2.fromOffset(b.W, b.H) }, MORPH)
        U.Tween(face, { BackgroundColor3 = fillOf(b.Fill), BackgroundTransparency = b.Alpha or 0 }, MORPH)
        U.Tween(corner, { CornerRadius = UDim.new(0, b.Radius) }, MORPH)
        local last = U.Tween(shadow, {
            Size = UDim2.new(1, b.Spread * 2, 1, b.Spread * 2),
            Position = UDim2.new(0.5, 0, 0.5, b.Drop),
            SliceScale = b.Slice or 1,
            ImageTransparency = b.ShadowAlpha or Theme.Get("ShadowTransparency"),
        }, MORPH)
        last.Completed:Connect(function()
            if token == animToken then done() end
        end)
    end

    -- Opening and closing with the menu key ----------------------------------------------------------
    -- Open: the panel fades in while it scales up from 96% and rises 8 px, then the contents follow
    -- through the veil a beat later. Close: the contents veil over, then the panel fades, shrinks and
    -- drops 6 px, a little faster. The window scales about its centre (the position compensates for
    -- the top-left anchor), and its resting position is restored exactly afterwards.
    local OPEN = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
    local CLOSE = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local CLOSE_VEIL = TweenInfo.new(0.05, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local OPEN_SCALE, OPEN_RISE, CLOSE_DROP = 0.96, 8, 6
    local motion = { Tweens = {}, Rest = nil, Hidden = {} }

    local function motionTween(instance, goals, tweenInfo)
        local tween = U.Tween(instance, goals, tweenInfo)
        table.insert(motion.Tweens, tween)
        return tween
    end

    -- Moves everything inside the window (except its shadow and the veil) far out of view, or back.
    -- Moving rather than hiding keeps every element "visible", so animated elements never think they
    -- are off screen and pause during the short fade.
    local BODY_AWAY = 20000
    local function setBody(visible)
        if visible then
            for _, item in ipairs(motion.Hidden) do item[1].Position = item[2] end
            motion.Hidden = {}
            return
        end
        if #motion.Hidden > 0 then return end
        for _, child in ipairs(root:GetChildren()) do
            if child:IsA("GuiObject") and child ~= rootShadow and child ~= veil then
                local p = child.Position
                table.insert(motion.Hidden, { child, p })
                child.Position = UDim2.new(p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset + BODY_AWAY)
            end
        end
    end

    -- The window's own fill, hairline and shadow: 0 shows them, 1 hides them.
    local function chromeAlpha(alpha, tweenInfo)
        local shadowGoal = alpha >= 1 and 1 or Glass.ShadowRest()
        if tweenInfo then
            motionTween(root, { BackgroundTransparency = alpha }, tweenInfo)
            motionTween(rootStroke, { Transparency = alpha }, tweenInfo)
            return motionTween(rootShadow, { ImageTransparency = shadowGoal }, tweenInfo)
        end
        root.BackgroundTransparency = alpha
        rootStroke.Transparency = alpha
        rootShadow.ImageTransparency = shadowGoal
    end

    -- Where the window sits while scaled by s and moved down by dy, so it scales about its centre.
    local function offsetFor(rest, s, dy)
        local rect = windowRect()
        local dx = math.floor((1 - s) * rect.W / 2 + 0.5)
        local dyScaled = math.floor((1 - s) * rect.H / 2 + 0.5)
        return UDim2.new(rest.X.Scale, rest.X.Offset + dx, rest.Y.Scale, rest.Y.Offset + dyScaled + dy)
    end

    -- Ends any open/close animation at once, leaving the window at rest.
    local function settleOpen()
        local running = motion.Tweens
        motion.Tweens = {}
        for _, tween in ipairs(running) do pcall(function() tween:Cancel() end) end
        if motion.Rest then
            root.Position = motion.Rest
            motion.Rest = nil
        end
        popScale.Scale = 1
        chromeAlpha(0)
        setBody(true)
    end

    local function playOpen()
        local token = animToken
        local rest = root.Position
        motion.Rest = rest
        popScale.Scale = OPEN_SCALE
        root.Position = offsetFor(rest, OPEN_SCALE, OPEN_RISE)
        chromeAlpha(1)
        setBody(false)
        root.Visible = true
        Glass.SetBlur(true)
        motionTween(popScale, { Scale = 1 }, OPEN)
        motionTween(root, { Position = rest }, OPEN).Completed:Connect(function()
            if token == animToken then motion.Rest = nil end
        end)
        chromeAlpha(0, OPEN)
        -- The contents follow once the panel is nearly opaque (Quint out is ~97% there at 0.1 s).
        task.delay(0.1, function()
            if token ~= animToken or Library.Unloaded then return end
            setBody(true)
            veil.BackgroundTransparency = 0
            veil.Visible = true
            motionTween(veil, { BackgroundTransparency = 1 }, VEIL_OUT).Completed:Connect(function()
                if token == animToken then veil.Visible = false end
            end)
        end)
    end

    local function playClose()
        Glass.SetBlur(false)
        if not root.Visible then return end
        local token = animToken
        local rest = root.Position
        motion.Rest = rest
        veil.BackgroundTransparency = 1
        veil.Visible = true
        motionTween(veil, { BackgroundTransparency = 0 }, CLOSE_VEIL).Completed:Connect(function()
            if token ~= animToken then return end
            setBody(false)
            veil.Visible = false
            veil.BackgroundTransparency = 1
            motionTween(popScale, { Scale = OPEN_SCALE }, CLOSE)
            motionTween(root, { Position = offsetFor(rest, OPEN_SCALE, CLOSE_DROP) }, CLOSE)
            chromeAlpha(1, CLOSE).Completed:Connect(function()
                if token ~= animToken then return end
                if not Library.Toggled then root.Visible = false end
                settleOpen()
            end)
        end)
    end

    -- Slide shut / slide open: the pill closes like a slider running back to zero. Its contents fade
    -- from the right, then the fill retracts toward the left end until only a round knob is left,
    -- and the knob shrinks away. Opening plays it forwards: the knob pops in at the left end, the fill
    -- runs out to full width and the contents slide in. While it moves the pill is anchored at its
    -- left edge (so the left end stays put) and clips its contents; PillUI.Settle puts it back.
    PillUI.SlideShut = TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
    PillUI.SlideOpen = TweenInfo.new(0.4, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
    PillUI.KnobOut = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    PillUI.KnobIn = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    PillUI.Tweens = {}
    function PillUI.Tween(instance, goals, info)
        local tween = U.Tween(instance, goals, info)
        table.insert(PillUI.Tweens, tween)
        return tween
    end
    function PillUI.LeftAnchor()
        if pillHolder.AnchorPoint.X == 0 then return end
        local p = pillHolder.Position
        pillHolder.AnchorPoint = Vector2.new(0, 0.5)
        pillHolder.Position = UDim2.fromOffset(p.X.Offset - math.floor(pillW / 2), p.Y.Offset)
        pillFace.ClipsDescendants = true
        -- No dragging mid-slide: the drag and the clamp work from the pill's centre.
        pillHit.Interactable = false
    end
    -- Ends any slide at once: centre anchor, full width, full size.
    function PillUI.Settle()
        PillUI.Token = PillUI.Token + 1
        local running = PillUI.Tweens
        PillUI.Tweens = {}
        for _, tween in ipairs(running) do pcall(function() tween:Cancel() end) end
        if pillHolder.AnchorPoint.X == 0 then
            local p = pillHolder.Position
            pillHolder.AnchorPoint = Vector2.new(0.5, 0.5)
            pillHolder.Position = UDim2.fromOffset(p.X.Offset + math.floor(pillW / 2), p.Y.Offset)
        end
        pillHolder.Size = UDim2.fromOffset(pillW, PILL_H)
        pillFace.ClipsDescendants = false
        pillHit.Interactable = true
        pillScale.Scale = 1
    end
    function PillUI.Close(done)
        PillUI.Settle()
        local token = PillUI.Token
        if not pillHolder.Visible then
            if done then done() end
            return
        end
        -- Contents out, right to left.
        local count = #pillColumns
        for index, entry in ipairs(pillColumns) do
            local delay = (count - index) * 0.018
            local info = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay)
            for _, fade in ipairs(entry.Fades) do PillUI.Tween(fade[1], { [fade[2]] = 1 }, info) end
        end
        PillUI.LeftAnchor()
        PillUI.Tween(pillHolder, { Size = UDim2.fromOffset(PILL_H, PILL_H) }, PillUI.SlideShut).Completed:Connect(function()
            if token ~= PillUI.Token then return end
            pillChrome(1, PillUI.KnobOut)
            PillUI.Tween(pillScale, { Scale = 0.55 }, PillUI.KnobOut).Completed:Connect(function()
                if token ~= PillUI.Token then return end
                pillHolder.Visible = false
                PillUI.Settle()
                if done then done() end
            end)
        end)
    end
    function PillUI.Open()
        PillUI.Settle()
        local token = PillUI.Token
        clampPill()
        for _, entry in ipairs(pillColumns) do
            for _, fade in ipairs(entry.Fades) do fade[1][fade[2]] = 1 end
        end
        PillUI.LeftAnchor()
        pillHolder.Size = UDim2.fromOffset(PILL_H, PILL_H)
        pillScale.Scale = 0.55
        pillChrome(1)
        pillHolder.Visible = true
        pillChrome(0, PillUI.KnobIn)
        PillUI.Tween(pillScale, { Scale = 1 }, PillUI.KnobIn)
        task.delay(0.08, function()
            if token ~= PillUI.Token or Library.Unloaded then return end
            PillUI.Tween(pillHolder, { Size = UDim2.fromOffset(pillW, PILL_H) }, PillUI.SlideOpen).Completed:Connect(function()
                if token == PillUI.Token then PillUI.Settle() end
            end)
            -- The contents start sliding in while the fill is still running out.
            task.delay(0.16, function()
                if token == PillUI.Token and not Library.Unloaded then revealPill() end
            end)
        end)
    end

    local function settleHidden()
        animToken = animToken + 1
        PillUI.Settle()
        settleOpen()
        clearGhost()
        veil.Visible = false
        veil.BackgroundTransparency = 1
    end

    -- Shows the pill in place, chrome at rest, with its contents revealed.
    local function showPill()
        pillScale.Scale = 1
        pillChrome(0)
        pillHolder.Visible = true
        revealPill()
    end

    function Window:Minimize()
        if self.Minimized or Library.Unloaded then return end
        self.Minimized = true
        Fable.Popup.Close()
        Fable.Tooltip.Frame.Visible = false
        pcall(function() searchBox:ReleaseFocus() end)
        settleHidden()
        local from = windowRect()
        placePill(from)
        pillHovered = false
        paintPill(false)
        Glass.SetBlur(false)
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
            morph(from, pillRect(), function()
                showPill()
                clearGhost()
            end)
        end)
    end

    -- onRestored (optional) runs once the window is fully back, e.g. to focus its search box.
    function Window:Restore(onRestored)
        if not self.Minimized or Library.Unloaded then return end
        self.Minimized = false
        settleHidden()
        local token = animToken
        root.Visible = false
        if not Library.Toggled then
            pillHolder.Visible = false
            return
        end
        local function grow()
            if token ~= animToken then return end
            local from, to = pillRect(), windowRect()
            pillHolder.Visible = false
            Glass.SetBlur(true)
            morph(from, to, function()
                popScale.Scale = 1
                veil.BackgroundTransparency = 0
                veil.Visible = true
                root.Visible = true
                clearGhost()
                U.Tween(veil, { BackgroundTransparency = 1 }, VEIL_OUT).Completed:Connect(function()
                    if token == animToken then veil.Visible = false end
                end)
                if typeof(onRestored) == "function" then task.spawn(onRestored) end
            end)
        end
        -- The pill's contents fade out first, then its capsule grows back into the window.
        local fade = pillHolder.Visible and fadePillContents(ITEM_OUT)
        if fade then
            fade.Completed:Connect(grow)
        else
            grow()
        end
    end

    function Window:IsMinimized()
        return self.Minimized == true
    end

    -- Changes the text on the right of the pill; false or "" hides it (and its hairline).
    function Window:SetPillText(text)
        self.PillText = text
        paintPillText()
        layoutPill()
        clampPill()
    end

    -- A new font changes how wide the pill text is.
    table.insert(Fable.FontListeners, function()
        buildPillMark()
        paintPillText()
        layoutPill()
        clampPill()
    end)

    Window.Pill = pillHolder
    Window._PillHit = pillHit
    Window._PillLabel = pillLabel
    Window._PillButtons = PillUI.Buttons
    Window._PillChip = PillUI.Chip
    Window._PillFill = PillFX.Fill

    Window.Root, Window.Sidebar, Window.TabList, Window.Pages = root, sidebar, tabList, pages
    Window.SearchBox = searchBox
    Window._Labels = {
        Title = titleLabel, Footer = footerLabel, GameName = playerName, Logo = logoImage,
        BrandDiscord = brandDiscord, GameNameClip = nameClip,
        TabTitle = tabTitle, TabDescription = tabDescription,
    }
    Window._Corner = rootCorner
    Window._PopScale = popScale

    -- Window API -------------------------------------------------------------------------------------
    function Window:SetTitle(text)
        self.Title = tostring(text)
        titleLabel.Text = self.Title
        -- Without a logo the pill shows the title too.
        if not self.Logo then
            buildPillMark()
            layoutPill()
        end
        if Fable.MobileLetter then Fable.MobileLetter.Text = string.upper(string.sub(self.Title, 1, 1)) end
    end

    -- The script's footer text no longer takes the footer's second line (that shows the discord);
    -- it is kept and shown in the game name's tooltip.
    function Window:SetFooter(text)
        self.Footer = text and tostring(text) or ""
    end

    -- Changes the discord line under the logo and in the footer; false or "" hides both.
    function Window:SetDiscord(text)
        self.Discord = text
        layoutBrand()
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
        Glass.SheenCorner.CornerRadius = UDim.new(0, value)
        Glass.Specular.Position = UDim2.fromOffset(value, 0)
        Glass.Specular.Size = UDim2.new(1, -value * 2, 0, 1)
    end

    -- Liquid glass on or off (see Glass above). The blur follows: on only while the window is open.
    function Window:SetGlass(enabled, blur)
        Glass.Enabled = enabled ~= false
        if blur ~= nil then Glass.BlurEnabled = blur ~= false end
        Glass.Paint()
        Glass.SetBlur(Library.Toggled and not self.Minimized and root.Visible)
    end

    function Window:IsGlass()
        return Glass.Enabled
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
        Fable.FitOverlay()
        Fable.Popup.Close()
        Fable.Tooltip.Frame.Visible = false
        -- Already showing and at rest: nothing to replay.
        local pillAtRest = pillHolder.Visible and pillHolder.AnchorPoint.X == 0.5 and pillHit.Interactable
        if visible and not self.Minimized and root.Visible and motion.Rest == nil and popScale.Scale == 1 then
            -- The window is already open and still: showing it again changes nothing.
            Glass.SetBlur(true)
            return
        end
        settleHidden()
        if self.Minimized and visible and pillAtRest then
            Glass.SetBlur(false)
            root.Visible = false
            if Fable.MobileButton then Fable.MobileButton.Visible = false end
            return
        end
        if self.Minimized then
            -- Minimised: the menu key shows and hides the pill instead of the window (no blur).
            Glass.SetBlur(false)
            root.Visible = false
            if visible then
                PillUI.Open()
            else
                PillUI.Close()
            end
        else
            pillHolder.Visible = false
            if visible then
                playOpen()
            else
                playClose()
            end
        end
        if Fable.MobileButton then Fable.MobileButton.Visible = not visible end
    end

    function Window:_rescale()
        local scale = Library.DPIScale
        Fable.WindowScale.Scale, Fable.OverlayScale.Scale, Fable.NotifyScale.Scale = scale, scale, scale
        clampPill()
    end

    -- Header text follows the active tab.
    -- The header text eases in (fade and a 4 px rise) when the tab changes, instead of jumping.
    local headerTab
    function Window:_showHeader(tab)
        local changed = headerTab ~= nil and headerTab ~= tab
        headerTab = tab
        tabTitle.Text = tab.Name
        tabDescription.Text = tab.Description or ""
        local hasDescription = tab.Description ~= nil and tab.Description ~= ""
        local titleY = hasDescription and TITLE_Y or TITLE_ALONE_Y
        tabDescription.Visible = hasDescription
        if not changed then
            tabTitle.Position = UDim2.new(0, 0, 0.5, titleY)
            tabDescription.Position = UDim2.new(0, 0, 0.5, DESCRIPTION_Y)
            return
        end
        local info = Fable.Motion.State
        tabTitle.TextTransparency, tabDescription.TextTransparency = 1, 1
        tabTitle.Position = UDim2.new(0, 0, 0.5, titleY + 4)
        tabDescription.Position = UDim2.new(0, 0, 0.5, DESCRIPTION_Y + 4)
        Tween(tabTitle, { TextTransparency = 0, Position = UDim2.new(0, 0, 0.5, titleY) }, info)
        Tween(tabDescription, { TextTransparency = 0, Position = UDim2.new(0, 0, 0.5, DESCRIPTION_Y) }, TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, 0.03))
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

    -- The "join our Discord" popup (src/15_gate.lua); CreateWindow{ JoinGate = false } leaves it out.
    if Library.JoinGate and Library.JoinGate.Destroy then pcall(function() Library.JoinGate:Destroy() end) end
    Library.JoinGate = Fable.SetupGate and Fable.SetupGate(Window, info) or nil

    if info.AutoShow ~= false then
        task.defer(function() Library:Toggle(true) end)
    end
    return Window
end

-- Liquid glass for the window: Library:SetGlass(true / false[, blur]).
function Library:SetGlass(enabled, blur)
    if self.Unloaded or not self.Window then return end
    self.Window:SetGlass(enabled, blur)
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
