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
