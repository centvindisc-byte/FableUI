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
