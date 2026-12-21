-- ==== 00_header.lua ====
--[[
    FableUI — a clean, modern Roblox UI library by Fishy Studios.

    Target : Roblox client (Luau), any executor. Also previews in Studio.
    API    : Obsidian / Linoria compatible. A script built for either switches over by changing its URL.
    Load   : loadstring(game:HttpGet("https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/Library.lua"))()

    This file is generated from src/ by tools/build.sh. Edit src/, not Library.lua.
]]

local cloneref = (typeof(cloneref) == "function" and cloneref) or function(obj) return obj end
local function service(name) return cloneref(game:GetService(name)) end

local CoreGui = service("CoreGui")
local HttpService = service("HttpService")
local Players = service("Players")
local RunService = service("RunService")
local TextService = service("TextService")
local TweenService = service("TweenService")
local UserInputService = service("UserInputService")
local Teams = service("Teams")

local ENV = (typeof(getgenv) == "function" and getgenv()) or _G
local LocalPlayer = Players.LocalPlayer
local unpackArgs = table.unpack or unpack

-- Re-running the loader replaces the old copy instead of stacking two interfaces on screen.
do
    local prior = ENV.FableLibrary
    if type(prior) == "table" and type(prior.Unload) == "function" then
        pcall(prior.Unload, prior)
    end
end

local Library = {
    Version = "1.4.0",
    Name = "Fable",

    Options = {},
    Toggles = {},
    Labels = {},
    Buttons = {},

    Toggled = false,
    Unloaded = false,
    Window = nil,

    DPIScale = 1,
    NotifySide = "Right",
    ShowCustomCursor = false, -- accepted for Obsidian parity; Fable keeps the system cursor
    ShowToggleFrameInKeybinds = true,
    ForceCheckbox = false,
    IsMobile = false,

    -- FishyUI parity fields.
    LocalPlayer = LocalPlayer,
    CornerRadius = 12,
    Language = "en",
    Cursor = "Default",
    CursorStyles = { "Default" },
    AccentGradient = nil, -- a ColorSequence once SetAccentGradient sets one; nil follows the theme
    ActivityLog = {}, -- newest-first { time, title }

    Signals = {},
    UnloadSignals = {},
    DependencyBoxes = {},
}

ENV.Options = Library.Options
ENV.Toggles = Library.Toggles

-- Shared, private namespace. Everything internal hangs off this one table so the bundled file stays
-- well under Luau's limit on locals in a single scope.
local Fable = {}

-- ==== 01_theme.lua ====
-------------------------------------------------------------------------------------------------------
-- Theme
--
-- A theme is seven base colours. Everything else the interface paints with (muted text, hover fills,
-- the soft accent behind a selected tab) is derived from them, so a custom five-colour Obsidian scheme
-- still comes out looking deliberate rather than mismatched.
-------------------------------------------------------------------------------------------------------
local Theme = {}
Fable.Theme = Theme

local function hex(code) return Color3.fromHex(code) end

Theme.Presets = {
    -- The house theme: near-black surfaces a few steps apart, hairlines that read without shouting,
    -- an off-white that is easy on the eyes, and one violet accent. The slider runs deep violet to lilac.
    Fable = {
        Background = hex("#070708"), Surface = hex("#0D0D10"), Elevated = hex("#15151A"),
        Border = hex("#212128"), Text = hex("#EDEDF0"), Accent = hex("#8B5CF6"), Danger = hex("#F0545E"),
        SliderStart = hex("#6D28D9"), SliderEnd = hex("#C4A1FF"),
    },
    Ember = {
        Background = hex("#0B0B0D"), Surface = hex("#121215"), Elevated = hex("#19191D"),
        Border = hex("#24242A"), Text = hex("#ECECEF"), Accent = hex("#FF7A45"), Danger = hex("#F25560"),
    },
    Graphite = {
        Background = hex("#0C0D10"), Surface = hex("#13151A"), Elevated = hex("#1A1D24"),
        Border = hex("#262A33"), Text = hex("#E8EAF0"), Accent = hex("#5B8CFF"), Danger = hex("#F25560"),
    },
    Jade = {
        Background = hex("#0A0D0C"), Surface = hex("#111614"), Elevated = hex("#171E1B"),
        Border = hex("#222B27"), Text = hex("#E6EEEA"), Accent = hex("#34D399"), Danger = hex("#F25560"),
    },
    Sakura = {
        Background = hex("#0D0B0C"), Surface = hex("#151214"), Elevated = hex("#1D181B"),
        Border = hex("#2A2227"), Text = hex("#F0E9EC"), Accent = hex("#FF6B9A"), Danger = hex("#FF5C5C"),
    },
    Midnight = {
        Background = hex("#000000"), Surface = hex("#08080A"), Elevated = hex("#101014"),
        Border = hex("#1C1C22"), Text = hex("#F2F2F5"), Accent = hex("#8B7CFF"), Danger = hex("#F25560"),
    },
    Sand = {
        Background = hex("#0E0D0B"), Surface = hex("#161513"), Elevated = hex("#1E1C19"),
        Border = hex("#2B2824"), Text = hex("#EFEBE4"), Accent = hex("#E0B860"), Danger = hex("#F0625A"),
    },
    Paper = {
        Background = hex("#ECECEE"), Surface = hex("#FFFFFF"), Elevated = hex("#F4F4F6"),
        Border = hex("#E1E1E6"), Text = hex("#17171A"), Accent = hex("#E8622C"), Danger = hex("#D93A45"),
    },
}
Theme.Order = { "Fable", "Ember", "Graphite", "Jade", "Sakura", "Midnight", "Sand", "Paper" }

Theme.Current = "Fable"
Theme.Tokens = {}

local function luminance(color)
    return 0.2126 * color.R + 0.7152 * color.G + 0.0722 * color.B
end

-- Fills in the derived tokens from the seven base colours.
function Theme.Derive(base)
    local t = {}
    for key, value in pairs(base) do t[key] = value end

    local light = luminance(t.Surface) > 0.5
    -- Three text steps. Faint stays near 4:1 on the surface so 12 px captions remain readable.
    t.TextMuted = t.Text:Lerp(t.Surface, 0.26)
    t.TextFaint = t.Text:Lerp(t.Surface, 0.42)
    t.BorderStrong = t.Border:Lerp(t.Text, light and 0.14 or 0.1)
    t.Hover = t.Elevated:Lerp(t.Text, light and 0.04 or 0.045)
    t.Pressed = t.Elevated:Lerp(t.Text, light and 0.08 or 0.08)
    t.AccentSoft = t.Accent:Lerp(t.Surface, light and 0.86 or 0.84)
    t.AccentHover = t.Accent:Lerp(Color3.new(1, 1, 1), 0.12)
    -- Accent used as text or an icon on a dark surface: lifted a little so it clears 4.5:1.
    t.AccentText = light and t.Accent:Lerp(Color3.new(0, 0, 0), 0.12) or t.Accent:Lerp(Color3.new(1, 1, 1), 0.22)
    t.OnAccent = luminance(t.Accent) > 0.6 and Color3.fromRGB(20, 20, 22) or Color3.new(1, 1, 1)
    t.DangerSoft = t.Danger:Lerp(t.Surface, 0.82)
    t.Knob = light and Color3.new(1, 1, 1) or Color3.fromRGB(245, 245, 247)
    t.KnobOff = light and Color3.new(1, 1, 1) or t.Text:Lerp(t.Surface, 0.45)
    -- Slider fills run as a gradient; themes may set the two ends, otherwise they come from the accent.
    t.SliderStart = base.SliderStart or t.Accent:Lerp(Color3.new(0, 0, 0), 0.22)
    t.SliderEnd = base.SliderEnd or t.Accent:Lerp(Color3.new(1, 1, 1), 0.3)
    -- The slider texture: fine white hatching over the saturated fill, on light and dark themes alike.
    t.Pattern = Color3.new(1, 1, 1)
    t.PatternTransparency = light and 0.78 or 0.84
    t.SliderTrack = light and t.Elevated:Lerp(t.Text, 0.06) or t.Elevated
    -- Text and hairlines laid over the slider gradient (the minimised pill): white on every theme.
    t.OnGradient = Color3.new(1, 1, 1)
    t.OnGradientDanger = Color3.fromRGB(255, 190, 194)
    -- Pill lettering: a pale tint of the gradient's light end for the bottom of the letters, and a deep
    -- shade of its dark end for the soft shadow under them.
    t.OnGradientSoft = Color3.new(1, 1, 1):Lerp(t.SliderEnd, 0.42)
    t.OnGradientShadow = t.SliderStart:Lerp(Color3.new(0, 0, 0), 0.55)
    -- The minimised pill's base: a deep, near-black tint of the accent (dark on light themes too, so its
    -- white lettering always reads); the slider gradient glows softly over it.
    t.PillBase = light and t.Text:Lerp(t.Accent, 0.14) or t.Background:Lerp(t.Accent, 0.08)
    -- Liquid glass (the window): how much of the game shows through the window's fill (content, and
    -- the half-step more solid sidebar), the soft light from the top edge, the 1 px specular line, the
    -- lit top of the rim, a lighter shadow under glass, and the BlurEffect size behind the window.
    t.GlassTransparency = light and 0.12 or 0.16
    t.GlassSidebarTransparency = light and 0.06 or 0.08
    t.GlassBoxTransparency = light and 0.3 or 0.42
    t.GlassSheenTransparency = light and 0.55 or 0.955
    t.GlassHighlight = Color3.new(1, 1, 1)
    t.GlassHighlightTransparency = light and 0.2 or 0.68
    t.GlassRim = t.Border:Lerp(Color3.new(1, 1, 1), light and 0.6 or 0.2)
    t.GlassShadowTransparency = light and 0.9 or 0.74
    t.GlassBlurSize = 12
    t.Shadow = Color3.new(0, 0, 0)
    t.ShadowTransparency = light and 0.86 or 0.55
    return t
end

Theme.Tokens = Theme.Derive(Theme.Presets.Fable)

-- Every themed property in the interface is recorded here: instance -> { Property = token }.
-- A theme change walks the registry once. Weak keys let destroyed instances fall out on their own.
Theme.Registry = setmetatable({}, { __mode = "k" })
-- Elements whose colours depend on their own state (a toggle that is on, a hovered row) register a
-- refresh function instead; it runs after the static properties have been repainted.
Theme.Refreshers = {}

function Theme.Get(token)
    return Theme.Tokens[token]
end

function Theme.Bind(instance, map)
    local entry = Theme.Registry[instance]
    if not entry then
        entry = {}
        Theme.Registry[instance] = entry
    end
    for property, token in pairs(map) do
        entry[property] = token
        instance[property] = Theme.Tokens[token]
    end
    return instance
end

function Theme.Unbind(instance, property)
    local entry = Theme.Registry[instance]
    if entry then entry[property] = nil end
end

function Theme.OnRefresh(fn)
    table.insert(Theme.Refreshers, fn)
    return fn
end

function Theme.OffRefresh(fn)
    local index = table.find(Theme.Refreshers, fn)
    if index then table.remove(Theme.Refreshers, index) end
end

function Theme.Apply(base, animate)
    Theme.Tokens = Theme.Derive(base)
    local info = TweenInfo.new(animate and 0.28 or 0, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
    for instance, entry in pairs(Theme.Registry) do
        if instance.Parent ~= nil then
            local goals = {}
            for property, token in pairs(entry) do
                local value = Theme.Tokens[token]
                if typeof(value) == "Color3" then
                    goals[property] = value
                elseif value ~= nil then
                    instance[property] = value
                end
            end
            if next(goals) then
                if animate then
                    TweenService:Create(instance, info, goals):Play()
                else
                    for property, value in pairs(goals) do instance[property] = value end
                end
            end
        end
    end
    for _, fn in ipairs(Theme.Refreshers) do
        pcall(fn, animate)
    end
end

-- Obsidian's scheme keys, mapped onto Fable's base tokens. Library.Scheme mirrors the live theme so a
-- script that reads or edits it the Obsidian way keeps working.
Theme.SchemeKeys = {
    BackgroundColor = "Background",
    MainColor = "Surface",
    AccentColor = "Accent",
    OutlineColor = "Border",
    FontColor = "Text",
    RedColor = "Danger",
    DarkColor = "Elevated",
}

function Theme.BaseFromScheme(scheme)
    local base = {}
    for _, key in ipairs({ "Background", "Surface", "Elevated", "Border", "Text", "Accent", "Danger" }) do
        base[key] = Theme.Tokens[key]
    end
    -- Keep the slider gradient only while the accent is unchanged; a new accent derives its own.
    local accent = scheme.AccentColor or scheme.Accent
    if typeof(accent) ~= "Color3" or accent == Theme.Tokens.Accent then
        base.SliderStart, base.SliderEnd = Theme.Tokens.SliderStart, Theme.Tokens.SliderEnd
    end
    if typeof(scheme.SliderStart) == "Color3" then base.SliderStart = scheme.SliderStart end
    if typeof(scheme.SliderEnd) == "Color3" then base.SliderEnd = scheme.SliderEnd end
    for schemeKey, token in pairs(Theme.SchemeKeys) do
        local value = scheme[schemeKey]
        if typeof(value) == "Color3" then base[token] = value end
    end
    for token in pairs(base) do
        local value = scheme[token]
        if typeof(value) == "Color3" then base[token] = value end
    end
    -- A five-colour scheme has no Elevated; place it between Surface and the text so inputs still read.
    if scheme.DarkColor == nil and scheme.Elevated == nil and scheme.MainColor ~= nil then
        base.Elevated = base.Surface:Lerp(base.Text, 0.04)
    end
    return base
end

function Theme.SchemeFromTokens()
    local scheme = {}
    for schemeKey, token in pairs(Theme.SchemeKeys) do
        scheme[schemeKey] = Theme.Tokens[token]
    end
    scheme.Font = Fable.Fonts and Fable.Fonts.Regular
    return scheme
end

-- ==== 02_util.lua ====
-------------------------------------------------------------------------------------------------------
-- Utilities: instance construction, fonts, motion, text measurement
-------------------------------------------------------------------------------------------------------
local U = {}
Fable.U = U

-- Builder Sans is Roblox's own UI typeface: neutral, tight and very legible at small sizes.
local BUILDER = "rbxasset://fonts/families/BuilderSans.json"
Fable.Fonts = {
    Family = BUILDER,
    -- Every weight renders Bold: the owner wants all text bold and easy to read.
    Regular = Font.new(BUILDER, Enum.FontWeight.Bold),
    Medium = Font.new(BUILDER, Enum.FontWeight.Bold),
    SemiBold = Font.new(BUILDER, Enum.FontWeight.Bold),
    Bold = Font.new(BUILDER, Enum.FontWeight.Bold),
    Mono = Font.fromEnum(Enum.Font.RobotoMono),
}
-- Every label records which weight it uses so Library:SetFont can re-skin the whole interface.
Fable.FontRegistry = setmetatable({}, { __mode = "k" })
-- Called after Library:SetFont, for layouts that depend on text width.
Fable.FontListeners = {}

function U.SetFamily(family)
    local fonts = Fable.Fonts
    fonts.Family = family
    fonts.Regular = Font.new(family, Enum.FontWeight.Bold)
    fonts.Medium = Font.new(family, Enum.FontWeight.Bold)
    fonts.SemiBold = Font.new(family, Enum.FontWeight.Bold)
    fonts.Bold = Font.new(family, Enum.FontWeight.Bold)
    for label, weight in pairs(Fable.FontRegistry) do
        if label.Parent ~= nil and weight ~= "Mono" then
            label.FontFace = fonts[weight]
        end
    end
end

-- Create("Frame", { Size = ..., Parent = ... }, { children }). Parent is applied last so the instance
-- is fully configured before it enters the tree.
function U.Create(class, props, children)
    local instance = Instance.new(class)
    local parent
    if props then
        for key, value in pairs(props) do
            if key == "Parent" then
                parent = value
            else
                instance[key] = value
            end
        end
    end
    if children then
        for _, child in ipairs(children) do child.Parent = instance end
    end
    if parent then instance.Parent = parent end
    return instance
end

-- A frame with no fill and no border: the building block for layout-only containers.
function U.Box(props)
    props = props or {}
    if props.BackgroundTransparency == nil then props.BackgroundTransparency = 1 end
    if props.BorderSizePixel == nil then props.BorderSizePixel = 0 end
    return U.Create("Frame", props)
end

function U.Corner(parent, radius)
    return U.Create("UICorner", { CornerRadius = UDim.new(0, radius or 6), Parent = parent })
end

function U.Stroke(parent, token, thickness, transparency)
    local stroke = U.Create("UIStroke", {
        Thickness = thickness or 1,
        Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = parent,
    })
    Theme.Bind(stroke, { Color = token or "Border" })
    return stroke
end

function U.Padding(parent, top, right, bottom, left)
    right = right or top
    bottom = bottom or top
    left = left or right
    return U.Create("UIPadding", {
        PaddingTop = UDim.new(0, top), PaddingRight = UDim.new(0, right),
        PaddingBottom = UDim.new(0, bottom), PaddingLeft = UDim.new(0, left),
        Parent = parent,
    })
end

function U.List(parent, padding, direction, align)
    return U.Create("UIListLayout", {
        Padding = UDim.new(0, padding or 0),
        FillDirection = direction or Enum.FillDirection.Vertical,
        HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = parent,
    })
end

-- A text label bound to the theme and the font registry.
function U.Text(props)
    local weight = props.Weight or "Regular"
    local token = props.Color or "Text"
    props.Weight = nil
    props.Color = nil
    if props.BackgroundTransparency == nil then props.BackgroundTransparency = 1 end
    if props.BorderSizePixel == nil then props.BorderSizePixel = 0 end
    props.FontFace = Fable.Fonts[weight]
    -- One size up from the design sizes so text reads clearly in game.
    props.TextSize = (props.TextSize or 14) + 1
    if props.TextXAlignment == nil then props.TextXAlignment = Enum.TextXAlignment.Left end
    if props.RichText == nil then props.RichText = true end
    local class = props.Class or "TextLabel"
    props.Class = nil
    local label = U.Create(class, props)
    Fable.FontRegistry[label] = weight
    Theme.Bind(label, { TextColor3 = token })
    return label
end

-- An invisible button laid over a region: input without any default Roblox button visuals.
function U.Hitbox(parent, zindex)
    return U.Create("TextButton", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = zindex or 1,
        Parent = parent,
    })
end

local EASE = {
    Fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    Base = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
}
U.Ease = EASE

function U.Tween(instance, goals, info)
    if typeof(info) == "string" then info = EASE[info] end
    local tween = TweenService:Create(instance, info or EASE.Base, goals)
    tween:Play()
    return tween
end

-- Measured widths are kept (GetTextBoundsAsync can yield), keyed by text, size and font; the cache
-- starts over once it holds a few hundred entries.
local widthCache, widthCount = {}, 0
function U.TextWidth(text, size, font)
    font = font or Fable.Fonts.Medium
    local key
    pcall(function() key = tostring(text) .. "\0" .. tostring(size) .. "\0" .. font.Family .. "\0" .. tostring(font.Weight) .. "\0" .. tostring(font.Style) end)
    if key and widthCache[key] then return widthCache[key] end
    local width, measured = U.MeasureText(text, size, font)
    -- Only a real measurement is kept, never the rough fallback.
    if key and measured then
        if widthCount >= 400 then widthCache, widthCount = {}, 0 end
        widthCache[key] = width
        widthCount = widthCount + 1
    end
    return width
end

function U.MeasureText(text, size, font)
    local ok, bounds = pcall(function()
        local params = Instance.new("GetTextBoundsParams")
        params.Text = text
        params.Size = size
        params.Font = font or Fable.Fonts.Medium
        params.Width = 10000
        return TextService:GetTextBoundsAsync(params)
    end)
    if ok and bounds then return bounds.X, true end
    return #tostring(text) * size * 0.52, false
end

function U.Round(value, places)
    local mult = 10 ^ (places or 0)
    return math.floor(value * mult + 0.5) / mult
end

function U.Clamp(value, low, high)
    if value < low then return low end
    if value > high then return high end
    return value
end

function U.FormatNumber(value, places)
    places = places or 0
    if places <= 0 then return tostring(math.floor(value + 0.5)) end
    local text = string.format("%." .. places .. "f", value)
    return text
end

function U.Find(list, value)
    for index, item in ipairs(list) do
        if item == value then return index end
    end
    return nil
end

function U.Connect(signal, fn)
    local connection = signal:Connect(fn)
    table.insert(Library.Signals, connection)
    return connection
end

-- Connects fn for a single firing. The connection is tracked (so Unload still cuts it if it never
-- fires) and drops out of Library.Signals once it has run, so repeated use never piles up.
-- Disconnects a tracked connection and takes it out of Library.Signals.
function U.Drop(connection)
    if not connection then return end
    connection:Disconnect()
    local index = U.Find(Library.Signals, connection)
    if index then table.remove(Library.Signals, index) end
end

function U.Once(signal, fn)
    local connection
    connection = signal:Connect(function(...)
        U.Drop(connection)
        fn(...)
    end)
    table.insert(Library.Signals, connection)
    return connection
end

function U.MouseLocation()
    return UserInputService:GetMouseLocation()
end

function U.IsPointer(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

-- The first character of text, whole (a letter like "É" or an emoji is several bytes), upper-cased
-- when it is a plain ASCII letter. Used for the one-letter badges.
function U.Initial(text)
    local first = string.match(tostring(text or ""), "^[%z\1-\127\194-\244][\128-\191]*") or ""
    if #first == 1 then first = string.upper(first) end
    return first
end

-- During a drag only the finger that started it counts (a thumb on the movement stick must not
-- move or end it); a mouse always counts. first is the InputObject that began the drag.
function U.SameTouch(first, input)
    return input.UserInputType ~= Enum.UserInputType.Touch or input == first
end

function U.IsMove(input)
    return input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch
end

-- True when the point (screen pixels) lies inside a GuiObject's on-screen rectangle.
function U.Inside(gui, point)
    local pos, size = gui.AbsolutePosition, gui.AbsoluteSize
    return point.X >= pos.X and point.X <= pos.X + size.X and point.Y >= pos.Y and point.Y <= pos.Y + size.Y
end

-- Hover/press feedback for a filled control: background fades between three theme tokens (0.12 s for
-- hover, 0.08 s for press). The first paint snaps, so a control never fades in on creation.
function U.HoverFill(target, hitbox, tokens, isEnabled)
    tokens = tokens or {}
    local rest, hover, pressed = tokens[1] or "Elevated", tokens[2] or "Hover", tokens[3] or "Pressed"
    local state = { Hovered = false, Pressed = false }
    local function paint(animate)
        local token = rest
        if not isEnabled or isEnabled() then
            if state.Pressed then token = pressed elseif state.Hovered then token = hover end
        end
        if animate and Fable.TweenBind and Fable.Motion then
            Fable.TweenBind(target, { BackgroundColor3 = token }, state.Pressed and Fable.Motion.Press or Fable.Motion.Hover)
        else
            Theme.Bind(target, { BackgroundColor3 = token })
        end
    end
    hitbox.MouseEnter:Connect(function() state.Hovered = true paint(true) end)
    hitbox.MouseLeave:Connect(function() state.Hovered = false state.Pressed = false paint(true) end)
    hitbox.MouseButton1Down:Connect(function() state.Pressed = true paint(true) end)
    hitbox.MouseButton1Up:Connect(function() state.Pressed = false paint(true) end)
    paint(false)
    state.Paint = function() paint(false) end
    return state
end

-- Chevron drawn from two thin rotated bars, so it never depends on an image asset loading.
function U.Chevron(parent, size, token)
    size = size or 8
    local holder = U.Box({ Size = UDim2.fromOffset(size + 2, size + 2), Parent = parent })
    local length = math.floor(size * 0.72 + 0.5)
    for index, rotation in ipairs({ 45, -45 }) do
        local bar = U.Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, (index == 1 and -1 or 1) * math.floor(length * 0.34 + 0.5), 0.5, 0),
            Size = UDim2.fromOffset(length, 2),
            Rotation = rotation,
            BorderSizePixel = 0,
            Parent = holder,
        })
        U.Corner(bar, 1)
        Theme.Bind(bar, { BackgroundColor3 = token or "TextMuted" })
    end
    return holder
end

-- Check mark drawn from two bars, as above. The tick runs (1,5) -> (5,9) -> (11,1) inside a 12x10 box;
-- both legs are centred on whole pixels with even lengths, so every offset is a whole number and the
-- mark renders crisp. The long leg runs 1 px past the joint to close the elbow without a notch.
function U.Check(parent, token)
    local holder = U.Box({
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(12, 10),
        Parent = parent,
    })
    local short = U.Create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(3, 7),
        Size = UDim2.fromOffset(6, 2),
        Rotation = 45,
        BorderSizePixel = 0,
        Parent = holder,
    })
    local long = U.Create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(8, 5),
        Size = UDim2.fromOffset(12, 2),
        Rotation = -53,
        BorderSizePixel = 0,
        Parent = holder,
    })
    U.Corner(short, 1)
    U.Corner(long, 1)
    Theme.Bind(short, { BackgroundColor3 = token or "OnAccent" })
    Theme.Bind(long, { BackgroundColor3 = token or "OnAccent" })
    return holder
end

-- Soft drop shadow: a blurred 9-slice image behind a panel. Purely cosmetic; if the asset is
-- unavailable the panel simply has no shadow.
local SHADOW_IMAGE = "rbxassetid://6014261993"
function U.Shadow(parent, spread, zindex)
    spread = spread or 28
    local shadow = U.Create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 6),
        Size = UDim2.new(1, spread * 2, 1, spread * 2),
        BackgroundTransparency = 1,
        Image = SHADOW_IMAGE,
        ScaleType = Enum.ScaleType.Slice,
        SliceCenter = Rect.new(49, 49, 450, 450),
        ImageTransparency = Theme.Tokens.ShadowTransparency,
        ZIndex = zindex or 0,
        Parent = parent,
    })
    Theme.Bind(shadow, { ImageColor3 = "Shadow", ImageTransparency = "ShadowTransparency" })
    return shadow
end

-- Drag a frame by a handle. Positions are kept in offset so the window stays where it was put.
function U.Draggable(frame, handle, onMove)
    local dragging, startPoint, startPos, first
    handle.InputBegan:Connect(function(input)
        if not U.IsPointer(input) then return end
        dragging, first = true, input
        startPoint = Vector2.new(input.Position.X, input.Position.Y)
        startPos = frame.Position
    end)
    U.Connect(UserInputService.InputChanged, function(input)
        if not dragging or not U.IsMove(input) or not U.SameTouch(first, input) then return end
        local scale = Library.DPIScale
        local delta = (Vector2.new(input.Position.X, input.Position.Y) - startPoint) / scale
        -- Whole-pixel offsets only: a fractional position blurs every label inside the frame.
        frame.Position = UDim2.new(startPos.X.Scale, math.floor(startPos.X.Offset + delta.X + 0.5),
            startPos.Y.Scale, math.floor(startPos.Y.Offset + delta.Y + 0.5))
        if onMove then onMove() end
    end)
    U.Connect(UserInputService.InputEnded, function(input)
        if U.IsPointer(input) and U.SameTouch(first, input) then dragging, first = false, nil end
    end)
end

-- ==== 03_core.lua ====
-------------------------------------------------------------------------------------------------------
-- Core runtime: the ScreenGui, its layers, callbacks, tooltips and popups
-------------------------------------------------------------------------------------------------------
local Create, Box, Corner, Stroke, Padding, List, Text, Hitbox, Tween =
    U.Create, U.Box, U.Corner, U.Stroke, U.Padding, U.List, U.Text, U.Hitbox, U.Tween

function Library:SafeCallback(fn, ...)
    if typeof(fn) ~= "function" then return end
    local results = { pcall(fn, ...) }
    if not results[1] then
        local message = tostring(results[2])
        warn("[FableUI] callback error: " .. message)
        if self.NotifyOnError then
            self:Notify({ Title = "Callback error", Description = message, Time = 5 })
        end
        return
    end
    return unpackArgs(results, 2)
end

function Library:GiveSignal(connection)
    table.insert(self.Signals, connection)
    return connection
end

function Library:OnUnload(callback)
    table.insert(self.UnloadSignals, callback)
end

-- Where the interface lives: the executor's hidden container if it has one, CoreGui if it can be
-- reached, otherwise the player's own PlayerGui (which is also what Studio uses).
local function mountTarget()
    if typeof(gethui) == "function" then
        local ok, container = pcall(gethui)
        if ok and container then return container end
    end
    local ok = pcall(function() return CoreGui:GetChildren() end)
    if ok and not RunService:IsStudio() then return CoreGui end
    if LocalPlayer then
        return LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 5)
    end
    return CoreGui
end

local ScreenGui = Create("ScreenGui", {
    Name = "FableUI",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 9999,
})
pcall(function() ScreenGui.Parent = mountTarget() end)
if ScreenGui.Parent == nil then ScreenGui.Parent = CoreGui end
Library.ScreenGui = ScreenGui

local function layer(name, zindex)
    local frame = Box({ Name = name, Size = UDim2.fromScale(1, 1), ZIndex = zindex, Parent = ScreenGui })
    local scale = Create("UIScale", { Scale = Library.DPIScale, Parent = frame })
    return frame, scale
end

-- Windows, then anything that floats above them (dropdowns, pickers, tooltips), then toasts.
Fable.WindowLayer, Fable.WindowScale = layer("Windows", 10)
Fable.OverlayLayer, Fable.OverlayScale = layer("Overlay", 50)
Fable.NotifyLayer, Fable.NotifyScale = layer("Notifications", 80)

-- Converts a screen-space point into the overlay layer's local, unscaled offset space.
function Fable.ToOverlay(point)
    local origin = Fable.OverlayLayer.AbsolutePosition
    return (point - origin) / Library.DPIScale
end

-- The top-bar inset. Touch InputObject positions are measured below it, while this ScreenGui (which
-- ignores the inset) and GetMouseLocation measure from the very top of the screen.
function Fable.GuiInset()
    local ok, inset = pcall(function() return game:GetService("GuiService"):GetGuiInset() end)
    if ok and typeof(inset) == "Vector2" then return inset end
    return Vector2.new(0, 0)
end

-- Roblox's top bar (menu, chat and backpack buttons) covers the top of the screen, and this ScreenGui
-- draws over it. The floating layer (watermark, keybind list, popups, tooltips) starts just below the
-- bar, so a dark chip or panel never lands on top of Roblox's own buttons as a black strip. Every
-- placement in that layer goes through Fable.ToOverlay, so nothing else changes. Re-fitted whenever
-- the menu is shown, in case a game hides or shows the top bar.
function Fable.TopInset()
    return math.max(0, math.floor(Fable.GuiInset().Y + 0.5))
end

function Fable.FitOverlay()
    local top = Fable.TopInset()
    local layer = Fable.OverlayLayer
    if layer.Position.Y.Offset ~= top then
        layer.Position = UDim2.fromOffset(0, top)
        layer.Size = UDim2.new(1, 0, 1, -top)
    end
    return top
end
Fable.FitOverlay()

-- Screen point of a pointer input, in the same space as AbsolutePosition.
function Fable.PointerPoint(input)
    if input and input.UserInputType == Enum.UserInputType.Touch then
        return Vector2.new(input.Position.X, input.Position.Y) + Fable.GuiInset()
    end
    return U.MouseLocation()
end

-------------------------------------------------------------------------------------------------------
-- Tooltip
-------------------------------------------------------------------------------------------------------
local Tooltip = {}
Fable.Tooltip = Tooltip

-- Motion presets shared by the structural pieces (popups, tabs, buttons, toasts).
Fable.Motion = {
    -- Zero length: takes over from any tween still running on the same property. Shared, not made per paint.
    Instant = TweenInfo.new(0),
    PageRise = TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    Slide = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    Sheen = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
    HeaderLag = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, 0.03),
    Hover = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    Press = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    State = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    Open = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    Close = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
}

-- Re-binds a property to a theme token, but glides there from the current value instead of jumping.
-- The registry still holds the token, so theme switches repaint it as usual.
function Fable.TweenBind(instance, map, info)
    local goals, from = {}, {}
    for property, token in pairs(map) do from[property] = instance[property] end
    Theme.Bind(instance, map)
    for property, token in pairs(map) do
        goals[property] = Theme.Get(token)
        instance[property] = from[property]
    end
    return Tween(instance, goals, info or Fable.Motion.State)
end

-- Draws a UIStroke inside its frame's edge where the engine supports it, so a CanvasGroup (which
-- clips to its own bounds) never cuts its border off.
function Fable.InnerStroke(stroke)
    pcall(function() stroke.BorderStrokePosition = Enum.BorderStrokePosition.Inner end)
    return stroke
end

-- A group that can fade as one piece (children included). Falls back to a plain Frame.
function Fable.FadeGroup(props)
    local ok, group = pcall(Create, "CanvasGroup", props)
    if ok and group then return group end
    return Create("Frame", props)
end

