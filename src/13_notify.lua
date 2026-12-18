-------------------------------------------------------------------------------------------------------
-- Notifications
-------------------------------------------------------------------------------------------------------
local NOTIFY_W = 300

local notifyStack = Box({
    Name = "Stack",
    AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, -18, 1, -18),
    Size = UDim2.fromOffset(NOTIFY_W, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    Parent = Fable.NotifyLayer,
})
local notifyLayout = List(notifyStack, 8)
notifyLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
Fable.NotifyStack = notifyStack

function Library:SetNotifySide(side)
    self.NotifySide = side == "Left" and "Left" or "Right"
    local left = self.NotifySide == "Left"
    notifyStack.AnchorPoint = Vector2.new(left and 0 or 1, 1)
    notifyStack.Position = left and UDim2.new(0, 18, 1, -18) or UDim2.new(1, -18, 1, -18)
    notifyLayout.HorizontalAlignment = left and Enum.HorizontalAlignment.Left or Enum.HorizontalAlignment.Right
end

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
    local card = Create("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Position = UDim2.fromOffset(self.NotifySide == "Left" and -NOTIFY_W - 30 or NOTIFY_W + 30, 0),
        BorderSizePixel = 0,
        Parent = holder,
    })
    Theme.Bind(card, { BackgroundColor3 = "Surface" })
    Corner(card, 8)
    Stroke(card, "Border")
    Fable.TrackShadow(card, Fable.NotifyLayer, 18, 0)
    local body = Box({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
    Padding(body, 12, 14, 14, 14)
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

    local progress = Create("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 9, 1, 0),
        Size = UDim2.new(1, -18, 0, 2),
        BorderSizePixel = 0,
        Parent = card,
    })
    Theme.Bind(progress, { BackgroundColor3 = "Accent" })
    progress.BackgroundTransparency = 0.3
    progress.Name = "Progress"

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
        local away = Library.NotifySide == "Left" and -NOTIFY_W - 30 or NOTIFY_W + 30
        local tween = Tween(card, { Position = UDim2.fromOffset(away, 0) }, "Base")
        tween.Completed:Connect(function() holder:Destroy() end)
    end
    notification.Close = notification.Destroy

    Tween(card, { Position = UDim2.new() }, "Slow")
    if typeof(duration) == "Instance" then
        progress.Visible = false
        duration.Destroying:Connect(function() notification:Destroy() end)
    else
        duration = tonumber(duration) or 5
        Tween(progress, { Size = UDim2.new(0, 0, 0, 2) }, TweenInfo.new(duration, Enum.EasingStyle.Linear))
        task.delay(duration, function() notification:Destroy() end)
    end
    return notification
end
