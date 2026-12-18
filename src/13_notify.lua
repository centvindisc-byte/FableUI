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
    holder.LayoutOrder = -math.floor(os.clock() * 1000)
    Padding(holder, 0, 0, NOTIFY_GAP, 0)
    local away = self.NotifySide == "Left" and -NOTIFY_W - 30 or NOTIFY_W + 30
    local card = Fable.FadeGroup({
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Position = UDim2.fromOffset(away, 0),
        BorderSizePixel = 0,
        Parent = holder,
    })
    Theme.Bind(card, { BackgroundColor3 = "Surface" })
    Corner(card, 10)
    Fable.InnerStroke(Stroke(card, "Border"))
    local popScale = Create("UIScale", { Scale = 0.96, Parent = card })
    local shadow = Fable.TrackShadow(card, Fable.NotifyLayer, 18, 0)
    local canFade = card:IsA("CanvasGroup")
    local body = Box({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
    Padding(body, 12, 14, 16, 14)
    List(body, 3)

    if title then
        Text({ Size = UDim2.new(1, 0, 0, 18), Text = title, TextSize = 14, Weight = "SemiBold", LayoutOrder = 1, Parent = body })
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
        Position = UDim2.new(0, 14, 1, -7),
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
    function notification:Destroy()
        if closed then return end
        closed = true
        if holder.Parent == nil or Library.Unloaded then
            if holder.Parent then holder:Destroy() end
            return
        end
        -- Slide out and fade, then fold the toast's height (and its gap) so the stack glides together.
        local out = Library.NotifySide == "Left" and -NOTIFY_W - 30 or NOTIFY_W + 30
        Tween(card, { Position = UDim2.fromOffset(out, 0) }, EXIT)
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
    Tween(card, { Position = UDim2.new() }, ENTER)
    Tween(popScale, { Scale = 1 }, ENTER)
    if typeof(duration) == "Instance" then
        track.Visible = false
        duration.Destroying:Connect(function() notification:Destroy() end)
    else
        duration = tonumber(duration) or 5
        Tween(progress, { Size = UDim2.fromScale(0, 1) }, TweenInfo.new(duration, Enum.EasingStyle.Linear))
        task.delay(duration, function() notification:Destroy() end)
    end
    return notification
end