do
    local frame = Fable.FadeGroup({
        Name = "Tooltip",
        -- Sized by its text alone: without an explicit zero size the frame keeps Roblox's default
        -- 100 x 100 as a minimum and every tip shows as a large dark square.
        Size = UDim2.fromOffset(0, 0),
        AutomaticSize = Enum.AutomaticSize.XY,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 200,
        Parent = Fable.OverlayLayer,
    })
    Theme.Bind(frame, { BackgroundColor3 = "Elevated" })
    Corner(frame, 7)
    Fable.InnerStroke(Stroke(frame, "BorderStrong"))
    Padding(frame, 7, 10, 7, 10)
    Create("UISizeConstraint", { MaxSize = Vector2.new(260, 400), Parent = frame })
    local label = Text({
        AutomaticSize = Enum.AutomaticSize.XY,
        Size = UDim2.fromOffset(0, 0),
        TextSize = 13,
        TextWrapped = true,
        Color = "TextMuted",
        ZIndex = 201,
        Parent = frame,
    })
    -- The label wraps at 240 px (the frame's 260 less its padding); without this a long tip would grow
    -- past the frame instead of wrapping inside it.
    Create("UISizeConstraint", { MaxSize = Vector2.new(240, 400), Parent = label })
    Tooltip.Frame, Tooltip.Label = frame, label

    local owner, pending, shownAt = nil, 0, 0
    local canFade = frame:IsA("CanvasGroup")
    function Tooltip.Attach(gui, getText)
        gui.MouseEnter:Connect(function()
            local text = getText()
            if not text or text == "" then return end
            owner = gui
            pending = pending + 1
            local ticket = pending
            task.delay(0.35, function()
                if owner ~= gui or ticket ~= pending or Library.Unloaded then return end
                -- The element may have been hidden (tab switch, closed window) while the delay ran.
                if Fable.Shown and not Fable.Shown(gui) then owner = nil return end
                label.Text = text
                shownAt = os.clock()
                -- Fades in while rising a few pixels toward the pointer offset.
                if canFade then
                    frame.GroupTransparency = 1
                    Tween(frame, { GroupTransparency = 0 }, Fable.Motion.Open)
                end
                frame.Visible = true
            end)
        end)
        gui.MouseLeave:Connect(function()
            if owner == gui then
                owner = nil
                frame.Visible = false
            end
        end)
    end

    local nextCheck, lastX, lastY = 0, nil, nil
    U.Connect(RunService.RenderStepped, function()
        if not frame.Visible then return end
        -- MouseLeave never fires for an element that is hidden under the pointer, so check here
        -- (four times a second: walking the ancestors every frame adds nothing you could see).
        local now = os.clock()
        if owner == nil or (now >= nextCheck and (owner.Parent == nil or (Fable.Shown and not Fable.Shown(owner)))) then
            owner = nil
            frame.Visible = false
            return
        end
        if now >= nextCheck then nextCheck = now + 0.25 end
        local scale = Library.DPIScale
        local point = Fable.ToOverlay(U.MouseLocation())
        local layerSize = Fable.OverlayLayer.AbsoluteSize / scale
        local size = frame.AbsoluteSize / scale
        local t = U.Clamp((os.clock() - shownAt) / 0.16, 0, 1)
        local rise = math.floor(5 * (1 - t) * (1 - t) + 0.5)
        -- Below and right of the pointer; flipped to the other side when it would leave the screen.
        local x, y = point.X + 14, point.Y + 18
        if layerSize.X > 0 and x + size.X > layerSize.X - 8 then x = point.X - size.X - 10 end
        if layerSize.Y > 0 and y + size.Y > layerSize.Y - 8 then y = point.Y - size.Y - 10 end
        x, y = math.max(8, x), math.max(8, y)
        x, y = math.floor(x + 0.5), math.floor(y + rise + 0.5)
        -- A still pointer leaves the tooltip where it is: no write.
        if x == lastX and y == lastY then return end
        lastX, lastY = x, y
        frame.Position = UDim2.fromOffset(x, y)
    end)
end

-------------------------------------------------------------------------------------------------------
-- Popups: one floating panel at a time (dropdown list, colour picker, keybind mode menu).
-- Clicking anywhere outside the open popup and its anchor closes it. Panels open with a short fade,
-- a 0.96 -> 1 scale and a 4 px slide away from their anchor, and close a little faster.
-------------------------------------------------------------------------------------------------------
local Popup = { Current = nil, Motion = setmetatable({}, { __mode = "k" }) }
Fable.Popup = Popup

local function motionOf(panel)
    local state = Popup.Motion[panel]
    if not state then
        state = {
            Scale = panel:FindFirstChildOfClass("UIScale") or Create("UIScale", { Name = "PopScale", Parent = panel }),
            Ticket = 0,
        }
        Popup.Motion[panel] = state
    end
    return state
end

local function shadowOf(panel)
    local shadow = Fable.Shadows and Fable.Shadows[panel]
    if shadow and shadow.Parent then return shadow end
    return nil
end

local function animateIn(panel, anchor)
    local state = motionOf(panel)
    state.Ticket = state.Ticket + 1
    local target = panel.Position
    local below = true
    if anchor and anchor.Parent then
        local top = Fable.ToOverlay(anchor.AbsolutePosition)
        below = target.Y.Offset >= top.Y
    end
    local w = panel.Size.X.Offset
    local h = panel.Size.Y.Offset
    if h <= 0 then h = panel.AbsoluteSize.Y / Library.DPIScale end
    local s0 = 0.96
    local dx = math.floor(w * (1 - s0) / 2 + 0.5)
    local dy = below and -4 or (math.floor(h * (1 - s0) + 0.5) + 4)
    local info = Fable.Motion.Open
    panel.Position = UDim2.new(target.X.Scale, target.X.Offset + dx, target.Y.Scale, target.Y.Offset + dy)
    state.Scale.Scale = s0
    if panel:IsA("CanvasGroup") then panel.GroupTransparency = 1 end
    local shadow = shadowOf(panel)
    -- The shadow fades with the panel; its theme binding is lifted for the motion and restored after.
    if shadow then Theme.Unbind(shadow, "ImageTransparency") shadow.ImageTransparency = 1 end
    panel.Visible = true
    Tween(state.Scale, { Scale = 1 }, info)
    state.PositionTween = Tween(panel, { Position = target }, info)
    if panel:IsA("CanvasGroup") then Tween(panel, { GroupTransparency = 0 }, info) end
    if shadow then
        Tween(shadow, { ImageTransparency = Theme.Get("ShadowTransparency") }, info)
        local ticket = state.Ticket
        task.delay(info.Time, function()
            if state.Ticket ~= ticket or shadow.Parent == nil then return end
            Theme.Bind(shadow, { ImageTransparency = "ShadowTransparency" })
        end)
    end
end

local function animateOut(panel)
    local state = motionOf(panel)
    state.Ticket = state.Ticket + 1
    local ticket = state.Ticket
    if state.PositionTween then state.PositionTween:Cancel() state.PositionTween = nil end
    if not panel:IsA("CanvasGroup") or Library.Unloaded then
        panel.Visible = false
        state.Scale.Scale = 1
        local shadow = shadowOf(panel)
        if shadow then Theme.Bind(shadow, { ImageTransparency = "ShadowTransparency" }) end
        return
    end
    local info = Fable.Motion.Close
    Tween(state.Scale, { Scale = 0.98 }, info)
    Tween(panel, { GroupTransparency = 1 }, info)
    local shadow = shadowOf(panel)
    if shadow then Theme.Unbind(shadow, "ImageTransparency") Tween(shadow, { ImageTransparency = 1 }, info) end
    task.delay(info.Time, function()
        if state.Ticket ~= ticket or Library.Unloaded or panel.Parent == nil then return end
        if Popup.IsOpen(panel) then return end
        panel.Visible = false
        state.Scale.Scale = 1
        panel.GroupTransparency = 0
        if shadow and shadow.Parent then Theme.Bind(shadow, { ImageTransparency = "ShadowTransparency" }) end
    end)
end

function Popup.Open(panel, anchor, onClose)
    if Popup.Current and Popup.Current.Panel ~= panel then Popup.Close() end
    local reopen = Popup.Current and Popup.Current.Panel == panel
    Popup.Current = { Panel = panel, Anchor = anchor, OnClose = onClose }
    if reopen and panel.Visible then return end
    animateIn(panel, anchor)
end

function Popup.Close()
    local current = Popup.Current
    if not current then return end
    Popup.Current = nil
    animateOut(current.Panel)
    if current.OnClose then Library:SafeCallback(current.OnClose) end
end

function Popup.IsOpen(panel)
    return Popup.Current ~= nil and Popup.Current.Panel == panel
end

-- Places a panel directly under (or above, if there is no room below) an anchor element.
function Popup.Place(panel, anchor, width, gap)
    gap = gap or 6
    local scale = Library.DPIScale
    local state = Popup.Motion[panel]
    -- A placement while the open motion runs wins over the motion's own target.
    if state and state.PositionTween then state.PositionTween:Cancel() state.PositionTween = nil end
    local popScale = (state and state.Scale.Scale > 0) and state.Scale.Scale or 1
    local topLeft = Fable.ToOverlay(anchor.AbsolutePosition)
    local anchorSize = anchor.AbsoluteSize / scale
    local layerSize = Fable.OverlayLayer.AbsoluteSize / scale
    local w = width or anchorSize.X
    local h = panel.AbsoluteSize.Y / scale / popScale
    if h <= 0 then h = panel.Size.Y.Offset end
    -- A given width right-aligns the panel to its anchor; otherwise it starts at the anchor's left edge.
    -- Either way it stays 6 px inside the screen.
    local x = width and (topLeft.X + anchorSize.X - w) or topLeft.X
    x = U.Clamp(x, 6, math.max(6, layerSize.X - w - 6))
    local y = topLeft.Y + anchorSize.Y + gap
    if y + h > layerSize.Y - 6 then
        y = math.max(6, topLeft.Y - h - gap)
    end
    panel.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
    if width then panel.Size = UDim2.fromOffset(math.floor(w + 0.5), panel.Size.Y.Offset) end
end

U.Connect(UserInputService.InputBegan, function(input)
    local current = Popup.Current
    if not current then return end
    if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch
        and input.UserInputType ~= Enum.UserInputType.MouseButton2 then
        return
    end
    local point = Fable.PointerPoint(input)
    if U.Inside(current.Panel, point) then return end
    if current.Anchor and U.Inside(current.Anchor, point) then return end
    Popup.Close()
end)

-- A floating panel in the overlay layer, styled like every other surface. It is a CanvasGroup so the
-- whole panel fades as one piece, and it carries a soft shadow that sits just under it in the layer.
function Fable.Panel(props)
    local panel = Fable.FadeGroup({
        Name = props.Name or "Panel",
        Size = props.Size or UDim2.fromOffset(200, 100),
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 100,
        ClipsDescendants = props.Clip == true,
        Parent = Fable.OverlayLayer,
    })
    Theme.Bind(panel, { BackgroundColor3 = "Surface" })
    Corner(panel, 9)
    Fable.InnerStroke(Stroke(panel, "BorderStrong"))
    if Fable.TrackShadow then Fable.TrackShadow(panel, Fable.OverlayLayer, 18, 99) end
    return panel
end

-- ==== 04_window.lua ====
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
    return Fable.TweenBind(instance, { [property] = token }, tweenInfo or U.Ease.Fast)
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
        local resizing, startPoint, startSize, first
        gripHit.InputBegan:Connect(function(input)
            if not U.IsPointer(input) then return end
            resizing, first = true, input
            gripHeld = true
            paintGrip()
            startPoint = Vector2.new(input.Position.X, input.Position.Y)
            startSize = root.AbsoluteSize / Library.DPIScale
        end)
        U.Connect(UserInputService.InputChanged, function(input)
            if not resizing or not U.IsMove(input) or not U.SameTouch(first, input) then return end
            local delta = (Vector2.new(input.Position.X, input.Position.Y) - startPoint) / Library.DPIScale
            local w = math.max(WC.MIN_SIZE.X, startSize.X + delta.X)
            local h = math.max(WC.MIN_SIZE.Y, startSize.Y + delta.Y)
            root.Size = UDim2.fromOffset(math.floor(w), math.floor(h))
        end)
        U.Connect(UserInputService.InputEnded, function(input)
            if U.IsPointer(input) and resizing and U.SameTouch(first, input) then
                resizing, first = false, nil
                gripHeld = false
                paintGrip()
            end
        end)
    end
    if info.Resizable == false then grip.Visible = false end

    -- Minimise: the window folds into a floating gradient pill ---------------------------------------
    -- A dark capsule with the slider's violet as a soft moving glow, a faint pixel grid, a highlight
    -- sweeping through it and a light from above. On top, left to right: the Fable logo, a hairline,
    -- the pill text ("KEYLESS | discord.gg/fablehub" by default, CreateWindow{ PillText = ... } to
    -- change), then the search and hide buttons.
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
        -- (the gradient layer is mostly see-through), a barely-there pixel grid and a quiet rim.
        -- GlowRest is the gradient layer's transparency; PixelsRest / PixelsHover the grid's.
        Pitch = 4, GroupRows = 7, Cycle = 5.5, Sweep = 0.45,
        StrokeRest = 0.88, StrokeHover = 0.76, ShineRest = 0.94, ShineHover = 0.88,
        SheenRest = 0.95, SheenHover = 0.92, Scrim = 1, GlowRest = 0.72,
        PixelsRest = 0.95, PixelsHover = 0.92,
        Groups = {}, Width = -1, Hovered = false,
    }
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

    -- One animation frame: colours flow and the highlight sweeps (it rests off to the side between
    -- sweeps, written once rather than every frame).
    function PillFX.Step(t)
        local phase = (t % PillFX.Cycle) / PillFX.Cycle
        if PillFX.Base then PillFX.Gradient.Offset = Vector2.new(phase * 0.5 - 0.5, 0) end
        if not PillFX.IsGroup then return end
        local sweep = phase / PillFX.Sweep
        if sweep <= 1 then
            local eased = sweep * sweep * (3 - 2 * sweep)
            PillFX.ShineGradient.Offset = Vector2.new(eased * 1.3 - 0.65, 0)
            PillFX.ShineIdle = false
        elseif not PillFX.ShineIdle then
            PillFX.ShineGradient.Offset = Vector2.new(-1, 0)
            PillFX.ShineIdle = true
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
        layoutFooter()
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
        if Fable.MobileLetter then Fable.MobileLetter.Text = U.Initial(self.Title) end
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
        Tween(tabDescription, { TextTransparency = 0, Position = UDim2.new(0, 0, 0.5, DESCRIPTION_Y) }, Fable.Motion.HeaderLag)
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
        Text = U.Initial(Library.Window and Library.Window.Title or "F"),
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

-- ==== 05_layout.lua ====
-------------------------------------------------------------------------------------------------------
-- Tabs, groupboxes, tabboxes, dependency boxes and the warning box
-------------------------------------------------------------------------------------------------------

-- Every container (groupbox, tabbox page, dependency box) shares these methods. Element constructors
-- (AddToggle, AddSlider, ...) are added to it by the element files that follow.
local Container = {}
Container.__index = Container

-- A soft shadow behind a floating surface (popups, toasts). The ScreenGui sorts siblings, so a shadow
-- made inside the surface would paint over it; this one lives in the given layer, just under the
-- surface, and follows its on-screen rectangle.
-- drop (default 4) moves the shadow down by that many pixels, so less of it shows above the surface.
Fable.Shadows = setmetatable({}, { __mode = "k" })
function Fable.TrackShadow(target, layer, spread, zindex, drop)
    spread = spread or 18
    drop = drop or 4
    -- One shadow per surface: a second call (a panel that already got one from Fable.Panel) reuses it.
    local existing = Fable.Shadows[target]
    if existing and existing.Parent then return existing end
    local shadow = U.Shadow(layer, spread, zindex or 0)
    Fable.Shadows[target] = shadow
    shadow.Name = "Shadow"
    shadow.AnchorPoint = Vector2.new(0, 0)
    shadow.Visible = false
    local function sync()
        if target.Parent == nil or shadow.Parent == nil then return end
        local scale = Library.DPIScale
        local pos = (target.AbsolutePosition - layer.AbsolutePosition) / scale
        local size = target.AbsoluteSize / scale
        shadow.Position = UDim2.fromOffset(math.floor(pos.X - spread + 0.5), math.floor(pos.Y - spread + drop + 0.5))
        shadow.Size = UDim2.fromOffset(math.floor(size.X + spread * 2 + 0.5), math.floor(size.Y + spread * 2 + 0.5))
        local shown = target.Visible and size.X > 0 and size.Y > 0
        local parent = target.Parent
        while shown and parent and parent ~= layer and parent:IsA("GuiObject") do
            shown = parent.Visible
            parent = parent.Parent
        end
        shadow.Visible = shown
    end
    for _, property in ipairs({ "AbsolutePosition", "AbsoluteSize", "Visible" }) do
        target:GetPropertyChangedSignal(property):Connect(sync)
    end
    local root = layer.Parent or layer
    local function gone()
        if shadow.Parent then shadow:Destroy() end
    end
    target.Destroying:Connect(gone)
    target.AncestryChanged:Connect(function()
        if not target:IsDescendantOf(root) then gone() else sync() end
    end)
    sync()
    return shadow
end

function Container:NextOrder()
    self._order = (self._order or 0) + 1
    return self._order
end

function Fable.NewContainer(content, tab, parent)
    local container = setmetatable({
        Content = content,
        Tab = tab,
        Parent = parent,
        Elements = {},
        _order = 0,
    }, Container)
    return container
end

-- Shows or hides an element's row, honouring both its own Visible flag and the current search.
function Fable.RefreshElement(element)
    if element.Holder then
        local shown = element.Visible ~= false and not element.SearchHidden
        element.Holder.Visible = shown
        if not shown then Fable.ClosePopupsIn(element.Holder) end
    end
end

-- Closes the open popup (dropdown list, picker, mode menu) when its anchor sits inside gui, so a list
-- never floats on alone after its element was hidden.
function Fable.ClosePopupsIn(gui)
    local current = Fable.Popup.Current
    local anchor = current and current.Anchor
    if anchor and (anchor == gui or anchor:IsDescendantOf(gui)) then Fable.Popup.Close() end
end

-- A full-width row in a container that an element draws into.
function Fable.NewRow(container, height, element)
    local holder = Box({
        Name = element and element.Type or "Row",
        Size = UDim2.new(1, 0, 0, height or 30),
        LayoutOrder = container:NextOrder(),
        Parent = container.Content,
    })
    if element then
        element.Holder = holder
        element.Container = container
        element.Visible = element.Visible ~= false
        table.insert(container.Elements, element)
        Fable.RefreshElement(element)
    end
    return holder
end

-- Shared element methods, mixed into each element type.
local ElementBase = {}
Fable.ElementBase = ElementBase

function ElementBase:SetVisible(visible)
    self.Visible = visible ~= false
    Fable.RefreshElement(self)
    if self.Container and self.Container.Tab then self.Container.Tab:_refreshBoxes() end
end

-- Stores the handler; it runs on the next change (Obsidian behaviour), not straight away.
function ElementBase:OnChanged(fn)
    self.Changed = fn
end

function Fable.Element(kind, fields)
    local element = fields or {}
    element.Type = kind
    for key, fn in pairs(ElementBase) do
        if element[key] == nil then element[key] = fn end
    end
    return element
end

-- Calls an element's callbacks and changed handlers after its value moved.
function Fable.Fire(element, ...)
    Library:SafeCallback(element.Callback, ...)
    Library:SafeCallback(element.Changed, ...)
    Library:UpdateDependencyBoxes()
end

-------------------------------------------------------------------------------------------------------
-- Tab
-------------------------------------------------------------------------------------------------------
local Tab = {}
Tab.__index = Tab

function Fable.NewTab(window, name, icon, description)
    if typeof(name) == "table" then
        icon, description, name = name.Icon, name.Description, name.Name
    end
    name = tostring(name or ("Tab " .. (#window.TabOrder + 1)))

    local tab = setmetatable({
        Name = name,
        Description = description,
        Window = window,
        Groupboxes = {},
        Tabboxes = {},
        Boxes = {},
    }, Tab)

    -- Sidebar button -----------------------------------------------------------------------------
    local button = Create("Frame", {
        Name = name,
        Size = UDim2.new(1, 0, 0, 36),
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        LayoutOrder = #window.TabOrder + 1,
        Parent = window.TabList,
    })
    Theme.Bind(button, { BackgroundColor3 = "Elevated" })
    Corner(button, 7)
    -- The active row is a small raised card: Elevated fill with the same hairline as the groupboxes.
    local rowStroke = Stroke(button, "Border", 1, 1)

    -- Every tab carries an icon: the one given, or one guessed from its name, or its initial as a
    -- last resort when icons could not be fetched.
    local resolved = Fable.ResolveIcon(icon) or (icon ~= false and Fable.ResolveIcon(Fable.GuessIcon(name))) or nil
    local iconLabel
    local tile = Create("Frame", {
        Name = "Icon",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 6, 0.5, 0),
        Size = UDim2.fromOffset(26, 26),
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        Parent = button,
    })
    -- The icon stands on its own: no backing tile. Only its colour marks the active tab.
    if resolved then
        iconLabel = Create("ImageLabel", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(16, 16),
            BackgroundTransparency = 1,
            Parent = tile,
        })
        Fable.ApplyIcon(iconLabel, resolved)
        Theme.Bind(iconLabel, { ImageColor3 = "TextMuted" })
    else
        iconLabel = Text({
            Size = UDim2.fromScale(1, 1),
            Text = U.Initial(name),
            TextSize = 13,
            Weight = "SemiBold",
            Color = "TextMuted",
            TextXAlignment = Enum.TextXAlignment.Center,
            Parent = tile,
        })
    end
    local label = Text({
        Position = UDim2.fromOffset(42, 0),
        Size = UDim2.new(1, -50, 1, 0),
        Text = name,
        TextSize = 13,
        Weight = "Medium",
        Color = "TextMuted",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = button,
    })
    local hit = Hitbox(button, 2)
    local hovered, pressed = false, false

    local function paint(animate)
        local active = window.ActiveTab == tab
        local motion = Fable.Motion
        local info = animate and motion.State or motion.Instant
        local textToken = (active or hovered) and "Text" or "TextMuted"
        local iconToken = active and "AccentText" or (hovered and "Text" or "TextMuted")
        local iconProp = iconLabel:IsA("ImageLabel") and "ImageColor3" or "TextColor3"
        if animate then
            Fable.TweenBind(label, { TextColor3 = textToken }, motion.Hover)
            Fable.TweenBind(iconLabel, { [iconProp] = iconToken }, info)
        else
            Theme.Bind(label, { TextColor3 = textToken })
            Theme.Bind(iconLabel, { [iconProp] = iconToken })
        end
        -- Press: the row fills solid for a beat. (A UIScale sink would shrink the row toward its top-left
        -- corner, since the list layout pins rows by that corner.)
        local fill = (active or pressed) and 0 or (hovered and 0.5 or 1)
        local fillToken = (pressed and not active) and "Hover" or "Elevated"
        if animate then Fable.TweenBind(button, { BackgroundColor3 = fillToken }, pressed and motion.Press or motion.Hover)
        else Theme.Bind(button, { BackgroundColor3 = fillToken }) end
        Tween(button, { BackgroundTransparency = fill }, animate and (pressed and motion.Press or motion.Hover) or info)
        Tween(rowStroke, { Transparency = active and 0 or 1 }, info)
        -- The label leans 2 px right on hover, then settles back.
        Tween(label, { Position = UDim2.fromOffset((hovered and not active) and 44 or 42, 0) }, animate and motion.State or info)
    end
    tab._paint = paint
    hit.MouseEnter:Connect(function() hovered = true paint(true) end)
    hit.MouseLeave:Connect(function() hovered = false pressed = false paint(true) end)
    hit.MouseButton1Down:Connect(function() pressed = true paint(true) end)
    hit.MouseButton1Up:Connect(function() pressed = false paint(true) end)
    hit.MouseButton1Click:Connect(function() tab:Show() end)
    -- A name cut short by the sidebar's width shows in full as a tooltip.
    Tooltip.Attach(hit, function()
        local ok, fits = pcall(function() return label.TextFits end)
        if ok and fits == false then return tab.Name end
        return nil
    end)

    -- Page -----------------------------------------------------------------------------------------
    local page = Create("ScrollingFrame", {
        Name = name,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = false,
        Parent = window.Pages,
    })
    Theme.Bind(page, { ScrollBarImageColor3 = "BorderStrong" })
    Padding(page, 16, 16, 16, 16)
    List(page, 12)

    local warning = Create("Frame", {
        Name = "Warning",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BorderSizePixel = 0,
        Visible = false,
        LayoutOrder = 0,
        Parent = page,
    })
    Theme.Bind(warning, { BackgroundColor3 = "DangerSoft" })
    Corner(warning, 8)
    local warningStroke = Stroke(warning, "Danger", 1, 0.55)
    Padding(warning, 12, 14, 12, 14)
    List(warning, 4)
    local warningTitle = Text({
        Size = UDim2.new(1, 0, 0, 18),
        Text = "Notice",
        TextSize = 13,
        Weight = "SemiBold",
        Color = "Danger",
        TextTruncate = Enum.TextTruncate.AtEnd,
        LayoutOrder = 1,
        Parent = warning,
    })
    local warningText = Text({
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Text = "",
        TextSize = 13,
        TextWrapped = true,
        Color = "TextMuted",
        LayoutOrder = 2,
        Parent = warning,
    })

    local columns = Box({
        Name = "Columns",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 1,
        Parent = page,
    })
    local function column(side)
        local frame = Box({
            Name = side,
            Position = side == "Left" and UDim2.new() or UDim2.new(0.5, 6, 0, 0),
            Size = UDim2.new(0.5, -6, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Parent = columns,
        })
        List(frame, 12)
        return frame
    end
    tab.Left, tab.Right = column("Left"), column("Right")

    tab.Button, tab.Page, tab.Columns = button, page, columns
    tab._warning = { Frame = warning, Title = warningTitle, Text = warningText, Stroke = warningStroke }

    window.Tabs[name] = tab
    table.insert(window.TabOrder, tab)
    if not window.ActiveTab then tab:Show() else paint(false) end
    return tab
end

function Tab:Show()
    local window = self.Window
    local previous = window.ActiveTab
    if previous == self then return end
    Fable.Popup.Close()
    window.ActiveTab = self
    for _, tab in ipairs(window.TabOrder) do tab.Page.Visible = tab == self end
    -- Only the two tab buttons whose state changed need repainting.
    if previous then previous._paint(true) end
    self._paint(true)
    window:_showHeader(self)
    -- The incoming page rises 8 px while its boxes fade in one after another (30 ms apart).
    self.Columns.Position = UDim2.fromOffset(0, 8)
    Tween(self.Columns, { Position = UDim2.new() }, Fable.Motion.PageRise)
    if previous then
        for index, box in ipairs(self.Boxes) do
            if box.Veil then Fable.Reveal(box.Veil, math.min(index - 1, 6) * 0.03, 0.22) end
        end
    end
    -- The search box is shared by every tab, so the page that comes in follows what it holds now,
    -- including a search cleared while another tab was showing.
    local query = window.SearchBox and window.SearchBox.Text or ""
    if query ~= "" or (self._query or "") ~= "" then self:ApplySearch(query) end
end

function Tab:UpdateWarningBox(info)
    info = info or {}
    local w = self._warning
    w.Title.Text = info.Title ~= nil and tostring(info.Title) or "Notice"
    if info.Text ~= nil then w.Text.Text = tostring(info.Text) end
    -- An empty title or body takes no room, so the box never carries a blank line and a stray gap.
    w.Title.Visible = w.Title.Text ~= ""
    w.Text.Visible = w.Text.Text ~= ""
    local normal = info.IsNormal == true
    Theme.Bind(w.Frame, { BackgroundColor3 = normal and "Elevated" or "DangerSoft" })
    Theme.Bind(w.Stroke, { Color = normal and "Border" or "Danger" })
    Theme.Bind(w.Title, { TextColor3 = normal and "Text" or "Danger" })
    w.Stroke.Transparency = normal and 0 or 0.55
    w.Frame.Visible = info.Visible ~= false
end

function Tab:SelectSection(name)
    for _, box in ipairs(self.Boxes) do
        if box.Name == name and box.Frame then
            local offset = box.Frame.AbsolutePosition.Y - self.Page.AbsolutePosition.Y
            self.Page.CanvasPosition = Vector2.new(0, math.max(0, self.Page.CanvasPosition.Y + offset - 16))
            return true
        end
    end
    return false
end

local function elementMatches(element, query)
    local text = element.Text
    if typeof(text) ~= "string" then return false end
    return string.find(string.lower(text), query, 1, true) ~= nil
end

-- Walks a container, marking elements hidden by the search. Returns whether anything matched.
local function searchContainer(container, query)
    local any = false
    for _, element in ipairs(container.Elements) do
        local match
        if element.Type == "DependencyBox" then
            match = searchContainer(element, query)
        else
            match = query == "" or elementMatches(element, query)
        end
        element.SearchHidden = not match
        Fable.RefreshElement(element)
        if match and element.Visible ~= false then any = true end
    end
    return any
end

function Tab:ApplySearch(text)
    local query = string.lower(tostring(text or ""))
    query = query:gsub("^%s+", ""):gsub("%s+$", "")
    self._query = query
    for _, box in ipairs(self.Boxes) do
        if box.IsTabbox then
            local any = false
            for _, page in ipairs(box.Tabs) do
                if searchContainer(page, query) then any = true end
            end
            box.Frame.Visible = not box.Hidden and (query == "" or any)
        else
            local nameMatch = query ~= "" and string.find(string.lower(box.Name or ""), query, 1, true) ~= nil
            local any = searchContainer(box, nameMatch and "" or query)
            -- A box hidden with SetVisible(false) stays hidden whatever the search says.
            box.Frame.Visible = not box.Hidden and (query == "" or any or nameMatch)
        end
    end
end

function Tab:_refreshBoxes()
    if self._query and self._query ~= "" then self:ApplySearch(self._query) end
end

-------------------------------------------------------------------------------------------------------
-- Veil: a cover in the surface colour that fades away, so a box's contents fade in as one piece
-- without touching any element's own transparency. It rests hidden at zero size.
-------------------------------------------------------------------------------------------------------
function Fable.Veil(host, token, radius)
    local veil = Create("Frame", {
        Name = "Veil",
        Size = UDim2.fromOffset(0, 0),
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 40,
        Parent = host,
    })
    Theme.Bind(veil, { BackgroundColor3 = token or "Surface" })
    if radius and radius > 0 then Corner(veil, radius) end
    return veil
end

local veilTickets = setmetatable({}, { __mode = "k" })
function Fable.Reveal(veil, delay, duration)
    if not veil or veil.Parent == nil or Library.Unloaded then return end
    delay, duration = delay or 0, duration or 0.2
    local ticket = (veilTickets[veil] or 0) + 1
    veilTickets[veil] = ticket
    veil.Size = UDim2.fromScale(1, 1)
    -- Start from the host's own fill so a glass box doesn't flash solid while its rows fade in. A
    -- see-through holder (like a tabbox's body) has no fill of its own, so look past it.
    local host = veil.Parent
    while host and host:IsA("GuiObject") and host.BackgroundTransparency >= 1 do host = host.Parent end
    veil.BackgroundTransparency = (host and host:IsA("GuiObject")) and host.BackgroundTransparency or 0
    veil.Visible = true
    Tween(veil, { BackgroundTransparency = 1 },
        TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay))
    task.delay(delay + duration, function()
        if veilTickets[veil] ~= ticket or veil.Parent == nil then return end
        veil.Visible = false
        veil.Size = UDim2.fromOffset(0, 0)
    end)
end

-------------------------------------------------------------------------------------------------------
-- Groupbox
-------------------------------------------------------------------------------------------------------
-- Groupboxes and tabboxes turn to glass with the window (Library:SetGlass): their fill goes
-- translucent so the game shows through, while the hairline and the text stay solid.
Fable.GlassBoxes = setmetatable({}, { __mode = "k" })
Fable.GlassBoxesOn = false
function Fable.PaintGlassBoxes(on)
    Fable.GlassBoxesOn = on and true or false
    local alpha = on and (tonumber(Theme.Get("GlassBoxTransparency")) or 0.42) or 0
    for frame in pairs(Fable.GlassBoxes) do
        if frame.Parent ~= nil then frame.BackgroundTransparency = alpha end
    end
end

local function boxFrame(tab, side, name)
    local frame = Create("Frame", {
        Name = name or "Groupbox",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BorderSizePixel = 0,
        LayoutOrder = #tab.Boxes + 1,
        Parent = side == "Right" and tab.Right or tab.Left,
    })
    Theme.Bind(frame, { BackgroundColor3 = "Surface" })
    Corner(frame, 8)
    Stroke(frame, "Border")
    Fable.GlassBoxes[frame] = true
    if Fable.GlassBoxesOn then
        frame.BackgroundTransparency = tonumber(Theme.Get("GlassBoxTransparency")) or 0.42
    end
    return frame
end

-- A box's control area: 14 px side insets (the same as the header title), 4 px between rows.
local function contentFrame(parent, top, bottom)
    local content = Box({
        Name = "Content",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Parent = parent,
    })
    local padding = Padding(content, top, 14, bottom, 14)
    local layout = List(content, 4)
    -- With no visible rows the padding folds away (and the header rule with it), so an empty box is a
    -- tidy titled card instead of a header over a blank band.
    local function fold(rule)
        local last
        local function update()
            -- Runs on every size change (each frame of the window's open animation); only an empty
            -- box becoming filled, or the reverse, changes anything.
            local empty = layout.AbsoluteContentSize.Y <= 0
            if empty == last then return end
            last = empty
            padding.PaddingTop = UDim.new(0, empty and 0 or top)
            padding.PaddingBottom = UDim.new(0, empty and 0 or bottom)
            if rule then rule.Visible = not empty end
        end
        layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(update)
        update()
    end
    return content, fold
end

function Tab:AddGroupbox(side, name, icon)
    local frame = boxFrame(self, side, name)
    local inner = Box({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = frame })
    List(inner, 0)

    -- Header: 38 px, a title at the same size as the rows below it (so the box name never reads weaker
    -- than its own controls), and a hairline rule that separates it from them.
    local header = Box({ Name = "Header", Size = UDim2.new(1, 0, 0, 38), LayoutOrder = 1, Parent = inner })
    local headerInner = Box({ Size = UDim2.new(1, 0, 1, -1), Parent = header })
    Padding(headerInner, 0, 14, 0, 14)
    local image = Fable.ResolveIcon(icon)
    if image then
        local iconLabel = Create("ImageLabel", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(14, 14),
            BackgroundTransparency = 1,
            Parent = headerInner,
        })
        Fable.ApplyIcon(iconLabel, image)
        Theme.Bind(iconLabel, { ImageColor3 = "TextMuted" })
    end
    local title = Text({
        Position = UDim2.fromOffset(image and 22 or 0, 0),
        Size = UDim2.new(1, image and -22 or 0, 1, 0),
        Text = tostring(name or "Groupbox"),
        TextSize = 14,
        Weight = "SemiBold",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = headerInner,
    })
    local rule = Create("Frame", {
        Name = "Rule",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 1),
        BorderSizePixel = 0,
        Parent = header,
    })
    Theme.Bind(rule, { BackgroundColor3 = "Border" })

    -- 10 px of air between the rule and the first control, 12 px under the last one.
    local content, fold = contentFrame(inner, 10, 12)
    content.LayoutOrder = 2
    fold(rule)

    local box = Fable.NewContainer(content, self)
    box.Name = tostring(name or "Groupbox")
    box.Frame = frame
    box.Veil = Fable.Veil(frame, "Surface", 8)
    box.Title = title
    box.Side = side
    box.Hidden = false
    function box:SetTitle(text)
        self.Name = tostring(text)
        title.Text = self.Name
    end
    function box:SetVisible(visible)
        self.Hidden = visible == false
        frame.Visible = not self.Hidden
        if self.Hidden then Fable.ClosePopupsIn(frame) end
        self.Tab:_refreshBoxes()
    end
    table.insert(self.Boxes, box)
    self.Groupboxes[box.Name] = box
    return box
end

function Tab:AddLeftGroupbox(name, icon) return self:AddGroupbox("Left", name, icon) end
function Tab:AddRightGroupbox(name, icon) return self:AddGroupbox("Right", name, icon) end

-------------------------------------------------------------------------------------------------------
-- Tabbox: a groupbox whose header is a segmented control switching between pages
-------------------------------------------------------------------------------------------------------
function Tab:AddTabbox(side, name)
    local frame = boxFrame(self, side, name)
    List(frame, 0)
    -- 12 px above the segmented control, 12 px below it, and the same 14 px side inset as the controls.
    local top = Box({ Name = "Top", Size = UDim2.new(1, 0, 0, 54), LayoutOrder = 1, Parent = frame })
    local segment = Create("Frame", {
        Name = "Segments",
        Position = UDim2.fromOffset(14, 12),
        Size = UDim2.new(1, -28, 0, 30),
        BorderSizePixel = 0,
        Parent = top,
    })
    Theme.Bind(segment, { BackgroundColor3 = "Background" })
    Corner(segment, 7)
    Stroke(segment, "Border")
    local pill = Create("Frame", {
        Name = "Pill",
        Position = UDim2.fromOffset(3, 3),
        Size = UDim2.new(0, 0, 1, -6),
        BorderSizePixel = 0,
        Parent = segment,
    })
    Theme.Bind(pill, { BackgroundColor3 = "Elevated" })
    Corner(pill, 4)
    Stroke(pill, "BorderStrong")
    local buttons = Box({ Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = segment })
    local buttonLayout = List(buttons, 0, Enum.FillDirection.Horizontal)
    buttonLayout.VerticalAlignment = Enum.VerticalAlignment.Center

    local body = Box({
        Name = "Body",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 2,
        Parent = frame,
    })

    local tabbox = {
        Name = tostring(name or "Tabbox"),
        Frame = frame,
        Tabs = {},
        IsTabbox = true,
        Active = nil,
        Owner = self,
    }

    local function layoutPill(animate)
        local count = #tabbox.Tabs
        if count == 0 then return end
        local active = tabbox.Active
        local index = U.Find(tabbox.Tabs, active) or 1
        local width = 1 / count
        for _, page in ipairs(tabbox.Tabs) do
            page.Button.Size = UDim2.new(width, 0, 1, 0)
            local token = (page == active or page._hovered) and "Text" or "TextMuted"
            if animate then Fable.TweenBind(page.Label, { TextColor3 = token }, Fable.Motion.Hover)
            else Theme.Bind(page.Label, { TextColor3 = token }) end
        end
        local goal = {
            Position = UDim2.new(width * (index - 1), 3, 0, 3),
            Size = UDim2.new(width, -6, 1, -6),
        }
        if animate then
            Tween(pill, goal, Fable.Motion.Slide)
        else
            pill.Position, pill.Size = goal.Position, goal.Size
        end
    end

    function tabbox:AddTab(tabName)
        local content, fold = contentFrame(body, 0, 12)
        fold(nil)
        content.Visible = false
        local page = Fable.NewContainer(content, tabbox.Owner)
        page.Name = tostring(tabName)
        local button = Create("TextButton", {
            Name = page.Name,
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = #self.Tabs + 1,
            ZIndex = 3,
            Parent = buttons,
        })
        page.Label = Text({
            Size = UDim2.fromScale(1, 1),
            Text = page.Name,
            TextSize = 13,
            Weight = "Medium",
            Color = "TextMuted",
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 3,
            Parent = button,
        })
        page.Button = button
        function page:Show() tabbox:Select(page) end
        button.MouseButton1Click:Connect(function() tabbox:Select(page) end)
        button.MouseEnter:Connect(function() page._hovered = true layoutPill(true) end)
        button.MouseLeave:Connect(function() page._hovered = false layoutPill(true) end)
        table.insert(self.Tabs, page)
        if not self.Active then self.Active = page content.Visible = true end
        layoutPill(false)
        return page
    end

    function tabbox:Select(page)
        if self.Active == page then return end
        if self.Active then
            self.Active.Content.Visible = false
            Fable.ClosePopupsIn(self.Active.Content)
        end
        self.Active = page
        page.Content.Visible = true
        layoutPill(true)
        Fable.Reveal(tabbox.Veil, 0, 0.18)
    end

    tabbox.Hidden = false
    function tabbox:SetVisible(visible)
        self.Hidden = visible == false
        frame.Visible = not self.Hidden
        if self.Hidden then Fable.ClosePopupsIn(frame) end
        self.Owner:_refreshBoxes()
    end

    tabbox.Veil = Fable.Veil(body, "Surface", 8)
    table.insert(self.Boxes, tabbox)
    self.Tabboxes[tabbox.Name] = tabbox
    return tabbox
end

function Tab:AddLeftTabbox(name) return self:AddTabbox("Left", name) end
function Tab:AddRightTabbox(name) return self:AddTabbox("Right", name) end

-------------------------------------------------------------------------------------------------------
-- Dependency box: a nested container shown only while its conditions hold
-------------------------------------------------------------------------------------------------------
function Container:AddDependencyBox()
    local frame = Box({
        Name = "DependencyBox",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = self:NextOrder(),
        Parent = self.Content,
    })
    local depLayout = List(frame, 4)

    local box = Fable.NewContainer(frame, self.Tab, self)
    box.Type = "DependencyBox"
    box.Holder = frame
    box.Visible = true
    box.Dependencies = {}
    box.Container = self
    table.insert(self.Elements, box)

    function box:SetupDependencies(dependencies)
        -- A missing element (a typo'd Toggles.X) is skipped with a warning instead of breaking the script.
        local kept = {}
        for index, dependency in ipairs(typeof(dependencies) == "table" and dependencies or {}) do
            if typeof(dependency) ~= "table" or typeof(dependency[1]) ~= "table" then
                warn("[FableUI] SetupDependencies: dependency " .. index .. " has no element, skipped")
            else
                table.insert(kept, dependency)
            end
        end
        self.Dependencies = kept
        self:Update()
    end

    function box:Update()
        local visible = true
        for _, dependency in ipairs(self.Dependencies) do
            local element, wanted = dependency[1], dependency[2]
            local value = element.Value
            if element.Type == "Dropdown" and element.Multi and typeof(value) == "table" then
                if value[wanted] ~= true then visible = false break end
            elseif value ~= wanted then
                visible = false
                break
            end
        end
        -- A parent dependency box that is hidden hides everything nested in it.
        local parent = self.Parent
        if parent and parent.Type == "DependencyBox" and parent.Visible == false then visible = false end
        local was = self.Visible
        if was == visible and self._shown ~= nil then return end
        self.Visible = visible
        self._shown = visible
        Fable.RefreshElement(self)
        self:_motion(was, visible)
        -- Nested boxes depend on this one, so they re-evaluate whenever it flips (a script may set up
        -- the inner box first, while this one still read as shown).
        if was ~= visible then self:_updateNested() end
    end

    function box:_updateNested()
        for _, element in ipairs(self.Elements) do
            if element.Type == "DependencyBox" and element.Update then element:Update() end
        end
    end

    -- Opening a dependency box unfolds it: the height grows from 0 to its contents (clipped meanwhile),
    -- then hands back to automatic sizing. Hiding is immediate so the layout never lags behind.
    local expandTicket = 0
    local function settle()
        frame.AutomaticSize = Enum.AutomaticSize.Y
        frame.ClipsDescendants = false
        frame.Size = UDim2.new(1, 0, 0, 0)
    end
    function box:_motion(was, visible)
        if was == visible then return end
        expandTicket = expandTicket + 1
        if not visible or Library.Unloaded or not frame.Visible then settle() return end
        local ticket = expandTicket
        frame.AutomaticSize = Enum.AutomaticSize.None
        frame.ClipsDescendants = true
        frame.Size = UDim2.new(1, 0, 0, 0)
        -- One frame later the layout has measured the contents. U.Once keeps Library.Signals from
        -- collecting a dead connection every time a box opens.
        U.Once(RunService.Heartbeat, function()
            if ticket ~= expandTicket or Library.Unloaded or frame.Parent == nil then return end
            local height = math.floor(depLayout.AbsoluteContentSize.Y / Library.DPIScale + 0.5)
            if height <= 0 then settle() return end
            Tween(frame, { Size = UDim2.new(1, 0, 0, height) }, Fable.Motion.State)
            task.delay(Fable.Motion.State.Time, function()
                if ticket == expandTicket and frame.Parent then settle() end
            end)
        end)
    end

    function box:SetVisible(visible)
        local was = self.Visible
        self.Visible = visible ~= false
        Fable.RefreshElement(self)
        self:_motion(was, self.Visible)
        if was ~= self.Visible then self:_updateNested() end
    end

    table.insert(Library.DependencyBoxes, box)
    return box
end

function Container:AddDependencyGroupbox()
    return self:AddDependencyBox()
end

function Library:UpdateDependencyBoxes()
    for _, box in ipairs(self.DependencyBoxes) do
        box:Update()
    end
end

-- ==== 06_basic.lua ====
-------------------------------------------------------------------------------------------------------
-- Accessories, labels, dividers and buttons
-------------------------------------------------------------------------------------------------------

-- A right-aligned strip at the end of a row that holds key pickers and colour pickers. The row's label
-- is narrowed as accessories are added so the two never overlap.
-- top = true pins the strip to the first line instead of the row's centre (for wrapped labels).
function Fable.Accessories(element, row, label, reserve, top)
    reserve = reserve or 0
    local strip = Box({
        Name = "Accessories",
        AnchorPoint = Vector2.new(1, top and 0 or 0.5),
        Position = top and UDim2.new(1, -reserve, 0, -2) or UDim2.new(1, -reserve, 0.5, 0),
        Size = UDim2.new(0, 0, 0, 24),
        AutomaticSize = Enum.AutomaticSize.X,
        Parent = row,
    })
    local layout = List(strip, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    element._strip = strip
    element._accessoryCount = 0

    local fitted
    local function fit()
        if not label then return end
        local width = math.ceil(strip.AbsoluteSize.X / Library.DPIScale)
        if width <= 0 then width = element._accessoryCount * 44 end
        local gap = (element._accessoryCount > 0) and 8 or 0
        local inset = reserve + width + gap + (element._labelInset or 0)
        if inset == fitted then return end
        fitted = inset
        label.Size = UDim2.new(1, -inset, label.Size.Y.Scale, label.Size.Y.Offset)
    end
    strip:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)

    function element:AddKeyPicker(idx, info)
        self._accessoryCount = self._accessoryCount + 1
        Fable.KeyPicker(self, strip, idx, info)
        fit()
        return self
    end

    function element:AddColorPicker(idx, info)
        self._accessoryCount = self._accessoryCount + 1
        Fable.ColorPicker(self, strip, idx, info)
        fit()
        return self
    end
end

-- Hover text for an element, switching to its DisabledTooltip while it is disabled.
function Fable.AttachTooltip(element, gui)
    Tooltip.Attach(gui, function()
        if element.Disabled then return element.DisabledTooltip or element.Tooltip end
        return element.Tooltip
    end)
end

-------------------------------------------------------------------------------------------------------
-- Label
-------------------------------------------------------------------------------------------------------
function Container:AddLabel(a, b)
    local idx, info
    if typeof(a) == "table" then
        info = a
    elseif typeof(b) == "table" then
        idx, info = a, b
    else
        info = { Text = a, DoesWrap = b }
    end
    info = info or {}
    local wrap = info.DoesWrap == true or info.Wrap == true

    local label = Fable.Element("Label", {
        Text = tostring(info.Text or ""),
        DoesWrap = wrap,
        Visible = info.Visible,
    })
    -- 28 px: room for a 24 px keycap or swatch beside the text with 2 px to spare top and bottom.
    local row = Fable.NewRow(self, wrap and 0 or 28, label)
    if wrap then
        row.AutomaticSize = Enum.AutomaticSize.Y
        Padding(row, 3, 0, 3, 0)
    end

    local text = Text({
        Size = wrap and UDim2.new(1, 0, 0, 0) or UDim2.fromScale(1, 1),
        AutomaticSize = wrap and Enum.AutomaticSize.Y or Enum.AutomaticSize.None,
        Text = label.Text,
        TextSize = info.Size or 14,
        TextWrapped = wrap,
        Color = wrap and "TextMuted" or "Text",
        TextTruncate = wrap and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd,
        Parent = row,
    })
    label.TextLabel = text
    -- Wrapped labels take key and colour pickers too; the strip sits level with the first line.
    Fable.Accessories(label, row, text, 0, wrap)

    function label:SetText(value)
        self.Text = tostring(value == nil and "" or value)
        text.Text = self.Text
    end

    local key = idx or info.Idx
    if key then
        Library.Options[key] = label
        Library.Labels[key] = label
    end
    return label
end

-------------------------------------------------------------------------------------------------------
-- Divider
-------------------------------------------------------------------------------------------------------
function Container:AddDivider(info)
    local caption = typeof(info) == "string" and info or (typeof(info) == "table" and info.Text) or nil
    local divider = Fable.Element("Divider", { Text = caption })
    -- Plain: a 13 px row with the hairline on its 6th pixel (6 px above, 6 below). Captioned: a 24 px row
    -- with the hairlines on pixel 12, level with the caption's centre. Whole pixels, so the line is crisp.
    local row = Fable.NewRow(self, caption and 24 or 13, divider)
    if caption then
        local label = Text({
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(0, 16),
            AutomaticSize = Enum.AutomaticSize.X,
            Text = caption,
            TextSize = 12,
            Weight = "Medium",
            Color = "TextFaint",
            Parent = row,
        })
        Padding(label, 0, 8, 0, 8)
        local lines = {}
        for _, side in ipairs({ 0, 1 }) do
            local line = Create("Frame", {
                AnchorPoint = Vector2.new(side, 0),
                Position = UDim2.new(side, 0, 0, 12),
                Size = UDim2.new(0.5, -40, 0, 1),
                BorderSizePixel = 0,
                Parent = row,
            })
            Theme.Bind(line, { BackgroundColor3 = "Border" })
            table.insert(lines, line)
        end
        local lastHalf
        local function fitLines()
            local half = math.ceil(label.AbsoluteSize.X / Library.DPIScale / 2)
            if half <= 0 or half == lastHalf then return end
            lastHalf = half
            for _, line in ipairs(lines) do line.Size = UDim2.new(0.5, -half, 0, 1) end
        end
        label:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitLines)
        fitLines()
    else
        local line = Create("Frame", {
            Position = UDim2.fromOffset(0, 6),
            Size = UDim2.new(1, 0, 0, 1),
            BorderSizePixel = 0,
            Parent = row,
        })
        Theme.Bind(line, { BackgroundColor3 = "Border" })
    end
    return divider
end

-------------------------------------------------------------------------------------------------------
-- Button
-------------------------------------------------------------------------------------------------------
local BUTTON_HEIGHT = 32

local SHEEN = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 1),
    NumberSequenceKeypoint.new(0.38, 1),
    NumberSequenceKeypoint.new(0.5, 0.78),
    NumberSequenceKeypoint.new(0.62, 1),
    NumberSequenceKeypoint.new(1, 1),
})

