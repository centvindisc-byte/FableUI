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
