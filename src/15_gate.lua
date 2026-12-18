-------------------------------------------------------------------------------------------------------
-- Join gate: the "join our Discord" popup
--
-- Shown Delay seconds after the window first opens, and again every Interval seconds while it is
-- locked. It sits on the window: a dim layer that eats clicks over the whole window, and a card in
-- the pill's dark style with the Fable logo, the invite (with a Copy button) and a password box. The
-- password from the Discord's password channel unlocks it for UnlockHours; the unlock is saved to File
-- (with a signature, so editing the expiry by hand voids it) and read back on the next load, so
-- reloading or re-executing the script doesn't bring it back early.
--
-- When a reminder comes due and the window is hidden (menu key) it opens the window; when the window
-- is minimised to the pill it restores it. Closing the card (X), hiding or minimising the window while
-- it shows all count as dismissing it; the next reminder comes Interval seconds later.
--
--     Library:CreateWindow({ ..., JoinGate = { Invite = "discord.gg/you", Password = "...", Interval = 300 } })
--     Library:CreateWindow({ ..., JoinGate = false })      -- no gate
--     Library.JoinGate:Show() / :Close() / :Unlock(text) / :IsUnlocked() / :Lock() / :Destroy()
-------------------------------------------------------------------------------------------------------
local Gate = {}
Fable.Gate = Gate

Gate.Defaults = {
    Invite = "discord.gg/fablehub",
    Password = "Fable2027",
    Interval = 300,
    UnlockHours = 24,
    Delay = 0.8,
    File = "FableUI/unlock.json",
    Title = "Want more keyless scripts?",
    Text = "Use this script without this popup: join our Discord and enter the password from the password channel.",
}