local function buildButton(row, info, element)
    local primary = info.Variant == "Primary"
    local motion = Fable.Motion
    -- Anchored at its centre so the press scale sinks it in place rather than toward its top-left.
    local frame = Create("Frame", {
        Name = "Button",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BorderSizePixel = 0,
        Parent = row,
    })
    -- 7 px corners: the same radius as every 32 px field (dropdowns, inputs), so a row of controls
    -- reads as one family.
    Corner(frame, 7)
    local stroke = Stroke(frame, primary and "SliderEnd" or "Border", 1, primary and 0.55 or 0)
    -- Press feedback: the button scales to 0.97 while held and springs back on release.
    local press = Create("UIScale", { Parent = frame })

    -- Primary buttons are filled with the purple slider gradient (a white frame tinted by a UIGradient)
    -- and catch a soft diagonal sheen that sweeps across on hover.
    local gradient, glaze, sheen, sheenGradient
    if primary then
        frame.BackgroundColor3 = Color3.new(1, 1, 1)
        gradient = Create("UIGradient", { Rotation = 0, Parent = frame })
        glaze = Create("Frame", {
            Name = "Glaze",
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 1,
            Parent = frame,
        })
        Corner(glaze, 7)
        sheen = Create("Frame", {
            Name = "Sheen",
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 2,
            Parent = frame,
        })
        Corner(sheen, 7)
        sheenGradient = Create("UIGradient", { Transparency = SHEEN, Rotation = 18, Offset = Vector2.new(-1, 0), Parent = sheen })
    end

    local label = Text({
        Size = UDim2.new(1, -16, 1, 0),
        Position = UDim2.fromOffset(8, 0),
        Text = element.Text,
        TextSize = 13,
        Weight = "Medium",
        Color = primary and "OnAccent" or (element.Risky and "Danger" or "Text"),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 3,
        Parent = frame,
    })
    -- DoubleClick: a thin bar that drains while the button waits for the confirming click.
    local fuse = Create("Frame", {
        Name = "Fuse",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -3),
        Size = UDim2.new(1, -20, 0, 2),
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 3,
        Parent = frame,
    })
    Corner(fuse, 1)
    Theme.Bind(fuse, { BackgroundColor3 = "Danger" })
    local hit = Hitbox(frame, 4)

    element.Frame, element.Label, element.Hit = frame, label, hit
    element._stroke = stroke

    local hovered, held, armed = false, false, false
    local function paintGradient()
        if not gradient then return end
        local a, b
        if element.Disabled then
            a, b = Theme.Get("Elevated"), Theme.Get("Elevated")
        else
            a, b = Theme.Get("SliderStart"), Theme.Get("SliderEnd")
        end
        gradient.Color = ColorSequence.new(a, b)
    end
    if gradient then Theme.OnRefresh(paintGradient) end

    local function paint(animate)
        local live = not element.Disabled
        local info = animate and motion.Hover or motion.Instant
        local strokeToken = primary and "SliderEnd" or "Border"
        local strokeAlpha = primary and 0.55 or 0
        -- A disabled Primary drops its violet edge with its gradient, so it reads as plainly off.
        if primary and not live then strokeToken, strokeAlpha = "Border", 0 end
        if armed then
            strokeToken, strokeAlpha = "Danger", 0.2
        elseif live and hovered then
            strokeToken = primary and "SliderEnd" or "BorderStrong"
            strokeAlpha = primary and 0.15 or 0
        end
        Fable.TweenBind(stroke, { Color = strokeToken }, info)
        Tween(stroke, { Transparency = strokeAlpha }, info)
        if primary then
            paintGradient()
            local glow = 1
            if live and held then glow = 0.94 elseif live and hovered then glow = 0.88 end
            Tween(glaze, { BackgroundTransparency = glow }, info)
        else
            local token = "Elevated"
            if armed then token = "DangerSoft"
            elseif live and held then token = "Pressed"
            elseif live and hovered then token = "Hover" end
            Fable.TweenBind(frame, { BackgroundColor3 = token }, info)
        end
        Tween(press, { Scale = (live and held) and 0.97 or 1 }, held and motion.Press or motion.State)
    end

    local function restText(animate)
        label.Text = element.Text
        local token = element.Disabled and "TextFaint" or (primary and "OnAccent" or (element.Risky and "Danger" or "Text"))
        if animate then Fable.TweenBind(label, { TextColor3 = token }, motion.Hover) else Theme.Bind(label, { TextColor3 = token }) end
    end
    element._restText = restText
    paint(false)

    -- Swaps the caption with a quick fade so a text change reads as motion, not a jump.
    local function swapText(text, token)
        label.Text = text
        label.TextTransparency = 1
        Tween(label, { TextTransparency = 0 }, motion.State)
        Fable.TweenBind(label, { TextColor3 = token }, motion.Hover)
    end

    local armTicket = 0
    local function disarm(animate)
        if not armed then return end
        armed = false
        armTicket = armTicket + 1
        fuse.Visible = false
        if animate then swapText(element.Text, element.Disabled and "TextFaint" or (primary and "OnAccent" or (element.Risky and "Danger" or "Text")))
        else restText(false) end
        paint(animate)
    end

    hit.MouseEnter:Connect(function()
        hovered = true
        paint(true)
        if sheenGradient and not element.Disabled then
            sheenGradient.Offset = Vector2.new(-1, 0)
            Tween(sheenGradient, { Offset = Vector2.new(1, 0) }, Fable.Motion.Sheen)
        end
    end)
    hit.MouseLeave:Connect(function() hovered = false held = false paint(true) end)
    hit.MouseButton1Down:Connect(function() held = true paint(true) end)
    hit.MouseButton1Up:Connect(function() held = false paint(true) end)

    hit.MouseButton1Click:Connect(function()
        if element.Disabled or Library.Unloaded then return end
        if element.DoubleClick and not armed then
            armed = true
            armTicket = armTicket + 1
            local ticket = armTicket
            swapText("Click again to confirm", "Danger")
            fuse.Size = UDim2.new(1, -20, 0, 2)
            fuse.Visible = true
            Tween(fuse, { Size = UDim2.new(0, 0, 0, 2) }, TweenInfo.new(1.6, Enum.EasingStyle.Linear))
            paint(true)
            task.delay(1.6, function()
                if armed and ticket == armTicket and not Library.Unloaded then disarm(true) end
            end)
            return
        end
        if armed then disarm(true) else restText(false) end
        Library:SafeCallback(element.Func)
        Library:SafeCallback(element.Callback)
    end)
    Fable.AttachTooltip(element, hit)

    function element:SetText(value)
        self.Text = tostring(value)
        -- While armed the caption reads "Click again to confirm"; the new text shows once it disarms.
        if not armed then label.Text = self.Text end
    end

    function element:SetDisabled(disabled)
        self.Disabled = disabled == true
        if self.Disabled then disarm(false) end
        paint(false)
        restText(false)
    end

    function element:SetVisible(visible)
        self.Visible = visible ~= false
        if self.IsSub then
            frame.Visible = self.Visible
            if self._relayout then self._relayout() end
        else
            Fable.RefreshElement(self)
        end
    end

    if element.Disabled then element:SetDisabled(true) end
    return element
end

-- AddButton accepts ({ Text, Func, ... }), ("Text", func) and (idx, { Text, Func, ... }).
local function buttonInfo(a, b)
    if typeof(a) == "table" then return a end
    if typeof(b) == "table" then
        local info = {}
        for key, value in pairs(b) do info[key] = value end
        if info.Idx == nil then info.Idx = a end
        if info.Text == nil then info.Text = a end
        return info
    end
    return { Text = a, Func = b }
end

function Container:AddButton(a, b)
    local info = buttonInfo(a, b)
    local button = Fable.Element("Button", {
        Text = tostring(info.Text or "Button"),
        Func = info.Func or info.Callback,
        DoubleClick = info.DoubleClick == true,
        Tooltip = info.Tooltip,
        DisabledTooltip = info.DisabledTooltip,
        Risky = info.Risky == true,
        Disabled = info.Disabled == true,
        Visible = info.Visible,
    })
    local row = Fable.NewRow(self, BUTTON_HEIGHT, button)
    local strip = Box({ Size = UDim2.fromScale(1, 1), Parent = row })
    local layout = List(strip, 6, Enum.FillDirection.Horizontal)
    layout.VerticalAlignment = Enum.VerticalAlignment.Center

    local slot = Box({ Size = UDim2.fromScale(1, 1), LayoutOrder = 1, Parent = strip })
    buildButton(slot, info, button)
    button.Slot = slot
    button.Subs = {}

    local function relayout()
        local shown = { slot }
        for _, sub in ipairs(button.Subs) do
            if sub.Visible ~= false then table.insert(shown, sub.Slot) end
            sub.Slot.Visible = sub.Visible ~= false
        end
        -- Every slot gives up a whole-pixel share of the 6 px gaps; the first slots take any remainder.
        local count = #shown
        local total = 6 * (count - 1)
        local share = math.floor(total / count)
        local extra = total - share * count
        for index, frame in ipairs(shown) do
            frame.Size = UDim2.new(1 / count, -(share + (index <= extra and 1 or 0)), 1, 0)
        end
    end

    -- Chaining :AddButton puts another button beside this one, splitting the row evenly.
    function button:AddButton(c, d)
        local subInfo = buttonInfo(c, d)
        local sub = Fable.Element("Button", {
            Text = tostring(subInfo.Text or "Button"),
            Func = subInfo.Func or subInfo.Callback,
            DoubleClick = subInfo.DoubleClick == true,
            Tooltip = subInfo.Tooltip,
            DisabledTooltip = subInfo.DisabledTooltip,
            Risky = subInfo.Risky == true,
            Disabled = subInfo.Disabled == true,
            IsSub = true,
            Visible = subInfo.Visible,
        })
        local subSlot = Box({ Size = UDim2.fromScale(1, 1), LayoutOrder = #button.Subs + 2, Parent = strip })
        sub.Slot = subSlot
        sub._relayout = relayout
        buildButton(subSlot, subInfo, sub)
        -- A sub-button chains too, so Button:AddButton(...):AddButton(...) fills one row.
        function sub:AddButton(e, f) return button:AddButton(e, f) end
        table.insert(button.Subs, sub)
        relayout()
        if subInfo.Idx then Library.Buttons[subInfo.Idx] = sub end
        return sub
    end

    if info.Idx then Library.Buttons[info.Idx] = button end
    return button
end

-- ==== 07_toggle.lua ====
-------------------------------------------------------------------------------------------------------
-- Toggle and Checkbox
-------------------------------------------------------------------------------------------------------
-- Switch: a squircle track (not a full pill) that matches the thick slider. Off it is an Elevated well
-- with a hairline border and a muted knob; on it fills with the SliderStart -> SliderEnd gradient and a
-- near-white rounded-square knob slides across. All offsets are whole pixels.
-- Constants live in one table: the bundle shares a single scope capped at 200 locals.
local TG = {
    SWITCH_W = 42, SWITCH_H = 24, SWITCH_R = 8,
    KNOB = 18, KNOB_R = 6, KNOB_PAD = 3, KNOB_PRESS = 4,
    BOX = 18, BOX_R = 6,
}

-- Shared row geometry for every form control, so toggles, dropdowns, inputs, key pickers and colour
-- swatches line up with each other and with the 28 px slider track (radius 9, about 32 %):
--   Row        single-line rows (label + control on the right)
--   Caption    the label line above a field, then CaptionGap, then the Field (18 + 6 + 28 = 52, as the slider)
--   FieldInset text inset inside a field; popup list text lands on the same x
--   Accessory  keycaps, swatches and the switch are all 24 px tall with radius 8 (the same ~33 % squircle)
Fable.Metrics = {
    Row = 30, Caption = 18, CaptionGap = 6, Field = 28, FieldRadius = 9, FieldInset = 12,
    Accessory = 24, AccessoryRadius = 8,
}

TG.TOGGLE_EASE = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
TG.KNOB_SLIDE = TweenInfo.new(0.2, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
TG.KNOB_SQUASH = TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
TG.HOVER_EASE = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- True when a GuiObject and every ancestor are visible and its ScreenGui is enabled. Animated loops
-- use it to skip work for elements on hidden tabs, collapsed groups or a closed window.
function Fable.Shown(gui)
    local node = gui
    while node do
        if node:IsA("GuiObject") then
            if not node.Visible then return false end
        elseif node:IsA("LayerCollector") then
            return node.Enabled
        end
        node = node.Parent
    end
    return false
end

-- Fable.TweenBind with the hover easing as its default.
function Fable.BindTween(instance, map, info)
    return Fable.TweenBind(instance, map, info or TG.HOVER_EASE)
end

-- Like U.HoverFill (same tokens and return value), but the fill fades between states: 0.12 s for
-- hover, 0.08 s for press.
TG.PRESS_EASE = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
function Fable.HoverTween(target, hitbox, tokens, isEnabled)
    tokens = tokens or {}
    local rest, hover, pressedToken = tokens[1] or "Elevated", tokens[2] or "Hover", tokens[3] or "Pressed"
    local state = { Hovered = false, Pressed = false }
    local function paint(info)
        local token = rest
        if not isEnabled or isEnabled() then
            if state.Pressed then token = pressedToken elseif state.Hovered then token = hover end
        end
        Fable.BindTween(target, { BackgroundColor3 = token }, info or TG.HOVER_EASE)
    end
    hitbox.MouseEnter:Connect(function() state.Hovered = true paint() end)
    hitbox.MouseLeave:Connect(function() state.Hovered = false state.Pressed = false paint() end)
    hitbox.MouseButton1Down:Connect(function() state.Pressed = true paint(TG.PRESS_EASE) end)
    hitbox.MouseButton1Up:Connect(function() state.Pressed = false paint() end)
    Theme.Bind(target, { BackgroundColor3 = rest })
    state.Paint = function() paint() end
    return state
end

-- One shared Heartbeat loop drifts the gradient inside every switched-on toggle, so the fill gently
-- flows. It only touches toggles that are on and on screen, and Unload disconnects it.
TG.Flow = { Items = {}, Conn = nil }
function TG.Flow.Add(entry)
    table.insert(TG.Flow.Items, entry)
    if TG.Flow.Conn then return end
    TG.Flow.Conn = U.Connect(RunService.Heartbeat, function()
        if Library.Unloaded then return end
        local t = os.clock()
        local items = TG.Flow.Items
        for index = #items, 1, -1 do
            local item = items[index]
            local gradient = item.Gradient
            -- Toggles that are off cost one Lua call a frame. For the rest, whether they still exist
            -- and are on screen is checked four times a second, not every frame.
            if item.IsOn() then
                if t >= (item.NextCheck or 0) then
                    item.NextCheck = t + 0.25
                    if gradient.Parent == nil or item.Control.Parent == nil then
                        table.remove(items, index)
                        item.OnScreen = false
                    else
                        item.OnScreen = Fable.Shown(item.Control)
                    end
                end
                if item.OnScreen then
                    -- Slow sway (about 5 s per cycle), phase-shifted per toggle so they don't move in lockstep.
                    gradient.Offset = Vector2.new(math.sin(t * 1.25 + item.Phase) * 0.28, 0)
                end
            else
                item.NextCheck = 0
            end
        end
    end)
end

-- Every toggle, named or not, so the join popup can pause them all.
Fable.AllToggles = setmetatable({}, { __mode = "k" })

function TG.Common(container, idx, info, style)
    info = info or {}
    local toggle = Fable.Element("Toggle", {
        Text = tostring(info.Text or idx or "Toggle"),
        Value = info.Default == true,
        Risky = info.Risky == true,
        Disabled = info.Disabled == true,
        Tooltip = info.Tooltip,
        DisabledTooltip = info.DisabledTooltip,
        Callback = info.Callback,
        Visible = info.Visible,
        Style = style,
        Addons = {},
    })
    local row = Fable.NewRow(container, 30, toggle)
    local hit = Hitbox(row, 1)

    local checkbox = style == "Checkbox"
    local control, knob, check, label
    local radius = checkbox and TG.BOX_R or TG.SWITCH_R

    if checkbox then
        control = Create("Frame", {
            Name = "Box",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(TG.BOX, TG.BOX),
            BorderSizePixel = 0,
            Parent = row,
        })
        label = Text({
            Position = UDim2.fromOffset(TG.BOX + 10, 0),
            Size = UDim2.new(1, -(TG.BOX + 10), 1, 0),
            Text = toggle.Text,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Parent = row,
        })
        toggle._labelInset = TG.BOX + 10
        Fable.Accessories(toggle, row, label, 0)
    else
        control = Create("Frame", {
            Name = "Switch",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, 0, 0.5, 0),
            Size = UDim2.fromOffset(TG.SWITCH_W, TG.SWITCH_H),
            BorderSizePixel = 0,
            Parent = row,
        })
        label = Text({
            Size = UDim2.new(1, -(TG.SWITCH_W + 12), 1, 0),
            Text = toggle.Text,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Parent = row,
        })
        Fable.Accessories(toggle, row, label, TG.SWITCH_W + 12)
    end
    Corner(control, radius)
    local stroke = Stroke(control, "Border")

    -- Soft accent halo just outside the control, faded in on hover.
    local halo = Create("Frame", {
        Name = "Halo",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, 4, 1, 4),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 0,
        Parent = control,
    })
    Corner(halo, radius + 2)
    local haloStroke = Stroke(halo, "Accent", 2, 1)

    -- Gradient fill for the on state: a white frame tinted by a UIGradient, faded in and out.
    local fill = Create("Frame", {
        Name = "Fill",
        Size = UDim2.fromScale(1, 1),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 1,
        ZIndex = 1,
        Parent = control,
    })
    Corner(fill, radius)
    local gradient = Create("UIGradient", { Rotation = 0, Parent = fill })
    TG.Flow.Add({
        Gradient = gradient,
        Control = control,
        Phase = math.random() * 6.28,
        IsOn = function() return toggle.Value and not toggle.Disabled end,
    })

    if checkbox then
        -- Crisp 2 px check mark on whole-pixel centres, drawn above the gradient.
        check = Box({
            Name = "Check",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(12, 12),
            ZIndex = 2,
            Parent = control,
        })
        check.Visible = false
        toggle._checkParts = {}
        for _, seg in ipairs({ { 3, 7, 6, 45 }, { 8, 6, 10, -45 } }) do
            local part = Create("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromOffset(seg[1], seg[2]),
                Size = UDim2.fromOffset(seg[3], 2),
                Rotation = seg[4],
                BorderSizePixel = 0,
                ZIndex = 2,
                Parent = check,
            })
            Corner(part, 1)
            Theme.Bind(part, { BackgroundColor3 = "OnAccent" })
            table.insert(toggle._checkParts, part)
        end
        Create("UIScale", { Parent = check })
    else
        knob = Create("Frame", {
            Name = "Knob",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, TG.KNOB_PAD, 0.5, 0),
            Size = UDim2.fromOffset(TG.KNOB, TG.KNOB),
            BorderSizePixel = 0,
            ZIndex = 2,
            Parent = control,
        })
        Corner(knob, TG.KNOB_R)
        -- A faint dark hairline keeps the knob crisp against the light end of the gradient.
        Stroke(knob, "Shadow", 1, 0.82)
    end
    toggle.Label, toggle.Control = label, control

    local hovered, pressed = false, false
    local lastOn, checkTicket, stretchTicket = nil, 0, 0
    local function paint(animate)
        local on = toggle.Value
        local disabled = toggle.Disabled
        local tw = animate and TG.TOGGLE_EASE or Fable.Motion.Instant
        local labelToken = disabled and "TextFaint" or (toggle.Risky and "Danger" or "Text")
        if animate then Fable.BindTween(label, { TextColor3 = labelToken }, TG.TOGGLE_EASE)
        else Theme.Bind(label, { TextColor3 = labelToken }) end

        -- Track / box base.
        local hot = hovered and not disabled
        Theme.Unbind(control, "BackgroundColor3")
        Tween(control, {
            BackgroundColor3 = Theme.Get(hot and not on and "Hover" or "Elevated"),
            BackgroundTransparency = disabled and 0.45 or 0,
        }, tw)

        -- Gradient fill.
        local a, b
        if toggle.Risky then
            local danger = Theme.Get("Danger")
            a, b = danger:Lerp(Color3.new(0, 0, 0), 0.18), danger:Lerp(Color3.new(1, 1, 1), 0.22)
        else
            a, b = Theme.Get("SliderStart"), Theme.Get("SliderEnd")
        end
        gradient.Color = ColorSequence.new(a, b)
        Tween(fill, { BackgroundTransparency = on and (disabled and 0.55 or 0) or 1 }, tw)

        -- Hairline border: brightens a touch on hover.
        if on then
            Theme.Bind(stroke, { Color = toggle.Risky and "Danger" or "SliderStart" })
            Tween(stroke, { Transparency = disabled and 0.7 or (hot and 0.15 or 0.45) }, tw)
        else
            Theme.Bind(stroke, { Color = hot and "BorderStrong" or "Border" })
            Tween(stroke, { Transparency = disabled and 0.5 or 0 }, tw)
        end

        -- Accent halo: fades in on hover, a little stronger while pressed.
        Theme.Bind(haloStroke, { Color = toggle.Risky and "Danger" or "Accent" })
        local haloAlpha = 1
        if hot then haloAlpha = pressed and 0.62 or (on and 0.72 or 0.82) end
        Tween(haloStroke, { Transparency = haloAlpha }, animate and TG.HOVER_EASE or tw)

        local flipped = lastOn ~= nil and lastOn ~= on
        lastOn = on

        if knob then
            Theme.Unbind(knob, "BackgroundColor3")
            -- Pressed: the knob squashes (wider, shorter) toward the side it will travel to, its outer
            -- edge pinned to the track padding.
            local squash = pressed and not disabled
            local w = TG.KNOB + (squash and TG.KNOB_PRESS or 0)
            local h = TG.KNOB - (squash and 2 or 0)
            local x = on and (TG.SWITCH_W - TG.KNOB_PAD - w) or TG.KNOB_PAD
            Tween(knob, {
                BackgroundColor3 = Theme.Get((on and not disabled) and "Knob" or "KnobOff"),
                BackgroundTransparency = disabled and 0.35 or 0,
            }, tw)
            if flipped and animate then
                -- Travel: slide with a quick stretch that settles back to a square as it lands.
                stretchTicket = stretchTicket + 1
                local ticket = stretchTicket
                -- The outer edge stays pinned to the track padding while the knob stretches and settles.
                local function edge(width) return on and (TG.SWITCH_W - TG.KNOB_PAD - width) or TG.KNOB_PAD end
                Tween(knob, { Position = UDim2.new(0, edge(TG.KNOB + 4), 0.5, 0) }, TG.KNOB_SLIDE)
                Tween(knob, { Size = UDim2.fromOffset(TG.KNOB + 4, TG.KNOB - 2) }, TG.KNOB_SQUASH)
                task.delay(0.07, function()
                    if ticket ~= stretchTicket or Library.Unloaded then return end
                    Tween(knob, {
                        Position = UDim2.new(0, edge(TG.KNOB), 0.5, 0),
                        Size = UDim2.fromOffset(TG.KNOB, TG.KNOB),
                    }, TG.TOGGLE_EASE)
                end)
            else
                stretchTicket = stretchTicket + 1
                Tween(knob, {
                    Position = UDim2.new(0, x, 0.5, 0),
                    Size = UDim2.fromOffset(w, h),
                }, animate and TG.KNOB_SQUASH or tw)
            end
        end
        if check then
            local scale = check:FindFirstChildOfClass("UIScale")
            local parts = toggle._checkParts
            checkTicket = checkTicket + 1
            local ticket = checkTicket
            if not animate then
                check.Visible = on
                scale.Scale = 1
                for _, part in ipairs(parts) do part.BackgroundTransparency = 0 end
            elseif on and (flipped or not check.Visible) then
                -- Check draws in: the short stroke first, then the long one, while the mark scales up.
                check.Visible = true
                scale.Scale = 0.55
                for _, part in ipairs(parts) do part.BackgroundTransparency = 1 end
                Tween(scale, { Scale = 1 }, TG.TOGGLE_EASE)
                Tween(parts[1], { BackgroundTransparency = 0 }, TG.KNOB_SQUASH)
                task.delay(0.05, function()
                    if ticket ~= checkTicket or Library.Unloaded then return end
                    Tween(parts[2], { BackgroundTransparency = 0 }, TG.TOGGLE_EASE)
                end)
            elseif not on and check.Visible then
                Tween(scale, { Scale = 0.7 }, TG.HOVER_EASE)
                for _, part in ipairs(parts) do Tween(part, { BackgroundTransparency = 1 }, TG.HOVER_EASE) end
                task.delay(0.12, function()
                    if ticket ~= checkTicket or Library.Unloaded then return end
                    check.Visible = false
                end)
            end
        end
    end
    toggle._paint = paint
    -- An animated theme switch fades the track, fill and knob with everything else instead of snapping.
    Theme.OnRefresh(function(animate) paint(animate == true) end)

    hit.MouseEnter:Connect(function() hovered = true paint(true) end)
    hit.MouseLeave:Connect(function()
        hovered = false
        pressed = false
        paint(true)
    end)
    hit.MouseButton1Down:Connect(function()
        if toggle.Disabled or Library.Unloaded then return end
        pressed = true
        paint(true)
    end)
    hit.MouseButton1Up:Connect(function()
        if not pressed then return end
        pressed = false
        paint(true)
    end)
    hit.MouseButton1Click:Connect(function()
        pressed = false
        if toggle.Disabled or Library.Unloaded then return end
        toggle:SetValue(not toggle.Value)
    end)
    Fable.AttachTooltip(toggle, hit)

    function toggle:SetValue(value)
        value = value == true
        -- While the join popup pauses the script, a change from outside (a script, a config load)
        -- becomes what the toggle goes back to when the pause ends.
        if self._HeldValue ~= nil and not Fable.PauseApplying then
            self._HeldValue = value
            return
        end
        -- Already showing this value (a config load sets every toggle): nothing to repaint.
        if self.Value == value then return end
        self.Value = value
        paint(true)
        -- Key pickers bound with SyncToggleState follow the toggle's state.
        for _, addon in ipairs(self.Addons) do
            if addon.Type == "KeyPicker" and addon.SyncToggleState then
                addon.Toggled = value
                Library:UpdateKeybindFrame(addon)
            end
        end
        Fable.Fire(self, value)
    end

    function toggle:SetText(value)
        self.Text = tostring(value)
        label.Text = self.Text
    end

    function toggle:SetDisabled(disabled)
        self.Disabled = disabled == true
        if self.Disabled then pressed = false end
        paint(true)
    end

    function toggle:SetRisky(risky)
        self.Risky = risky == true
        paint(true)
    end

    paint(false)
    if idx then Library.Toggles[idx] = toggle end
    toggle.Idx = idx
    Fable.AllToggles[toggle] = true
    return toggle
