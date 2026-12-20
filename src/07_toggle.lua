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

-- Theme.Bind, but the instance eases to the token's colour instead of snapping. The binding is
-- recorded first, so a later theme switch still repaints it.
function Fable.BindTween(instance, map, info)
    local entry = Theme.Registry[instance]
    if not entry then
        entry = {}
        Theme.Registry[instance] = entry
    end
    local goals = {}
    for property, token in pairs(map) do
        entry[property] = token
        goals[property] = Theme.Tokens[token]
    end
    return Tween(instance, goals, info or TG.HOVER_EASE)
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
Fable.ToggleFlow = TG.Flow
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
            if gradient.Parent == nil or item.Control.Parent == nil then
                table.remove(items, index)
            elseif item.IsOn() then
                -- Walking the ancestors every frame for every toggle adds up; check four times a second.
                if t >= (item.NextCheck or 0) then
                    item.NextCheck = t + 0.25
                    item.OnScreen = Fable.Shown(item.Control)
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
        local tw = animate and TG.TOGGLE_EASE or TweenInfo.new(0)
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
        if self.Value == value then
            paint(true)
            return
        end
        self.Value = value
        paint(true)
        -- Key pickers bound with SyncToggleState follow the toggle's state.
        for _, addon in ipairs(self.Addons) do
            if addon.Type == "KeyPicker" and addon.SyncToggleState then
                addon.Toggled = value
                Library:UpdateKeybindFrame()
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
