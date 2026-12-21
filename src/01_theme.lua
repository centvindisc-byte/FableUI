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