end

function Container:AddToggle(idx, info)
    local style = (Library.ForceCheckbox or (info and info.Checkbox == true)) and "Checkbox" or "Switch"
    return TG.Common(self, idx, info, style)
end

function Container:AddCheckbox(idx, info)
    return TG.Common(self, idx, info, "Checkbox")
end

-- ==== 08_slider.lua ====
-------------------------------------------------------------------------------------------------------
-- Slider
--
-- A thick squircle track: label on the left and the value on the right above it, the bar underneath.
-- The filled part is a living violet gradient: its colours flow slowly along the bar, a soft highlight
-- band sweeps through it, and a crisp grid of small square pixels sits over it, fading in toward the
-- fill's leading edge where a few pixels twinkle. Gradient and pixel grid are laid out at the width of
-- the whole track and revealed by the fill, so neither stretches as the value moves. The handle is a
-- slim vertical grip riding just inside the fill's edge. The fill is a CanvasGroup so its rounded ends
-- clip everything cleanly. The value is editable: click it and type.
-- Geometry is computed in whole pixels of the track's own (unscaled) width.
-------------------------------------------------------------------------------------------------------
local SLIDER_H, SLIDER_H_COMPACT = 28, 26
local SLIDER_RADIUS = 9
local FILL_MIN = 14          -- the fill never shrinks below this, so the grip always has a seat
local GRIP_W, GRIP_W_DRAG, GRIP_INSET = 4, 6, 7
local SHEEN_REST, SHEEN_HOVER, SHEEN_DRAG = 0.9, 0.84, 0.8

-- Everything for the animated fill lives in one table (the bundle shares one scope of locals).
local SliderFX = {
    Items = {}, Conn = nil,
    Pitch = 4,            -- pixel cell 3 px + 1 px gap
    MaxColumns = 120,     -- past this the pitch grows by a pixel, keeping instance counts modest
    MaxRows = 7,          -- 7 rows -> 20 gradient keypoints, the most a NumberSequence takes
    Cycle = 3.2,          -- seconds for the colours to flow one full period along the bar
    Sweep = 0.55,         -- share of each cycle the highlight band spends crossing the fill
    Sparks = 5,           -- twinkling pixels near the leading edge
    SparkZone = 6,        -- ...within this many columns of the grip
    -- Pixel grid opacity (as transparency below the theme's PatternTransparency) and highlight band.
    PixelLift = { Rest = 0.1, Hover = 0.16, Drag = 0.2 },
    Shine = { Rest = 0.74, Hover = 0.64, Drag = 0.58 },
    SparkPeak = { Rest = 0.42, Hover = 0.55, Drag = 0.62 },
    Edge = { Rest = 0.86, Hover = 0.78, Drag = 0.72 },   -- leading-edge glow (transparency)
    EdgeWidth = 30,
}
-- One shared Heartbeat drives every slider: it flows the gradient, sweeps the highlight and twinkles
-- the edge pixels. Disabled sliders and sliders off screen are skipped; Unload disconnects it.
function SliderFX.Add(entry)
    table.insert(SliderFX.Items, entry)
    entry.Phase = (#SliderFX.Items % 7) * 0.41
    entry.NextCheck, entry.OnScreen = 0, false
    if SliderFX.Conn then return end
    SliderFX.Conn = U.Connect(RunService.Heartbeat, function()
        if Library.Unloaded then return end
        local now = os.clock()
        local items = SliderFX.Items
        for index = #items, 1, -1 do
            local item = items[index]
            if not item.Disabled() then
                -- Whether the slider still exists and is on screen: four times a second, not every frame.
                if now >= item.NextCheck then
                    item.NextCheck = now + 0.25
                    if item.Track.Parent == nil then
                        table.remove(items, index)
                        item.OnScreen = false
                    else
                        local size = item.Track.AbsoluteSize
                        item.OnScreen = size.X > 0 and size.Y > 0 and Fable.Shown(item.Track)
                    end
                end
                if item.OnScreen then item.Step(now + item.Phase) end
            end
        end
    end)
end

-- Hard-edged horizontal bands for the pixel rows: opaque on cell rows, clear on the 1 px gaps.
-- Keypoints sit on pixel centres so the edges stay crisp at 1:1 scale.
function SliderFX.RowMask(rows, pitch)
    local span = rows * pitch - 1
    local points = { NumberSequenceKeypoint.new(0, 0) }
    for g = 1, rows - 1 do
        local gap = g * pitch - 1
        table.insert(points, NumberSequenceKeypoint.new((gap - 0.5) / span, 0))
        table.insert(points, NumberSequenceKeypoint.new((gap + 0.5) / span, 1))
        table.insert(points, NumberSequenceKeypoint.new((gap + 1.5) / span, 0))
    end
    table.insert(points, NumberSequenceKeypoint.new(1, 0))
    return NumberSequence.new(points)
end

-- A plain CanvasGroup (or a clipping Frame where CanvasGroup is missing).
function SliderFX.Group(props)
    local ok, group = pcall(Instance.new, "CanvasGroup")
    local isGroup = ok and group ~= nil
    if not isGroup then
        group = Instance.new("Frame")
        group.ClipsDescendants = true
    end
    group.BackgroundTransparency = 1
    group.BorderSizePixel = 0
    for key, value in pairs(props) do group[key] = value end
    return group, isGroup
end

local SLIDE = TweenInfo.new(0.14, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

-- A rounded fill that clips its children to its corners. Falls back to a clipping frame where
-- CanvasGroup is unavailable; the hatching then squares off at the very ends, nothing worse.
local function clippingFill(parent)
    local ok, group = pcall(Instance.new, "CanvasGroup")
    if not ok or not group then
        group = Instance.new("Frame")
        group.ClipsDescendants = true
    end
    group.Name = "Fill"
    group.BackgroundTransparency = 1
    group.BorderSizePixel = 0
    group.Size = UDim2.new(0, FILL_MIN, 1, 0)
    group.ZIndex = 1
    group.Parent = parent
    Create("UICorner", { CornerRadius = UDim.new(0, SLIDER_RADIUS), Parent = group })
    return group
end

function Container:AddSlider(idx, info)
    info = info or {}
    local slider = Fable.Element("Slider", {
        Text = tostring(info.Text or idx or "Slider"),
        Min = tonumber(info.Min) or 0,
        Max = tonumber(info.Max) or 100,
        Rounding = tonumber(info.Rounding) or 0,
        Prefix = info.Prefix or "",
        Suffix = info.Suffix or "",
        Compact = info.Compact == true,
        HideMax = info.HideMax == true,
        Disabled = info.Disabled == true,
        Tooltip = info.Tooltip,
        DisabledTooltip = info.DisabledTooltip,
        Callback = info.Callback,
        FormatDisplayValue = info.FormatDisplayValue,
        Visible = info.Visible,
    })
    -- NaN fails every comparison, so it would slip through U.Clamp; treat it as "not given".
    if slider.Min ~= slider.Min then slider.Min = 0 end
    if slider.Max ~= slider.Max then slider.Max = math.max(100, slider.Min) end
    if slider.Max < slider.Min then slider.Min, slider.Max = slider.Max, slider.Min end
    local default = tonumber(info.Default)
    if default == nil or default ~= default then default = slider.Min end
    slider.Value = U.Clamp(U.Round(default, slider.Rounding), slider.Min, slider.Max)

    local compact = slider.Compact
    local trackH = compact and SLIDER_H_COMPACT or SLIDER_H
    local gripH = trackH - 10
    -- Full: an 18 px caption line, a 6 px gap, then the 28 px bar. Compact: the bar alone, value beside it.
    local row = Fable.NewRow(self, compact and 30 or (18 + 6 + trackH), slider)

    local label = Text({
        Size = UDim2.new(1, -96, 0, 18),
        Text = slider.Text,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Visible = not compact,
        Parent = row,
    })
    -- The value reads as plain text; focused, it becomes a small field. Its padding is pulled out past
    -- the row's edge so at rest the digits line up with the end of the track.
    local valueBox = Text({
        Class = "TextBox",
        AnchorPoint = Vector2.new(1, 0),
        Position = compact and UDim2.new(1, 6, 0.5, -11) or UDim2.new(1, 6, 0, -2),
        Size = UDim2.fromOffset(compact and 60 or 92, 22),
        Text = "",
        TextSize = 13,
        Weight = "Medium",
        Color = "TextMuted",
        ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Right,
        Parent = row,
    })
    Theme.Bind(valueBox, { BackgroundColor3 = "Elevated" })
    Corner(valueBox, 6)
    Padding(valueBox, 0, 6, 0, 6)
    local valueStroke = Stroke(valueBox, "BorderStrong")
    valueStroke.Enabled = false

    local trackHolder = Box({
        Name = "Track",
        AnchorPoint = Vector2.new(0, compact and 0.5 or 1),
        Position = compact and UDim2.fromScale(0, 0.5) or UDim2.fromScale(0, 1),
        Size = compact and UDim2.new(1, -68, 0, trackH) or UDim2.new(1, 0, 0, trackH),
        Parent = row,
    })
    local track = Create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BorderSizePixel = 0,
        Parent = trackHolder,
    })
    Theme.Bind(track, { BackgroundColor3 = "SliderTrack" })
    Corner(track, SLIDER_RADIUS)
    local trackStroke = Stroke(track, "Border")

    local fill = clippingFill(track)
    -- The gradient is twice the track's width and repeats every track width, so sliding its Offset by
    -- half a turn loops seamlessly (sized in layout()). Anchored at the left, revealed by the fill.
    local base = Create("Frame", {
        Name = "Gradient",
        Size = UDim2.new(0, 0, 1, 0),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        Parent = fill,
    })
    local gradient = Create("UIGradient", { Parent = base })
    -- Depth: the start of the fill sits a little deeper, so the bar still reads dark-to-bright.
    local depth = Create("Frame", {
        Name = "Depth",
        Size = UDim2.fromScale(1, 1),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0.45,
        ZIndex = 2,
        Parent = fill,
    })
    Create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.6, 1),
            NumberSequenceKeypoint.new(1, 1),
        }),
        Parent = depth,
    })

    -- The pixel grid: columns of white cells masked into rows by a hard-banded gradient on their
    -- group, inside an outer group that fades them in toward the fill's leading edge. The outer group
    -- spans the fill, so the brightest pixels always sit at the edge; the columns keep their place.
    local pixels, pixelsIsGroup = SliderFX.Group({ Name = "Pixels", Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = fill })
    Create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.92),
            NumberSequenceKeypoint.new(0.55, 0.55),
            NumberSequenceKeypoint.new(0.85, 0.12),
            NumberSequenceKeypoint.new(1, 0),
        }),
        Parent = pixels,
    })
    local pixelRows, rowsIsGroup = SliderFX.Group({ Name = "Rows", Size = UDim2.new(0, 0, 0, 0), Parent = pixels })
    local rowMask = Create("UIGradient", { Rotation = 90, Parent = pixelRows })
    -- Without CanvasGroup the mask can't cut rows, so the grid is left out rather than drawn as stripes.
    pixels.Visible = pixelsIsGroup and rowsIsGroup
    local columns = {}
    local grid = { Pitch = SliderFX.Pitch, Rows = 0, Top = 0, Columns = 0, Width = -1 }

    -- Twinkling pixels near the leading edge, on the same grid (positioned by the shared loop).
    local sparks = {}
    for index = 1, SliderFX.Sparks do
        local spark = Create("Frame", {
            Name = "Spark",
            Size = UDim2.fromOffset(SliderFX.Pitch - 1, SliderFX.Pitch - 1),
            BorderSizePixel = 0,
            BackgroundTransparency = 1,
            ZIndex = 4,
            Parent = fill,
        })
        Theme.Bind(spark, { BackgroundColor3 = "Pattern" })
        sparks[index] = { Frame = spark, Start = 0, Length = 1, Column = -1, Row = 0 }
    end

    -- The leading edge glows softly and breathes; it peaks just behind the grip so the grip keeps
    -- its contrast. Driven by the shared loop (no tween), which eases it toward the state's level.
    local edge = Create("Frame", {
        Name = "Edge",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, SliderFX.EdgeWidth, 1, 0),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = SliderFX.Edge.Rest,
        ZIndex = 4,
        Parent = fill,
    })
    Create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.68, 0),
            NumberSequenceKeypoint.new(1, 0.45),
        }),
        Parent = edge,
    })

    -- The highlight band: a soft white slash that sweeps across the fill once per cycle.
    local shine = Create("Frame", {
        Name = "Shine",
        Size = UDim2.fromScale(1, 1),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = SliderFX.Shine.Rest,
        ZIndex = 5,
        Parent = fill,
    })
    local shineGradient = Create("UIGradient", {
        Rotation = 12,
        Offset = Vector2.new(-1, 0),
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.36, 1),
            NumberSequenceKeypoint.new(0.47, 0.25),
            NumberSequenceKeypoint.new(0.5, 0),
            NumberSequenceKeypoint.new(0.53, 0.25),
            NumberSequenceKeypoint.new(0.64, 1),
            NumberSequenceKeypoint.new(1, 1),
        }),
        Parent = shine,
    })

    -- A faint light from above: white fading out by mid-height. Hover and drag lift it a touch.
    local sheen = Create("Frame", {
        Name = "Sheen",
        Size = UDim2.fromScale(1, 1),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = SHEEN_REST,
        ZIndex = 6,
        Parent = fill,
    })
    Create("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.55, 1),
            NumberSequenceKeypoint.new(1, 1),
        }),
        Parent = sheen,
    })

    -- The grip: a slim vertical squircle seated just inside the fill's edge, with a hairline shadow
    -- so it stays crisp against the light end of the gradient.
    local thumb = Create("Frame", {
        Name = "Thumb",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, FILL_MIN - GRIP_INSET, 0.5, 0),
        Size = UDim2.fromOffset(GRIP_W, gripH),
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = track,
    })
    Theme.Bind(thumb, { BackgroundColor3 = "Knob" })
    Corner(thumb, 2)
    local thumbStroke = Create("UIStroke", {
        Thickness = 1,
        Transparency = 0.72,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = thumb,
    })
    Theme.Bind(thumbStroke, { Color = "Shadow" })

    -- Track width in local (unscaled) pixels, read off the track's own height so UIScale on the window
    -- (DPI, the open animation) is accounted for. Zero until the track has been laid out.
    local localWidth = 0
    local unitNow = 0 -- screen pixels per layout pixel, kept by layout() so the loop reads no sizes
    local place

    -- Lays the pixel grid out for a track width: whole-pixel cells from the left edge, rows centred.
    local function layoutGrid(width)
        local pitch = SliderFX.Pitch
        while math.ceil(width / pitch) > SliderFX.MaxColumns do pitch = pitch + 1 end
        local cell = pitch - 1
        local rows = math.min(math.floor((trackH + 1) / pitch), SliderFX.MaxRows)
        local span = rows * pitch - 1
        local top = math.floor((trackH - span) / 2)
        if pitch ~= grid.Pitch or rows ~= grid.Rows then rowMask.Transparency = SliderFX.RowMask(rows, pitch) end
        local needed = math.ceil(width / pitch)
        pixelRows.Position = UDim2.fromOffset(0, top)
        pixelRows.Size = UDim2.fromOffset(width, span)
        for index = #columns + 1, needed do
            local column = Create("Frame", {
                Size = UDim2.new(0, cell, 1, 0),
                BorderSizePixel = 0,
                Parent = pixelRows,
            })
            Theme.Bind(column, { BackgroundColor3 = "Pattern" })
            columns[index] = column
        end
        for index, column in ipairs(columns) do
            column.Visible = index <= needed
            if index <= needed and (pitch ~= grid.Pitch or column.Position.X.Offset ~= (index - 1) * pitch or grid.Width < 0) then
                column.Position = UDim2.fromOffset((index - 1) * pitch, 0)
                column.Size = UDim2.new(0, cell, 1, 0)
            end
        end
        if pitch ~= grid.Pitch then
            for _, spark in ipairs(sparks) do spark.Frame.Size = UDim2.fromOffset(cell, cell) end
        end
        grid.Pitch, grid.Rows, grid.Top, grid.Width = pitch, rows, top, width
    end

    local function layout()
        local abs = track.AbsoluteSize
        if abs.X <= 0 or abs.Y <= 0 then return end
        local width = math.floor(abs.X * trackH / abs.Y + 0.5)
        unitNow = abs.Y / trackH
        -- The window's open and close scale tweens change AbsoluteSize every frame without changing
        -- the track's own width; re-placing then would cut a running value slide short.
        if width == localWidth then return end
        localWidth = width
        base.Size = UDim2.new(0, width * 2, 1, 0)
        if width ~= grid.Width then layoutGrid(width) end
        if place then place(false) end
    end
    track:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
    task.defer(layout)

    slider.Label, slider.Track, slider.ValueBox = label, track, valueBox
    slider.Fill, slider.Thumb = fill, thumb

    local hovered, dragging, instant = false, false, false
    local dragInput -- the input that began the drag (a touch drag follows that finger only)

    local function displayValue()
        if slider.FormatDisplayValue then
            local ok, result = pcall(slider.FormatDisplayValue, slider, slider.Value)
            if ok and result ~= nil then return tostring(result) end
        end
        local text = slider.Prefix .. U.FormatNumber(slider.Value, slider.Rounding) .. slider.Suffix
        if slider.HideMax == false and info.ShowMax == true then
            text = text .. " / " .. slider.Prefix .. U.FormatNumber(slider.Max, slider.Rounding) .. slider.Suffix
        end
        return text
    end

    -- Label and value colours, and the focused value field.
    local function paintText()
        local disabled = slider.Disabled
        local focused = valueBox:IsFocused()
        valueBox.BackgroundTransparency = focused and 0 or 1
        valueStroke.Enabled = focused
        local valueToken = disabled and "TextFaint" or ((focused or dragging or hovered) and "Text" or "TextMuted")
        Theme.Bind(valueBox, { TextColor3 = valueToken })
        Theme.Bind(label, { TextColor3 = disabled and "TextFaint" or "Text" })
    end

    -- Interaction state: track brightens and its hairline firms up on hover, the sheen lifts, the grip
    -- widens a little while held, and the pixels, highlight band and edge sparkle glow a little more.
    local fx = { Peak = SliderFX.SparkPeak.Rest, Edge = SliderFX.Edge.Rest, EdgeNow = SliderFX.Edge.Rest, Last = nil }
    local function paintState(animate)
        local disabled = slider.Disabled
        local active = not disabled and (dragging or hovered)
        local level = dragging and "Drag" or (hovered and "Hover" or "Rest")
        Theme.Bind(track, { BackgroundColor3 = active and "Hover" or "SliderTrack" })
        Theme.Bind(trackStroke, { Color = active and "BorderStrong" or "Border" })
        local sheenGoal = { BackgroundTransparency = disabled and 1
            or (dragging and SHEEN_DRAG or (hovered and SHEEN_HOVER or SHEEN_REST)) }
        local gripGoal = { Size = UDim2.fromOffset((dragging and not disabled) and GRIP_W_DRAG or GRIP_W, gripH) }
        local patternT = tonumber(Theme.Get("PatternTransparency")) or 0.84
        local pixelGoal = { GroupTransparency = U.Clamp(patternT - SliderFX.PixelLift[level], 0, 1) }
        local shineGoal = { BackgroundTransparency = SliderFX.Shine[level] }
        fx.Peak = SliderFX.SparkPeak[level]
        fx.Edge = SliderFX.Edge[level]
        if not animate then
            fx.EdgeNow = fx.Edge
            edge.BackgroundTransparency = fx.Edge
        end
        if animate then
            Tween(sheen, sheenGoal, "Fast")
            Tween(thumb, gripGoal, "Fast")
            Tween(shine, shineGoal, "Fast")
            if pixelsIsGroup then Tween(pixels, pixelGoal, "Fast") end
        else
            sheen.BackgroundTransparency = sheenGoal.BackgroundTransparency
            thumb.Size = gripGoal.Size
            shine.BackgroundTransparency = shineGoal.BackgroundTransparency
            if pixelsIsGroup then pixels.GroupTransparency = pixelGoal.GroupTransparency end
        end
        paintText()
    end

    -- The flowing colours: start -> cool violet -> end -> warm orchid -> start, twice over the
    -- double-width gradient. The two in-between hues are nudged off the theme's own pair, so any
    -- accent gets the same gentle shimmer.
    local function paintFill()
        local disabled = slider.Disabled
        if disabled then
            local faint = Theme.Get("TextFaint")
            gradient.Color = ColorSequence.new(faint, faint)
            gradient.Offset = Vector2.new(0, 0)
        else
            local a, b = Theme.Get("SliderStart"), Theme.Get("SliderEnd")
            local mid = a:Lerp(b, 0.5)
            local h, sat, v = mid:ToHSV()
            local cool = Color3.fromHSV((h - 0.04) % 1, sat, math.min(1, v * 1.04))
            local warm = Color3.fromHSV((h + 0.05) % 1, sat, math.min(1, v * 1.08))
            gradient.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, a),
                ColorSequenceKeypoint.new(0.125, cool),
                ColorSequenceKeypoint.new(0.25, b),
                ColorSequenceKeypoint.new(0.375, warm),
                ColorSequenceKeypoint.new(0.5, a),
                ColorSequenceKeypoint.new(0.625, cool),
                ColorSequenceKeypoint.new(0.75, b),
                ColorSequenceKeypoint.new(0.875, warm),
                ColorSequenceKeypoint.new(1, a),
            })
        end
        base.BackgroundTransparency = disabled and 0.6 or 0
        depth.Visible = not disabled
        pixels.Visible = not disabled and pixelsIsGroup and rowsIsGroup
        shine.Visible = not disabled
        edge.Visible = not disabled
        for _, spark in ipairs(sparks) do spark.Frame.Visible = not disabled end
        Theme.Bind(thumb, { BackgroundColor3 = disabled and "KnobOff" or "Knob" })
    end

    -- One animation frame (called by the shared loop while enabled and on screen).
    local function step(t)
        local cycle = SliderFX.Cycle
        local phase = (t % cycle) / cycle
        -- Colours drift rightward one full period per cycle; offset -0.5 -> 0 loops seamlessly.
        gradient.Offset = Vector2.new(phase * 0.5 - 0.5, 0)
        -- Highlight band: an eased pass across the fill, then it rests off the edge until the next cycle.
        local sweep = phase / SliderFX.Sweep
        if sweep <= 1 then
            local eased = sweep * sweep * (3 - 2 * sweep)
            shineGradient.Offset = Vector2.new(eased * 1.3 - 0.65, 0)
            fx.ShineIdle = false
        elseif not fx.ShineIdle then
            shineGradient.Offset = Vector2.new(-1, 0)
            fx.ShineIdle = true
        end
        -- Leading-edge glow: eases toward the hover/drag level (about 0.12 s) and breathes gently.
        local dt = fx.Last and math.min(math.max(t - fx.Last, 0), 0.1) or 0
        fx.Last = t
        fx.EdgeNow = fx.EdgeNow + (fx.Edge - fx.EdgeNow) * math.min(1, dt * 14)
        edge.BackgroundTransparency = U.Clamp(fx.EdgeNow + 0.045 * math.sin(t * 2.4), 0, 1)
        -- Edge sparkle: a few grid cells just behind the grip fade in and out, then hop elsewhere.
        local unit = unitNow
        if unit <= 0 or grid.Rows <= 0 then return end
        local pitch = grid.Pitch
        local fillWidth = fill.Size.X.Offset
        if fill.Size.X.Scale ~= 0 then fillWidth = math.floor(fill.AbsoluteSize.X / unit + 0.5) end
        local limit = fillWidth - GRIP_INSET - math.ceil(GRIP_W_DRAG / 2) - 2
        local maxCol = math.floor((limit - (pitch - 1)) / pitch)
        local minCol = math.max(0, maxCol - SliderFX.SparkZone + 1)
        for _, spark in ipairs(sparks) do
            local age = (t - spark.Start) / spark.Length
            if age >= 1 or age < 0 or spark.Column > maxCol or spark.Column < minCol then
                if maxCol < 0 then
                    spark.Frame.BackgroundTransparency = 1
                    spark.Column = -1
                    age = nil
                else
                    local first = spark.Column < 0
                    spark.Column = math.random(minCol, maxCol)
                    spark.Row = math.random(0, grid.Rows - 1)
                    spark.Length = 0.7 + math.random() * 0.8
                    spark.Start = first and (t - math.random() * spark.Length) or t
                    spark.Frame.Position = UDim2.fromOffset(spark.Column * pitch, grid.Top + spark.Row * pitch)
                    age = (t - spark.Start) / spark.Length
                end
            end
            if age then
                local pulse = math.sin(math.pi * age)
                local weight = 0.5 + 0.5 * (spark.Column - minCol + 1) / SliderFX.SparkZone
                spark.Frame.BackgroundTransparency = 1 - fx.Peak * weight * pulse * pulse
            end
        end
    end
    SliderFX.Add({ Track = track, Step = step, Disabled = function() return slider.Disabled end })

    -- Places the fill and the grip. The fill runs from FILL_MIN to the full width; the grip's centre
    -- sits GRIP_INSET in from the fill's end, so it travels from GRIP_INSET to width - GRIP_INSET.
    local placeTweens = {}
    place = function(animate)
        local range = slider.Max - slider.Min
        local alpha = range == 0 and 0 or (slider.Value - slider.Min) / range
        local fillSize, gripPos
        if localWidth > 0 then
            local w = math.floor(FILL_MIN + alpha * (localWidth - FILL_MIN) + 0.5)
            fillSize = UDim2.new(0, w, 1, 0)
            gripPos = UDim2.new(0, w - GRIP_INSET, 0.5, 0)
        else
            local offset = math.floor(FILL_MIN * (1 - alpha) + 0.5)
            fillSize = UDim2.new(alpha, offset, 1, 0)
            gripPos = UDim2.new(alpha, offset - GRIP_INSET, 0.5, 0)
        end
        -- While dragging the grip follows the pointer directly: any slide still running is stopped
        -- and the parts are set in place, with no tween made per move.
        if placeTweens[1] then placeTweens[1]:Cancel() placeTweens[2]:Cancel() placeTweens[1], placeTweens[2] = nil, nil end
        if animate and not instant then
            placeTweens[1] = Tween(fill, { Size = fillSize }, SLIDE)
            placeTweens[2] = Tween(thumb, { Position = gripPos }, SLIDE)
        else
            fill.Size = fillSize
            thumb.Position = gripPos
        end
    end

    -- The fill's colours only change with the theme or Disabled, so a value change leaves them alone.
    local function paint(animate)
        place(animate)
        if not valueBox:IsFocused() then valueBox.Text = displayValue() end
        paintText()
    end

    function slider:SetValue(value)
        value = tonumber(value)
        if value == nil or value ~= value then return end
        value = U.Clamp(U.Round(value, self.Rounding), self.Min, self.Max)
        if value == self.Value then
            -- Most pointer moves in a drag round to the value already shown: nothing to repaint.
            if not instant then paint(true) end
            return
        end
        self.Value = value
        paint(true)
        Fable.Fire(self, value)
    end

    -- Each bound is clamped against the other, so Min <= Value <= Max always holds afterwards.
    local function settleBounds()
        local clamped = U.Clamp(slider.Value, slider.Min, slider.Max)
        if clamped ~= slider.Value then slider:SetValue(clamped) else paint(false) end
    end

    function slider:SetMin(value)
        value = tonumber(value)
        if value == nil or value ~= value then return end
        self.Min = math.min(value, self.Max)
        settleBounds()
    end

    function slider:SetMax(value)
        value = tonumber(value)
        if value == nil or value ~= value then return end
        self.Max = math.max(value, self.Min)
        settleBounds()
    end

    function slider:SetPrefix(value) self.Prefix = tostring(value or "") paint(false) end
    function slider:SetSuffix(value) self.Suffix = tostring(value or "") paint(false) end

    function slider:SetText(value)
        self.Text = tostring(value)
        label.Text = self.Text
    end

    function slider:SetDisabled(disabled)
        self.Disabled = disabled == true
        valueBox.TextEditable = not self.Disabled
        if self.Disabled and valueBox:IsFocused() then valueBox:ReleaseFocus() end
        if self.Disabled then dragging = false end
        paint(false)
        paintFill()
        paintState(false)
    end

    -- Dragging ------------------------------------------------------------------------------------
    local hit = Hitbox(trackHolder, 4)
    slider._Hit = hit

    -- Maps the pointer to the grip's centre.
    local function fromPoint(x)
        local width = track.AbsoluteSize.X
        if width <= 0 then return end
        local unit = track.AbsoluteSize.Y / trackH
        if unit <= 0 then unit = Library.DPIScale end
        local span = width - FILL_MIN * unit
        local alpha = 0
        if span > 0 then
            alpha = U.Clamp((x - track.AbsolutePosition.X - GRIP_INSET * unit) / span, 0, 1)
        end
        slider:SetValue(slider.Min + (slider.Max - slider.Min) * alpha)
    end

    hit.InputBegan:Connect(function(input)
        if slider.Disabled or not U.IsPointer(input) then return end
        dragging, dragInput = true, input
        paintState(true)
        fromPoint(input.Position.X)
    end)
    hit.MouseEnter:Connect(function()
        hovered = true
        paintState(true)
    end)
    hit.MouseLeave:Connect(function()
        hovered = false
        paintState(true)
    end)
    U.Connect(UserInputService.InputChanged, function(input)
        if dragging and U.IsMove(input) and U.SameTouch(dragInput, input) then
            -- While held, the fill and value track the pointer with no easing.
            instant = true
            fromPoint(input.Position.X)
            instant = false
        end
    end)
    U.Connect(UserInputService.InputEnded, function(input)
        if dragging and U.IsPointer(input) and U.SameTouch(dragInput, input) then
            dragging, dragInput = false, nil
            paintState(true)
        end
    end)
    Fable.AttachTooltip(slider, hit)

    -- Typing a value ------------------------------------------------------------------------------
    valueBox.Focused:Connect(function()
        if slider.Disabled then valueBox:ReleaseFocus() return end
        valueBox.Text = U.FormatNumber(slider.Value, slider.Rounding)
        paintText()
    end)
    valueBox.FocusLost:Connect(function()
        local cleaned = valueBox.Text:gsub("[^%d%.%-]", "")
        local number = tonumber(cleaned)
        if number then slider:SetValue(number) end
        valueBox.Text = displayValue()
        paintText()
    end)

    Theme.OnRefresh(function()
        paint(false)
        paintFill()
        paintState(false)
    end)
    paint(false)
    paintFill()
    paintState(false)
    if slider.Disabled then slider:SetDisabled(true) end

    if idx then Library.Options[idx] = slider end
    slider.Idx = idx
    return slider