local GATE_W, GATE_PAD = 344, 20
local GATE_SHOW = TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local GATE_FADE = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local GATE_HIDE = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local GATE_DIM = 0.42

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
    self.Interval = math.max(5, tonumber(self.Interval) or 300)
    self.UnlockHours = math.max(0, tonumber(self.UnlockHours) or 24)
    self.Delay = math.max(0, tonumber(self.Delay) or 0.8)
    self._now = function() return os.time() end
    -- When the next popup is due (os.clock), nil until the window first opens.
    self.NextAt = nil

    local root = Window.Root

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

    -- The dim: covers the window, eats its clicks, fades to a soft black ----------------------------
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
    local dimCorner = Corner(dim, Window._Corner and Window._Corner.CornerRadius.Offset or 14)
    self.Dim = dim

    -- The card ---------------------------------------------------------------------------------------
    local okGroup, card = pcall(Instance.new, "CanvasGroup")
    local isGroup = okGroup and card ~= nil
    if not isGroup then card = Instance.new("Frame") end
    card.Name = "JoinGate"
    card.AnchorPoint = Vector2.new(0.5, 0.5)
    card.Position = UDim2.fromScale(0.5, 0.5)
    card.BorderSizePixel = 0
    card.ZIndex = 82
    card.Visible = false
    card.Parent = root
    Theme.Bind(card, { BackgroundColor3 = "PillBase" })
    Corner(card, 16)
    local cardStroke = Create("UIStroke", {
        Color = Color3.new(1, 1, 1), Transparency = 0.86, Thickness = 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = card,
    })
    local cardScale = Create("UIScale", { Scale = 1, Parent = card })
    self.Frame = card

    -- The slider glow: the pill's flowing violet, faint over the whole card and brighter in a 2 px
    -- band along the top edge.
    local glow = Create("Frame", {
        Name = "Glow", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.8, BorderSizePixel = 0, ZIndex = 83, Parent = card,
    })
    Corner(glow, 16)
    local glowGradient = Create("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.55, 0.75), NumberSequenceKeypoint.new(1, 1),
        }),
        Parent = glow,
    })
    local band = Create("Frame", {
        Name = "Band", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0),
        Size = UDim2.new(1, -32, 0, 2), BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0, ZIndex = 84, Parent = card,
    })
    Corner(band, 1)
    local bandGradient = Create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.2), NumberSequenceKeypoint.new(0.8, 0.2), NumberSequenceKeypoint.new(1, 1),
        }),
        Parent = band,
    })
    local function paintGlow()
        local a, b = Theme.Get("SliderStart"), Theme.Get("SliderEnd")
        local seq = ColorSequence.new({
            ColorSequenceKeypoint.new(0, a), ColorSequenceKeypoint.new(0.25, b), ColorSequenceKeypoint.new(0.5, a),
            ColorSequenceKeypoint.new(0.75, b), ColorSequenceKeypoint.new(1, a),
        })
        glow.BackgroundColor3 = a
        bandGradient.Color = seq
        band.BackgroundColor3 = Color3.new(1, 1, 1)
    end
    paintGlow()
    Theme.OnRefresh(paintGlow)

    local y = GATE_PAD
    -- Logo (or the title) and the close X.
    local mark
    if Window.Logo then
        mark = Create("ImageLabel", {
            Name = "Logo", Position = UDim2.fromOffset(GATE_PAD, y), Size = UDim2.fromOffset(102, 22),
            BackgroundTransparency = 1, Image = Window.Logo, ScaleType = Enum.ScaleType.Fit,
            ImageTransparency = 0, ZIndex = 85, Parent = card,
        })
        mark.Size = UDim2.fromOffset(math.floor(22 * 640 / 139 + 0.5), 22)
    else
        mark = Text({
            Name = "Logo", Position = UDim2.fromOffset(GATE_PAD, y), Size = UDim2.fromOffset(200, 22),
            Text = Window.Title, TextSize = 15, Weight = "Bold", Color = "OnGradient", RichText = false,
            ZIndex = 85, Parent = card,
        })
    end
    local close = Box({
        Name = "Close", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -GATE_PAD + 6, 0, y - 3),
        Size = UDim2.fromOffset(28, 28), ZIndex = 85, Parent = card,
    })
    local closeBars = {}
    for index, rotation in ipairs({ 45, -45 }) do
        local bar = Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(12, 2),
            Rotation = rotation, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.35,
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
        for _, bar in ipairs(closeBars) do Tween(bar, { BackgroundTransparency = 0.35 }, GATE_FADE) end
    end)
    Tooltip.Attach(closeHit, function() return "Close (it comes back in " .. math.floor(self.Interval / 60 + 0.5) .. " min)" end)
    self._CloseHit = closeHit
    y = y + 22 + 16

    -- Title and text.
    Text({
        Name = "Title", Position = UDim2.fromOffset(GATE_PAD, y), Size = UDim2.new(1, -GATE_PAD * 2, 0, 24),
        Text = tostring(self.Title), TextSize = 17, Weight = "Bold", Color = "OnGradient", RichText = false,
        ZIndex = 85, Parent = card,
    })
    y = y + 24 + 6
    local body = Text({
        Name = "Body", Position = UDim2.fromOffset(GATE_PAD, y), Size = UDim2.new(1, -GATE_PAD * 2, 0, 40),
        Text = tostring(self.Text), TextSize = 12, Weight = "Medium", Color = "OnGradient", RichText = false,
        TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 85, Parent = card,
    })
    body.TextTransparency = 0.3
    y = y + 40 + 12

    -- A field-like row: a frosted strip with its content, and an accent button on the right.
    local ROW_H = 36
    local function row(name, rowY)
        local frame = Create("Frame", {
            Name = name, Position = UDim2.fromOffset(GATE_PAD, rowY), Size = UDim2.new(1, -GATE_PAD * 2, 0, ROW_H),
            BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.93, BorderSizePixel = 0,
            ZIndex = 85, Parent = card,
        })
        Corner(frame, 10)
        local stroke = Create("UIStroke", {
            Color = Color3.new(1, 1, 1), Transparency = 0.88, Thickness = 1,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = frame,
        })
        return frame, stroke
    end
    local function button(parent, name, label, width, accent)
        local face = Create("Frame", {
            Name = name, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0),
            Size = UDim2.fromOffset(width, ROW_H - 8), BorderSizePixel = 0, ZIndex = 86, Parent = parent,
            BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = accent and 0 or 0.88,
        })
        Corner(face, 7)
        if accent then
            local gradient = Create("UIGradient", { Parent = face })
            local function paint()
                gradient.Color = ColorSequence.new(Theme.Get("SliderStart"), Theme.Get("SliderEnd"))
            end
            paint()
            Theme.OnRefresh(paint)
        end
        Text({
            Size = UDim2.fromScale(1, 1), Text = label, TextSize = 12, Weight = "Bold", Color = "OnGradient",
            TextXAlignment = Enum.TextXAlignment.Center, RichText = false, ZIndex = 87, Parent = face,
        })
        local scale = Create("UIScale", { Scale = 1, Parent = face })
        local hit = Hitbox(face, 88)
        hit.Name = name .. "Hit"
        local rest = face.BackgroundTransparency
        hit.MouseEnter:Connect(function() Tween(face, { BackgroundTransparency = accent and 0 or 0.8 }, GATE_FADE) end)
        hit.MouseLeave:Connect(function()
            Tween(face, { BackgroundTransparency = rest }, GATE_FADE)
            Tween(scale, { Scale = 1 }, GATE_FADE)
        end)
        hit.MouseButton1Down:Connect(function() Tween(scale, { Scale = 0.95 }, GATE_FADE) end)
        hit.MouseButton1Up:Connect(function() Tween(scale, { Scale = 1 }, GATE_FADE) end)
        return hit, face
    end

    -- Invite row.
    local inviteRow = row("Invite", y)
    Text({
        Name = "InviteText", Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -90, 1, 0),
        Text = tostring(self.Invite), TextSize = 13, Weight = "Bold", Color = "OnGradient", RichText = false,
        TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 86, Parent = inviteRow,
    })
    local copyHit, copyFace = button(inviteRow, "Copy", "Copy", 64, false)
    self._CopyHit = copyHit
    y = y + ROW_H + 10

    -- Password row.
    local passRow, passStroke = row("Password", y)
    local box = Text({
        Class = "TextBox", Name = "PasswordBox", Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -100, 1, 0),
        Text = "", PlaceholderText = "Enter password", ClearTextOnFocus = false,
        TextSize = 13, Weight = "Bold", Color = "OnGradient", RichText = false, ClipsDescendants = true,
        ZIndex = 86, Parent = passRow,
    })
    box.PlaceholderColor3 = Color3.fromRGB(170, 166, 190)
    self._Box = box
    local unlockHit = button(passRow, "Unlock", "Unlock", 76, true)
    self._UnlockHit = unlockHit
    y = y + ROW_H + 8

    -- A note under the rows: how long the unlock lasts, or what went wrong.
    local note = Text({
        Name = "Note", Position = UDim2.fromOffset(GATE_PAD, y), Size = UDim2.new(1, -GATE_PAD * 2, 0, 16),
        Text = "", TextSize = 11, Weight = "Medium", Color = "OnGradient", RichText = false, ZIndex = 85, Parent = card,
    })
    local hours = self.UnlockHours
    note.Text = "Unlocks this script for " .. (hours == 1 and "1 hour" or (tostring(hours) .. " hours")) .. "."
    note.TextTransparency = 0.45
    -- What went wrong, in the note's place (empty while nothing has).
    local errorLabel = Text({
        Name = "Error", Position = note.Position, Size = note.Size, Text = "", TextSize = 11, Weight = "Bold",
        Color = "OnGradientDanger", RichText = false, ZIndex = 85, Parent = card,
    })
    self._Error = errorLabel
    y = y + 16 + GATE_PAD - 4
    card.Size = UDim2.fromOffset(GATE_W, y)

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

    -- Showing and hiding ------------------------------------------------------------------------------
    local motion = 0
    local function present()
        motion = motion + 1
        clearError()
        dim.Visible = true
        dim.BackgroundTransparency = 1
        Tween(dim, { BackgroundTransparency = GATE_DIM }, GATE_FADE)
        dimCorner.CornerRadius = Window._Corner and Window._Corner.CornerRadius or dimCorner.CornerRadius
        card.Position = UDim2.fromScale(0.5, 0.5)
        card.Visible = true
        cardScale.Scale = 0.94
        Tween(cardScale, { Scale = 1 }, GATE_SHOW)
        if isGroup then
            card.GroupTransparency = 1
            Tween(card, { GroupTransparency = 0 }, GATE_FADE)
        end
    end
    local function dismiss(instant)
        motion = motion + 1
        local ticket = motion
        pcall(function() box:ReleaseFocus() end)
        if instant then
            dim.Visible, card.Visible = false, false
            return
        end
        Tween(dim, { BackgroundTransparency = 1 }, GATE_HIDE)
        Tween(cardScale, { Scale = 0.96 }, GATE_HIDE)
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
                if ticket == motion and self.Visible and not self.Destroyed and not Library.Unloaded then present() end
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
        self.Destroyed = true
        self.Visible = false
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
    copyHit.MouseButton1Click:Connect(function()
        local copy = (typeof(setclipboard) == "function" and setclipboard) or (typeof(toclipboard) == "function" and toclipboard)
        if copy and pcall(copy, tostring(self.Invite)) then
            Library:Notify({ Title = "Copied", Description = tostring(self.Invite) .. " is on your clipboard.", Time = 3 })
        else
            Library:Notify({ Title = "Discord", Description = "Join at " .. tostring(self.Invite), Time = 5 })
        end
    end)

    -- One loop: the flowing glow while shown, the reminder clock while locked.
    U.Connect(RunService.Heartbeat, function()
        if self.Destroyed or Library.Unloaded then return end
        local clock = os.clock()
        if card.Visible then
            local phase = (clock % 4) / 4
            bandGradient.Offset = Vector2.new(phase * 2 - 1, 0)
        end
        if self.Unlocked and not self:IsUnlocked() then
            -- The unlock ran out while the script was running.
            self.Unlocked, self.UnlockedUntil = false, nil
            self.NextAt = clock + self.Delay
        end
        if self:IsUnlocked() then return end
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
    Library:OnUnload(function() self.Destroyed = true end)

    self:_load()
    return self
end
