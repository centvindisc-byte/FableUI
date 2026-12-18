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
        if watch then watch:Disconnect() watch = nil end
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