end

-- ==== 09_dropdown.lua ====
-------------------------------------------------------------------------------------------------------
-- Dropdown (single, multi, searchable, player and team lists)
-------------------------------------------------------------------------------------------------------
-- One table for the constants and helpers: the bundle shares a single scope capped at 200 locals.
local DD = {
    ITEM_H = 28, ITEM_GAP = 2, MAX_ITEMS = 8,
    DD_FADE = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    DD_STATE = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    DD_STAGGER = 0.018, DD_STAGGER_COUNT = 8,
}

-- Synchronous width of a line of bold UI text (Builder Sans Bold), for fitting text without yielding.
-- Falls back to an estimate where TextService can't measure.
function Fable.MeasureText(text, size)
    local ok, bounds = pcall(function()
        return TextService:GetTextSize(text, size, Enum.Font.BuilderSansBold, Vector2.new(10000, 200))
    end)
    if ok and typeof(bounds) == "Vector2" then return bounds.X end
    return #text * size * 0.55
end

-- Closes the open popup once its anchor is no longer on screen: a dependency box, SetVisible or a
-- collapsed parent hid the control it belongs to, so the list must not float on by itself.
function Fable.CloseIfAnchorHidden()
    local current = Fable.Popup.Current
    local anchor = current and current.Anchor
    if anchor and (anchor.Parent == nil or not Fable.Shown(anchor)) then Fable.Popup.Close() end
end
do
    local updateBoxes = Library.UpdateDependencyBoxes
    function Library:UpdateDependencyBoxes(...)
        -- A config load sets many values at once and runs this once at the end instead.
        if self._Batching then return end
        updateBoxes(self, ...)
        Fable.CloseIfAnchorHidden()
    end
    -- Anything else that hides an anchor (a groupbox hidden from a script) is caught within 0.2 s.
    local nextCheck = 0
    U.Connect(RunService.Heartbeat, function()
        if Library.Unloaded or not Fable.Popup.Current then return end
        local now = os.clock()
        if now < nextCheck then return end
        nextCheck = now + 0.2
        Fable.CloseIfAnchorHidden()
    end)
end

-- Keeps an open popup attached to its anchor: when the anchor moves (page scroll, window drag, DPI
-- change) the popup is placed again; when the anchor leaves the screen the popup closes.
function Fable.FollowAnchor(panel, anchor, place)
    local function follow()
        if Library.Unloaded or not Fable.Popup.IsOpen(panel) then return end
        if not Fable.Shown(anchor) then Fable.Popup.Close() return end
        place()
    end
    anchor:GetPropertyChangedSignal("AbsolutePosition"):Connect(follow)
    anchor:GetPropertyChangedSignal("AbsoluteSize"):Connect(follow)
end

-- Player and team lists. Players show as "DisplayName (@Name)"; the value stays the user name.
function DD.specialValues(kind, excludeLocal)
    local values, names = {}, {}
    if kind == "Player" then
        for _, player in ipairs(Players:GetPlayers()) do
            if not (excludeLocal and player == LocalPlayer) then
                table.insert(values, player.Name)
                local display = player.DisplayName
                if typeof(display) == "string" and display ~= "" and display ~= player.Name then
                    names[player.Name] = display .. " (@" .. player.Name .. ")"
                else
                    names[player.Name] = "@" .. player.Name
                end
            end
        end
    elseif kind == "Team" then
        for _, team in ipairs(Teams:GetTeams()) do table.insert(values, team.Name) end
    end
    table.sort(values, function(a, b) return string.lower(names[a] or a) < string.lower(names[b] or b) end)
    return values, names
end

-- Values may be a list or a dictionary of value -> display text (sorted by its display text).
function DD.normalizeValues(source)
    local values, names = {}, {}
    if typeof(source) ~= "table" then return values, names end
    if #source > 0 or next(source) == nil then
        for _, value in ipairs(source) do table.insert(values, value) end
        return values, names
    end
    for key, display in pairs(source) do
        table.insert(values, key)
        names[key] = tostring(display)
    end
    table.sort(values, function(a, b) return string.lower(names[a]) < string.lower(names[b]) end)
    return values, names
end

function Container:AddDropdown(idx, info)
    info = info or {}
    local dropdown = Fable.Element("Dropdown", {
        Text = info.Text and tostring(info.Text) or nil,
        Values = {},
        DisplayNames = {},
        DisabledValues = {},
        Placeholder = info.Placeholder ~= nil and tostring(info.Placeholder) or "Select…",
        ExcludeLocalPlayer = info.ExcludeLocalPlayer == true,
        Multi = info.Multi == true,
        AllowNull = info.AllowNull == true,
        Searchable = info.Searchable == true,
        SpecialType = info.SpecialType,
        Disabled = info.Disabled == true,
        Tooltip = info.Tooltip,
        DisabledTooltip = info.DisabledTooltip,
        Callback = info.Callback,
        FormatDisplayValue = info.FormatDisplayValue,
        MaxVisibleDropdownItems = tonumber(info.MaxVisibleDropdownItems) or DD.MAX_ITEMS,
        Visible = info.Visible,
    })
    if dropdown.SpecialType then
        dropdown.Values, dropdown.DisplayNames = DD.specialValues(dropdown.SpecialType, dropdown.ExcludeLocalPlayer)
    else
        dropdown.Values, dropdown.DisplayNames = DD.normalizeValues(info.Values)
    end
    for _, value in ipairs(info.DisabledValues or {}) do dropdown.DisabledValues[value] = true end
    dropdown.Value = dropdown.Multi and {} or nil

    -- Same geometry as the slider: an 18 px caption, 6 px gap, then a 28 px field with radius 9.
    -- Without a caption the field sits centred in a standard 30 px row.
    local G = Fable.Metrics
    local hasLabel = dropdown.Text ~= nil and dropdown.Text ~= ""
    local row = Fable.NewRow(self, hasLabel and (G.Caption + G.CaptionGap + G.Field) or G.Row, dropdown)

    local label
    if hasLabel then
        label = Text({
            Size = UDim2.new(1, 0, 0, G.Caption),
            Text = dropdown.Text,
            TextTruncate = Enum.TextTruncate.AtEnd,
            RichText = false,
            Parent = row,
        })
    end
    local field = Create("Frame", {
        Name = "Field",
        AnchorPoint = Vector2.new(0, hasLabel and 1 or 0.5),
        Position = UDim2.fromScale(0, hasLabel and 1 or 0.5),
        Size = UDim2.new(1, 0, 0, G.Field),
        BorderSizePixel = 0,
        Parent = row,
    })
    Corner(field, G.FieldRadius)
    local fieldStroke = Stroke(field, "Border")
    -- Open state: the same soft 2 px accent ring the text input shows while focused (radius 2 px larger,
    -- so the curves stay concentric).
    local halo = Create("Frame", {
        Name = "FocusRing",
        AnchorPoint = field.AnchorPoint,
        Position = UDim2.new(0, -2, field.Position.Y.Scale, hasLabel and 2 or 0),
        Size = UDim2.new(1, 4, 0, G.Field + 4),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Parent = row,
    })
    Corner(halo, G.FieldRadius + 2)
    local haloStroke = Stroke(halo, "Accent", 2, 1)
    -- Values are user data, so they render as plain text (an "&" or "<" never turns into markup).
    local display = Text({
        Position = UDim2.fromOffset(G.FieldInset, 0),
        Size = UDim2.new(1, -(G.FieldInset + 30), 1, 0),
        Text = "",
        TextSize = 13,
        TextTruncate = Enum.TextTruncate.AtEnd,
        RichText = false,
        Parent = field,
    })
    local chevron = U.Chevron(field, 8, "TextMuted")
    chevron.AnchorPoint = Vector2.new(1, 0.5)
    chevron.Position = UDim2.new(1, -12, 0.5, 0)
    local hit = Hitbox(field, 2)
    local fill = Fable.HoverTween(field, hit, { "Elevated", "Hover", "Pressed" }, function() return not dropdown.Disabled end)
    dropdown.Label, dropdown.Field, dropdown.Display = label, field, display

    -- Popup list --------------------------------------------------------------------------------
    local panel = Fable.Panel({ Name = "DropdownList", Clip = true })
    Theme.Bind(panel, { BackgroundColor3 = "Elevated" })
    Fable.TrackShadow(panel, Fable.OverlayLayer, 18, 99)
    -- 4 px inside a radius 9 panel: rows and the search box use radius 5 so the corners stay concentric,
    -- and their text starts 8 px in, landing exactly under the field's own text (4 + 8 = 12).
    Padding(panel, 4, 4, 4, 4)
    local searchBox
    local listTop = 0
    if dropdown.Searchable then
        local searchFrame = Create("Frame", {
            Size = UDim2.new(1, 0, 0, DD.ITEM_H),
            BorderSizePixel = 0,
            ZIndex = 101,
            Parent = panel,
        })
        Theme.Bind(searchFrame, { BackgroundColor3 = "Surface" })
        Corner(searchFrame, 5)
        local searchStroke = Stroke(searchFrame, "Border")
        searchBox = Text({
            Class = "TextBox",
            Position = UDim2.fromOffset(8, 0),
            Size = UDim2.new(1, -16, 1, 0),
            Text = "",
            PlaceholderText = "Search…",
            ClearTextOnFocus = false,
            TextSize = 13,
            RichText = false,
            ClipsDescendants = true,
            ZIndex = 102,
            Parent = searchFrame,
        })
        Theme.Bind(searchBox, { PlaceholderColor3 = "TextFaint" })
        -- Focus ring: the hairline eases to the accent while typing and back when focus leaves.
        searchBox.Focused:Connect(function() Fable.BindTween(searchStroke, { Color = "Accent" }, DD.DD_FADE) end)
        searchBox.FocusLost:Connect(function() Fable.BindTween(searchStroke, { Color = "Border" }, DD.DD_FADE) end)
        listTop = DD.ITEM_H + 4
    end
    local list = Create("ScrollingFrame", {
        Position = UDim2.fromOffset(0, listTop),
        Size = UDim2.new(1, 0, 1, -listTop),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        -- The bar takes its own lane instead of painting over the rows' check marks.
        VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ZIndex = 101,
        Parent = panel,
    })
    Theme.Bind(list, { ScrollBarImageColor3 = "BorderStrong" })
    List(list, DD.ITEM_GAP)
    local empty = Text({
        Size = UDim2.new(1, 0, 0, DD.ITEM_H),
        Text = "No results",
        TextSize = 13,
        Color = "TextFaint",
        TextXAlignment = Enum.TextXAlignment.Center,
        Visible = false,
        ZIndex = 102,
        LayoutOrder = 100000,
        Parent = list,
    })

    local items = {}
    local fieldHovered = false

    local function nameOf(value)
        return dropdown.DisplayNames[value] or tostring(value)
    end

    local function isSelected(value)
        if dropdown.Multi then return dropdown.Value[value] == true end
        return dropdown.Value == value
    end

    local function paintItem(item)
        local selected = isSelected(item.Value)
        local disabled = dropdown.DisabledValues[item.Value] == true
        local hot = item.Hovered and not disabled
        -- Only start tweens when something changed: paint() runs over every row.
        local token = disabled and "TextFaint" or (selected and "AccentText" or "Text")
        if item.Token ~= token then
            item.Token = token
            Fable.BindTween(item.Label, { TextColor3 = token }, DD.DD_FADE)
        end
        -- Hover: the highlight fades in and the label nudges 2 px right.
        if item.Hot ~= hot then
            item.Hot = hot
            Tween(item.Frame, { BackgroundTransparency = hot and 0 or 1 }, DD.DD_FADE)
            if not item.Revealing then
                Tween(item.Label, { Position = UDim2.fromOffset(hot and 10 or 8, 0) }, DD.DD_FADE)
            end
        end
        -- Selection: the check pops in (scale + fade) or fades out.
        local check, scale = item.Check, item.CheckScale
        if item.Selected == nil then
            check.Visible = selected
        elseif selected ~= item.Selected then
            item.CheckTicket = (item.CheckTicket or 0) + 1
            local ticket = item.CheckTicket
            if selected then
                check.Visible = true
                scale.Scale = 0.5
                for _, bar in ipairs(item.CheckBars) do bar.BackgroundTransparency = 1 end
                Tween(scale, { Scale = 1 }, DD.DD_STATE)
                for _, bar in ipairs(item.CheckBars) do Tween(bar, { BackgroundTransparency = 0 }, DD.DD_FADE) end
            else
                Tween(scale, { Scale = 0.6 }, DD.DD_FADE)
                for _, bar in ipairs(item.CheckBars) do Tween(bar, { BackgroundTransparency = 1 }, DD.DD_FADE) end
                task.delay(0.12, function()
                    if item.CheckTicket ~= ticket or Library.Unloaded then return end
                    check.Visible = false
                    scale.Scale = 1
                    for _, bar in ipairs(item.CheckBars) do bar.BackgroundTransparency = 0 end
                end)
            end
        end
        item.Selected = selected
    end

    local function displayText()
        if dropdown.FormatDisplayValue then
            local ok, result = pcall(dropdown.FormatDisplayValue, dropdown, dropdown.Value)
            if ok and result ~= nil then return tostring(result), true end
        end
        if dropdown.Multi then
            local chosen = {}
            for _, value in ipairs(dropdown:GetActiveValues()) do table.insert(chosen, nameOf(value)) end
            if #chosen == 0 then return dropdown.Placeholder, false end
            -- Too many to show: as many names as fit, then a count ("Trees, Water  +3").
            local full = table.concat(chosen, ", ")
            local width = display.AbsoluteSize.X / Library.DPIScale
            if #chosen < 2 or width <= 0 then return full, true end
            local size = display.TextSize
            if Fable.MeasureText(full, size) <= width then return full, true end
            for count = #chosen - 1, 1, -1 do
                local text = table.concat(chosen, ", ", 1, count) .. "  +" .. (#chosen - count)
                if count == 1 or Fable.MeasureText(text, size) <= width then return text, true end
            end
            return full, true
        end
        if dropdown.Value == nil then return dropdown.Placeholder, false end
        return nameOf(dropdown.Value), true
    end

    local function paintDisplay()
        local text, chosen = displayText()
        display.Text = text
        Theme.Bind(display, { TextColor3 = dropdown.Disabled and "TextFaint" or (chosen and "Text" or "TextFaint") })
    end

    -- The field alone (its border and dimming): all a hover changes, so the rows are left alone.
    local fieldState -- open, hovered and disabled as last painted (the theme repaints bound colours)
    local function paintField()
        local isOpen = Fable.Popup.IsOpen(panel)
        local state = (isOpen and "o" or "-") .. (fieldHovered and "h" or "-") .. (dropdown.Disabled and "d" or "-")
        if state == fieldState then return end
        fieldState = state
        Fable.BindTween(fieldStroke, { Color = isOpen and "Accent"
            or ((fieldHovered and not dropdown.Disabled) and "BorderStrong" or "Border") }, DD.DD_FADE)
        Tween(haloStroke, { Transparency = isOpen and 0.78 or 1 }, DD.DD_STATE)
        -- Disabled fields dim like a disabled toggle's track.
        Tween(field, { BackgroundTransparency = dropdown.Disabled and 0.45 or 0 }, DD.DD_FADE)
        Tween(fieldStroke, { Transparency = dropdown.Disabled and 0.5 or 0 }, DD.DD_FADE)
    end

    local function paint()
        paintDisplay()
        if label then Theme.Bind(label, { TextColor3 = dropdown.Disabled and "TextFaint" or "Text" }) end
        for _, bar in ipairs(chevron:GetChildren()) do
            Theme.Bind(bar, { BackgroundColor3 = dropdown.Disabled and "TextFaint" or "TextMuted" })
        end
        paintField()
        for _, item in ipairs(items) do paintItem(item) end
    end

    local function select(value)
        if dropdown.DisabledValues[value] then return end
        if dropdown.Multi then
            local nextValue = {}
            for key, flag in pairs(dropdown.Value) do nextValue[key] = flag end
            if nextValue[value] then nextValue[value] = nil else nextValue[value] = true end
            dropdown:SetValue(nextValue)
        else
            if dropdown.Value == value then
                if dropdown.AllowNull then dropdown:SetValue(nil) end
            else
                dropdown:SetValue(value)
            end
            Fable.Popup.Close()
        end
    end

    local function filter()
        local query = searchBox and string.lower(searchBox.Text) or ""
        local shown = 0
        for _, item in ipairs(items) do
            local visible = query == ""
            if not visible then
                -- The lowered names are kept on the row and redone only when its name changes.
                local name = nameOf(item.Value)
                if item.SearchName ~= name then
                    item.SearchName = name
                    item.SearchText = string.lower(name) .. "\0" .. string.lower(tostring(item.Value))
                end
                visible = string.find(item.SearchText, query, 1, true) ~= nil
            end
            item.Frame.Visible = visible
            if visible then shown = shown + 1 end
        end
        empty.Text = (query ~= "") and "No results" or "No options"
        empty.Visible = shown == 0
        return shown
    end

    local shownCount = 0
    local function sizePanel()
        shownCount = filter()
        local rows = math.max(1, math.min(shownCount, math.max(1, math.floor(dropdown.MaxVisibleDropdownItems))))
        local height = rows * (DD.ITEM_H + DD.ITEM_GAP) - DD.ITEM_GAP + 8 + listTop
        panel.Size = UDim2.fromOffset(math.floor(field.AbsoluteSize.X / Library.DPIScale + 0.5), height)
        return rows
    end

    -- Opens scrolled so the chosen value sits in view (centred when the list is long), else at the top.
    -- Returns the position of the first row in view, so the reveal staggers the rows actually seen.
    local function scrollToSelection(rows)
        local pitch = DD.ITEM_H + DD.ITEM_GAP
        local target = 0
        if not dropdown.Multi and dropdown.Value ~= nil and shownCount > rows then
            local order = 0
            for _, item in ipairs(items) do
                if item.Frame.Visible then
                    order = order + 1
                    if item.Value == dropdown.Value then
                        local first = U.Clamp(order - math.floor((rows - 1) / 2), 1, shownCount - rows + 1)
                        target = (first - 1) * pitch
                        break
                    end
                end
            end
        end
        list.CanvasPosition = Vector2.new(0, target)
        -- The canvas may only grow on the next layout pass, which would clamp the first assignment.
        if target > 0 then
            task.defer(function()
                if Fable.Popup.IsOpen(panel) then list.CanvasPosition = Vector2.new(0, target) end
            end)
        end
        return math.floor(target / pitch) + 1
    end

    local function place()
        sizePanel()
        Fable.Popup.Place(panel, field)
    end

    -- Rows are kept by value: a new list reuses the rows of values it still has (renamed and
    -- reordered), makes rows only for new values and removes the rest, so refreshing a long list
    -- (players joining, a config saved) doesn't rebuild every row.
    local function rebuild()
        local spare = {}
        for _, item in ipairs(items) do
            local pool = spare[item.Value]
            if not pool then pool = {} spare[item.Value] = pool end
            table.insert(pool, item)
        end
        table.clear(items)
        for index, value in ipairs(dropdown.Values) do
            local pool = spare[value]
            local reused = pool and table.remove(pool, 1)
            if reused then
                reused.Frame.Name = tostring(value)
                reused.Frame.LayoutOrder = index
                reused.Label.Text = nameOf(value)
                table.insert(items, reused)
            else
                local frame = Create("Frame", {
                    Name = tostring(value),
                    Size = UDim2.new(1, 0, 0, DD.ITEM_H),
                    BorderSizePixel = 0,
                    BackgroundTransparency = 1,
                    LayoutOrder = index,
                    ZIndex = 102,
                    Parent = list,
                })
                Theme.Bind(frame, { BackgroundColor3 = "Hover" })
                Corner(frame, 5)
                local itemLabel = Text({
                    Position = UDim2.fromOffset(8, 0),
                    Size = UDim2.new(1, -38, 1, 0),
                    Text = nameOf(value),
                    TextSize = 13,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    RichText = false,
                    ZIndex = 103,
                    Parent = frame,
                })
                -- The check's centre lines up with the field's chevron above it.
                local checkHolder = Box({
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -6, 0.5, 0),
                    Size = UDim2.fromOffset(14, 14),
                    ZIndex = 103,
                    Parent = frame,
                })
                local check = U.Check(checkHolder, "AccentText")
                local bars = {}
                for _, bar in ipairs(check:GetChildren()) do
                    bar.ZIndex = 104
                    table.insert(bars, bar)
                end
                local checkScale = Create("UIScale", { Parent = check })
                local itemHit = Hitbox(frame, 105)
                local item = { Value = value, Frame = frame, Label = itemLabel, Check = check, Hovered = false,
                    CheckBars = bars, CheckScale = checkScale }
                itemHit.MouseEnter:Connect(function() item.Hovered = true paintItem(item) end)
                itemHit.MouseLeave:Connect(function() item.Hovered = false paintItem(item) end)
                itemHit.MouseButton1Click:Connect(function() select(value) end)
                table.insert(items, item)
            end
        end
        for _, pool in pairs(spare) do
            for _, item in ipairs(pool) do item.Frame:Destroy() end
        end
        paint()
        if Fable.Popup.IsOpen(panel) then place() end
    end

    -- Staggered reveal: the first rows fade in and rise 4 px, about 18 ms apart.
    local revealTicket = 0
    local function reveal(firstInView)
        revealTicket = revealTicket + 1
        local ticket = revealTicket
        local order = 0
        local skip = (firstInView or 1) - 1
        for _, item in ipairs(items) do
            if item.Frame.Visible then
                order = order + 1
                local labelGoal = UDim2.fromOffset(item.Hovered and 10 or 8, 0)
                if order <= skip or order > skip + DD.DD_STAGGER_COUNT then
                    item.Revealing = false
                    item.Label.TextTransparency = 0
                    item.Label.Position = labelGoal
                else
                    item.Revealing = true
                    item.Label.TextTransparency = 1
                    item.Label.Position = UDim2.fromOffset(8, 4)
                    local delay = (order - skip - 1) * DD.DD_STAGGER
                    local function run()
                        if ticket ~= revealTicket or Library.Unloaded then return end
                        item.Revealing = false
                        Tween(item.Label, { TextTransparency = 0, Position = UDim2.fromOffset(item.Hovered and 10 or 8, 0) }, DD.DD_STATE)
                    end
                    if delay <= 0 then run() else task.delay(delay, run) end
                end
            end
        end
    end

    local function open()
        if dropdown.Disabled then return end
        if Fable.Popup.IsOpen(panel) then Fable.Popup.Close() return end
        if searchBox then searchBox.Text = "" end
        local rows = sizePanel()
        Fable.Popup.Place(panel, field)
        Fable.Popup.Open(panel, field, function()
            Tween(chevron, { Rotation = 0 }, DD.DD_STATE)
            paint()
        end)
        Tween(chevron, { Rotation = 180 }, DD.DD_STATE)
        reveal(scrollToSelection(rows))
        paint()
        -- On a phone or tablet, focusing it would put the on-screen keyboard over the list.
        local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
        if searchBox and not touchOnly then task.defer(function() searchBox:CaptureFocus() end) end
    end
    hit.MouseButton1Click:Connect(open)
    hit.MouseEnter:Connect(function() fieldHovered = true paintField() end)
    hit.MouseLeave:Connect(function() fieldHovered = false paintField() end)
    Fable.AttachTooltip(dropdown, hit)
    Fable.FollowAnchor(panel, field, place)
    -- A narrower or wider field refits the multi-select summary.
    -- The window's open and minimise animations scale it, changing this size every frame; measuring
    -- once it settles keeps the "+N" count from flickering and saves a text measure per frame.
    local sizeTicket = 0
    display:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        if not dropdown.Multi then return end
        sizeTicket = sizeTicket + 1
        local ticket = sizeTicket
        task.delay(0.05, function()
            if ticket == sizeTicket and not Library.Unloaded then paintDisplay() end
        end)
    end)
    if searchBox then
        -- Filtering changes the list's height; placing it again keeps a list that opened upward
        -- pinned to the field instead of leaving a gap.
        searchBox:GetPropertyChangedSignal("Text"):Connect(function()
            if Fable.Popup.IsOpen(panel) then
                place()
                list.CanvasPosition = Vector2.new(0, 0)
            end
        end)
    end

    -- API ----------------------------------------------------------------------------------------
    function dropdown:SetValue(value)
        if self.Multi then
            local set = {}
            if typeof(value) == "table" then
                -- Accept both { "A", "B" } and { A = true, B = true }. Values not in the list yet are kept,
                -- since a config often loads before a script fills the list.
                for key, flag in pairs(value) do
                    if typeof(key) == "number" then
                        -- { [1] = true } is a set of numeric values; { "A" } is a list.
                        if flag == true then set[key] = true elseif flag ~= false then set[flag] = true end
                    elseif flag == true then
                        set[key] = true
                    end
                end
            end
            self.Value = set
        else
            if value == nil and not self.AllowNull and #self.Values > 0 and self.Value ~= nil and U.Find(self.Values, self.Value) then
                -- A single dropdown that may not be empty keeps its value instead of clearing it.
                paint()
                return
            end
            self.Value = value
        end
        paint()
        -- Fires even when the value is unchanged, as Obsidian and FishyUI do.
        Fable.Fire(self, self.Value)
    end

    function dropdown:SetValues(values)
        self.Values, self.DisplayNames = DD.normalizeValues(values)
        if self.Multi then
            for key in pairs(self.Value) do
                if not U.Find(self.Values, key) then self.Value[key] = nil end
            end
        elseif self.Value ~= nil and not U.Find(self.Values, self.Value) then
            self.Value = nil
        end
        rebuild()
    end

    function dropdown:AddValues(values)
        if typeof(values) ~= "table" then values = { values } end
        local list, names = DD.normalizeValues(values)
        for _, value in ipairs(list) do
            if not U.Find(self.Values, value) then table.insert(self.Values, value) end
            if names[value] then self.DisplayNames[value] = names[value] end
        end
        rebuild()
    end

    function dropdown:SetDisabledValues(values)
        self.DisabledValues = {}
        for _, value in ipairs(values or {}) do self.DisabledValues[value] = true end
        paint()
    end

    function dropdown:GetActiveValues()
        if not self.Multi then return self.Value ~= nil and 1 or 0 end
        local active, listed = {}, {}
        for _, value in ipairs(self.Values) do
            listed[value] = true
            if self.Value[value] then table.insert(active, value) end
        end
        -- Chosen values the list doesn't hold yet come last.
        local extra = {}
        for value, flag in pairs(self.Value) do
            if flag == true and not listed[value] then table.insert(extra, value) end
        end
        table.sort(extra, function(a, b) return tostring(a) < tostring(b) end)
        for _, value in ipairs(extra) do table.insert(active, value) end
        return active
    end

    function dropdown:SetVisible(visible)
        Fable.ElementBase.SetVisible(self, visible)
        if self.Visible == false and Fable.Popup.IsOpen(panel) then Fable.Popup.Close() end
    end

    function dropdown:SetText(value)
        self.Text = tostring(value)
        if label then label.Text = self.Text end
    end

    function dropdown:SetDisabled(disabled)
        self.Disabled = disabled == true
        if self.Disabled and Fable.Popup.IsOpen(panel) then Fable.Popup.Close() end
        fill.Paint()
        paint()
    end

    function dropdown:Refresh()
        if not self.SpecialType or Library.Unloaded then return end
        local values, names = DD.specialValues(self.SpecialType, self.ExcludeLocalPlayer)
        self.Values, self.DisplayNames = values, names
        if self.Multi then
            for key in pairs(self.Value) do
                if not U.Find(values, key) then self.Value[key] = nil end
            end
        elseif self.Value ~= nil and not U.Find(values, self.Value) then
            self.Value = nil
        end
        rebuild()
    end

    rebuild()

    -- Defaults: an index into Values, a value, or (multi) a list or set of values.
    local default = info.Default
    if dropdown.Multi then
        if typeof(default) == "table" then
            local set = {}
            for key, flag in pairs(default) do
                if typeof(key) == "number" then
                    local value = typeof(flag) == "number" and dropdown.Values[flag] or flag
                    if flag == true then value = key elseif flag == false then value = nil end
                    if value ~= nil then set[value] = true end
                elseif flag == true then
                    set[key] = true
                end
            end
            dropdown.Value = set
        end
    else
        if typeof(default) == "number" and dropdown.Values[default] ~= nil and not U.Find(dropdown.Values, default) then
            dropdown.Value = dropdown.Values[default]
        elseif default ~= nil then
            -- Kept even when the list doesn't hold it yet.
            dropdown.Value = default
        end
    end
    paint()
    Theme.OnRefresh(function() paint() end)

    if dropdown.SpecialType == "Player" then
        U.Connect(Players.PlayerAdded, function() dropdown:Refresh() end)
        U.Connect(Players.PlayerRemoving, function() task.defer(function() dropdown:Refresh() end) end)
    elseif dropdown.SpecialType == "Team" then
        -- Teams list themselves as they are added and removed, like players do.
        pcall(function()
            U.Connect(Teams.ChildAdded, function() task.defer(function() dropdown:Refresh() end) end)
            U.Connect(Teams.ChildRemoved, function() task.defer(function() dropdown:Refresh() end) end)
        end)
    end

    if dropdown.Disabled then dropdown:SetDisabled(true) end
    if idx then Library.Options[idx] = dropdown end
    dropdown.Idx = idx
    return dropdown
end

-- ==== 10_input.lua ====
-------------------------------------------------------------------------------------------------------
-- Input (text box)
-------------------------------------------------------------------------------------------------------
local IN = {
    IN_FADE = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    IN_STATE = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    IN_SHAKE = TweenInfo.new(0.04, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
}

function Container:AddInput(idx, info)
    info = info or {}
    local input = Fable.Element("Input", {
        Text = info.Text and tostring(info.Text) or nil,
        Value = tostring(info.Default or ""),
        Numeric = info.Numeric == true,
        Finished = info.Finished == true,
        AllowEmpty = info.AllowEmpty ~= false,
        EmptyReset = info.EmptyReset,
        MaxLength = tonumber(info.MaxLength),
        Placeholder = info.Placeholder or "",
        Disabled = info.Disabled == true,
        Tooltip = info.Tooltip,
        DisabledTooltip = info.DisabledTooltip,
        Callback = info.Callback,
        Visible = info.Visible,
    })

    -- Same geometry as the dropdown and the slider: an 18 px caption, 6 px gap, a 28 px field with
    -- radius 9; without a caption the field sits centred in a standard 30 px row.
    local G = Fable.Metrics
    local hasLabel = input.Text ~= nil and input.Text ~= ""
    local row = Fable.NewRow(self, hasLabel and (G.Caption + G.CaptionGap + G.Field) or G.Row, input)
    local label
    if hasLabel then
        label = Text({
            Size = UDim2.new(1, 0, 0, G.Caption),
            Text = input.Text,
            TextTruncate = Enum.TextTruncate.AtEnd,
            RichText = false,
            Parent = row,
        })
    end
    local anchorY = hasLabel and 1 or 0.5
    local function fieldAt(x, grow)
        grow = grow or 0
        return UDim2.new(0, x - grow, anchorY, hasLabel and grow or 0)
    end
    local field = Create("Frame", {
        Name = "Field",
        AnchorPoint = Vector2.new(0, anchorY),
        Position = fieldAt(0),
        Size = UDim2.new(1, 0, 0, G.Field),
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = row,
    })
    Theme.Bind(field, { BackgroundColor3 = "Elevated" })
    Corner(field, G.FieldRadius)
    local stroke = Stroke(field, "Border")
    -- Focus halo: a soft 2 px accent ring just outside the field (a sibling, since the field clips),
    -- its radius 2 px larger so the two curves stay concentric.
    local halo = Create("Frame", {
        Name = "FocusRing",
        AnchorPoint = Vector2.new(0, anchorY),
        Position = fieldAt(0, 2),
        Size = UDim2.new(1, 4, 0, G.Field + 4),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Parent = row,
    })
    Corner(halo, G.FieldRadius + 2)
    local haloStroke = Stroke(halo, "Accent", 2, 1)
    -- Typed text is plain text (RichText off, so "<b>" stays "<b>") and clips at the box's own edge,
    -- keeping the same 12 px inset on the right; at rest long text ends in "…".
    local box = Text({
        Class = "TextBox",
        Position = UDim2.fromOffset(G.FieldInset, 0),
        Size = UDim2.new(1, -2 * G.FieldInset, 1, 0),
        Text = input.Value,
        PlaceholderText = input.Placeholder,
        ClearTextOnFocus = info.ClearTextOnFocus == true,
        TextSize = 13,
        RichText = false,
        ClipsDescendants = true,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = field,
    })
    Theme.Bind(box, { PlaceholderColor3 = "TextFaint" })
    input.Label, input.Box, input.Field = label, box, field

    local focused, hovered = false, false
    local function paintField()
        local hot = hovered and not input.Disabled
        Fable.BindTween(field, { BackgroundColor3 = (hot and not focused) and "Hover" or "Elevated" }, IN.IN_FADE)
        Fable.BindTween(stroke, { Color = focused and "Accent" or (hot and "BorderStrong" or "Border") }, IN.IN_STATE)
        Tween(haloStroke, { Transparency = focused and 0.78 or 1 }, IN.IN_STATE)
        -- Disabled fields dim like a disabled toggle's track.
        Tween(field, { BackgroundTransparency = input.Disabled and 0.45 or 0 }, IN.IN_FADE)
        Tween(stroke, { Transparency = input.Disabled and 0.5 or 0 }, IN.IN_FADE)
        -- The placeholder dims while the box has focus, so the caret reads first.
        Fable.BindTween(box, { PlaceholderColor3 = focused and "BorderStrong" or "TextFaint" }, IN.IN_STATE)
    end
    field.MouseEnter:Connect(function() hovered = true paintField() end)
    field.MouseLeave:Connect(function() hovered = false paintField() end)

    -- A quick 3 px side-to-side shake when a numeric box rejects a character.
    local shakeTicket = 0
    local function shake()
        shakeTicket = shakeTicket + 1
        local ticket = shakeTicket
        local steps = { 3, -3, 2, -1, 0 }
        local function stepAt(i)
            if ticket ~= shakeTicket or Library.Unloaded then return end
            Tween(field, { Position = fieldAt(steps[i]) }, IN.IN_SHAKE)
            Tween(halo, { Position = fieldAt(steps[i], 2) }, IN.IN_SHAKE)
            if i < #steps then task.delay(0.04, function() stepAt(i + 1) end) end
        end
        stepAt(1)
    end

    -- Reset (EmptyReset or the previous value): the restored text fades in and drops 4 px into place.
    local function playReset()
        box.TextTransparency = 1
        box.Position = UDim2.fromOffset(G.FieldInset, -4)
        Tween(box, { TextTransparency = 0, Position = UDim2.fromOffset(G.FieldInset, 0) }, IN.IN_STATE)
    end

    local function clean(text)
        if input.Numeric then
            -- Keep one leading minus and one decimal point.
            local sign = string.sub(text, 1, 1) == "-" and "-" or ""
            local digits = text:gsub("[^%d%.]", "")
            local first = string.find(digits, ".", 1, true)
            if first then
                digits = string.sub(digits, 1, first) .. string.gsub(string.sub(digits, first + 1), "%.", "")
            end
            text = sign .. digits
        end
        if input.MaxLength and #text > input.MaxLength then
            -- Count characters, not bytes, so a letter like "é" or an emoji is never cut in half.
            local count, cut = 0, #text
            for index = 1, #text do
                local byte = string.byte(text, index)
                if byte < 0x80 or byte >= 0xC0 then
                    count = count + 1
                    if count > input.MaxLength then cut = index - 1 break end
                end
            end
            text = string.sub(text, 1, cut)
        end
        return text
    end

    -- The default goes through the same cleaner as typed text (Numeric, MaxLength).
    input.Value = clean(input.Value)
    box.Text = input.Value

    local function commit(text)
        text = clean(text)
        local reset = false
        if text == "" and not input.AllowEmpty then
            text = input.EmptyReset ~= nil and tostring(input.EmptyReset) or input.Value
            reset = text ~= ""
        end
        box.Text = text
        if reset then playReset() end
        if text == input.Value then return end
        input.Value = text
        Fable.Fire(input, text)
    end

    local editing = false
    box:GetPropertyChangedSignal("Text"):Connect(function()
        local cleaned = clean(box.Text)
        if cleaned ~= box.Text then
            if editing and input.Numeric then shake() end
            -- Keep the caret where it was, less the characters taken out (writing Text moves it).
            local caret, removed = box.CursorPosition, #box.Text - #cleaned
            box.Text = cleaned
            if caret and caret > 0 then box.CursorPosition = math.max(1, math.min(#cleaned + 1, caret - removed)) end
            return
        end
        if editing and not input.Finished then
            -- An emptied box resets on FocusLost, not mid-edit, so the user can retype.
            if box.Text == "" and not input.AllowEmpty then return end
            commit(box.Text)
        end
    end)
    box.Focused:Connect(function()
        if input.Disabled then box:ReleaseFocus() return end
        editing = true
        focused = true
        -- While typing the caret needs the whole line, so the "…" comes off.
        box.TextTruncate = Enum.TextTruncate.None
        paintField()
    end)
    box.FocusLost:Connect(function(enterPressed)
        editing = false
        focused = false
        box.TextTruncate = Enum.TextTruncate.AtEnd
        paintField()
        -- A Finished input commits when typing ends, by Enter or by clicking away, so text typed and
        -- then followed by a button press (e.g. naming a config, then Create) is never lost.
        commit(box.Text)
    end)
    Fable.AttachTooltip(input, field)

    function input:SetValue(value)
        value = clean(tostring(value or ""))
        box.Text = value
        if value == self.Value then return end
        self.Value = value
        Fable.Fire(self, value)
    end

    function input:SetText(value)
        self.Text = tostring(value)
        if label then label.Text = self.Text end
    end

    function input:SetPlaceholder(value)
        self.Placeholder = tostring(value)
        box.PlaceholderText = self.Placeholder
    end

    function input:SetDisabled(disabled)
        self.Disabled = disabled == true
        box.TextEditable = not self.Disabled
        Fable.BindTween(box, { TextColor3 = self.Disabled and "TextFaint" or "Text" }, IN.IN_STATE)
        if label then Fable.BindTween(label, { TextColor3 = self.Disabled and "TextFaint" or "Text" }, IN.IN_STATE) end
        paintField()
        if self.Disabled and box:IsFocused() then box:ReleaseFocus() end
    end

    if input.Disabled then input:SetDisabled(true) end
    if idx then Library.Options[idx] = input end
    input.Idx = idx
    return input
end

-- ==== 11_keypicker.lua ====
-------------------------------------------------------------------------------------------------------
-- Key picker and the keybind list
-------------------------------------------------------------------------------------------------------
local KP = {}
KP.MOUSE_KEYS = {
    MB1 = Enum.UserInputType.MouseButton1,
    MB2 = Enum.UserInputType.MouseButton2,
    MB3 = Enum.UserInputType.MouseButton3,
}

KP.SHORT_NAMES = {
    LeftShift = "LShift", RightShift = "RShift", LeftControl = "LCtrl", RightControl = "RCtrl",
    LeftAlt = "LAlt", RightAlt = "RAlt", LeftSuper = "LSuper", RightSuper = "RSuper",
    Return = "Enter", Backspace = "Back", CapsLock = "Caps", PageUp = "PgUp", PageDown = "PgDn",
    One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8",
    Nine = "9", Zero = "0", Minus = "-", Equals = "=", LeftBracket = "[", RightBracket = "]",
    Semicolon = ";", Quote = "'", Comma = ",", Period = ".", Slash = "/", BackSlash = "\\",
    Backquote = "`", Insert = "Ins", Delete = "Del",
}

function Fable.KeyName(key)
    if key == nil or key == "" then return "None" end
    if typeof(key) == "EnumItem" then
        if key.EnumType == Enum.UserInputType then
            for name, kind in pairs(KP.MOUSE_KEYS) do
                if kind == key then return name end
            end
            return "None"
        end
        return key.Name
    end
    return tostring(key)
end

function Fable.KeyDisplay(name)
    return KP.SHORT_NAMES[name] or name
end

function Fable.KeyMatches(input, name)
    if name == nil or name == "None" then return false end
    local mouse = KP.MOUSE_KEYS[name]
    if mouse then return input.UserInputType == mouse end
    return input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == name
end

function KP.keyFromInput(input)
    for name, kind in pairs(KP.MOUSE_KEYS) do
        if input.UserInputType == kind then return name end
    end
    if input.UserInputType == Enum.UserInputType.Keyboard then return input.KeyCode.Name end
    return nil
end

function KP.isHeld(name)
    local mouse = KP.MOUSE_KEYS[name]
    if mouse then return UserInputService:IsMouseButtonPressed(mouse) end
    local ok, code = pcall(function() return Enum.KeyCode[name] end)
    return ok and code ~= nil and UserInputService:IsKeyDown(code)
end

Fable.KeyPickers = {}

-------------------------------------------------------------------------------------------------------
-- Keycap drawing helpers (kept on Fable so they add no top-level locals).
-------------------------------------------------------------------------------------------------------

-- Re-binds a themed property and eases from the old colour to the new one. No-op when unchanged.
function Fable.KeyShade(instance, property, token)
    local entry = Theme.Registry[instance]
    if entry and entry[property] == token then return end
    local old = instance[property]
    Theme.Bind(instance, { [property] = token })
    if entry and old ~= nil then
        instance[property] = old
        Tween(instance, { [property] = Theme.Get(token) }, "Fast")
    end
end

-- A physical-looking keycap: a hairline-stroked base whose darker bottom lip peeks out under the face.
--   cap   (the lip colour, stroke, min size)
--   face  (the key's top surface, 2 px shorter than the cap)
--   label (key text, centred on the face; direct child of cap)
-- The cap's width comes from an invisible copy of the text plus padding, while the visible label spans
-- the whole cap, so a one-letter key is centred on a min-width cap instead of sitting 2 px left.
function Fable.KeyCap(props)
    local height = props.Height or 24
    local minWidth = props.MinWidth or 32
    local radius = props.Radius or 8
    local lip = props.Lip or 2
    local cap = Create("Frame", {
        Name = props.Name or "KeyCap",
        Size = UDim2.fromOffset(minWidth, height),
        AutomaticSize = Enum.AutomaticSize.X,
        BorderSizePixel = 0,
        LayoutOrder = props.LayoutOrder or 1,
        Visible = props.Visible ~= false,
        Parent = props.Parent,
    })
    Theme.Bind(cap, { BackgroundColor3 = "Background" })
    Corner(cap, radius)
    local stroke = Stroke(cap, "Border")
    Create("UISizeConstraint", { MinSize = Vector2.new(minWidth, height), Parent = cap })
    local face = Create("Frame", {
        Name = "Face",
        Size = UDim2.new(1, 0, 1, -lip),
        BorderSizePixel = 0,
        ZIndex = 1,
        Parent = cap,
    })
    Theme.Bind(face, { BackgroundColor3 = "Elevated" })
    Corner(face, radius)
    local label = Text({
        Name = "Key",
        Size = UDim2.new(1, 0, 1, -lip),
        Text = props.Text or "",
        TextSize = props.TextSize or 12,
        Weight = "SemiBold",
        Color = "TextMuted",
        TextXAlignment = Enum.TextXAlignment.Center,
        RichText = false,
        ZIndex = 2,
        Parent = cap,
    })
    local pad = props.PadX or 10
    local sizer = Box({ Name = "Sizer", Size = UDim2.fromOffset(0, height - lip), AutomaticSize = Enum.AutomaticSize.X, Parent = cap })
    local measure = Text({
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = label.Text,
        TextSize = props.TextSize or 12,
        Weight = "SemiBold",
        RichText = false,
        TextTransparency = 1,
        Parent = sizer,
    })
    Padding(measure, 0, pad, 0, pad)
    label:GetPropertyChangedSignal("Text"):Connect(function() measure.Text = label.Text end)
    return cap, face, label, stroke
end

-------------------------------------------------------------------------------------------------------
-- Keybind list: a floating card listing every bound key; active binds are highlighted.
-------------------------------------------------------------------------------------------------------
do
    local SPREAD = 22
    -- The shadow is a sibling under the card (not a child), so it never paints over the card itself.
    local shadow = U.Shadow(Fable.OverlayLayer, SPREAD, 39)
    shadow.Name = "KeybindsShadow"
    shadow.AnchorPoint = Vector2.new(0, 0)
    shadow.Visible = false

    local frame = Create("Frame", {
        Name = "Keybinds",
        Position = UDim2.fromOffset(18, 260),
        Size = UDim2.fromOffset(232, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 40,
        Parent = Fable.OverlayLayer,
    })
    Theme.Bind(frame, { BackgroundColor3 = "Surface" })
    Corner(frame, 10)
    Stroke(frame, "Border")
    List(frame, 0)

    local head = Box({ Name = "Header", Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 1, Parent = frame })
    Padding(head, 0, 12, 0, 14)
    Text({
        Size = UDim2.new(1, -40, 1, 0),
        Text = "Keybinds",
        TextSize = 12,
        Weight = "SemiBold",
        Color = "Text",
        Parent = head,
    })
    local count = Text({
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, 40, 1, 0),
        Text = "",
        TextSize = 11,
        Weight = "Medium",
        Color = "TextFaint",
        TextXAlignment = Enum.TextXAlignment.Right,
        Parent = head,
    })
    local rule = Create("Frame", { Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, LayoutOrder = 2, Parent = frame })
    Theme.Bind(rule, { BackgroundColor3 = "Border" })
    -- The body grows with its rows up to eight of them (6 + 8 x 30 - 2 + 6 = 250 px), then scrolls, so a
    -- script with many binds never pushes the card off the screen.
    local body = Create("ScrollingFrame", {
        Name = "Body",
        Size = UDim2.new(1, 0, 0, 40),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        LayoutOrder = 3,
        Parent = frame,
    })
    Theme.Bind(body, { ScrollBarImageColor3 = "BorderStrong" })
    Padding(body, 6, 6, 6, 6)
    local bodyLayout = List(body, 2)
    local function fitBody()
        local content = math.floor(bodyLayout.AbsoluteContentSize.Y / (Library.DPIScale or 1) + 0.5)
        body.Size = UDim2.new(1, 0, 0, math.min(math.max(content, 28) + 12, 250))
    end
    bodyLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitBody)
    fitBody()
    local none = Text({
        Size = UDim2.new(1, 0, 0, 28),
        Text = "No keybinds",
        TextSize = 12,
        Color = "TextFaint",
        LayoutOrder = 100000,
        Parent = body,
    })
    Padding(none, 0, 8, 0, 8)
    U.Draggable(frame, Hitbox(head, 2))

    local function syncShadow()
        shadow.Visible = frame.Visible and frame.Parent ~= nil
        if not shadow.Visible then return end
        local scale = Library.DPIScale or 1
        local pos = Fable.ToOverlay(frame.AbsolutePosition)
        local size = frame.AbsoluteSize / scale
        shadow.Position = UDim2.fromOffset(math.floor(pos.X - SPREAD + 0.5), math.floor(pos.Y - SPREAD + 4 + 0.5))
        shadow.Size = UDim2.fromOffset(math.floor(size.X + SPREAD * 2 + 0.5), math.floor(size.Y + SPREAD * 2 + 0.5))
    end
    frame:GetPropertyChangedSignal("Visible"):Connect(syncShadow)
    frame:GetPropertyChangedSignal("AbsolutePosition"):Connect(syncShadow)
    frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncShadow)

    Library.KeybindFrame = frame
    Library.KeybindContainer = body
    Fable.KeybindNone = none
    Fable.KeybindCount = count
    Fable.KeybindShadowSync = syncShadow
end

Fable.KeyEase = {
    Press = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    State = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    Fade = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

-- Keybind list rows grow in (height 0 -> 28, contents fade and slide 6 px from the left) when a bind
-- appears, and collapse out when it goes; the card's automatic height follows, so it resizes smoothly.
-- While the card is hidden, rows change instantly.
function Fable.KeyRowShow(picker, show)
    local row = picker._listRow
    if picker._listShown == show then return end
    picker._listShown = show
    picker._listTicket = (picker._listTicket or 0) + 1
    local ticket = picker._listTicket
    local ease = Fable.KeyEase
    local texts = { picker._listName, picker._listMode, picker._listKey }
    local animate = Fable.Shown(Library.KeybindFrame)
    if not animate then
        row.Visible = show
        if not show then
            picker._listOn = nil
            row.BackgroundTransparency = 1
        end
        row.Size = UDim2.new(1, 0, 0, 28)
        for _, label in ipairs(texts) do label.TextTransparency = 0 end
        picker._listCap.BackgroundTransparency = 0
        picker._listFace.BackgroundTransparency = 0
        picker._listCapStroke.Transparency = 0
        picker._listName.Position = UDim2.fromOffset(8, 0)
        return
    end
    if show then
        row.Visible = true
        row.Size = UDim2.new(1, 0, 0, 0)
        for _, label in ipairs(texts) do label.TextTransparency = 1 end
        picker._listCap.BackgroundTransparency = 1
        picker._listFace.BackgroundTransparency = 1
        picker._listCapStroke.Transparency = 1
        picker._listName.Position = UDim2.fromOffset(2, 0)
        Tween(row, { Size = UDim2.new(1, 0, 0, 28) }, ease.State)
        Tween(picker._listName, { Position = UDim2.fromOffset(8, 0) }, ease.State)
        task.delay(0.04, function()
            if ticket ~= picker._listTicket or Library.Unloaded then return end
            for _, label in ipairs(texts) do Tween(label, { TextTransparency = 0 }, ease.State) end
            Tween(picker._listCap, { BackgroundTransparency = 0 }, ease.State)
            Tween(picker._listFace, { BackgroundTransparency = 0 }, ease.State)
            Tween(picker._listCapStroke, { Transparency = 0 }, ease.State)
        end)
    else
        picker._listOn = nil
        for _, label in ipairs(texts) do Tween(label, { TextTransparency = 1 }, ease.Fade) end
        Tween(picker._listCap, { BackgroundTransparency = 1 }, ease.Fade)
        Tween(picker._listFace, { BackgroundTransparency = 1 }, ease.Fade)
        Tween(picker._listCapStroke, { Transparency = 1 }, ease.Fade)
        Tween(row, { BackgroundTransparency = 1 }, ease.Fade)
        Tween(row, { Size = UDim2.new(1, 0, 0, 0) }, ease.State)
        task.delay(0.18, function()
            if ticket ~= picker._listTicket or Library.Unloaded then return end
            row.Visible = false
            row.Size = UDim2.new(1, 0, 0, 28)
        end)
    end
end

local function keyRowShown(picker)
    if not picker._listRow or picker.NoUI or picker.Value == "None" or picker.Value == nil then return false end
    if picker.Mode == "Toggle" and picker.SyncToggleState and not Library.ShowToggleFrameInKeybinds then return false end
    return true
end

-- One picker: its chip and its row in the keybind list.
function Fable.UpdateKeyRow(picker)
    if picker._paint then picker._paint() end
    local row = picker._listRow
    if not row then return end
    local show = keyRowShown(picker)
    Fable.KeyRowShow(picker, show)
    if not show then return end
    local on = picker:GetState()
    row.Name = picker.Text
    picker._listName.Text = picker.Text
    picker._listKey.Text = Fable.KeyDisplay(picker.Value)
    picker._listMode.Text = picker.Mode
    Fable.KeyShade(picker._listName, "TextColor3", on and "Text" or "TextMuted")
    Fable.KeyShade(picker._listKey, "TextColor3", on and "AccentText" or "TextMuted")
    Fable.KeyShade(picker._listFace, "BackgroundColor3", on and "AccentSoft" or "Elevated")
    Fable.KeyShade(picker._listMode, "TextColor3", on and "TextMuted" or "TextFaint")
    if not picker._listBound then
        picker._listBound = true
        Theme.Bind(row, { BackgroundColor3 = "Hover" })
    end
    -- Active rows ease their highlight in and out.
    if picker._listOn ~= on then
        picker._listOn = on
        Tween(row, { BackgroundTransparency = on and 0 or 1 }, Fable.KeyEase.State)
    end
end

-- Repaints the keybind list. With a picker, only that picker's chip and row are repainted (a key
-- press or a rebind changes nothing else); the header count and the empty note always follow.
function Library:UpdateKeybindFrame(only)
    if self._Batching then return end
    if only then
        Fable.UpdateKeyRow(only)
    else
        for _, picker in ipairs(Fable.KeyPickers) do Fable.UpdateKeyRow(picker) end
    end
    local any, active = false, 0
    for _, picker in ipairs(Fable.KeyPickers) do
        if keyRowShown(picker) then
            any = true
            if picker:GetState() then active = active + 1 end
        end
    end
    Fable.KeybindNone.Visible = not any
    Fable.KeybindCount.Text = (active > 0) and (tostring(active) .. " on") or ""
    Fable.KeybindShadowSync()
end

-------------------------------------------------------------------------------------------------------
-- KeyPicker: attached to a toggle or label row via :AddKeyPicker(idx, info)
-------------------------------------------------------------------------------------------------------
function Fable.KeyPicker(parent, strip, idx, info)
    info = info or {}
    local picker = {
        Type = "KeyPicker",
        Text = tostring(info.Text or parent.Text or idx or "Keybind"),
        Value = Fable.KeyName(info.Default),
        Mode = info.Mode or "Toggle",
        Modes = info.Modes or { "Always", "Toggle", "Hold" },
        SyncToggleState = info.SyncToggleState == true and parent.Type == "Toggle",
        NoUI = info.NoUI == true,
        Callback = info.Callback,
        ChangedCallback = info.ChangedCallback,
        Clicked = info.Clicked,
        Toggled = false,
        Parent = parent,
        Idx = idx,
    }
    if picker.SyncToggleState then picker.Toggled = parent.Value == true end
    if parent.Addons then table.insert(parent.Addons, picker) end

    -- Keycap chip -------------------------------------------------------------------------------
    local chip, chipFace, chipLabel, chipStroke = Fable.KeyCap({
        Name = "KeyPicker",
        Height = Fable.Metrics.Accessory,
        MinWidth = 32,
        Radius = Fable.Metrics.AccessoryRadius,
        TextSize = 12,
        PadX = 10,
        Visible = not picker.NoUI,
        Parent = strip,
    })
    local chipHit = Hitbox(chip, 3)
    picker._ChipHit = chipHit
    local hovered, pressed = false, false

    -- Mode menu (right click) -------------------------------------------------------------------
    local ROW_H, CAPTION_H = 28, 22
    local menu = Fable.Panel({ Name = "KeyModes", Size = UDim2.fromOffset(136, 8 + CAPTION_H + #picker.Modes * ROW_H) })
    Padding(menu, 4, 4, 4, 4)
    List(menu, 0)
    local caption = Text({
        Name = "Caption",
        Size = UDim2.new(1, 0, 0, CAPTION_H),
        Text = "Activation",
        TextSize = 11,
        Weight = "Medium",
        Color = "TextFaint",
        LayoutOrder = 0,
        ZIndex = 101,
        Parent = menu,
    })
    Padding(caption, 0, 8, 0, 8)
    local modeRows = {}
    for index, mode in ipairs(picker.Modes) do
        local option = Create("Frame", {
            Name = mode,
            Size = UDim2.new(1, 0, 0, ROW_H),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            LayoutOrder = index,
            ZIndex = 101,
            Parent = menu,
        })
        Theme.Bind(option, { BackgroundColor3 = "Hover" })
        Corner(option, 6)
        local optionLabel = Text({
            Position = UDim2.fromOffset(8, 0),
            Size = UDim2.new(1, -34, 1, 0),
            Text = mode,
            TextSize = 13,
            Weight = "Medium",
            ZIndex = 102,
            Parent = option,
        })
        local markHolder = Box({
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -8, 0.5, 0),
            Size = UDim2.fromOffset(12, 12),
            ZIndex = 102,
            Visible = false,
            Parent = option,
        })
        U.Check(markHolder, "AccentText")
        local markScale = Create("UIScale", { Parent = markHolder })
        local optionHit = Hitbox(option, 103)
        optionHit.MouseEnter:Connect(function()
            Tween(option, { BackgroundTransparency = 0 }, "Fast")
            Tween(optionLabel, { Position = UDim2.fromOffset(10, 0) }, "Fast")
        end)
        optionHit.MouseLeave:Connect(function()
            Tween(option, { BackgroundTransparency = 1 }, "Fast")
            Tween(optionLabel, { Position = UDim2.fromOffset(8, 0) }, "Fast")
        end)
        optionHit.MouseButton1Click:Connect(function()
            picker:SetValue({ picker.Value, mode })
            Fable.Popup.Close()
        end)
        modeRows[mode] = { Label = optionLabel, Mark = markHolder, Scale = markScale }
    end

    -- Keybind list row --------------------------------------------------------------------------
    if not picker.NoUI then
        local listRow = Create("Frame", {
            Name = picker.Text,
            Size = UDim2.new(1, 0, 0, 28),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Visible = false,
            ClipsDescendants = true,
            Parent = Library.KeybindContainer,
        })
        Theme.Bind(listRow, { BackgroundColor3 = "Hover" })
        Corner(listRow, 6)
        picker._listName = Text({
            Position = UDim2.fromOffset(8, 0),
            Size = UDim2.new(1, -112, 1, 0),
            Text = picker.Text,
            TextSize = 13,
            Weight = "Medium",
            Color = "TextMuted",
            TextTruncate = Enum.TextTruncate.AtEnd,
            RichText = false,
            Parent = listRow,
        })
        -- Right edge 6 px in, so with the body padding the keycaps end 12 px from the card's edge,
        -- under the header's count; the names start at 14 px, under the header's title.
        local right = Box({
            Name = "Right",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -6, 0.5, 0),
            Size = UDim2.fromOffset(0, 20),
            AutomaticSize = Enum.AutomaticSize.X,
            Parent = listRow,
        })
        local rightLayout = List(right, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
        rightLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        picker._listMode = Text({
            Size = UDim2.fromScale(0, 1),
            AutomaticSize = Enum.AutomaticSize.X,
            Text = picker.Mode,
            TextSize = 11,
            Weight = "Medium",
            Color = "TextFaint",
            LayoutOrder = 1,
            Parent = right,
        })
        local listCap, listFace, listKey, listCapStroke = Fable.KeyCap({
            Name = "Key",
            Height = 20,
            MinWidth = 26,
            Radius = 7,
            TextSize = 11,
            PadX = 7,
            LayoutOrder = 2,
            Parent = right,
        })
        -- The name takes whatever the mode and keycap leave (8 px gap), so long key names never overlap it.
        local function fitName()
            local width = right.AbsoluteSize.X / (Library.DPIScale or 1)
            if width <= 0 then width = 98 end
            picker._listName.Size = UDim2.new(1, -(8 + 8 + 6 + math.floor(width + 0.5)), 1, 0)
        end
        right:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitName)
        fitName()
        picker._listKey = listKey
        picker._listFace = listFace
        picker._listCap = listCap
        picker._listCapStroke = listCapStroke
        picker._listRow = listRow
    end

    local listening = false
    local listenStart = 0
    local listenConn, pulseConn
    local consumedAt = -1
    local boundInput = nil

    local sinkTarget = 0
    local function paint()
        local display = Fable.KeyDisplay(picker.Value)
        local active = picker.Value ~= "None" and picker.Mode ~= "Always" and picker:GetState()
        local textToken, faceToken, strokeToken, strokeAlpha
        if listening then
            chipLabel.Text = "···"
            textToken, faceToken, strokeToken, strokeAlpha = "AccentText", hovered and "Hover" or "Elevated", "Accent", 0
        elseif active then
            chipLabel.Text = display
            textToken, faceToken, strokeToken, strokeAlpha = "AccentText", "AccentSoft", "Accent", 0.45
        else
            chipLabel.Text = display
            if picker.Value == "None" then textToken = "TextFaint" elseif hovered then textToken = "Text" else textToken = "TextMuted" end
            faceToken = (pressed and "Pressed") or (hovered and "Hover") or "Elevated"
            strokeToken, strokeAlpha = hovered and "BorderStrong" or "Border", 0
        end
        Fable.KeyShade(chipLabel, "TextColor3", textToken)
        Fable.KeyShade(chipFace, "BackgroundColor3", faceToken)
        Fable.KeyShade(chipStroke, "Color", strokeToken)
        -- While listening the pulse loop owns the stroke's transparency.
        if not listening and chipStroke.Transparency ~= strokeAlpha then Tween(chipStroke, { Transparency = strokeAlpha }, "Fast") end
        -- Pressing sinks the face onto its lip (eased, 80 ms).
        local sink = (pressed and not listening) and 1 or 0
        if sinkTarget ~= sink then
            sinkTarget = sink
            Tween(chipFace, { Position = UDim2.fromOffset(0, sink) }, Fable.KeyEase.Press)
            Tween(chipLabel, { Position = UDim2.fromOffset(0, sink) }, Fable.KeyEase.Press)
        end
        for mode, rowParts in pairs(modeRows) do
            local selected = mode == picker.Mode
            Fable.KeyShade(rowParts.Label, "TextColor3", selected and "AccentText" or "Text")
            if rowParts.Mark.Visible ~= selected then
                rowParts.Mark.Visible = selected
                if selected then
                    rowParts.Scale.Scale = 0.5
                    Tween(rowParts.Scale, { Scale = 1 }, Fable.KeyEase.State)
                end
            end
        end
    end
    picker._paint = paint

    local function stopListening()
        listening = false
        U.Drop(listenConn) listenConn = nil
        U.Drop(pulseConn) pulseConn = nil
        chipLabel.TextTransparency = 0
        paint()
    end

    function picker:GetState()
        -- Nothing runs while the join popup pauses the script.
        if Library.Paused then return false end
        if self.Mode == "Always" then return true end
        if self.Mode == "Hold" then
            if self.Value == "None" then return false end
            return KP.isHeld(self.Value)
        end
        return self.Toggled
    end

    function picker:SetValue(data)
        local key, mode = data, nil
        if typeof(data) == "table" then key, mode = data[1], data[2] end
        local name = Fable.KeyName(key)
        local changed = name ~= self.Value
        self.Value = name
        if mode and U.Find(self.Modes, mode) and mode ~= self.Mode then
            self.Mode = mode
            -- A new mode starts from a clean state (a synced toggle keeps following its toggle).
            if self.SyncToggleState then self.Toggled = parent.Value == true else self.Toggled = false end
        end
        Library:UpdateKeybindFrame(self)
        if changed then
            Library:SafeCallback(self.ChangedCallback, name)
            Library:SafeCallback(self.Changed, name)
        end
    end

    function picker:OnClick(fn) self.Clicked = fn end
    function picker:OnChanged(fn) self.Changed = fn end
    function picker:SetText(value)
        self.Text = tostring(value)
        Library:UpdateKeybindFrame(self)
    end

    local function startListening()
        if listening or Library.Unloaded then return end
        listening = true
        listenStart = tick()
        paint()
        -- Gentle breathing on the "···" and the accent ring while waiting for a key (sine-eased, 1.2 s
        -- cycle). Skipped while the chip is off screen; Unload disconnects it.
        local t0 = tick()
        pulseConn = RunService.RenderStepped:Connect(function()
            if Library.Unloaded or not Fable.Shown(chip) then return end
            local wave = 0.5 - 0.5 * math.cos((tick() - t0) * math.pi * 2 / 1.2)
            chipLabel.TextTransparency = wave * 0.6
            chipStroke.Transparency = wave * 0.55
        end)
        table.insert(Library.Signals, pulseConn)
        -- Defer so the click that started listening is not taken as the new key.
        task.defer(function()
            if not listening then return end
            listenConn = UserInputService.InputBegan:Connect(function(input)
                if not listening then return end
                if input.UserInputType == Enum.UserInputType.Touch then
                    stopListening()
                    return
                end
                local name = KP.keyFromInput(input)
                if not name then return end
                if name == "MB1" then
                    -- A left click elsewhere cancels; on the chip itself it binds MB1 once the
                    -- first click has clearly finished (guards against a fast double click).
                    if not U.Inside(chip, U.MouseLocation()) then
                        stopListening()
                        return
                    end
                    if tick() - listenStart < 0.25 then return end
                end
                if name == "MB1" or name == "MB2" then consumedAt = tick() end
                if input.KeyCode == Enum.KeyCode.Escape then
                    stopListening()
                    return
                end
                if input.KeyCode == Enum.KeyCode.Backspace then name = "None" end
                boundInput = input
                task.defer(function() boundInput = nil end)
                stopListening()
                picker:SetValue({ name, picker.Mode })
            end)
            table.insert(Library.Signals, listenConn)
        end)
    end

    -- The press that finished a rebind must not start a new one (or open the menu) on release.
    local function swallowed()
        if tick() - consumedAt < 0.6 then
            consumedAt = -1
            return true
        end
        return false
    end

    chipHit.MouseEnter:Connect(function() hovered = true paint() end)
    chipHit.MouseLeave:Connect(function() hovered = false pressed = false paint() end)
    chipHit.MouseButton1Down:Connect(function() if not listening then pressed = true paint() end end)
    chipHit.MouseButton1Up:Connect(function() pressed = false paint() end)
    local longPressed = false
    chipHit.MouseButton1Click:Connect(function()
        pressed = false
        -- The release that ends a long press (which opened the mode menu) is not a click.
        if longPressed then longPressed = false paint() return end
        if swallowed() then paint() return end
        startListening()
    end)
    local function toggleMenu()
        if swallowed() or listening then return end
        if Fable.Popup.IsOpen(menu) then Fable.Popup.Close() return end
        Fable.Popup.Place(menu, chip, 136)
        Fable.Popup.Open(menu, chip)
        paint()
    end
    chipHit.MouseButton2Click:Connect(toggleMenu)
    -- Touch has no right click: a long press opens the mode menu.
    chipHit.TouchLongPress:Connect(function(_, state)
        if state ~= nil and state ~= Enum.UserInputState.Begin then return end
        longPressed = true
        pressed = false
        toggleMenu()
    end)
    Tooltip.Attach(chipHit, function() return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
        and "Tap to rebind  ·  hold for mode" or "Click to rebind  ·  right-click for mode" end)
    Fable.FollowAnchor(menu, chip, function() Fable.Popup.Place(menu, chip, 136) end)

    -- Global input: run the bound behaviour.
    U.Connect(UserInputService.InputBegan, function(input, processed)
        if Library.Unloaded or listening or input == boundInput then return end
        -- The join popup pauses the script: key binds wait until it closes.
        if Library.Paused then return end
        if not Fable.KeyMatches(input, picker.Value) then return end
        if processed and UserInputService:GetFocusedTextBox() then return end
        if picker.Mode == "Toggle" then
            if picker.SyncToggleState then
                -- A disabled toggle stays put, whether it is clicked or its key is pressed.
                if parent.Disabled then return end
                parent:SetValue(not parent.Value)
                picker.Toggled = parent.Value
            else
                picker.Toggled = not picker.Toggled
            end
            Library:SafeCallback(picker.Callback, picker.Toggled)
            Library:SafeCallback(picker.Clicked, picker.Toggled)
        elseif picker.Mode == "Hold" then
            Library:SafeCallback(picker.Callback, true)
            Library:SafeCallback(picker.Clicked, true)
        else
            Library:SafeCallback(picker.Clicked, picker.Toggled)
        end
        Library:UpdateKeybindFrame(picker)
    end)
    U.Connect(UserInputService.InputEnded, function(input)
        if Library.Unloaded or Library.Paused or picker.Mode ~= "Hold" or input == boundInput then return end
        if Fable.KeyMatches(input, picker.Value) then
            Library:SafeCallback(picker.Callback, false)
            Library:SafeCallback(picker.Clicked, false)
            Library:UpdateKeybindFrame(picker)
        end
    end)

    table.insert(Fable.KeyPickers, picker)
    Library:UpdateKeybindFrame(picker)
    if idx then Library.Options[idx] = picker end
    return picker
end

-- ==== 12_colorpicker.lua ====
-------------------------------------------------------------------------------------------------------
-- Colour picker: a swatch on the row, a popover with saturation/value field, hue and alpha bars, hex
-------------------------------------------------------------------------------------------------------
-- Popover layout (whole pixels, 12 px padding): an 18 px title, 8 px gap, the 150 px field, 12 px gap,
-- 12 px hue bar (and an alpha bar 8 px under it), 12 px gap, then a 28 px footer (preview + hex field).
local CP = { PICKER_W = 236, FIELD_H = 150, BAR_H = 12, KNOB = 16, FOOT_H = 28, PAD = 12 }

-- Transparency and HSV channels arrive from scripts and hand-edited configs: keep them in 0..1.
function CP.unit(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return U.Clamp(value, 0, 1)
end
CP.CP_EASE = {
    Move = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    Fade = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    Press = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

function CP.hueSequence()
    local points = {}
    for index = 0, 6 do
        local alpha = index / 6
        table.insert(points, ColorSequenceKeypoint.new(alpha, Color3.fromHSV(alpha == 1 and 0.999 or alpha, 1, 1)))
    end
    return ColorSequence.new(points)
end

function CP.toHex(color)
    return string.format("#%02X%02X%02X",
        math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5))
end

function Fable.ColorPicker(parent, strip, idx, info)
    info = info or {}
    local default = typeof(info.Default) == "Color3" and info.Default or Color3.new(1, 1, 1)
    local picker = {
        Type = "ColorPicker",
        Title = tostring(info.Title or info.Text or parent.Text or "Colour"),
        Value = default,
        Transparency = CP.unit(info.Transparency, 0),
        HasAlpha = info.Transparency ~= nil,
        Callback = info.Callback,
        Parent = parent,
        Idx = idx,
    }
    picker.Hue, picker.Sat, picker.Vib = default:ToHSV()
    if parent.Addons then table.insert(parent.Addons, picker) end

    -- Swatch -------------------------------------------------------------------------------------
    -- Same 24 px height and radius 8 as the keycaps and the switch beside it.
    local swatch = Create("Frame", {
        Name = "ColorPicker",
        Size = UDim2.fromOffset(Fable.Metrics.Accessory, Fable.Metrics.Accessory),
        BorderSizePixel = 0,
        LayoutOrder = 2,
        BackgroundColor3 = default,
        Parent = strip,
    })
    Corner(swatch, Fable.Metrics.AccessoryRadius)
    -- Hover lifts the swatch a touch (scale 1.06), pressing dips it; the hairline eases to the accent.
    local swatchScale = Create("UIScale", { Parent = swatch })
    local swatchStroke = Stroke(swatch, "BorderStrong")
    local swatchHit = Hitbox(swatch, 3)
    local swatchHot, swatchDown = false, false
    local panel
    local function paintSwatch()
        local scale = swatchDown and 0.94 or (swatchHot and 1.06 or 1)
        Tween(swatchScale, { Scale = scale }, swatchDown and CP.CP_EASE.Press or CP.CP_EASE.Fade)
        local openNow = Fable.Popup.IsOpen(panel)
        Fable.BindTween(swatchStroke, { Color = (openNow or swatchHot) and "Accent" or "BorderStrong" }, CP.CP_EASE.Fade)
    end
    swatchHit.MouseEnter:Connect(function() swatchHot = true paintSwatch() end)
    swatchHit.MouseLeave:Connect(function() swatchHot = false swatchDown = false paintSwatch() end)
    swatchHit.MouseButton1Down:Connect(function() swatchDown = true paintSwatch() end)
    swatchHit.MouseButton1Up:Connect(function() swatchDown = false paintSwatch() end)

    -- Popover ------------------------------------------------------------------------------------
    local hueY = 18 + 8 + CP.FIELD_H + 12
    local footerY = hueY + CP.BAR_H + (picker.HasAlpha and (8 + CP.BAR_H) or 0) + 12
    local height = CP.PAD + footerY + CP.FOOT_H + CP.PAD
    panel = Fable.Panel({ Name = "ColorPicker", Size = UDim2.fromOffset(CP.PICKER_W, height) })
    Theme.Bind(panel, { BackgroundColor3 = "Elevated" })
    Fable.TrackShadow(panel, Fable.OverlayLayer, 18, 99)
    Padding(panel, CP.PAD, CP.PAD, CP.PAD, CP.PAD)

    Text({
        Size = UDim2.new(1, 0, 0, 18),
        Text = picker.Title,
        TextSize = 13,
        Weight = "SemiBold",
        TextTruncate = Enum.TextTruncate.AtEnd,
        RichText = false,
        ZIndex = 101,
        Parent = panel,
    })

    local field = Create("Frame", {
        Position = UDim2.fromOffset(0, 26),
        Size = UDim2.new(1, 0, 0, CP.FIELD_H),
        BorderSizePixel = 0,
        ZIndex = 101,
        Parent = panel,
    })
    Corner(field, 6)
    local whiteLayer = Create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        ZIndex = 102,
        Parent = field,
    })
    Corner(whiteLayer, 6)
    Create("UIGradient", {
        Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
        Parent = whiteLayer,
    })
    local blackLayer = Create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BorderSizePixel = 0,
        ZIndex = 103,
        Parent = field,
    })
    Corner(blackLayer, 6)
    Create("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) }),
        Parent = blackLayer,
    })
    -- A white ring with a faint dark outline, so it reads on white and on black alike.
    local fieldCursor = Create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(14, 14),
        BackgroundTransparency = 1,
        ZIndex = 105,
        Parent = field,
    })
    Corner(fieldCursor, 7)
    Create("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Parent = fieldCursor })
    local cursorRim = Create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(18, 18),
        BackgroundTransparency = 1,
        ZIndex = 104,
        Parent = fieldCursor,
    })
    Corner(cursorRim, 9)
    Create("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.7, Parent = cursorRim })
    local fieldHit = Hitbox(field, 106)

    -- A bar is a full pill (radius = half its height); its knob is a white disc 2 px taller each side,
    -- filled with the colour under it and ringed in white.
    local function bar(y, name)
        local frame = Create("Frame", {
            Name = name,
            Position = UDim2.fromOffset(0, y),
            Size = UDim2.new(1, 0, 0, CP.BAR_H),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 101,
            Parent = panel,
        })
        Corner(frame, CP.BAR_H / 2)
        local cursor = Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0, 0.5),
            Size = UDim2.fromOffset(CP.KNOB, CP.KNOB),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 103,
            Parent = frame,
        })
        Corner(cursor, CP.KNOB / 2)
        Create("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Parent = cursor })
        local rim = Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(CP.KNOB + 4, CP.KNOB + 4),
            BackgroundTransparency = 1,
            ZIndex = 102,
            Parent = cursor,
        })
        Corner(rim, CP.KNOB / 2 + 2)
        Create("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.7, Parent = rim })
        return frame, cursor, Hitbox(frame, 104)
    end

    local hueBar, hueCursor, hueHit = bar(hueY, "Hue")
    Create("UIGradient", { Color = CP.hueSequence(), Parent = hueBar })

    local alphaBar, alphaCursor, alphaHit
    if picker.HasAlpha then
        alphaBar, alphaCursor, alphaHit = bar(hueY + CP.BAR_H + 8, "Alpha")
        Create("UIGradient", {
            Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
            Parent = alphaBar,
        })
    end

    local preview = Create("Frame", {
        Position = UDim2.fromOffset(0, footerY),
        Size = UDim2.fromOffset(CP.FOOT_H, CP.FOOT_H),
        BorderSizePixel = 0,
        ZIndex = 101,
        Parent = panel,
    })
    Corner(preview, 6)
    Stroke(preview, "BorderStrong")
    local hexFrame = Create("Frame", {
        Position = UDim2.fromOffset(CP.FOOT_H + 8, footerY),
        Size = UDim2.new(1, -(CP.FOOT_H + 8), 0, CP.FOOT_H),
        BorderSizePixel = 0,
        ZIndex = 101,
        Parent = panel,
    })
    Theme.Bind(hexFrame, { BackgroundColor3 = "Surface" })
    Corner(hexFrame, 6)
    local hexStroke = Stroke(hexFrame, "Border")
    local hexBox = Text({
        Class = "TextBox",
        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.new(1, -20, 1, 0),
        Text = "",
        TextSize = 13,
        Weight = "Mono",
        ClearTextOnFocus = false,
        RichText = false,
        ZIndex = 102,
        Parent = hexFrame,
    })
    hexBox.FontFace = Fable.Fonts.Mono

    -- animate: cursors glide and colours cross-fade (hex entry, SetValue). While dragging everything
    -- follows the pointer directly.
    local function paint(animate)
        local color = Color3.fromHSV(picker.Hue, picker.Sat, picker.Vib)
        local pure = Color3.fromHSV(picker.Hue, 1, 1)
        picker.Value = color
        local function set(instance, goals)
            if animate then
                Tween(instance, goals, CP.CP_EASE.Move)
            else
                for key, value in pairs(goals) do instance[key] = value end
            end
        end
        set(swatch, { BackgroundColor3 = color, BackgroundTransparency = picker.Transparency })
        set(field, { BackgroundColor3 = pure })
        set(fieldCursor, { Position = UDim2.fromScale(picker.Sat, 1 - picker.Vib) })
        set(hueCursor, { Position = UDim2.fromScale(picker.Hue, 0.5), BackgroundColor3 = pure })
        set(preview, { BackgroundColor3 = color, BackgroundTransparency = picker.Transparency })
        if alphaBar then
            set(alphaBar, { BackgroundColor3 = color })
            set(alphaCursor, { Position = UDim2.fromScale(picker.Transparency, 0.5) })
        end
        if not hexBox:IsFocused() then
            local text = CP.toHex(color)
            if picker.HasAlpha then text = text .. "  " .. math.floor((1 - picker.Transparency) * 100 + 0.5) .. "%" end
            hexBox.Text = text
        end
    end

    local dragging, dragInput = nil, nil
    local function changed()
        paint(dragging == nil)
        Fable.Fire(picker, picker.Value, picker.Transparency)
    end

    -- Dragging on the field and bars.
    local function update(point)
        if dragging == "field" then
            local pos, size = field.AbsolutePosition, field.AbsoluteSize
            picker.Sat = U.Clamp((point.X - pos.X) / size.X, 0, 1)
            picker.Vib = 1 - U.Clamp((point.Y - pos.Y) / size.Y, 0, 1)
        elseif dragging == "hue" then
            local pos, size = hueBar.AbsolutePosition, hueBar.AbsoluteSize
            picker.Hue = U.Clamp((point.X - pos.X) / size.X, 0, 0.999)
        elseif dragging == "alpha" then
            local pos, size = alphaBar.AbsolutePosition, alphaBar.AbsoluteSize
            picker.Transparency = U.Round(U.Clamp((point.X - pos.X) / size.X, 0, 1), 2)
        else
            return
        end
        changed()
    end
    local function begin(kind)
        return function(input)
            if not U.IsPointer(input) then return end
            dragging, dragInput = kind, input
            picker.Dragging = true
            -- Screen point with the top bar counted, like AbsolutePosition (the GUI ignores the inset).
            update(Fable.PointerPoint(input))
        end
    end
    fieldHit.InputBegan:Connect(begin("field"))
    hueHit.InputBegan:Connect(begin("hue"))
    if alphaHit then alphaHit.InputBegan:Connect(begin("alpha")) end
    U.Connect(UserInputService.InputChanged, function(input)
        if dragging and U.IsMove(input) and U.SameTouch(dragInput, input) then update(Fable.PointerPoint(input)) end
    end)
    U.Connect(UserInputService.InputEnded, function(input)
        if U.IsPointer(input) and U.SameTouch(dragInput, input) then
            dragging, dragInput = nil, nil
            picker.Dragging = false
        end
    end)

    hexBox.Focused:Connect(function() Fable.BindTween(hexStroke, { Color = "Accent" }, CP.CP_EASE.Fade) end)
    hexBox.FocusLost:Connect(function()
        Fable.BindTween(hexStroke, { Color = "Border" }, CP.CP_EASE.Fade)
        local text = hexBox.Text
        -- "#RRGGBB", "RGB" shorthand, and with an alpha bar an opacity such as "#FF0000 80%".
        local code = string.match(text, "#?(%x%x%x%x%x%x)")
        if not code then
            local short = string.match(text, "^%s*#?(%x%x%x)%s*$") or string.match(text, "^%s*#?(%x%x%x)%s")
            if short then code = short:gsub("(%x)", "%1%1") end
        end
        local opacity = picker.HasAlpha and tonumber(string.match(text, "(%d+%.?%d*)%s*%%")) or nil
        local moved = false
        if code then
            local ok, color = pcall(Color3.fromHex, code)
            if ok and color then
                picker.Hue, picker.Sat, picker.Vib = color:ToHSV()
                moved = true
            end
        end
        if opacity then
            picker.Transparency = U.Round(1 - U.Clamp(opacity, 0, 100) / 100, 2)
            moved = true
        end
        if moved then changed() return end
        paint()
    end)

    local function open()
        if Fable.Popup.IsOpen(panel) then Fable.Popup.Close() return end
        Fable.Popup.Place(panel, swatch, CP.PICKER_W)
        Fable.Popup.Open(panel, swatch, paintSwatch)
        paintSwatch()
    end
    swatchHit.MouseButton1Click:Connect(open)
    Fable.FollowAnchor(panel, swatch, function() Fable.Popup.Place(panel, swatch, CP.PICKER_W) end)
    Tooltip.Attach(swatchHit, function() return CP.toHex(picker.Value) end)

    -- API ----------------------------------------------------------------------------------------
    -- SetValue takes an HSV table { h, s, v } (Linoria/Obsidian) or a Color3, plus an optional transparency.
    function picker:SetValue(value, transparency)
        if typeof(value) == "Color3" then
            self.Hue, self.Sat, self.Vib = value:ToHSV()
        elseif typeof(value) == "table" then
            self.Hue, self.Sat, self.Vib = CP.unit(value[1], self.Hue), CP.unit(value[2], self.Sat), CP.unit(value[3], self.Vib)
        end
        self.Transparency = CP.unit(transparency, self.Transparency)
        changed()
    end

    function picker:SetValueRGB(color, transparency)
        self:SetValue(color, transparency)
    end

    -- Stores the handler; it runs on the next change (Obsidian behaviour), not straight away.
    function picker:OnChanged(fn)
        self.Changed = fn
    end

    function picker:Open()
        if not Fable.Popup.IsOpen(panel) then open() end
    end

    -- Moves the picker to a colour without firing its callbacks (used to follow the theme's accent).
    function picker:_sync(color)
        if typeof(color) ~= "Color3" then return end
        self.Hue, self.Sat, self.Vib = color:ToHSV()
        paint()
    end

    function picker:SetVisible(visible)
        self.Visible = visible ~= false
        swatch.Visible = self.Visible
    end

    paint()
    if idx then Library.Options[idx] = picker end
    return picker
end

-------------------------------------------------------------------------------------------------------
-- Palette: a labelled row whose colour picker edits the accent itself (FishyUI's AddPalette)
-------------------------------------------------------------------------------------------------------
function Container:AddPalette(idx, info)
    if typeof(idx) == "table" then idx, info = idx.Idx, idx end
    info = info or {}
    local palette = Fable.Element("Palette", {
        Text = tostring(info.Text or "Accent"),
        Tooltip = info.Tooltip,
        Callback = info.Callback,
        Value = Theme.Tokens.Accent,
        Visible = info.Visible,
        Idx = idx,
    })
    local row = Fable.NewRow(self, Fable.Metrics.Row, palette)
    local label = Text({
        Size = UDim2.new(1, -(Fable.Metrics.Accessory + 8), 1, 0),
        Text = palette.Text,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = row,
    })
    palette.TextLabel = label
    local strip = Box({
        Name = "Accessories",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.new(0, 0, 0, 22),
        AutomaticSize = Enum.AutomaticSize.X,
        Parent = row,
    })
    local layout = List(strip, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
    layout.VerticalAlignment = Enum.VerticalAlignment.Center

    local picker = Fable.ColorPicker(palette, strip, nil, {
        Title = info.Title or palette.Text,
        Default = Theme.Tokens.Accent,
        Callback = function(color)
            palette.Value = color
            Fable.QueueAccent(color)
            Library:SafeCallback(palette.Callback, color)
            Library:SafeCallback(palette.Changed, color)
        end,
    })
    palette.Picker = picker
    if info.Tooltip then Fable.AttachTooltip(palette, label) end

    -- Follows the accent when a theme or another call changes it.
    Theme.OnRefresh(function()
        -- Mid-drag the picker leads; a re-theme catching up must not pull it back.
        if picker.Dragging then return end
        local accent = Theme.Tokens.Accent
        palette.Value = accent
        local current = picker.Value
        if math.abs(current.R - accent.R) + math.abs(current.G - accent.G) + math.abs(current.B - accent.B) > 3 / 255 then
            -- _sync only repaints; it does not run the callback.
            picker:_sync(accent)
        end
    end)

    function palette:SetValue(color)
        if typeof(color) ~= "Color3" then return end
        picker:SetValue(color)
    end
    function palette:Open() picker:Open() end
    function palette:SetText(value)
        self.Text = tostring(value)
        label.Text = self.Text
    end

    if idx then Library.Options[idx] = palette end
    return palette
end

-- ==== 13_notify.lua ====
-------------------------------------------------------------------------------------------------------
-- Notifications
-- Toasts slide in from the screen edge while fading and scaling up, drain a purple gradient bar,
-- then slide back out; the toasts around them close the gap smoothly instead of jumping.
-------------------------------------------------------------------------------------------------------
local NOTIFY_W = 300
local NOTIFY_GAP = 8

local notifyStack = Box({
    Name = "Stack",
    AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, -18, 1, -18 + NOTIFY_GAP),
    Size = UDim2.fromOffset(NOTIFY_W, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    Parent = Fable.NotifyLayer,
})
-- Spacing lives inside each toast's holder (bottom padding) so a closing toast can fold its gap away.
local notifyLayout = List(notifyStack, 0)
notifyLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
Fable.NotifyStack = notifyStack

-- Progress bars of live toasts, repainted by one theme refresher.
local liveBars = setmetatable({}, { __mode = "k" })
local function paintBar(gradient)
    gradient.Color = ColorSequence.new(Theme.Get("SliderStart"), Theme.Get("SliderEnd"))
end
Theme.OnRefresh(function()
    for gradient in pairs(liveBars) do
        if gradient.Parent then paintBar(gradient) end
    end
end)

function Library:SetNotifySide(side)
    self.NotifySide = side == "Left" and "Left" or "Right"
    local left = self.NotifySide == "Left"
    notifyStack.AnchorPoint = Vector2.new(left and 0 or 1, 1)
    notifyStack.Position = left and UDim2.new(0, 18, 1, -18 + NOTIFY_GAP) or UDim2.new(1, -18, 1, -18 + NOTIFY_GAP)
    notifyLayout.HorizontalAlignment = left and Enum.HorizontalAlignment.Left or Enum.HorizontalAlignment.Right
end

local ENTER = TweenInfo.new(0.34, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local EXIT = TweenInfo.new(0.2, Enum.EasingStyle.Quart, Enum.EasingDirection.In)
local FOLD = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

-- Library:Notify("text", seconds) or Library:Notify({ Title, Description, Time, SoundId })
-- Time may also be an Instance: the toast stays until that instance is destroyed.
function Library:Notify(a, b)
    if self.Unloaded then return end
    -- CreateWindow{ NotifySide = "Left" } (or a script setting Library.NotifySide) only sets the field;
    -- line the stack up with it here so toasts never slide in from one side and stack on the other.
    if (notifyStack.AnchorPoint.X == 0) ~= (self.NotifySide == "Left") then self:SetNotifySide(self.NotifySide) end
    local info = typeof(a) == "table" and a or { Description = tostring(a), Time = b }
    local title = info.Title and tostring(info.Title) or nil
    local description = info.Description and tostring(info.Description) or (info.Text and tostring(info.Text)) or ""
    local duration = info.Time
    if duration == nil then duration = b end
    if duration == nil then duration = info.Duration or 5 end
    local logged = title or description
    if logged ~= "" then
        table.insert(self.ActivityLog, 1, { time = os.date("%H:%M:%S"), title = logged })
        while #self.ActivityLog > 20 do table.remove(self.ActivityLog) end
    end

    local holder = Box({ Size = UDim2.fromOffset(NOTIFY_W, 0), AutomaticSize = Enum.AutomaticSize.Y, ClipsDescendants = false, Parent = notifyStack })
    -- A strictly decreasing counter: newest on top, and a burst within one millisecond keeps its order.
    Fable.NotifyOrder = (Fable.NotifyOrder or 0) - 1
    holder.LayoutOrder = Fable.NotifyOrder
    Padding(holder, 0, 0, NOTIFY_GAP, 0)
    local away = self.NotifySide == "Left" and -NOTIFY_W - 30 or NOTIFY_W + 30
    -- Anchored at its top centre so the 0.96 -> 1 scale grows from the middle, not from a corner.
    local card = Fable.FadeGroup({
        AnchorPoint = Vector2.new(0.5, 0),
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Position = UDim2.new(0.5, away, 0, 0),
        BorderSizePixel = 0,
        Parent = holder,
    })
    Theme.Bind(card, { BackgroundColor3 = "Surface" })
    Corner(card, 10)
    Fable.InnerStroke(Stroke(card, "Border"))
    local popScale = Create("UIScale", { Scale = 0.96, Parent = card })
    local shadow = Fable.TrackShadow(card, Fable.NotifyLayer, 18, 0)
    local canFade = card:IsA("CanvasGroup")
    -- 14 px on every side of the text. A timed toast adds a 3 px time bar in its own band at the
    -- bottom: 10 px under the text, 11 px above the card's edge.
    local timed = typeof(duration) ~= "Instance"
    local body = Box({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
    Padding(body, 14, 14, timed and 24 or 14, 14)
    List(body, 4)

    if title then
        -- Long titles wrap instead of running off the card.
        Text({
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Text = title,
            TextSize = 14,
            TextWrapped = true,
            Weight = "SemiBold",
            LayoutOrder = 1,
            Parent = body,
        })
    end
    if description ~= "" then
        Text({
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Text = description,
            TextSize = 13,
            TextWrapped = true,
            Color = title and "TextMuted" or "Text",
            LayoutOrder = 2,
            Parent = body,
        })
    end

    -- Time bar: a faint track with the purple gradient draining across it.
    local track = Create("Frame", {
        Name = "ProgressTrack",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 14, 1, -11),
        Size = UDim2.new(1, -28, 0, 3),
        BorderSizePixel = 0,
        Parent = card,
    })
    Theme.Bind(track, { BackgroundColor3 = "SliderTrack" })
    Corner(track, 2)
    local progress = Create("Frame", {
        Name = "Progress",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = track,
    })
    Corner(progress, 2)
    local barGradient = Create("UIGradient", { Parent = progress })
    paintBar(barGradient)
    liveBars[barGradient] = true

    if info.SoundId then
        pcall(function()
            local sound = Create("Sound", { SoundId = "rbxassetid://" .. tostring(info.SoundId):gsub("%D", ""), Volume = 2, Parent = ScreenGui })
            sound:Play()
            task.delay(4, function() sound:Destroy() end)
        end)
    end

    local notification = { Holder = holder, Card = card }
    local closed = false
    local watch -- the Destroying connection of a pinning instance, cut once the toast closes
    local cardStroke = card:FindFirstChildOfClass("UIStroke")
    function notification:Destroy()
        if closed then return end
        closed = true
        U.Drop(watch) watch = nil
        if holder.Parent == nil or Library.Unloaded then
            if holder.Parent then holder:Destroy() end
            return
        end
        -- Slide out and fade, then fold the toast's height (and its gap) so the stack glides together.
        local out = Library.NotifySide == "Left" and -NOTIFY_W - 30 or NOTIFY_W + 30
        Tween(card, { Position = UDim2.new(0.5, out, 0, 0) }, EXIT)
        Tween(popScale, { Scale = 0.96 }, EXIT)
        if canFade then Tween(card, { GroupTransparency = 1 }, EXIT) end
        if shadow and shadow.Parent then
            Theme.Unbind(shadow, "ImageTransparency")
            Tween(shadow, { ImageTransparency = 1 }, EXIT)
        end
        task.delay(EXIT.Time, function()
            if holder.Parent == nil then return end
            local height = math.floor(holder.AbsoluteSize.Y / Library.DPIScale + 0.5)
            holder.AutomaticSize = Enum.AutomaticSize.None
            holder.Size = UDim2.fromOffset(NOTIFY_W, height)
            holder.ClipsDescendants = true
            Tween(holder, { Size = UDim2.fromOffset(NOTIFY_W, 0) }, FOLD)
        end)
        task.delay(EXIT.Time + FOLD.Time + 0.02, function()
            liveBars[barGradient] = nil
            if holder.Parent then holder:Destroy() end
        end)
    end
    notification.Close = notification.Destroy

    -- Enter: from off-screen at the side, fading in and scaling 0.96 -> 1.
    if canFade then card.GroupTransparency = 1 Tween(card, { GroupTransparency = 0 }, ENTER) end
    if shadow then
        Theme.Unbind(shadow, "ImageTransparency")
        shadow.ImageTransparency = 1
        Tween(shadow, { ImageTransparency = Theme.Get("ShadowTransparency") }, ENTER)
        task.delay(ENTER.Time, function()
            if not closed and shadow.Parent then Theme.Bind(shadow, { ImageTransparency = "ShadowTransparency" }) end
        end)
    end
    Tween(card, { Position = UDim2.fromScale(0.5, 0) }, ENTER)
    Tween(popScale, { Scale = 1 }, ENTER)

    -- The timer: hovering a toast holds it (the bar stops draining), leaving resumes it, and a click
    -- dismisses it early.
    local remaining, startedAt, drain, timerTicket = 0, nil, nil, 0
    local function run()
        if closed or not timed then return end
        startedAt = os.clock()
        timerTicket = timerTicket + 1
        local ticket = timerTicket
        drain = Tween(progress, { Size = UDim2.fromScale(0, 1) }, TweenInfo.new(remaining, Enum.EasingStyle.Linear))
        task.delay(remaining, function()
            if ticket == timerTicket then notification:Destroy() end
        end)
    end
    local function hold()
        if closed or not startedAt then return end
        remaining = math.max(0, remaining - (os.clock() - startedAt))
        startedAt = nil
        timerTicket = timerTicket + 1
        if drain then drain:Cancel() drain = nil end
    end
    local hit = Hitbox(card, 5)
    hit.Name = "Dismiss"
    hit.MouseEnter:Connect(function()
        hold()
        if cardStroke and not closed then Fable.TweenBind(cardStroke, { Color = "BorderStrong" }, Fable.Motion.Hover) end
    end)
    hit.MouseLeave:Connect(function()
        if closed then return end
        if cardStroke then Fable.TweenBind(cardStroke, { Color = "Border" }, Fable.Motion.Hover) end
        -- Leave a beat to read the end of it, even if the pointer sat there until the bar ran out.
        if timed and not startedAt then remaining = math.max(remaining, 1) run() end
    end)
    hit.MouseButton1Click:Connect(function() notification:Destroy() end)

    if not timed then
        track.Visible = false
        -- Tracked, so Unload cuts it even while the pinning instance lives on.
        watch = U.Connect(duration.Destroying, function() notification:Destroy() end)
    else
        remaining = math.max(0, tonumber(duration) or 5)
        run()
    end
    return notification
end

-- ==== 14_api.lua ====
-------------------------------------------------------------------------------------------------------
-- Library API
-------------------------------------------------------------------------------------------------------
Library.Themes = Theme.Presets
Library.ThemeOrder = Theme.Order
Library.Theme = Theme.Current
Library.Scheme = Theme.SchemeFromTokens()
Library.FontFamily = "BuilderSans"
Library.Registry = Theme.Registry

-- Small preferences file so the chosen theme survives a rejoin. No-ops without executor file functions.
local PREFS_FOLDER, PREFS_FILE = "FableUI", "FableUI/prefs.json"
local function hasFiles()
    return typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"
end
function Fable.LoadPrefs()
    if not hasFiles() then return {} end
    local ok, data = pcall(function()
        if not isfile(PREFS_FILE) then return {} end
        return HttpService:JSONDecode(readfile(PREFS_FILE))
    end)
    return ok and typeof(data) == "table" and data or {}
end
function Fable.SavePrefs(changes)
    if not hasFiles() then return end
    pcall(function()
        if typeof(isfolder) == "function" and typeof(makefolder) == "function" and not isfolder(PREFS_FOLDER) then
            makefolder(PREFS_FOLDER)
        end
        local prefs = Fable.LoadPrefs()
        for key, value in pairs(changes) do prefs[key] = value end
        writefile(PREFS_FILE, HttpService:JSONEncode(prefs))
    end)
end

function Library:Toggle(value)
    if self.Unloaded or not self.Window then return end
    if value == nil then value = not self.Toggled end
    self.Toggled = value == true
    self.Window:_setVisible(self.Toggled)
end

-- FishyUI theme names, mapped onto the nearest Fable preset so a FishyUI script's theme call still lands.
Fable.ThemeAliases = {
    Amethyst = "Fable", Neon = "Fable",
    Glacier = "Graphite", Smoke = "Graphite",
    Aurora = "Jade",
    Onyx = "Midnight",
    Frost = "Paper",
}

function Library:SetTheme(name, remember)
    if not Theme.Presets[name] and Fable.ThemeAliases[name] then name = Fable.ThemeAliases[name] end
    local preset = Theme.Presets[name]
    if not preset or self.Unloaded then return false end
    Theme.Current = name
    self.Theme = name
    self.AccentGradient = nil
    Theme.Apply(preset, true)
    self.Scheme = Theme.SchemeFromTokens()
    self:UpdateKeybindFrame()
    if remember ~= false then Fable.SavePrefs({ Theme = name }) end
    if self.Window and self.Window.OnThemeChanged then self:SafeCallback(self.Window.OnThemeChanged, name) end
    return true
end

-- Registers a theme of your own: seven base colours (Background, Surface, Elevated, Border, Text,
-- Accent, Danger) or an Obsidian scheme table.
function Library:AddTheme(name, colors)
    Theme.Presets[name] = Theme.BaseFromScheme(colors)
    if not U.Find(Theme.Order, name) then table.insert(Theme.Order, name) end
    return Theme.Presets[name]
end

function Library:ApplyScheme(scheme)
    if typeof(scheme) ~= "table" then return false end
    Theme.Apply(Theme.BaseFromScheme(scheme), true)
    self.Scheme = Theme.SchemeFromTokens()
    self:UpdateKeybindFrame()
    return true
end

function Library:GetScheme()
    local copy = {}
    for _, key in ipairs({ "Background", "Surface", "Elevated", "Border", "Text", "Accent", "Danger", "SliderStart", "SliderEnd" }) do
        copy[key] = Theme.Tokens[key]
    end
    for schemeKey, token in pairs(Theme.SchemeKeys) do copy[schemeKey] = Theme.Tokens[token] end
    return copy
end

-- Obsidian scripts edit Library.Scheme and then call this.
function Library:UpdateColorsUsingRegistry()
    self:ApplyScheme(self.Scheme)
end

-- Applies the current theme with a new accent and slider ends. nil ends derive from the accent.
local function applyAccent(accent, sliderStart, sliderEnd)
    local base = Theme.BaseFromScheme(Library:GetScheme())
    base.Accent = accent
    base.SliderStart, base.SliderEnd = sliderStart, sliderEnd
    Theme.Apply(base, true)
    Library.Scheme = Theme.SchemeFromTokens()
    Library:UpdateKeybindFrame()
    return true
end

-- Re-theming walks every themed instance, so a colour picker dragged across the screen applies its
-- accent at most every 0.08 s; the last colour always lands. apply(color) defaults to SetAccent.
local accentQueue = { Last = -1, Pending = nil, Scheduled = false }
function Fable.QueueAccent(color, apply)
    apply = apply or function(c) Library:SetAccent(c) end
    local now = os.clock()
    if not accentQueue.Scheduled and now - accentQueue.Last >= 0.08 then
        accentQueue.Last = now
        apply(color)
        return
    end
    accentQueue.Pending, accentQueue.Apply = color, apply
    if accentQueue.Scheduled then return end
    accentQueue.Scheduled = true
    task.delay(math.max(0.01, 0.08 - (now - accentQueue.Last)), function()
        accentQueue.Scheduled = false
        local pending, run = accentQueue.Pending, accentQueue.Apply
        accentQueue.Pending, accentQueue.Apply = nil, nil
        if pending and not Library.Unloaded then
            accentQueue.Last = os.clock()
            run(pending)
        end
    end)
end
Library._QueueAccent = function(_, color, apply) return Fable.QueueAccent(color, apply) end

-- Accent only, keeping the rest of the theme. The slider gradient follows the new accent.
function Library:SetAccent(color)
    if typeof(color) ~= "Color3" or self.Unloaded then return false end
    self.AccentGradient = nil
    return applyAccent(color, nil, nil)
end

-- FishyUI's gradient call. A ColorSequence (or two Color3s) sets the slider gradient's two ends and an
-- accent blended between them; one Color3 is the same as SetAccent; nil goes back to the theme's own.
function Library:SetAccentGradient(a, b)
    if self.Unloaded then return false end
    local first, last
    if typeof(a) == "ColorSequence" then
        local points = a.Keypoints
        first, last = points[1].Value, points[#points].Value
    elseif typeof(a) == "Color3" and typeof(b) == "Color3" then
        first, last = a, b
    elseif typeof(a) == "Color3" then
        return self:SetAccent(a)
    elseif a == nil then
        local preset = Theme.Presets[Theme.Current] or Theme.Presets.Fable
        local accent = Theme.Tokens.Accent
        self.AccentGradient = nil
        if preset.Accent == accent then
            return applyAccent(accent, preset.SliderStart, preset.SliderEnd)
        end
        return applyAccent(accent, nil, nil)
    else
        return false
    end
    applyAccent(first:Lerp(last, 0.5), first, last)
    self.AccentGradient = ColorSequence.new(first, last)
    return true
end

-- Accepts an Enum.Font, a Font, a family asset path, or a family name such as "Gotham".
function Library:SetFont(font)
    local family
    if typeof(font) == "EnumItem" then
        family = Font.fromEnum(font).Family
    elseif typeof(font) == "Font" then
        family = font.Family
    elseif typeof(font) == "string" then
        if font:find("rbxasset", 1, true) then
            family = font
        else
            local ok, enumFont = pcall(function() return Enum.Font[font] end)
            if ok and enumFont then family = Font.fromEnum(enumFont).Family end
        end
    end
    if not family then return false end
    U.SetFamily(family)
    self.FontFamily = typeof(font) == "string" and font or tostring(family)
    if family == "rbxasset://fonts/families/BuilderSans.json" then self.FontFamily = "BuilderSans" end
    self.Scheme.Font = Fable.Fonts.Regular
    for _, fn in ipairs(Fable.FontListeners) do pcall(fn) end
    return true
end

function Library:SetFontFamily(name)
    return self:SetFont(name)
end

function Library:SetDPIScale(percent)
    percent = tonumber(percent) or 100
    if percent ~= percent then percent = 100 end
    if percent > 5 then percent = percent / 100 end
    -- 30%..300%: a zero or negative scale would divide every pointer position by zero.
    percent = U.Clamp(percent, 0.3, 3)
    self.DPIScale = percent
    -- A popup or tooltip placed at the old scale would sit in the wrong spot, so close them.
    Fable.Popup.Close()
    Fable.Tooltip.Frame.Visible = false
    if self.Window then
        self.Window:_rescale()
    else
        Fable.WindowScale.Scale, Fable.OverlayScale.Scale, Fable.NotifyScale.Scale = percent, percent, percent
    end
end

-------------------------------------------------------------------------------------------------------
-- Watermark: a small chip in the top-left corner (Linoria parity)
-------------------------------------------------------------------------------------------------------
do
    -- 30 px tall, 12 px side insets, 8 px corners like the groupboxes; a 6 px accent dot leads the text.
    local chip = Create("Frame", {
        Name = "Watermark",
        Position = UDim2.fromOffset(18, 18),
        Size = UDim2.fromOffset(0, 30),
        AutomaticSize = Enum.AutomaticSize.X,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 30,
        Parent = Fable.OverlayLayer,
    })
    Theme.Bind(chip, { BackgroundColor3 = "Surface" })
    Corner(chip, 8)
    local stroke = Stroke(chip, "Border")
    Padding(chip, 0, 12, 0, 12)
    local layout = List(chip, 8, Enum.FillDirection.Horizontal)
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    local dot = Create("Frame", { Size = UDim2.fromOffset(6, 6), BorderSizePixel = 0, LayoutOrder = 1, Parent = chip })
    Theme.Bind(dot, { BackgroundColor3 = "Accent" })
    Corner(dot, 3)
    local label = Text({
        Size = UDim2.fromOffset(0, 30),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = "",
        TextSize = 13,
        Weight = "Medium",
        LayoutOrder = 2,
        Parent = chip,
    })
    local hit = Hitbox(chip, 31)
    U.Draggable(chip, hit)
    -- Hover lifts the hairline a step, like every other surface you can grab.
    hit.MouseEnter:Connect(function() Fable.TweenBind(stroke, { Color = "BorderStrong" }, Fable.Motion.Hover) end)
    hit.MouseLeave:Connect(function() Fable.TweenBind(stroke, { Color = "Border" }, Fable.Motion.Hover) end)
    Library.Watermark = chip
    Library.WatermarkText = label

    -- Showing and hiding fade the chip, its hairline, dot and text together (no CanvasGroup, so the
    -- always-on text stays as crisp as the rest of the interface).
    local parts = { { chip, "BackgroundTransparency" }, { stroke, "Transparency" }, { dot, "BackgroundTransparency" }, { label, "TextTransparency" } }
    local ticket = 0
    function Fable.FadeWatermark(visible)
        ticket = ticket + 1
        local mine = ticket
        if visible then
            if not chip.Visible then
                for _, part in ipairs(parts) do part[1][part[2]] = 1 end
                chip.Visible = true
            end
            for _, part in ipairs(parts) do Tween(part[1], { [part[2]] = 0 }, Fable.Motion.State) end
        elseif chip.Visible then
            for _, part in ipairs(parts) do Tween(part[1], { [part[2]] = 1 }, Fable.Motion.Close) end
            task.delay(Fable.Motion.Close.Time, function()
                if mine ~= ticket or chip.Parent == nil then return end
                chip.Visible = false
                for _, part in ipairs(parts) do part[1][part[2]] = 0 end
            end)
        end
    end
end

function Library:SetWatermark(text)
    self.WatermarkText.Text = tostring(text)
end

function Library:SetWatermarkVisibility(visible)
    Fable.FadeWatermark(visible == true)
end

-------------------------------------------------------------------------------------------------------
-- FishyUI parity: these exist so a FishyUI script runs unchanged. FableUI has no sound design,
-- custom cursors or translations, so they accept the call and do nothing visible.
-------------------------------------------------------------------------------------------------------
function Library:SetLanguage(code)
    if typeof(code) == "string" then self.Language = code end
    return true
end
function Library:T(key) return key end
function Library:SetSoundEnabled(value) self.SoundEnabled = value == true return true end
function Library:SetSoundVolume(value) self.SoundVolume = tonumber(value) or 1 return true end
function Library:PlaySound() end
function Library:SetCursor(style)
    if typeof(style) == "string" then self.Cursor = style self.CursorStyle = style end
    return true
end

-- A short newest-first history (FishyUI's Activity log). Notifications feed it too.
function Library:Log(...)
    local parts = {}
    for index = 1, select("#", ...) do parts[index] = tostring((select(index, ...))) end
    local title = table.concat(parts, " ")
    table.insert(self.ActivityLog, 1, { time = os.date("%H:%M:%S"), title = title })
    while #self.ActivityLog > 20 do table.remove(self.ActivityLog) end
end

function Library:FactoryReset()
    Fable.SavePrefs({ Theme = "Fable" })
    self.Language, self.Cursor = "en", "Default"
    self:SetFont("rbxasset://fonts/families/BuilderSans.json")
    self:SetTheme("Fable")
    return true
end

-------------------------------------------------------------------------------------------------------
-- Unload
-------------------------------------------------------------------------------------------------------
function Library:Unload()
    if self.Unloaded then return end
    self.Unloaded = true
    Fable.Popup.Close()
    for _, connection in ipairs(self.Signals) do
        pcall(function() connection:Disconnect() end)
    end
    for _, callback in ipairs(self.UnloadSignals) do
        task.spawn(callback)
    end
    pcall(function() ScreenGui:Destroy() end)
    if ENV.FableLibrary == self then ENV.FableLibrary = nil end
    -- Otherwise the next load would keep handing out this dead copy through getgenv().Library.
    if ENV.Library == self then ENV.Library = nil end
end

-- Restore the remembered theme, if any.
do
    local saved = Fable.LoadPrefs().Theme
    if typeof(saved) == "string" and Theme.Presets[saved] and saved ~= Theme.Current then
        Theme.Current = saved
        Library.Theme = saved
        Theme.Apply(Theme.Presets[saved], false)
        Library.Scheme = Theme.SchemeFromTokens()
    end
end

-- True while the join popup shows (src/15_gate.lua): the script's toggles are off and key binds are
-- ignored until it closes. fn(paused) runs each time that changes, for loops a script runs itself.
Library.Paused = false
function Library:OnPauseChanged(fn)
    self._PauseListeners = self._PauseListeners or {}
    table.insert(self._PauseListeners, fn)
end

-- ==== 15_gate.lua ====
-------------------------------------------------------------------------------------------------------
-- Join gate: the "join our Discord" popup
--
-- Shown Delay seconds after the window first opens, and again every Interval seconds (2 minutes)
-- while it is locked. While it shows, the script is paused: its toggles are switched off and key
-- binds ignored, and everything that was on comes back on when it closes. It sits on the window: a dim layer that eats clicks over the whole window, and a card in
-- the pill's dark style with the Fable logo, the invite (with a Copy button) and a password box. The
-- password from the Discord's password channel unlocks it for UnlockHours; the unlock is saved to File
-- (with a signature, so editing the expiry by hand voids it) and read back on the next load, so
-- reloading or re-executing the script doesn't bring it back early.
--
-- When a reminder comes due and the window is hidden (menu key) it opens the window; when the window
-- is minimised to the pill it restores it. Closing the card (X), hiding or minimising the window while
-- it shows all count as dismissing it; the next reminder comes Interval seconds later.
--
--     Library:CreateWindow({ ..., JoinGate = { Invite = "discord.gg/you", Password = "...", Interval = 120 } })
--     Library:CreateWindow({ ..., JoinGate = false })      -- no gate
--     Library.JoinGate:Show() / :Close() / :Unlock(text) / :IsUnlocked() / :Lock() / :Destroy()
-------------------------------------------------------------------------------------------------------
local Gate = {}

Gate.Defaults = {
    Invite = "discord.gg/fablehub",
    Password = "Fable2027",
    Interval = 120,
    UnlockHours = 24,
    Delay = 0.8,
    File = "FableUI/unlock.json",
    Title = "Want more keyless scripts?",
    Text = "Join our Discord and grab the password.",
}

local GATE_W, GATE_PAD = 344, 20
local GATE_SHOW = TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local GATE_FADE = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local GATE_HIDE = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
-- The overlay's fill: nearly solid, so the window underneath is only a shadow of itself.
local GATE_DIM = 0.04

-- A small string hash (no bit library needed): signs the saved expiry so a hand edit voids it.
local function gateHash(text)
    local h = 5381
    for index = 1, #text do
        h = (h * 33 + string.byte(text, index)) % 2147483647
    end
    return string.format("%08x", h)
end

local function gateTrim(text)
    return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function gateFolderOf(path)
    return string.match(path, "^(.*)[/\\][^/\\]+$")
end

local function gateMakeFolders(path)
    if typeof(makefolder) ~= "function" then return end
    local built = ""
    for part in string.gmatch(path, "[^/\\]+") do
        built = built == "" and part or (built .. "/" .. part)
        local exists = false
        if typeof(isfolder) == "function" then
            local ok, result = pcall(isfolder, built)
            exists = ok and result == true
        end
        if not exists then pcall(makefolder, built) end
    end
end

function Fable.SetupGate(Window, info)
    if info.JoinGate == false then return nil end
    local options = typeof(info.JoinGate) == "table" and info.JoinGate or {}
    local self = { Visible = false, Unlocked = false, UnlockedUntil = nil, Destroyed = false }
    for key, value in pairs(Gate.Defaults) do
        if options[key] ~= nil then self[key] = options[key] else self[key] = value end
    end
    self.Interval = math.max(5, tonumber(self.Interval) or 120)
    -- At least a minute: a zero-length unlock would run out at once and bring the popup straight back.
    self.UnlockHours = math.max(1 / 60, tonumber(self.UnlockHours) or 24)
    self.Delay = math.max(0, tonumber(self.Delay) or 0.8)
    self._now = function() return os.time() end
    -- When the next popup is due (os.clock), nil until the window first opens.
    self.NextAt = nil

    local root = Window.Root
    -- The gate's theme refreshers, taken out again by Destroy (a new window replaces the gate).
    local refreshers = {}
    local function onRefresh(fn)
        table.insert(refreshers, fn)
        Theme.OnRefresh(fn)
    end

    -- Persistence -----------------------------------------------------------------------------------
    local function signature(expiry)
        return gateHash(tostring(expiry) .. "|" .. tostring(self.Password) .. "|" .. tostring(self.Invite) .. "|FableUI")
    end

    function self:_save()
        if typeof(writefile) ~= "function" then return false end
        local folder = gateFolderOf(self.File)
        if folder then gateMakeFolders(folder) end
        local ok = pcall(function()
            writefile(self.File, HttpService:JSONEncode({ ["until"] = self.UnlockedUntil, sig = signature(self.UnlockedUntil) }))
        end)
        return ok
    end

    function self:_load()
        if typeof(readfile) ~= "function" or typeof(isfile) ~= "function" then return false end
        local okExists, exists = pcall(isfile, self.File)
        if not okExists or not exists then return false end
        local ok, data = pcall(function() return HttpService:JSONDecode(readfile(self.File)) end)
        if not ok or typeof(data) ~= "table" then return false end
        local expiry = tonumber(data["until"])
        if not expiry or data.sig ~= signature(expiry) then return false end
        if self._now() >= expiry then return false end
        self.Unlocked, self.UnlockedUntil = true, expiry
        return true
    end

    function self:IsUnlocked()
        return self.Unlocked == true and self.UnlockedUntil ~= nil and self._now() < self.UnlockedUntil
    end

    -- The overlay: covers the whole window edge to edge (its own rounded corners), eats its clicks.
    -- A deep, nearly solid fill in the pill's dark tone, with the slider's violet as a soft glow that
    -- drifts down from the top.
    local dim = Create("TextButton", {
        Name = "JoinGateDim",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 80,
        Visible = false,
        Parent = root,
    })
    Theme.Bind(dim, { BackgroundColor3 = "PillBase" })
    local dimCorner = Corner(dim, Window._Corner and Window._Corner.CornerRadius.Offset or 14)
    self.Dim = dim
    local glow = Create("Frame", {
        Name = "Glow", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.55, BorderSizePixel = 0, ZIndex = 81, Parent = dim,
    })
    local glowCorner = Corner(glow, dimCorner.CornerRadius.Offset)
    local glowGradient = Create("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.45, 0.85), NumberSequenceKeypoint.new(1, 1),
        }),
        Parent = glow,
    })
    -- The slider's band along the overlay's top edge.
    local band = Create("Frame", {
        Name = "Band", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0),
        Size = UDim2.new(1, -48, 0, 2), BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0, ZIndex = 82, Parent = dim,
    })
    Corner(band, 1)
    local bandGradient = Create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.15), NumberSequenceKeypoint.new(0.8, 0.15), NumberSequenceKeypoint.new(1, 1),
        }),
        Parent = band,
    })
    local function paintGlow()
        local a, b = Theme.Get("SliderStart"), Theme.Get("SliderEnd")
        local seq = ColorSequence.new({
            ColorSequenceKeypoint.new(0, a), ColorSequenceKeypoint.new(0.25, b), ColorSequenceKeypoint.new(0.5, a),
            ColorSequenceKeypoint.new(0.75, b), ColorSequenceKeypoint.new(1, a),
        })
        glowGradient.Color = ColorSequence.new(a, b)
        bandGradient.Color = seq
    end
    paintGlow()
    onRefresh(paintGlow)

    -- Close: a bare X in the overlay's top-right corner.
    local close = Box({
        Name = "Close", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14),
        Size = UDim2.fromOffset(32, 32), ZIndex = 85, Parent = dim,
    })
    local closeBars = {}
    for index, rotation in ipairs({ 45, -45 }) do
        local bar = Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(14, 2),
            Rotation = rotation, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.4,
            BorderSizePixel = 0, ZIndex = 86, Parent = close,
        })
        Corner(bar, 1)
        closeBars[index] = bar
    end
    local closeHit = Hitbox(close, 87)
    closeHit.Name = "CloseHit"
    closeHit.MouseEnter:Connect(function()
        for _, bar in ipairs(closeBars) do Tween(bar, { BackgroundTransparency = 0 }, GATE_FADE) end
    end)
    closeHit.MouseLeave:Connect(function()
        for _, bar in ipairs(closeBars) do Tween(bar, { BackgroundTransparency = 0.4 }, GATE_FADE) end
    end)
    Tooltip.Attach(closeHit, function() return "Close (it comes back in " .. math.floor(self.Interval / 60 + 0.5) .. " min)" end)
    self._CloseHit = closeHit

    -- The content: one centred column (logo, headline, Discord button, password), no card behind it.
    local okGroup, card = pcall(Instance.new, "CanvasGroup")
    local isGroup = okGroup and card ~= nil
    if not isGroup then card = Instance.new("Frame") end
    card.Name = "JoinGate"
    card.AnchorPoint = Vector2.new(0.5, 0.5)
    card.Position = UDim2.fromScale(0.5, 0.5)
    card.BackgroundTransparency = 1
    card.BorderSizePixel = 0
    card.ZIndex = 83
    card.Visible = false
    card.Parent = root
    local cardScale = Create("UIScale", { Scale = 1, Parent = card })
    self.Frame = card

    local COL_W, ROW_H = 290, 42
    local pieces = {} -- { instance, resting Y } for the staggered rise on show
    local y = 0
    local function place(instance, height, gap)
        instance.Position = UDim2.new(0.5, 0, 0, y)
        instance.AnchorPoint = Vector2.new(0.5, 0)
        table.insert(pieces, { instance, y })
        y = y + height + (gap or 0)
    end

    -- The logo, big.
    local LOGO_H = 58
    local mark
    if Window.Logo then
        mark = Create("ImageLabel", {
            Name = "Logo", Size = UDim2.fromOffset(math.floor(LOGO_H * 640 / 139 + 0.5), LOGO_H),
            BackgroundTransparency = 1, Image = Window.Logo, ScaleType = Enum.ScaleType.Fit,
            ZIndex = 85, Parent = card,
        })
    else
        mark = Text({
            Name = "Logo", Size = UDim2.fromOffset(COL_W, LOGO_H), Text = Window.Title, TextSize = 34,
            Weight = "Bold", Color = "OnGradient", RichText = false,
            TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 85, Parent = card,
        })
    end
    place(mark, LOGO_H, 18)

    -- Headline: large, white lit from the top (fading to a pale violet at the bottom of the letters),
    -- over a faint shadow so it reads on any part of the glow. Then a short accent rule and one line
    -- of text in near-white, with "Discord" picked out in the accent's light end.
    local headline = Text({
        Name = "Title", Size = UDim2.fromOffset(COL_W + 120, 34), Text = tostring(self.Title), TextSize = 25,
        Weight = "Bold", Color = "OnGradient", RichText = false, TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 85, Parent = card,
    })
    local headlineShadow = Text({
        Name = "TitleShadow", Size = headline.Size, Text = headline.Text, TextSize = 25, Weight = "Bold",
        Color = "OnGradientShadow", RichText = false, TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 84, Parent = card,
    })
    headlineShadow.TextTransparency = 0.35
    local headlineTint = Create("UIGradient", { Rotation = 90, Parent = headline })
    local function paintHeadline()
        headlineTint.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(1, Theme.Get("OnGradientSoft")),
        })
    end
    paintHeadline()
    onRefresh(paintHeadline)
    place(headline, 34, 0)
    -- The shadow sits 2 px under the headline and rises with it.
    headlineShadow.AnchorPoint = Vector2.new(0.5, 0)
    headlineShadow.Position = UDim2.new(0.5, 0, 0, headline.Position.Y.Offset + 2)
    table.insert(pieces, { headlineShadow, headline.Position.Y.Offset + 2 })
    y = y + 10
    local rule = Create("Frame", {
        Name = "Rule", Size = UDim2.fromOffset(44, 3), BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0, ZIndex = 85, Parent = card,
    })
    Corner(rule, 2)
    local ruleGradient = Create("UIGradient", { Parent = rule })
    local function paintRule() ruleGradient.Color = ColorSequence.new(Theme.Get("SliderStart"), Theme.Get("SliderEnd")) end
    paintRule()
    onRefresh(paintRule)
    place(rule, 3, 12)
    local sub = Text({
        Name = "Body", Size = UDim2.fromOffset(COL_W + 120, 20), Text = "", TextSize = 14,
        Weight = "Bold", Color = "OnGradient", RichText = true, TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 85, Parent = card,
    })
    sub.TextTransparency = 0.12
    local function paintBody()
        local text = tostring(self.Text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
        local c = Theme.Get("SliderEnd"):Lerp(Color3.new(1, 1, 1), 0.35)
        local hex = string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
        sub.Text = (text:gsub("Discord", '<font color="' .. hex .. '">Discord</font>', 1))
    end
    paintBody()
    onRefresh(paintBody)
    place(sub, 20, 22)

    local function pressable(face, hit, restTransparency, hoverTransparency)
        local scale = Create("UIScale", { Scale = 1, Parent = face })
        hit.MouseEnter:Connect(function() Tween(face, { BackgroundTransparency = hoverTransparency }, GATE_FADE) end)
        hit.MouseLeave:Connect(function()
            Tween(face, { BackgroundTransparency = restTransparency }, GATE_FADE)
            Tween(scale, { Scale = 1 }, GATE_FADE)
        end)
        hit.MouseButton1Down:Connect(function() Tween(scale, { Scale = 0.97 }, GATE_FADE) end)
        hit.MouseButton1Up:Connect(function() Tween(scale, { Scale = 1 }, GATE_FADE) end)
    end
    local function accent(face)
        local gradient = Create("UIGradient", { Parent = face })
        local function paint() gradient.Color = ColorSequence.new(Theme.Get("SliderStart"), Theme.Get("SliderEnd")) end
        paint()
        onRefresh(paint)
    end

    -- The Discord button: the invite on the slider's gradient; a click copies it.
    local discord = Create("Frame", {
        Name = "Invite", Size = UDim2.fromOffset(COL_W, ROW_H), BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0, BorderSizePixel = 0, ZIndex = 85, Parent = card,
    })
    Corner(discord, ROW_H / 2)
    accent(discord)
    Text({
        Name = "InviteText", Position = UDim2.fromOffset(20, 0), Size = UDim2.new(1, -70, 1, 0),
        Text = tostring(self.Invite), TextSize = 14, Weight = "Bold", Color = "OnGradient", RichText = false,
        TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 86, Parent = discord,
    })
    -- A copy glyph: two overlapping rounded squares.
    local glyph = Box({
        Name = "CopyGlyph", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.5, 0),
        Size = UDim2.fromOffset(16, 16), ZIndex = 86, Parent = discord,
    })
    for index, offset in ipairs({ { 0, 0 }, { 5, 5 } }) do
        local square = Create("Frame", {
            Position = UDim2.fromOffset(offset[1], offset[2]), Size = UDim2.fromOffset(11, 11),
            BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = index == 1 and 1 or 0.75,
            BorderSizePixel = 0, ZIndex = 86 + index, Parent = glyph,
        })
        Corner(square, 3)
        Create("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1.5, Transparency = 0, Parent = square })
    end
    -- "Copied" takes the glyph's place for a moment after the invite goes on the clipboard.
    local copied = Text({
        Name = "Copied", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.5, 0),
        Size = UDim2.fromOffset(70, 20), Text = "Copied", TextSize = 12, Weight = "Bold", Color = "OnGradient",
        RichText = false, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 87, Parent = discord,
    })
    copied.Visible = false
    local copiedTicket = 0
    local function flashCopied()
        copiedTicket = copiedTicket + 1
        local ticket = copiedTicket
        copied.Visible, glyph.Visible = true, false
        task.delay(2.5, function()
            if ticket ~= copiedTicket or self.Destroyed then return end
            copied.Visible, glyph.Visible = false, true
        end)
    end
    local copyHit = Hitbox(discord, 88)
    copyHit.Name = "CopyHit"
    pressable(discord, copyHit, 0, 0.08)
    Tooltip.Attach(copyHit, function() return "Copy the invite" end)
    self._CopyHit = copyHit
    place(discord, ROW_H, 10)

    -- The password field, with a round go button inside its right end.
    local passRow = Create("Frame", {
        Name = "Password", Size = UDim2.fromOffset(COL_W, ROW_H), BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.93, BorderSizePixel = 0, ZIndex = 85, Parent = card,
    })
    Corner(passRow, ROW_H / 2)
    local passStroke = Create("UIStroke", {
        Color = Color3.new(1, 1, 1), Transparency = 0.86, Thickness = 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = passRow,
    })
    local box = Text({
        Class = "TextBox", Name = "PasswordBox", Position = UDim2.fromOffset(20, 0), Size = UDim2.new(1, -66, 1, 0),
        Text = "", PlaceholderText = "Enter password", ClearTextOnFocus = false,
        TextSize = 14, Weight = "Bold", Color = "OnGradient", RichText = false, ClipsDescendants = true,
        ZIndex = 86, Parent = passRow,
    })
    box.PlaceholderColor3 = Color3.fromRGB(150, 146, 170)
    self._Box = box
    local go = Create("Frame", {
        Name = "Unlock", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -5, 0.5, 0),
        Size = UDim2.fromOffset(ROW_H - 10, ROW_H - 10), BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0, BorderSizePixel = 0, ZIndex = 86, Parent = passRow,
    })
    Corner(go, (ROW_H - 10) / 2)
    accent(go)
    -- An arrow: a shaft and two short strokes for the head.
    for _, part in ipairs({
        { UDim2.new(0.5, -1, 0.5, 0), UDim2.fromOffset(11, 2), 0 },
        { UDim2.new(0.5, 2, 0.5, -2), UDim2.fromOffset(7, 2), 45 },
        { UDim2.new(0.5, 2, 0.5, 2), UDim2.fromOffset(7, 2), -45 },
    }) do
        local stroke = Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = part[1], Size = part[2], Rotation = part[3],
            BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 87, Parent = go,
        })
        Corner(stroke, 1)
    end
    local unlockHit = Hitbox(go, 88)
    unlockHit.Name = "UnlockHit"
    pressable(go, unlockHit, 0, 0.1)
    Tooltip.Attach(unlockHit, function() return "Unlock" end)
    self._UnlockHit = unlockHit
    place(passRow, ROW_H, 10)

    -- A faint note under the field: how long the unlock lasts; an error takes its place.
    local hours = self.UnlockHours
    local note = Text({
        Name = "Note", Size = UDim2.fromOffset(COL_W, 16),
        Text = "Unlocks for " .. (hours == 1 and "1 hour" or (tostring(hours) .. " hours")),
        TextSize = 11, Weight = "Medium", Color = "OnGradient", RichText = false,
        TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 85, Parent = card,
    })
    note.TextTransparency = 0.55
    local errorLabel = Text({
        Name = "Error", Size = UDim2.fromOffset(COL_W, 16), Text = "", TextSize = 11, Weight = "Bold",
        Color = "OnGradientDanger", RichText = false, TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 85, Parent = card,
    })
    errorLabel.AnchorPoint = Vector2.new(0.5, 0)
    errorLabel.Position = UDim2.new(0.5, 0, 0, y)
    self._Error = errorLabel
    place(note, 16, 0)
    card.Size = UDim2.fromOffset(COL_W + 60, y)

    -- The error state: the note turns red, the field's outline too, and the card shakes once.
    local errorText = ""
    function self:_showError(text)
        errorText = text
        errorLabel.Text = text
        note.Visible = false
        passStroke.Color = Theme.Get("OnGradientDanger")
        passStroke.Transparency = 0.3
        local steps = { 6, -6, 4, -2, 0 }
        local function stepAt(index)
            if Library.Unloaded or self.Destroyed then return end
            Tween(card, { Position = UDim2.new(0.5, steps[index], 0.5, 0) }, TweenInfo.new(0.04, Enum.EasingStyle.Sine))
            if index < #steps then task.delay(0.04, function() stepAt(index + 1) end) end
        end
        stepAt(1)
    end
    local function clearError()
        if errorText == "" then return end
        errorText = ""
        errorLabel.Text = ""
        note.Visible = true
        passStroke.Color = Color3.new(1, 1, 1)
        passStroke.Transparency = 0.88
    end
    box:GetPropertyChangedSignal("Text"):Connect(function() if errorText ~= "" then clearError() end end)

    -- Pausing the script while it shows ---------------------------------------------------------------
    -- Every toggle that is on is switched off (its callback runs, so the feature behind it stops), and
    -- so is every key picker toggled on by its own key; key binds are ignored while paused (see
    -- Library.Paused in the key picker). Closing or unlocking switches back on exactly what was on.
    -- Loops a script runs on its own can check Library.Paused or use Library:OnPauseChanged(fn).
    local held = nil
    local function exempt(toggle)
        local idx = toggle.Idx
        return type(idx) == "string" and (idx:find("^ThemeManager_") ~= nil or idx:find("^SaveManager_") ~= nil)
    end
    local function apply(toggle, value)
        Fable.PauseApplying = true
        pcall(function() toggle:SetValue(value) end)
        Fable.PauseApplying = false
    end
    local function setPaused(paused)
        if paused == (held ~= nil) then return end
        if paused then
            held = { Toggles = {}, Pickers = {} }
            Library.Paused = true
            for toggle in pairs(Fable.AllToggles or {}) do
                if not exempt(toggle) then
                    -- _HeldValue is what the toggle goes back to; changes made while paused land there.
                    toggle._HeldValue = toggle.Value == true
                    table.insert(held.Toggles, toggle)
                    if toggle.Value == true then apply(toggle, false) end
                end
            end
            for _, picker in ipairs(Fable.KeyPickers or {}) do
                if picker.Mode == "Toggle" and not picker.SyncToggleState and picker.Toggled then
                    table.insert(held.Pickers, picker)
                    picker.Toggled = false
                    Library:SafeCallback(picker.Callback, false)
                    Library:SafeCallback(picker.Clicked, false)
                elseif picker.Mode == "Hold" and picker.Value ~= "None" and KP.isHeld(picker.Value) then
                    -- A key held down when the popup shows is let go.
                    Library:SafeCallback(picker.Callback, false)
                    Library:SafeCallback(picker.Clicked, false)
                end
            end
        else
            local was = held
            held = nil
            Library.Paused = false
            for _, toggle in ipairs(was.Toggles) do
                local value = toggle._HeldValue
                toggle._HeldValue = nil
                if value == true and toggle.Value ~= true and not Library.Unloaded then apply(toggle, true) end
            end
            if not Library.Unloaded then
                for _, picker in ipairs(was.Pickers) do
                    if not picker.Toggled then
                        picker.Toggled = true
                        Library:SafeCallback(picker.Callback, true)
                        Library:SafeCallback(picker.Clicked, true)
                    end
                end
            end
        end
        pcall(function() Library:UpdateKeybindFrame() end)
        for _, fn in ipairs(Library._PauseListeners or {}) do Library:SafeCallback(fn, paused) end
    end

    -- Showing and hiding ------------------------------------------------------------------------------
    local motion = 0
    local function present()
        motion = motion + 1
        clearError()
        setPaused(true)
        -- The invite goes straight on the clipboard each time the popup shows.
        if self._copy then self:_copy() end
        local radius = Window._Corner and Window._Corner.CornerRadius or dimCorner.CornerRadius
        dimCorner.CornerRadius, glowCorner.CornerRadius = radius, radius
        dim.Visible = true
        dim.BackgroundTransparency = 1
        Tween(dim, { BackgroundTransparency = GATE_DIM }, GATE_FADE)
        card.Position = UDim2.fromScale(0.5, 0.5)
        card.Visible = true
        cardScale.Scale = 0.97
        Tween(cardScale, { Scale = 1 }, GATE_SHOW)
        if isGroup then
            card.GroupTransparency = 1
            Tween(card, { GroupTransparency = 0 }, GATE_FADE)
        end
        -- Each piece rises into place a beat after the one above it.
        for index, piece in ipairs(pieces) do
            piece[1].Position = UDim2.new(0.5, 0, 0, piece[2] + 10)
            Tween(piece[1], { Position = UDim2.new(0.5, 0, 0, piece[2]) },
                TweenInfo.new(0.34, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, 0.04 + index * 0.035))
        end
    end
    local function dismiss(instant)
        motion = motion + 1
        local ticket = motion
        pcall(function() box:ReleaseFocus() end)
        setPaused(false)
        if instant then
            dim.Visible, card.Visible = false, false
            return
        end
        Tween(dim, { BackgroundTransparency = 1 }, GATE_HIDE)
        Tween(cardScale, { Scale = 0.98 }, GATE_HIDE)
        local last = isGroup and Tween(card, { GroupTransparency = 1 }, GATE_HIDE) or Tween(dim, { BackgroundTransparency = 1 }, GATE_HIDE)
        last.Completed:Connect(function()
            if ticket ~= motion then return end
            dim.Visible, card.Visible = false, false
        end)
    end

    function self:Show()
        if self.Destroyed or Library.Unloaded or self:IsUnlocked() then return false end
        if self.Visible then return true end
        self.Visible = true
        self.NextAt = nil
        local wait = 0
        if not Library.Toggled then
            Library:Toggle(true)
            wait = 0.3
        end
        if Window.Minimized then
            Window:Restore()
            wait = 0.5
        end
        if wait > 0 then
            local ticket = motion
            task.delay(wait, function()
                if ticket ~= motion or not self.Visible or self.Destroyed or Library.Unloaded then return end
                -- Hidden or minimised again while it waited: leave it for the next reminder.
                if not Library.Toggled or Window.Minimized then self:Close(true) return end
                present()
            end)
        else
            present()
        end
        return true
    end

    function self:Close(instant)
        if not self.Visible then return end
        self.Visible = false
        self.NextAt = os.clock() + self.Interval
        dismiss(instant)
    end

    function self:Unlock(text)
        if self.Destroyed then return false end
        if gateTrim(text) ~= tostring(self.Password) then
            self:_showError("That password isn't right. Get it from the password channel.")
            return false
        end
        self.Unlocked = true
        self.UnlockedUntil = self._now() + math.floor(self.UnlockHours * 3600)
        self:_save()
        clearError()
        if self.Visible then
            self.Visible = false
            dismiss(false)
        end
        self.NextAt = nil
        Library:Notify({
            Title = "Unlocked",
            Description = "Thanks for joining. No more popups for " .. (self.UnlockHours == 1 and "1 hour" or (tostring(self.UnlockHours) .. " hours")) .. ".",
            Time = 4,
        })
        return true
    end

    function self:Lock()
        self.Unlocked = false
        self.UnlockedUntil = nil
        if typeof(delfile) == "function" then
            pcall(function()
                if typeof(isfile) ~= "function" or isfile(self.File) then delfile(self.File) end
            end)
        end
        self.NextAt = os.clock() + self.Interval
    end

    -- Takes the gate away for this run (no popup, no reminders). The saved unlock is left as it is.
    function self:Destroy()
        if self.Destroyed then return end
        if held then setPaused(false) end
        self.Destroyed = true
        self.Visible = false
        U.Drop(self._beat)
        self._beat = nil
        for _, fn in ipairs(refreshers) do Theme.OffRefresh(fn) end
        refreshers = {}
        pcall(function() dim:Destroy() end)
        pcall(function() card:Destroy() end)
        if Library.JoinGate == self then Library.JoinGate = nil end
    end

    -- Wiring ------------------------------------------------------------------------------------------
    closeHit.MouseButton1Click:Connect(function() self:Close() end)
    unlockHit.MouseButton1Click:Connect(function() self:Unlock(box.Text) end)
    box.FocusLost:Connect(function(enterPressed)
        if enterPressed and self.Visible and gateTrim(box.Text) ~= "" then self:Unlock(box.Text) end
    end)
    -- Puts the invite on the clipboard (when the executor can) and says so on the button.
    function self:_copy()
        local copy = (typeof(setclipboard) == "function" and setclipboard) or (typeof(toclipboard) == "function" and toclipboard)
        local ok = typeof(copy) == "function" and pcall(copy, tostring(self.Invite)) or false
        if ok then flashCopied() end
        return ok
    end
    copyHit.MouseButton1Click:Connect(function()
        if self:_copy() then
            Library:Notify({ Title = "Copied", Description = tostring(self.Invite) .. " is on your clipboard.", Time = 3 })
        else
            Library:Notify({ Title = "Discord", Description = "Join at " .. tostring(self.Invite), Time = 5 })
        end
    end)

    -- One loop: the flowing glow while shown, the reminder clock while locked.
    self._beat = U.Connect(RunService.Heartbeat, function()
        if self.Destroyed or Library.Unloaded then return end
        local clock = os.clock()
        if card.Visible then
            local phase = (clock % 4) / 4
            bandGradient.Offset = Vector2.new(phase * 2 - 1, 0)
        end
        local unlocked = self:IsUnlocked()
        if self.Unlocked and not unlocked then
            -- The unlock ran out while the script was running.
            self.Unlocked, self.UnlockedUntil = false, nil
            self.NextAt = clock + self.Delay
        end
        if unlocked then return end
        if self.Visible then
            -- Hiding or minimising the window while the popup shows dismisses it.
            if card.Visible and (not Library.Toggled or Window.Minimized) then self:Close(true) end
            return
        end
        if self.NextAt == nil then
            if Library.Toggled and root.Visible and not Window.Minimized then self.NextAt = clock + self.Delay end
            return
        end
        if clock >= self.NextAt then self:Show() end
    end)
    Library:OnUnload(function()
        -- Unloading while paused still tells listeners the pause is over.
        if held then setPaused(false) end
        self.Destroyed = true
    end)

    self:_load()
    return self
end

-- ==== 99_footer.lua ====
-- Published last, once every part of the library is defined.
ENV.FableLibrary = Library
ENV.Library = ENV.Library or Library
print("[FableUI] loaded v" .. Library.Version)
return Library

