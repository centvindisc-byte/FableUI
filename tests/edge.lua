-------------------------------------------------------------------------------------------------------
-- FableUI edge-case tests (bug hunt), run by tests/run.py after the main suite, in a fresh mock.
--
-- Each test loads its own copy of the library (the previous copy is unloaded by the loader itself),
-- drives it the way real scripts do (Obsidian / FishyUI style usage) and checks the state it ends in.
-- A failure here documents a library bug: run.py reports these as warnings unless --strict-edge is
-- passed, so a known bug never blocks a push. Tests named "BUG:" failed on the code they were written
-- against; the comment above each one gives the root cause. "Regression" tests guard bugs since fixed.
-------------------------------------------------------------------------------------------------------
return function(M)

-- Closer-to-Roblox behaviour for this suite (see the flags in mock_roblox.lua).
M.virtualClock = true
M.scaleGeometry = true
M.strictFocus = true

local T = {}
local function test(name, fn) table.insert(T, { name = name, fn = fn }) end

local function check(cond, msg, ...)
    if not cond then error(string.format(msg or "check failed", ...), 2) end
    return cond
end
local function eq(actual, expected, what)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
    end
end
local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end
local function colorNear(a, b, eps)
    eps = eps or 1.5 / 255
    return near(a.R, b.R, eps) and near(a.G, b.G, eps) and near(a.B, b.B, eps)
end
local function isNaN(v) return v ~= v end
local function hitOf(frame)
    local hit = M.childOfClass(frame, "TextButton")
    check(hit, "no hitbox (TextButton) under %s", M.fullName(frame))
    return hit
end

local repo = "https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/"
local S = {}

-- A fresh library and window. The loader unloads whatever copy is still on screen.
local function fresh(info)
    local fn, err = loadstring(game:HttpGet(repo .. "Library.lua"))
    check(fn, "Library.lua failed to compile: %s", tostring(err))
    local L = fn()
    S.L, S.F = L, L.__test_Fable
    local W
    if info ~= false then
        info = info or {}
        if info.Title == nil then info.Title = "Edge" end
        -- The join popup has its own suite (tests/gate.lua); here it would sit over every window.
        if info.JoinGate == nil then info.JoinGate = false end
        if info.Center == nil then info.Center = true end
        W = L:CreateWindow(info)
        M.advance(0.6)
        M.relayout()
    end
    return L, W, S.F
end

local function addon(path)
    local fn = check(loadstring(game:HttpGet(repo .. path)), "%s failed to compile", path)
    return fn()
end

local function popupPanel()
    local current = S.F.Popup.Current
    return current and current.Panel or nil
end

local function itemHit(panel, value)
    for _, frame in ipairs(M.find(panel, function(c, cls) return cls == "Frame" and c.Name == tostring(value) end)) do
        local hit = M.childOfClass(frame, "TextButton")
        if hit then return hit end
    end
    error("no item '" .. tostring(value) .. "' in popup " .. M.fullName(panel), 2)
end

local function show(W, tab)
    W:SelectTab(tab)
    M.advance(0.4)
    M.relayout()
end

-- Every themed property must hold its token's colour.
local function registryMismatches()
    local F = S.F
    local bad = {}
    for inst, entry in pairs(F.Theme.Registry) do
        if inst.Parent ~= nil and not M.isDestroyed(inst) then
            for prop, token in pairs(entry) do
                local want = F.Theme.Tokens[token]
                local have = inst[prop]
                local ok
                if typeof(want) == "Color3" then ok = typeof(have) == "Color3" and colorNear(have, want)
                else ok = have == want end
                if not ok then table.insert(bad, M.fullName(inst) .. "." .. prop .. " (" .. tostring(token) .. ")") end
            end
        end
    end
    table.sort(bad)
    return bad
end

local function leftovers()
    local total, detail = M.serviceConnections()
    local lines = {}
    for _, entry in ipairs(detail) do
        table.insert(lines, entry.name .. " x" .. entry.count .. " from " .. table.concat(entry.sites, ", "))
    end
    return total, table.concat(lines, "; ")
end

-- Unloads and insists nothing is left listening on any service.
local function finish(L)
    L:Unload()
    M.flush()
    M.advance(0.5)
    local total, detail = leftovers()
    check(total == 0, "service connections left after Unload: %s", detail)
end

local function sliderX(slider, alpha)
    local x, y, w, h = M.absRect(slider.Track)
    return x + 7 * (h / 28) + (w - 14 * (h / 28)) * alpha, y + h / 2
end

-------------------------------------------------------------------------------------------------------
-- Creation order
-------------------------------------------------------------------------------------------------------
test("elements added after the window is shown work like the others", function()
    local L, W = fresh()
    eq(L.Toggled, true, "window shown")
    local tab = W:AddTab("Late", "clock")
    local box = tab:AddLeftGroupbox("Late box")
    local t = box:AddToggle("LateToggle", { Text = "Late toggle" })
    local s = box:AddSlider("LateSlider", { Text = "Late slider", Min = 0, Max = 10, Default = 0 })
    local d = box:AddDropdown("LateDrop", { Text = "Late drop", Values = { "a", "b" } })
    M.flush()
    show(W, tab)
    check(tab.Page.Visible, "late tab page visible")
    M.click(hitOf(t.Holder))
    eq(t.Value, true, "late toggle clicked")
    local x, y = sliderX(s, 1)
    M.press(hitOf(s.Track.Parent), 1, x + 20, y)
    M.release(hitOf(s.Track.Parent), 1, x + 20, y, false)
    eq(s.Value, 10, "late slider dragged to the end")
    M.click(hitOf(d.Field))
    local panel = check(popupPanel(), "late dropdown opens")
    M.click(itemHit(panel, "b"))
    eq(d.Value, "b", "late dropdown pick")
    finish(L)
end)

test("elements built while the window is hidden show correctly once it opens", function()
    local L, W = fresh({ AutoShow = false })
    M.advance(0.5)
    eq(L.Toggled, false, "AutoShow = false keeps the window closed")
    check(not M.isShown(W.Root), "root hidden before Toggle")
    local tab = W:AddTab("Early")
    local box = tab:AddLeftGroupbox("Early box")
    local s = box:AddSlider("EarlySlider", { Text = "Early slider", Min = 0, Max = 100, Default = 40 })
    local t = box:AddToggle("EarlyToggle", { Text = "Early toggle", Default = true })
    L:Toggle(true)
    M.advance(0.6)
    M.relayout()
    check(M.isShown(t.Holder), "toggle on screen after opening")
    check(M.isShown(s.Track), "slider on screen after opening")
    local _, _, w = M.absRect(s.Track)
    local _, _, fw = M.absRect(s.Fill)
    check(w > 0, "slider track has width")
    -- 40% of the usable width plus the 14 px minimum fill.
    check(math.abs(fw - (14 + 0.4 * (w - 14))) <= 2, "slider fill laid out after a hidden build: fill %.1f of %.1f", fw, w)
    finish(L)
end)

-------------------------------------------------------------------------------------------------------
-- SetValue with odd input
-------------------------------------------------------------------------------------------------------
test("SetValue with nil, wrong types and out-of-range values", function()
    local L, W = fresh()
    local tab = W:AddTab("Values")
    local box = tab:AddLeftGroupbox("Values")
    local t = box:AddToggle("VT", { Text = "t", Default = true })
    t:SetValue(nil)
    eq(t.Value, false, "toggle SetValue(nil) is false")
    t:SetValue("yes")
    eq(t.Value, false, "toggle SetValue('yes') is false (== true semantics)")
    t:SetValue(true)

    local s = box:AddSlider("VS", { Text = "s", Min = 0, Max = 10, Default = 5 })
    s:SetValue(nil)
    eq(s.Value, 5, "slider SetValue(nil) ignored")
    s:SetValue("abc")
    eq(s.Value, 5, "slider SetValue('abc') ignored")
    s:SetValue("7")
    eq(s.Value, 7, "slider SetValue('7') accepted")
    s:SetValue(1e9)
    eq(s.Value, 10, "slider clamps a huge value")
    s:SetValue(-math.huge)
    eq(s.Value, 0, "slider clamps -inf")
    s:SetValue({})
    eq(s.Value, 0, "slider ignores a table")

    local d = box:AddDropdown("VD", { Values = { "a", "b" }, Default = "a" })
    d:SetValue(42)
    eq(d.Value, 42, "single dropdown keeps an unknown value (FishyUI parity)")
    eq(d.Display.Text, "42", "display shows it")
    d:SetValue("a")
    local m = box:AddDropdown("VM", { Values = { "a", "b" }, Multi = true })
    m:SetValue("a")
    eq(next(m.Value), nil, "multi SetValue with a string clears (not a table)")
    m:SetValue(nil)
    eq(typeof(m.Value), "table", "multi value stays a table after nil")

    local i = box:AddInput("VI", { Text = "i", Default = "x" })
    i:SetValue(123)
    eq(i.Value, "123", "input coerces a number to text")
    i:SetValue(nil)
    check(typeof(i.Value) == "string", "input value stays a string after nil, got %s", typeof(i.Value))

    local k = box:AddLabel("Key"):AddKeyPicker("VK", { Default = "F" })
    local kp = L.Options.VK
    kp:SetValue(Enum.KeyCode.Q)
    eq(kp.Value, "Q", "key picker takes an Enum.KeyCode")
    kp:SetValue({ "E", "NotAMode" })
    eq(kp.Value, "E", "key with bad mode")
    eq(kp.Mode, "Toggle", "unknown mode ignored")
    kp:SetValue(nil)
    eq(kp.Value, "None", "nil unbinds")
    kp:SetValue(Enum.UserInputType.MouseButton2)
    eq(kp.Value, "MB2", "mouse button enum")

    local cpLabel = box:AddLabel("Colour")
    cpLabel:AddColorPicker("VC", { Default = Color3.new(1, 0, 0) })
    local cp = L.Options.VC
    cp:SetValue(nil)
    check(typeof(cp.Value) == "Color3" and colorNear(cp.Value, Color3.new(1, 0, 0)), "colour picker ignores nil")
    cp:SetValue("red")
    check(colorNear(cp.Value, Color3.new(1, 0, 0)), "colour picker ignores a string")
    cp:SetValue({ 0.5, 1, 1 })
    check(colorNear(cp.Value, Color3.fromHSV(0.5, 1, 1)), "HSV table")
    finish(L)
end)

-- BUG: slider SetValue(0/0) stores NaN. tonumber(NaN) is NaN (not nil) and U.Clamp/U.Round pass NaN
-- through (every comparison with NaN is false), so the value, fill and text all become "nan".
test("BUG: slider rejects NaN", function()
    local L, W = fresh()
    local s = W:AddTab("NaN"):AddLeftGroupbox("NaN"):AddSlider("NaNS", { Text = "s", Min = 0, Max = 10, Default = 5 })
    s:SetValue(0 / 0)
    check(not isNaN(s.Value), "slider value became NaN")
    eq(s.Value, 5, "NaN ignored")
    finish(L)
end)

-- Regression (was a bug, now fixed): Transparency is stored unclamped, so SetValue(c, 5) or a hand-edited config puts the swatch,
-- preview and alpha cursor (UDim2.fromScale(5, 0.5)) far outside their bars.
test("colour picker clamps transparency to 0..1", function()
    local L, W = fresh()
    local label = W:AddTab("Alpha"):AddLeftGroupbox("Alpha"):AddLabel("c")
    label:AddColorPicker("AC", { Default = Color3.new(0, 0, 1), Transparency = 0.2 })
    local cp = L.Options.AC
    cp:SetValue(Color3.new(0, 1, 0), 5)
    check(cp.Transparency >= 0 and cp.Transparency <= 1, "transparency %s outside 0..1", tostring(cp.Transparency))
    cp:SetValue(Color3.new(0, 1, 0), -2)
    check(cp.Transparency >= 0 and cp.Transparency <= 1, "transparency %s outside 0..1", tostring(cp.Transparency))
    finish(L)
end)

-------------------------------------------------------------------------------------------------------
-- Sliders
-------------------------------------------------------------------------------------------------------
test("slider: Min > Max, Rounding 0 and 3, negative ranges, Min == Max", function()
    local L, W = fresh()
    local tab = W:AddTab("Sliders")
    local box = tab:AddLeftGroupbox("Sliders")
    local swapped = box:AddSlider("Swap", { Text = "swap", Min = 10, Max = 0, Default = 4 })
    eq(swapped.Min, 0, "Min > Max swapped (min)")
    eq(swapped.Max, 10, "Min > Max swapped (max)")
    eq(swapped.Value, 4, "default kept")
    local r0 = box:AddSlider("R0", { Text = "r0", Min = 0, Max = 1, Default = 0.6, Rounding = 0 })
    eq(r0.Value, 1, "Rounding 0 rounds the default")
    eq(r0.ValueBox.Text, "1", "Rounding 0 display")
    local r3 = box:AddSlider("R3", { Text = "r3", Min = 0, Max = 1, Default = 0.12345, Rounding = 3 })
    eq(r3.Value, 0.123, "Rounding 3")
    eq(r3.ValueBox.Text, "0.123", "Rounding 3 display")
    r3:SetValue(0.1 + 0.2)
    eq(r3.ValueBox.Text, "0.300", "Rounding 3 display of 0.1 + 0.2")
    local neg = box:AddSlider("Neg", { Text = "neg", Min = -100, Max = -20, Rounding = 0 })
    eq(neg.Value, -100, "negative range defaults to Min")
    local flat = box:AddSlider("Flat", { Text = "flat", Min = 5, Max = 5 })
    show(W, tab)
    -- Drag across the negative range.
    local hit = hitOf(neg.Track.Parent)
    local x, y = sliderX(neg, 0.5)
    M.press(hit, 1, x, y)
    check(math.abs(neg.Value - (-60)) <= 1, "middle of -100..-20 is about -60, got %s", tostring(neg.Value))
    local xe = sliderX(neg, 1)
    M.moveMouse(xe + 40, y)
    eq(neg.Value, -20, "past the end")
    M.moveMouse(x - 400, y)
    eq(neg.Value, -100, "before the start")
    M.release(hit, 1, x - 400, y, false)
    neg:SetValue(-5)
    eq(neg.Value, -20, "SetValue clamps into a negative range")
    -- Min == Max: dragging must not produce NaN.
    local fhit = hitOf(flat.Track.Parent)
    local fx, fy = sliderX(flat, 0.7)
    M.press(fhit, 1, fx, fy)
    M.release(fhit, 1, fx, fy, false)
    eq(flat.Value, 5, "Min == Max slider")
    check(not isNaN(flat.Fill.Size.X.Offset), "Min == Max fill size")
    -- Typing into the value box of a negative slider.
    M.type(neg.ValueBox, "-42")
    eq(neg.Value, -42, "typed negative value")
    finish(L)
end)

-- BUG: SetMin/SetMax never check the other bound. SetMin(50) on a 0..10 slider leaves Min = 50,
-- Max = 10, and U.Clamp(v, 50, 10) returns 10: the slider reports Value 10 with Min 50 (the fill is
-- computed from a negative range).
test("BUG: SetMin above Max keeps Min <= Value <= Max", function()
    local L, W = fresh()
    local s = W:AddTab("Bounds"):AddLeftGroupbox("Bounds"):AddSlider("B", { Text = "b", Min = 0, Max = 10, Default = 5 })
    s:SetMin(50)
    check(s.Min <= s.Max, "Min %s > Max %s after SetMin", tostring(s.Min), tostring(s.Max))
    check(s.Value >= s.Min and s.Value <= s.Max, "Value %s outside %s..%s", tostring(s.Value), tostring(s.Min), tostring(s.Max))
    finish(L)
end)

-------------------------------------------------------------------------------------------------------
-- Dropdowns
-------------------------------------------------------------------------------------------------------
test("dropdown: no values, duplicates, 200 values", function()
    local L, W = fresh()
    local tab = W:AddTab("Lists")
    local box = tab:AddLeftGroupbox("Lists")
    local empty = box:AddDropdown("Empty", { Text = "empty", Values = {} })
    local none = box:AddDropdown("NoValues", { Text = "no values given" })
    local dup = box:AddDropdown("Dup", { Text = "dup", Values = { "a", "a", "b" }, Default = "a" })
    local big = {}
    for i = 1, 200 do big[i] = "Item " .. i end
    local many = box:AddDropdown("Many", { Text = "many", Values = big, Searchable = true })
    show(W, tab)
    eq(empty.Display.Text, empty.Placeholder, "empty shows placeholder")
    M.click(hitOf(empty.Field))
    local panel = check(popupPanel(), "empty dropdown still opens")
    check(panel.Size.Y.Offset > 0, "empty panel has height")
    M.clickAt(5, 5)
    check(popupPanel() == nil, "closes")
    M.click(hitOf(none.Field))
    check(popupPanel(), "dropdown without Values opens")
    M.clickAt(5, 5)
    -- Duplicates: picking one copy selects the value.
    M.click(hitOf(dup.Field))
    M.click(itemHit(popupPanel(), "b"))
    eq(dup.Value, "b", "dup pick")
    -- 200 values: the panel is capped at MaxVisibleDropdownItems rows and the last one is pickable.
    M.click(hitOf(many.Field))
    panel = check(popupPanel(), "200-value dropdown opens")
    local maxH = 8 * 30 - 2 + 8 + 34
    check(panel.Size.Y.Offset <= maxH, "panel height %d capped (max %d)", panel.Size.Y.Offset, maxH)
    M.click(itemHit(panel, "Item 200"))
    eq(many.Value, "Item 200", "last of 200 picked")
    local count = 0
    M.eachDescendant(panel, function() count = count + 1 end)
    M.note("edge: a 200-value dropdown builds " .. count .. " instances in its list")
    finish(L)
end)

test("dropdown: SetValues and SetValue while the list is open", function()
    local L, W = fresh()
    local tab = W:AddTab("Open")
    local box = tab:AddLeftGroupbox("Open")
    local d = box:AddDropdown("Live", { Text = "live", Values = { "a", "b", "c" }, Default = "b" })
    show(W, tab)
    M.click(hitOf(d.Field))
    local panel = check(popupPanel(), "opens")
    local h3 = panel.Size.Y.Offset
    d:SetValues({ "a", "b", "c", "d", "e", "f" })
    M.flush()
    check(popupPanel() == panel, "stays open across SetValues")
    check(panel.Size.Y.Offset > h3, "panel grows with the new values (%d -> %d)", h3, panel.Size.Y.Offset)
    eq(d.Value, "b", "value kept")
    M.click(itemHit(panel, "f"))
    eq(d.Value, "f", "a value added while open can be picked")
    M.click(hitOf(d.Field))
    panel = popupPanel()
    d:SetValue("a")
    M.advance(0.3)
    local items = M.find(panel, function(c, cls) return cls == "Frame" and c.Name == "a" end)
    check(#items > 0, "item a exists")
    d:SetValues({})
    M.flush()
    check(popupPanel() == panel, "stays open when emptied")
    eq(d.Value, nil, "value dropped with its list")
    eq(d.Display.Text, d.Placeholder, "placeholder after emptying")
    M.clickAt(5, 5)
    finish(L)
end)

-- An open list that grows (SetValues) near the bottom of the screen must be placed again so it flips
-- above its field instead of running off screen.
test("an open dropdown that grows stays on screen", function()
    local L, W = fresh()
    local tab = W:AddTab("Grow")
    local box = tab:AddLeftGroupbox("Grow")
    local d = box:AddDropdown("Grow", { Text = "grow", Values = { "a" } })
    show(W, tab)
    -- Move the window down until the field sits near the bottom of the screen.
    local _, fy = M.absRect(d.Field)
    local p = W.Root.Position
    W.Root.Position = UDim2.new(p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset + math.floor(560 - fy))
    M.relayout()
    _, fy = M.absRect(d.Field)
    M.click(hitOf(d.Field))
    local panel = check(popupPanel(), "opens")
    local values = {}
    for i = 1, 8 do values[i] = "v" .. i end
    d:SetValues(values)
    M.advance(0.3)
    M.relayout()
    local _, py, _, ph = M.absRect(panel)
    check(py + ph <= M.viewport.Y, "panel bottom %d below the screen (%d)", py + ph, M.viewport.Y)
    M.clickAt(5, 5)
    finish(L)
end)

test("multi dropdown defaults as a list, a set and indexes", function()
    local L, W = fresh()
    local box = W:AddTab("Multi"):AddLeftGroupbox("Multi")
    local list = box:AddDropdown("ML", { Values = { "a", "b", "c" }, Multi = true, Default = { "a", "c" } })
    check(list.Value.a and list.Value.c and not list.Value.b, "list default")
    eq(list.Display.Text, "a, c", "list display")
    local set = box:AddDropdown("MS", { Values = { "a", "b", "c" }, Multi = true, Default = { b = true, c = false } })
    check(set.Value.b and not set.Value.c and not set.Value.a, "set default (false entries dropped)")
    local idx = box:AddDropdown("MI", { Values = { "a", "b", "c" }, Multi = true, Default = { 2, 3 } })
    check(idx.Value.b and idx.Value.c, "index default")
    local nums = box:AddDropdown("MN", { Values = { 10, 20, 30 }, Multi = true, Default = { 20 } })
    check(nums.Value[20] == true, "numeric values default by value")
    eq(table.concat(nums:GetActiveValues(), ","), "20", "GetActiveValues on numbers")
    set:SetValue({ "a" })
    check(set.Value.a and not set.Value.b, "SetValue list replaces")
    set:SetValue({ c = true })
    check(set.Value.c and not set.Value.a, "SetValue set replaces")
    finish(L)
end)

-------------------------------------------------------------------------------------------------------
-- Key pickers
-------------------------------------------------------------------------------------------------------
test("key picker modes with SyncToggleState", function()
    local L, W = fresh()
    local tab = W:AddTab("Keys")
    local box = tab:AddLeftGroupbox("Keys")
    local fired = {}
    local t = box:AddToggle("KT", { Text = "kt", Callback = function(v) table.insert(fired, v) end })
    t:AddKeyPicker("KTK", { Default = "X", Mode = "Toggle", SyncToggleState = true, Text = "kt" })
    local kp = L.Options.KTK
    show(W, tab)
    M.tapKey("X")
    eq(t.Value, true, "key flips the toggle")
    eq(kp.Toggled, true, "picker state follows")
    M.click(hitOf(t.Holder))
    eq(t.Value, false, "click flips back")
    eq(kp.Toggled, false, "picker follows a click")
    eq(kp:GetState(), false, "GetState off")
    t:SetValue(true)
    eq(kp:GetState(), true, "GetState follows SetValue")
    -- Hold: the picker reports the key, the toggle keeps its own value.
    kp:SetValue({ "X", "Hold" })
    eq(kp.Mode, "Hold", "mode Hold")
    M.keyDown("X")
    eq(kp:GetState(), true, "Hold: down")
    eq(t.Value, true, "Hold does not flip the toggle")
    M.keyUp("X")
    eq(kp:GetState(), false, "Hold: up")
    kp:SetValue({ "X", "Always" })
    eq(kp:GetState(), true, "Always")
    M.tapKey("X")
    eq(t.Value, true, "Always does not flip the toggle")
    kp:SetValue({ "X", "Toggle" })
    eq(kp.Toggled, t.Value, "back to Toggle resyncs with the toggle")
    M.tapKey("X")
    eq(t.Value, false, "Toggle again flips")
    -- Rebinding to the menu key must not double-fire.
    kp:SetValue({ "None", "Toggle" })
    M.tapKey("X")
    eq(t.Value, false, "unbound key does nothing")
    finish(L)
end)

test("toggle chains :AddKeyPicker():AddColorPicker() and the reverse", function()
    local L, W = fresh()
    local tab = W:AddTab("Chain")
    local box = tab:AddLeftGroupbox("Chain")
    local t = box:AddToggle("CT", { Text = "chained" })
    local r = t:AddKeyPicker("CTK", { Default = "Z" }):AddColorPicker("CTC", { Default = Color3.new(1, 1, 0), Transparency = 0 })
    eq(r, t, "chain returns the toggle")
    local t2 = box:AddToggle("CT2", { Text = "reverse" })
    t2:AddColorPicker("CT2C", { Default = Color3.new(0, 1, 1) }):AddKeyPicker("CT2K", { Default = "MB3", Mode = "Hold" })
    check(L.Options.CTK and L.Options.CTC and L.Options.CT2C and L.Options.CT2K, "all four registered")
    show(W, tab)
    local strip = t._strip
    check(strip:FindFirstChild("KeyPicker") and strip:FindFirstChild("ColorPicker"), "both accessories in the strip")
    -- The label is narrowed to make room for both accessories.
    M.relayout()
    local lx, _, lw = M.absRect(M.find(t.Holder, function(c, cls) return cls == "TextLabel" and c.Text == "chained" end)[1])
    local sx = M.absRect(strip)
    check(lx + lw <= sx + 1, "label (ends %d) overlaps the accessories (start %d)", lx + lw, sx)
    M.click(hitOf(strip:FindFirstChild("ColorPicker")))
    eq(popupPanel() and popupPanel().Name, "ColorPicker", "colour picker opens from a chained toggle")
    M.clickAt(5, 5)
    M.tapKey("Z")
    eq(L.Options.CTK.Toggled, true, "chained key picker works")
    finish(L)
end)

test("colour picker with Transparency: defaults, SetValue, alpha drag", function()
    local L, W = fresh()
    local tab = W:AddTab("Colour")
    local box = tab:AddLeftGroupbox("Colour")
    local t = box:AddToggle("CPT", { Text = "colour" })
    t:AddColorPicker("CPA", { Default = Color3.fromRGB(255, 0, 0), Transparency = 0.4 })
    t:AddColorPicker("CPN", { Default = Color3.fromRGB(0, 255, 0) })
    local a, n = L.Options.CPA, L.Options.CPN
    check(a.HasAlpha and not n.HasAlpha, "HasAlpha only with Transparency")
    eq(a.Transparency, 0.4, "default transparency")
    eq(n.Transparency, 0, "no-alpha transparency")
    local got = {}
    a:OnChanged(function(c, tr) table.insert(got, tr) end)
    a:SetValue(Color3.new(0, 0, 1), 0.75)
    eq(a.Transparency, 0.75, "SetValue transparency")
    eq(got[#got], 0.75, "changed handler receives the transparency")
    a:SetValueRGB(Color3.new(1, 1, 1))
    eq(a.Transparency, 0.75, "SetValueRGB without transparency keeps it")
    show(W, tab)
    local swatches = M.find(t._strip, function(c, cls) return cls == "Frame" and c.Name == "ColorPicker" end)
    eq(#swatches, 2, "two swatches")
    M.click(hitOf(swatches[1]))
    local panel = check(popupPanel(), "opens")
    local alpha = check(panel:FindFirstChild("Alpha"), "alpha bar present")
    local hit = hitOf(alpha)
    local x, y, w, h = M.absRect(alpha)
    M.drag(hit, x + w * 0.5, y + h / 2, x + w * 0.1, y + h / 2)
    eq(a.Transparency, 0.1, "alpha drag")
    M.clickAt(5, 5)
    M.click(hitOf(swatches[2]))
    check(popupPanel():FindFirstChild("Alpha") == nil, "no alpha bar without Transparency")
    M.clickAt(5, 5)
    finish(L)
end)

-- Regression (was a bug, now fixed): a toggle with Disabled = true still flips when its SyncToggleState key is pressed. The click path
-- checks toggle.Disabled, but the key picker's InputBegan handler calls parent:SetValue directly.
test("a disabled toggle ignores its keybind", function()
    local L, W = fresh()
    local t = W:AddTab("Dis"):AddLeftGroupbox("Dis"):AddToggle("DT", { Text = "locked", Disabled = true })
    t:AddKeyPicker("DTK", { Default = "J", SyncToggleState = true })
    M.tapKey("J")
    eq(t.Value, false, "disabled toggle flipped by its key")
    finish(L)
end)

-- Regression (was a bug, now fixed): a wrapped label (AddLabel(text, true)) gets no Fable.Accessories, so the Obsidian/Linoria chain
-- Groupbox:AddLabel("...", true):AddColorPicker(...) errors with "attempt to call method
-- 'AddColorPicker' (a nil value)"; non-wrapped labels support it.
test("a wrapped label takes :AddColorPicker / :AddKeyPicker", function()
    local L, W = fresh()
    local box = W:AddTab("Wrap"):AddLeftGroupbox("Wrap")
    local label = box:AddLabel("A long wrapped description with a colour", true)
    check(typeof(label.AddColorPicker) == "function", "wrapped label has no AddColorPicker")
    label:AddColorPicker("WC", { Default = Color3.new(1, 0, 0) })
    check(typeof(label.AddKeyPicker) == "function", "wrapped label has no AddKeyPicker")
    label:AddKeyPicker("WK", { Default = "U" })
    check(L.Options.WC and L.Options.WK, "registered")
    finish(L)
end)

-- Regression (was a bug, now fixed): Input Default is not run through the Numeric / MaxLength cleaner: the box is created with the raw
-- text before its Text-changed handler is connected, so Value and the box keep "abc123456".
test("input Default honours Numeric and MaxLength", function()
    local L, W = fresh()
    local i = W:AddTab("In"):AddLeftGroupbox("In"):AddInput("ND", { Text = "n", Numeric = true, MaxLength = 4, Default = "abc123456" })
    M.flush()
    eq(i.Value, "1234", "numeric default cleaned")
    eq(i.Box.Text, "1234", "box shows the cleaned default")
    finish(L)
end)

test("search with pattern characters and switching tabs", function()
    local L, W = fresh()
    local a = W:AddTab("SearchA")
    local b = W:AddTab("SearchB")
    local boxA = a:AddLeftGroupbox("A")
    local pct = boxA:AddToggle("Pct", { Text = "100% (max) [x]" })
    local other = boxA:AddToggle("Other", { Text = "plain" })
    local boxB = b:AddLeftGroupbox("B")
    local inB = boxB:AddToggle("InB", { Text = "plain too" })
    show(W, a)
    for _, q in ipairs({ "%", "(", "[x]", "%d", ".*" }) do
        local ok, err = pcall(M.type, W.SearchBox, q, { enter = false, keepFocus = true })
        check(ok, "search %q raised: %s", q, tostring(err))
    end
    M.type(W.SearchBox, "(max)", { keepFocus = true })
    check(pct.Holder.Visible and not other.Holder.Visible, "plain-text match on pattern characters")
    M.type(W.SearchBox, "zzz", { keepFocus = true })
    W.SearchBox:ReleaseFocus()
    M.click(hitOf(b.Button))
    M.advance(0.3)
    local q = W.SearchBox.Text
    if q ~= "" then
        check(not inB.Holder.Visible, "the search text '%s' still shows but tab B is unfiltered", q)
    end
    M.type(W.SearchBox, "", { keepFocus = false })
    finish(L)
end)

-- Regression: a zero or negative scale must not reach the layers' UIScale (ToOverlay divides by it).
test("SetDPIScale rejects zero and negative scales", function()
    local L, W = fresh()
    L:SetDPIScale(0)
    check(L.DPIScale > 0, "DPIScale %s accepted", tostring(L.DPIScale))
    L:SetDPIScale(-50)
    check(L.DPIScale > 0, "DPIScale %s accepted", tostring(L.DPIScale))
    L:SetDPIScale(100)
    finish(L)
end)

-------------------------------------------------------------------------------------------------------
-- Layout
-------------------------------------------------------------------------------------------------------
test("dependency boxes nested two levels", function()
    local L, W = fresh()
    local tab = W:AddTab("Deps")
    local box = tab:AddLeftGroupbox("Deps")
    local a = box:AddToggle("DA", { Text = "outer" })
    local b = box:AddToggle("DB", { Text = "inner" })
    local outer = box:AddDependencyBox()
    local inOuter = outer:AddToggle("DO", { Text = "in outer" })
    local inner = outer:AddDependencyBox()
    local deep = inner:AddSlider("DS", { Text = "in inner", Min = 0, Max = 1, Rounding = 2 })
    -- Inner set up first, as scripts often do.
    inner:SetupDependencies({ { b, true } })
    outer:SetupDependencies({ { a, true } })
    show(W, tab)
    check(not M.isShown(inOuter.Holder) and not M.isShown(deep.Holder), "both hidden at start")
    eq(inner.Visible, false, "inner reports hidden while its toggle is off")
    M.click(hitOf(b.Holder))
    check(not M.isShown(deep.Holder), "inner hidden while outer is hidden")
    eq(inner.Visible, false, "inner reports hidden while outer is hidden")
    M.click(hitOf(a.Holder))
    M.advance(0.4)
    check(M.isShown(inOuter.Holder), "outer shown")
    check(M.isShown(deep.Holder), "inner shown when both hold")
    eq(inner.Visible, true, "inner reports shown")
    M.click(hitOf(a.Holder))
    check(not M.isShown(deep.Holder), "inner hidden with outer")
    eq(inner.Visible, false, "inner reports hidden with outer")
    M.click(hitOf(a.Holder))
    M.advance(0.4)
    eq(outer.Holder.AutomaticSize, Enum.AutomaticSize.Y, "outer box hands back to automatic height after unfolding")
    eq(outer.Holder.ClipsDescendants, false, "outer box stops clipping after unfolding")
    finish(L)
end)

-- Regression (was a bug, now fixed): a dropdown list stays open, floating on its own, after its dropdown is hidden by a dependency
-- box (or SetVisible(false)). Only tab switches, minimise and the menu key close popups; neither
-- DependencyBox:Update nor ElementBase:SetVisible calls Popup.Close for popups anchored inside.
test("hiding a dropdown closes its open list", function()
    local L, W = fresh()
    local tab = W:AddTab("Hide")
    local box = tab:AddLeftGroupbox("Hide")
    local t = box:AddToggle("HT", { Text = "show", Default = true })
    local dep = box:AddDependencyBox()
    local d = dep:AddDropdown("HD", { Values = { "a", "b" } })
    dep:SetupDependencies({ { t, true } })
    local plain = box:AddDropdown("HP", { Values = { "a", "b" } })
    show(W, tab)
    M.click(hitOf(d.Field))
    check(popupPanel(), "open")
    t:SetValue(false) -- e.g. from a keybind while the list is open
    check(not M.isShown(d.Field), "field hidden")
    check(popupPanel() == nil, "list still open after its dropdown was hidden by a dependency box")
    M.click(hitOf(plain.Field))
    check(popupPanel(), "open")
    plain:SetVisible(false)
    check(popupPanel() == nil, "list still open after SetVisible(false)")
    finish(L)
end)

-- Regression: an inner box set up before its (hidden) parent must still report itself hidden.
test("nested box set up before its parent reports the right Visible", function()
    local L, W = fresh()
    local box = W:AddTab("Stale"):AddLeftGroupbox("Stale")
    local a = box:AddToggle("SA", { Text = "outer", Default = false })
    local b = box:AddToggle("SB", { Text = "inner", Default = true })
    local outer = box:AddDependencyBox()
    local inner = outer:AddDependencyBox()
    inner:AddLabel("deep")
    inner:SetupDependencies({ { b, true } })
    outer:SetupDependencies({ { a, true } })
    eq(outer.Visible, false, "outer hidden")
    eq(inner.Visible, false, "inner must report hidden while its parent is hidden")
    finish(L)
end)

test("tabbox with three tabs", function()
    local L, W = fresh()
    local tab = W:AddTab("Tabbox")
    local tb = tab:AddLeftTabbox("Three")
    local pages = { tb:AddTab("One"), tb:AddTab("Two"), tb:AddTab("Three") }
    for i, page in ipairs(pages) do page:AddToggle("TB" .. i, { Text = "page " .. i }) end
    show(W, tab)
    for i, page in ipairs(pages) do
        M.click(page.Button)
        M.advance(0.3)
        for j, other in ipairs(pages) do
            eq(other.Content.Visible, i == j, "page " .. j .. " visible after clicking " .. i)
        end
        M.click(hitOf(L.Toggles["TB" .. i].Holder))
        eq(L.Toggles["TB" .. i].Value, true, "toggle on page " .. i)
        local _, _, bw = M.absRect(page.Button)
        local _, _, rw = M.absRect(page.Button.Parent)
        check(math.abs(bw - rw / 3) <= 1, "button %d is a third of the bar (%d of %d)", i, bw, rw)
    end
    finish(L)
end)

test("twelve tabs in the sidebar", function()
    local L, W = fresh()
    local tabs = {}
    for i = 1, 12 do
        tabs[i] = W:AddTab("Tab number " .. i)
        tabs[i]:AddLeftGroupbox("Box " .. i):AddToggle("T12_" .. i, { Text = "toggle " .. i })
    end
    M.flush()
    M.relayout()
    local list = W.TabList
    local _, ly, _, lh = M.absRect(list)
    local _, by, _, bh = M.absRect(tabs[12].Button)
    eq(list.AutomaticCanvasSize, Enum.AutomaticSize.Y, "tab list grows its canvas")
    if by + bh > ly + lh then
        M.note(string.format("edge: 12 tabs overflow the sidebar (last tab ends at %d, list ends at %d); scroll bar thickness %d",
            by + bh, ly + lh, list.ScrollBarThickness))
    end
    M.click(hitOf(tabs[12].Button))
    eq(W.ActiveTab, tabs[12], "the twelfth tab can be selected")
    check(tabs[12].Page.Visible, "its page shows")
    M.click(hitOf(L.Toggles.T12_12.Holder))
    eq(L.Toggles.T12_12.Value, true, "element on the twelfth tab")
    eq(#W:GetTabOrder(), 12, "tab order")
    finish(L)
end)

test("very long titles and labels stay inside their rows", function()
    local long = string.rep("Very long text ", 40)
    local L, W = fresh({ Title = long, Footer = long })
    local tab = W:AddTab(long, nil, long)
    local box = tab:AddLeftGroupbox(long)
    local t = box:AddToggle("LongT", { Text = long })
    t:AddKeyPicker("LongK", { Default = "LeftControl", Text = long })
    local s = box:AddSlider("LongS", { Text = long, Min = 0, Max = 1e9, Default = 123456789, Suffix = " units" })
    local d = box:AddDropdown("LongD", { Text = long, Values = { long, "short" }, Default = 1 })
    local lbl = box:AddLabel(long)
    local wrapped = box:AddLabel(long, true)
    local btn = box:AddButton({ Text = long, Func = function() end })
    show(W, tab)
    M.relayout()
    local function inside(inst, parent, what)
        local x, _, w = M.absRect(inst)
        local px, _, pw = M.absRect(parent)
        check(x >= px - 1 and x + w <= px + pw + 1, "%s spills out of its row (%d..%d vs %d..%d)", what, x, x + w, px, px + pw)
    end
    for _, label in ipairs(M.find(W.Root, function(c, cls) return (cls == "TextLabel" or cls == "TextBox") and c.Text == long end)) do
        local wraps = label.TextWrapped
        local truncates = label.TextTruncate ~= Enum.TextTruncate.None
        check(wraps or truncates, "%s shows the long text without truncating or wrapping", M.fullName(label))
    end
    inside(t.Holder, t.Holder.Parent, "toggle row")
    inside(d.Field, d.Holder, "dropdown field")
    local toggleLabel = M.find(t.Holder, function(c, cls) return cls == "TextLabel" and c.Text == long end)[1]
    local lx, _, lw = M.absRect(toggleLabel)
    local sx = M.absRect(t._strip)
    check(lx + lw <= sx + 1, "long toggle label runs under its key chip (%d > %d)", lx + lw, sx)
    check(wrapped.TextLabel.TextWrapped and wrapped.Holder.AutomaticSize == Enum.AutomaticSize.Y, "wrapped label grows with its text")
    local note = L:Notify({ Title = long, Description = long, Time = 1 })
    M.advance(0.5)
    M.relayout()
    local _, _, nw = M.absRect(note.Holder)
    check(nw <= 400, "toast keeps its width (%d)", nw)
    M.advance(2)
    finish(L)
end)

-------------------------------------------------------------------------------------------------------
-- Lifecycle
-------------------------------------------------------------------------------------------------------
test("Library:Unload twice, and the API after unloading", function()
    local L, W = fresh()
    local box = W:AddTab("Gone"):AddLeftGroupbox("Gone")
    local t = box:AddToggle("GT", { Text = "t" })
    local s = box:AddSlider("GS", { Text = "s", Min = 0, Max = 10 })
    local d = box:AddDropdown("GD", { Values = { "a" } })
    local runs = 0
    L:OnUnload(function() runs = runs + 1 end)
    L:Unload()
    M.flush()
    L:Unload()
    M.flush()
    eq(runs, 1, "OnUnload runs once")
    local ok, err = pcall(function()
        t:SetValue(true)
        s:SetValue(3)
        d:SetValue("a")
        d:SetValues({ "x" })
        L:SetTheme("Midnight")
        L:SetDPIScale(1.5)
        L:Toggle(true)
        W:Minimize()
        W:Restore()
        L:SetWatermark("x")
        L:Notify("x")
    end)
    check(ok, "API after unload raised: %s", tostring(err))
    M.advance(1)
    local total, detail = leftovers()
    check(total == 0, "connections left: %s", detail)
end)

test("loading the library twice replaces the first copy", function()
    local first = fresh()
    local box = first.Window:AddTab("One"):AddLeftGroupbox("One")
    box:AddToggle("FirstOnly", { Text = "first" })
    M.advance(0.5)
    local L, W = fresh()
    check(first.Unloaded, "first copy unloaded")
    check(M.isDestroyed(first.ScreenGui), "first ScreenGui destroyed")
    eq(getgenv().FableLibrary, L, "getgenv().FableLibrary is the new copy")
    eq(getgenv().Options, L.Options, "getgenv().Options points at the new copy")
    check(L.Toggles.FirstOnly == nil, "new copy starts with no toggles of the old one")
    local guis = M.find(M.hiddenUI, function(c, cls) return cls == "ScreenGui" and not M.isDestroyed(c) end)
    eq(#guis, 1, "one live ScreenGui")
    -- The old copy's keybind must not toggle anything any more.
    M.tapKey("RightControl")
    eq(L.Toggled, false, "menu key reaches the new copy")
    M.tapKey("RightControl")
    eq(L.Toggled, true, "and back")
    finish(L)
end)

test("every loop and connection stops after Unload, even mid-animation", function()
    local L, W = fresh()
    local tab = W:AddTab("Loops")
    local box = tab:AddLeftGroupbox("Loops")
    local t = box:AddToggle("LT", { Text = "t", Default = true })
    local k = box:AddLabel("k"):AddKeyPicker("LK", { Default = "K" })
    local s = box:AddSlider("LS", { Text = "s", Min = 0, Max = 10, Default = 5 })
    local dep = box:AddDependencyBox()
    dep:AddLabel("dep")
    dep:SetupDependencies({ { t, true } })
    local d = box:AddDropdown("LD", { Values = { "a", "b" } })
    show(W, tab)
    -- Start everything that animates: a key picker listening, a dependency box unfolding, a dropdown,
    -- toasts, the pill, then unload while it all runs.
    M.click(hitOf(L.Options.LK and k._strip:FindFirstChild("KeyPicker")))
    M.flush()
    t:SetValue(false)
    t:SetValue(true)
    L:Notify({ Title = "a", Description = "b", Time = 3 })
    W:Minimize()
    M.advance(0.05)
    L:Unload()
    M.flush()
    local total, detail = leftovers()
    check(total == 0, "service connections after Unload: %s", detail)
    local ok, err = pcall(M.advance, 3)
    check(ok, "advancing after Unload raised: %s", tostring(err))
end)

-------------------------------------------------------------------------------------------------------
-- SaveManager / ThemeManager
-------------------------------------------------------------------------------------------------------
test("SaveManager: save, load, autoload, delete with special characters in names", function()
    local L, W = fresh()
    local box = W:AddTab("Cfg"):AddLeftGroupbox("Cfg")
    local t = box:AddToggle("SMT", { Text = "t" })
    local s = box:AddSlider("SMS", { Text = "s", Min = 0, Max = 100, Rounding = 1 })
    local SM = addon("addons/SaveManager.lua")
    SM:SetLibrary(L)
    SM:SetFolder("EdgeHub")
    local names = { "my config", "ünïcødé ✓", "a.b.c", "semi;colon,comma", "UPPER lower", "quote'single", "[brackets]", "%percent%", "x" }
    for index, name in ipairs(names) do
        t:SetValue(index % 2 == 0)
        s:SetValue(index * 1.5)
        local ok, err = SM:Save(name)
        check(ok, "Save(%q) failed: %s", name, tostring(err))
    end
    local listed = SM:RefreshConfigList()
    for _, name in ipairs(names) do
        check(table.find(listed, name), "%q missing from RefreshConfigList (%s)", name, table.concat(listed, " | "))
    end
    for index, name in ipairs(names) do
        t:SetValue(index % 2 ~= 0)
        s:SetValue(99)
        check(SM:Load(name), "Load(%q)", name)
        eq(t.Value, index % 2 == 0, "toggle after loading " .. name)
        eq(s.Value, index * 1.5, "slider after loading " .. name)
    end
    check(SM:SetAutoloadConfig("ünïcødé ✓"), "SetAutoloadConfig")
    eq(SM:GetAutoloadConfig(), "ünïcødé ✓", "GetAutoloadConfig")
    s:SetValue(0)
    check(SM:LoadAutoloadConfig(), "LoadAutoloadConfig")
    eq(s.Value, 3, "autoload applied")
    for _, name in ipairs(names) do check(SM:Delete(name), "Delete(%q)", name) end
    eq(#SM:RefreshConfigList(), 0, "all deleted")
    check(not SM:Load(""), "empty name refused")
    check(not SM:Save(""), "empty name refused")
    finish(L)
end)

-- BUG: a config name containing "/" or "\" is written into a sub folder that was never created
-- (writefile fails on a real executor) and RefreshConfigList, which matches "([^/\\]+)%.json$", lists
-- it under its last path segment, so it can never be loaded or deleted from the UI. Names are not
-- sanitised at all ("../x" writes outside the config folder).
test("BUG: SaveManager handles '/' in a config name", function()
    local L, W = fresh()
    local SM = addon("addons/SaveManager.lua")
    SM:SetLibrary(L)
    SM:SetFolder("EdgeHub")
    W:AddTab("Slash"):AddLeftGroupbox("Slash"):AddToggle("SL", { Text = "t", Default = true })
    local ok, err = SM:Save("pvp/legit")
    check(ok, "Save('pvp/legit') failed: %s", tostring(err))
    local listed = SM:RefreshConfigList()
    check(table.find(listed, "pvp/legit"), "'pvp/legit' listed as: %s", table.concat(listed, " | "))
    check(SM:Load("pvp/legit"), "Load('pvp/legit')")
    finish(L)
end)

-- BUG: a config named "autoload" is saved as autoload.json but RefreshConfigList filters the name
-- "autoload" out (it was meant to skip autoload.txt, which never matches ".json" anyway).
test("BUG: SaveManager lists a config named 'autoload'", function()
    local L, W = fresh()
    local SM = addon("addons/SaveManager.lua")
    SM:SetLibrary(L)
    SM:SetFolder("EdgeHub")
    W:AddTab("Auto"):AddLeftGroupbox("Auto"):AddToggle("AL", { Text = "t" })
    check(SM:Save("autoload"), "Save('autoload')")
    check(table.find(SM:RefreshConfigList(), "autoload"), "config 'autoload' missing from the list")
    finish(L)
end)

-- Regression: deleting the config that autoload points at clears autoload; "../" names stay inside
-- the config folder and keep their exact name in the list.
test("SaveManager: delete clears a matching autoload, '../' names stay in the folder", function()
    local L, W = fresh()
    local SM = addon("addons/SaveManager.lua")
    SM:SetLibrary(L)
    SM:SetFolder("EdgeHub4")
    W:AddTab("Del"):AddLeftGroupbox("Del"):AddToggle("DL", { Text = "t" })
    check(SM:Save("keep"), "Save('keep')")
    check(SM:Save("gone"), "Save('gone')")
    check(SM:SetAutoloadConfig("keep"), "SetAutoloadConfig")
    check(SM:Delete("gone"), "Delete('gone')")
    eq(SM:GetAutoloadConfig(), "keep", "autoload kept when another config is deleted")
    check(SM:Delete("keep"), "Delete('keep')")
    eq(SM:GetAutoloadConfig(), nil, "autoload cleared with its config")
    check(SM:Save("../escape"), "Save('../escape')")
    check(not isfile("EdgeHub4/escape.json"), "'../escape' was written outside the config folder")
    check(table.find(SM:RefreshConfigList(), "../escape"), "'../escape' listed under its own name")
    check(SM:Load("../escape"), "Load('../escape')")
    check(SM:Delete("../escape"), "Delete('../escape')")
    finish(L)
end)

-- BUG: a multi dropdown with number values is saved as its raw set { [10] = true, [30] = true }.
-- JSONEncode refuses a sparse number-keyed table ("Cannot convert mixed or non-array tables"), so
-- SaveManager:Save fails with "encode failed" for the WHOLE config. With consecutive keys
-- ({ [1] = true, [2] = true }) it encodes as [true, true] and loads back as the set { [true] = true }.
-- SaveManager now saves the list of chosen values (fixed). Still open: src/09_dropdown.lua SetValue
-- reads { [1] = true, [2] = true } as a list and stores { [true] = true } before anything is saved.
test("BUG: SaveManager saves a multi dropdown with number values", function()
    local L, W = fresh()
    local SM = addon("addons/SaveManager.lua")
    SM:SetLibrary(L)
    SM:SetFolder("EdgeHub")
    local box = W:AddTab("Nums"):AddLeftGroupbox("Nums")
    local sparse = box:AddDropdown("NumSparse", { Values = { 10, 20, 30 }, Multi = true, Default = { 10, 30 } })
    local dense = box:AddDropdown("NumDense", { Values = { 1, 2, 3 }, Multi = true })
    dense:SetValue({ [1] = true, [2] = true })
    local ok, err = SM:Save("numbers")
    check(ok, "Save with a numeric multi dropdown failed: %s", tostring(err))
    sparse:SetValue({})
    dense:SetValue({})
    check(SM:Load("numbers"), "Load")
    check(sparse.Value[10] and sparse.Value[30] and not sparse.Value[20], "sparse numeric multi value restored")
    check(dense.Value[1] and dense.Value[2] and not dense.Value[3], "dense numeric multi value restored")
    finish(L)
end)

test("ThemeManager: custom theme save and load round trip", function()
    local L, W = fresh()
    local tab = W:AddTab("Themes")
    local TM = addon("addons/ThemeManager.lua")
    TM:SetLibrary(L)
    TM:SetFolder("EdgeHub")
    TM:ApplyToTab(tab)
    show(W, tab)
    L:SetTheme("Jade")
    L:SetAccent(Color3.fromRGB(250, 120, 20))
    local saved = L:GetScheme()
    check(TM:SaveCustomTheme("My Orange ✓"), "SaveCustomTheme")
    check(table.find(TM:GetCustomThemeList(), "My Orange ✓"), "custom theme listed")
    L:SetTheme("Paper")
    M.advance(0.3)
    check(TM:ApplyTheme("My Orange ✓"), "ApplyTheme(custom)")
    M.advance(0.3)
    local now = L:GetScheme()
    for key, value in pairs(saved) do
        if typeof(value) == "Color3" then
            check(typeof(now[key]) == "Color3" and colorNear(now[key], value, 2 / 255), "token %s after reload: %s vs %s", key, tostring(now[key]), tostring(value))
        end
    end
    local bad = registryMismatches()
    check(#bad == 0, "registry out of sync after loading a custom theme: %s", table.concat(bad, "; "))
    -- Through the UI: pick it in the saved list and press Load.
    local list = L.Options.ThemeManager_CustomList
    list:SetValues(TM:GetCustomThemeList())
    list:SetValue("My Orange ✓")
    L:SetTheme("Midnight")
    check(TM:Delete("My Orange ✓"), "Delete custom theme")
    eq(#TM:GetCustomThemeList(), 0, "deleted")
    finish(L)
end)

-- BUG: Library:SetTheme / SetAccent from a script leave ThemeManager's Theme dropdown and accent picker
-- showing the old theme: ThemeManager only re-syncs (SyncUI) from its own callbacks and never hooks
-- Window.OnThemeChanged, which Library:SetTheme already calls.
test("BUG: ThemeManager controls follow Library:SetTheme from a script", function()
    local L, W = fresh()
    local TM = addon("addons/ThemeManager.lua")
    TM:SetLibrary(L)
    TM:SetFolder("EdgeHub3")
    TM:ApplyToTab(W:AddTab("TM"))
    L:SetTheme("Paper")
    eq(L.Options.ThemeManager_Theme.Value, "Paper", "theme dropdown after Library:SetTheme")
    check(colorNear(L.Options.ThemeManager_Accent.Value, S.F.Theme.Tokens.Accent, 3 / 255), "accent picker after Library:SetTheme")
    finish(L)
end)

-- BUG: after a custom theme is loaded, Library.Theme still names the previous built-in theme and the
-- Theme dropdown still shows it; ThemeManager:ApplyTheme (custom branch) only calls ApplyScheme.
test("BUG: loading a custom theme updates Library.Theme / the theme dropdown", function()
    local L, W = fresh()
    local tab = W:AddTab("Themes2")
    local TM = addon("addons/ThemeManager.lua")
    TM:SetLibrary(L)
    TM:SetFolder("EdgeHub2")
    TM:ApplyToTab(tab)
    L:SetTheme("Jade")
    L:SetAccent(Color3.fromRGB(250, 120, 20))
    TM:SaveCustomTheme("Orange")
    L:SetTheme("Paper")
    TM:ApplyTheme("Orange")
    TM:SyncUI()
    check(L.Theme ~= "Paper", "Library.Theme still says Paper after loading the custom theme 'Orange'")
    finish(L)
end)

-------------------------------------------------------------------------------------------------------
-- Scale, notifications, minimise
-------------------------------------------------------------------------------------------------------
for _, scale in ipairs({ 0.75, 1.5 }) do
    test("SetDPIScale(" .. scale .. ") then interact", function()
        local L, W = fresh()
        local tab = W:AddTab("Scale")
        local box = tab:AddLeftGroupbox("Scale")
        local t = box:AddToggle("ST", { Text = "t" })
        local s = box:AddSlider("SS", { Text = "s", Min = 0, Max = 100 })
        local d = box:AddDropdown("SD", { Values = { "a", "b", "c" } })
        box:AddLabel("c"):AddColorPicker("SC", { Default = Color3.new(1, 0, 0) })
        L:SetDPIScale(scale)
        eq(L.DPIScale, scale, "DPIScale")
        show(W, tab)
        M.click(hitOf(t.Holder))
        eq(t.Value, true, "toggle at scale " .. scale)
        local hit = hitOf(s.Track.Parent)
        local x, y = sliderX(s, 0.5)
        M.press(hit, 1, x, y)
        M.release(hit, 1, x, y, false)
        check(math.abs(s.Value - 50) <= 1, "slider centre at scale %s gives %s", tostring(scale), tostring(s.Value))
        local fx, fy, fw, fh = M.absRect(d.Field)
        M.click(hitOf(d.Field))
        local panel = check(popupPanel(), "dropdown opens")
        M.advance(0.3)
        M.relayout()
        local px, py, pw = M.absRect(panel)
        check(math.abs(px - fx) <= 2, "panel x %d under field x %d", px, fx)
        check(math.abs(pw - fw) <= 2, "panel width %d matches field %d", pw, fw)
        check(py >= fy + fh - 1 or py + 1 <= fy, "panel overlaps its field (panel y %d, field %d..%d)", py, fy, fy + fh)
        M.click(itemHit(panel, "c"))
        eq(d.Value, "c", "pick at scale " .. scale)
        local swatch = L.Options.SC.Parent._strip:FindFirstChild("ColorPicker")
        M.click(hitOf(swatch))
        local cp = check(popupPanel(), "colour picker opens")
        M.advance(0.3)
        M.relayout()
        local fieldHit
        for _, b in ipairs(M.find(cp, function(_, cls) return cls == "TextButton" end)) do
            if b.Parent.Size.Y.Offset == 150 then fieldHit = b end
        end
        check(fieldHit, "no saturation/value field")
        local cx, cy, cw, ch = M.absRect(fieldHit.Parent)
        M.press(fieldHit, 1, cx + cw * 0.25, cy + ch * 0.25)
        M.release(fieldHit, 1, cx + cw * 0.25, cy + ch * 0.25, false)
        check(near(L.Options.SC.Sat, 0.25, 0.02) and near(L.Options.SC.Vib, 0.75, 0.02),
            "field click at scale %s gave sat %.2f vib %.2f", tostring(scale), L.Options.SC.Sat, L.Options.SC.Vib)
        M.clickAt(2, 2)
        finish(L)
    end)
end

test("Notify spam: twenty toasts at once", function()
    local L = fresh()
    local notes = {}
    for i = 1, 20 do notes[i] = L:Notify({ Title = "Toast " .. i, Description = "spam", Time = 1 + i * 0.05 }) end
    M.advance(0.5)
    M.relayout()
    for i = 1, 20 do check(notes[i] and notes[i].Holder.Parent == S.F.NotifyStack, "toast %d in the stack", i) end
    local orders = {}
    for i = 1, 20 do orders[notes[i].Holder.LayoutOrder] = (orders[notes[i].Holder.LayoutOrder] or 0) + 1 end
    local ties = 0
    for _, n in pairs(orders) do if n > 1 then ties = ties + n end end
    if ties > 0 then M.note("edge: " .. ties .. " of 20 simultaneous toasts share a LayoutOrder (os.clock ms), so their order is undefined") end
    local offscreen = 0
    for i = 1, 20 do
        local _, y, _, h = M.absRect(notes[i].Holder)
        if y + h > M.viewport.Y or y < 0 then offscreen = offscreen + 1 end
    end
    if offscreen > 0 then M.note("edge: " .. offscreen .. " of 20 toasts sit off screen (no cap on the stack)") end
    M.advance(4)
    for i = 1, 20 do check(M.isDestroyed(notes[i].Holder), "toast %d gone after its time", i) end
    local shadows = 0
    for _, child in ipairs(S.F.NotifyLayer:GetChildren()) do if child.Name == "Shadow" then shadows = shadows + 1 end end
    eq(shadows, 0, "toast shadows cleaned up")
    finish(L)
end)

test("Notify with odd times and arguments", function()
    local L = fresh()
    local ok, err = pcall(function()
        L:Notify("zero", 0)
        L:Notify("negative", -1)
        L:Notify("text time", "abc")
        L:Notify(12345)
        L:Notify({})
        L:Notify({ Title = "only title" })
        L:Notify(nil)
    end)
    check(ok, "Notify raised: %s", tostring(err))
    M.advance(7)
    local left = 0
    for _, child in ipairs(S.F.NotifyStack:GetChildren()) do if child:IsA("GuiObject") then left = left + 1 end end
    eq(left, 0, "all odd toasts closed")
    finish(L)
end)

test("Minimize / Restore spam settles in the last state asked for", function()
    local L, W = fresh()
    for i = 1, 12 do
        if i % 2 == 1 then W:Minimize() else W:Restore() end
        M.advance(0.01 * (i % 4))
    end
    -- Last call was Restore.
    M.advance(1.5)
    eq(W.Minimized, false, "not minimised")
    eq(W.Root.Visible, true, "window visible")
    check(not W.Pill.Visible, "pill hidden")
    eq(W._PopScale.Scale, 1, "scale at rest")
    local ghosts = M.find(S.F.WindowLayer, function(c) return c.Name == "FableMorph" end)
    eq(#ghosts, 0, "no morph ghosts left")
    for i = 1, 7 do
        if i % 2 == 1 then W:Minimize() else W:Restore() end
        M.advance(0.02 * (i % 3))
    end
    M.advance(1.5)
    eq(W.Minimized, true, "minimised")
    eq(W.Root.Visible, false, "window hidden")
    check(M.isShown(W.Pill), "pill shown")
    eq(#M.find(S.F.WindowLayer, function(c) return c.Name == "FableMorph" end), 0, "no morph ghosts left")
    W:Restore()
    M.advance(1.5)
    eq(W.Root.Visible, true, "restored")
    -- Mixed with the menu key.
    W:Minimize()
    M.advance(0.05)
    L:Toggle(false)
    M.advance(0.05)
    L:Toggle(true)
    M.advance(0.05)
    W:Restore()
    M.advance(1.5)
    eq(W.Root.Visible, true, "restored after menu-key spam")
    check(not W.Pill.Visible, "pill hidden after menu-key spam")
    finish(L)
end)

test("minimise while a dropdown is open, theme switch while popups are open", function()
    local L, W = fresh()
    local tab = W:AddTab("Popups")
    local box = tab:AddLeftGroupbox("Popups")
    local d = box:AddDropdown("PD", { Values = { "a", "b", "c" }, Multi = true })
    box:AddLabel("c"):AddColorPicker("PC", { Default = Color3.new(1, 0, 0), Transparency = 0.5 })
    local kpHost = box:AddToggle("PT", { Text = "t" })
    kpHost:AddKeyPicker("PK", { Default = "P" })
    show(W, tab)
    M.click(hitOf(d.Field))
    local panel = check(popupPanel(), "dropdown open")
    W:Minimize()
    M.advance(1)
    check(popupPanel() == nil, "minimising closes the dropdown")
    check(not M.isShown(panel), "dropdown panel hidden after minimising")
    W:Restore()
    M.advance(1.5)
    M.relayout()
    check(not M.isShown(panel), "dropdown stays closed after restoring")
    -- Theme switches with each kind of popup open.
    local opens = {
        function() M.click(hitOf(d.Field)) end,
        function() M.click(hitOf(L.Options.PC.Parent._strip:FindFirstChild("ColorPicker"))) end,
        function() M.rightClick(hitOf(kpHost._strip:FindFirstChild("KeyPicker"))) end,
    }
    for index, openIt in ipairs(opens) do
        openIt()
        M.advance(0.3)
        local open = check(popupPanel(), "popup %d open", index)
        L:SetTheme(index % 2 == 1 and "Paper" or "Midnight")
        M.advance(0.5)
        eq(popupPanel(), open, "popup " .. index .. " stays open through a theme switch")
        local bad = registryMismatches()
        check(#bad == 0, "popup %d: registry out of sync after theme switch: %s", index, table.concat(bad, "; "))
        eq(open.GroupTransparency or 0, 0, "popup " .. index .. " opaque")
        M.clickAt(2, 2)
        M.advance(0.3)
    end
    finish(L)
end)

test("animated loops pause while the window is hidden", function()
    local L, W = fresh()
    local tab = W:AddTab("Idle")
    local box = tab:AddLeftGroupbox("Idle")
    local s = box:AddSlider("IS", { Text = "s", Min = 0, Max = 10, Default = 6 })
    show(W, tab)
    local gradient = M.childOfClass(s.Fill:FindFirstChild("Gradient"), "UIGradient")
    M.advance(0.3)
    local a = gradient.Offset.X
    M.advance(0.3)
    check(math.abs(gradient.Offset.X - a) > 1e-4, "slider gradient flows on screen")
    L:Toggle(false)
    M.advance(1)
    local b = gradient.Offset.X
    M.advance(1)
    eq(gradient.Offset.X, b, "slider gradient frozen while the window is hidden")
    finish(L)
end)


-------------------------------------------------------------------------------------------------------
-- Configuration UI, driven the way a player uses it
-------------------------------------------------------------------------------------------------------
local function buttonIn(root, text)
    local found = M.find(root, function(c, cls) return cls == "TextLabel" and c.Text == text and c.Parent.Name == "Button" end)
    check(#found > 0, "no button labelled '%s'", text)
    return hitOf(found[1].Parent)
end
local function lastToast(L)
    local texts = {}
    for _, label in ipairs(M.find(S.F.NotifyLayer, function(c, cls) return cls == "TextLabel" and c.Text ~= "" end)) do
        table.insert(texts, label.Text)
    end
    return table.concat(texts, " | ")
end

local function configWindow()
    local L, W = fresh()
    local box = W:AddTab("Main", "house"):AddLeftGroupbox("Stuff")
    box:AddToggle("CfgT", { Text = "t", Default = false })
    box:AddSlider("CfgS", { Text = "s", Default = 10, Min = 0, Max = 100, Rounding = 0 })
    box:AddDropdown("CfgD", { Text = "d", Values = { "A", "B", "C" }, Default = "A" })
    local settings = W:AddTab("Settings", "settings")
    local SM, TM = addon("addons/SaveManager.lua"), addon("addons/ThemeManager.lua")
    TM:SetLibrary(L) SM:SetLibrary(L)
    SM:IgnoreThemeSettings()
    TM:SetFolder("CfgHub") SM:SetFolder("CfgHub/configs")
    SM:BuildConfigSection(settings)
    TM:ApplyToTab(settings)
    show(W, "Settings")
    return L, W, SM, TM
end

-- Regression: the config name typed and then followed straight by a click on Create (no Enter, the box
-- still focused) used to be lost, so Create said "Name the config first" or saved under the old name.
test("config UI: name typed without Enter, Create, overwrite on a duplicate name, Load, Overwrite, Delete", function()
    local L, W, SM = configWindow()
    local O = L.Options
    local section = O.SaveManager_ConfigName.Container.Frame
    local list = O.SaveManager_ConfigList
    eq(list.Value, nil, "nothing selected on a fresh install")
    -- Buttons that need a selection say so instead of doing nothing.
    M.click(buttonIn(section, "Load"))
    M.advance(0.1)
    check(lastToast(L):find("Pick a config", 1, true), "Load with nothing picked explains, got %q", lastToast(L))
    M.type(O.SaveManager_ConfigName.Box, "  main cfg ", { keepFocus = true })
    L.Toggles.CfgT:SetValue(true) O.CfgS:SetValue(55) O.CfgD:SetValue("C")
    M.click(buttonIn(section, "Create"))
    check(M.FS.files["CfgHub/configs/settings/main cfg.json"], "config saved under the trimmed name")
    eq(list.Value, "main cfg", "new config selected")
    M.type(O.SaveManager_ConfigName.Box, "second", { keepFocus = true })
    L.Toggles.CfgT:SetValue(false) O.CfgS:SetValue(5)
    M.click(buttonIn(section, "Create"))
    eq(table.concat(list.Values, ","), "main cfg,second", "both listed")
    eq(list.Value, "second", "second selected")
    M.click(buttonIn(section, "Create"))
    M.advance(0.1)
    check(lastToast(L):find("Overwrote second", 1, true), "creating an existing name says it overwrote it")
    list:SetValue("main cfg")
    M.click(buttonIn(section, "Load"))
    eq(L.Toggles.CfgT.Value, true, "toggle loaded")
    eq(O.CfgS.Value, 55, "slider loaded")
    eq(O.CfgD.Value, "C", "dropdown loaded")
    O.CfgS:SetValue(66)
    M.click(buttonIn(section, "Overwrite"))
    O.CfgS:SetValue(1)
    check(SM:Load("main cfg") and O.CfgS.Value == 66, "overwrite saved the new value")
    M.click(buttonIn(section, "Set as autoload"))
    local autoload = M.find(section, function(c, cls) return cls == "TextLabel" and tostring(c.Text):find("^Autoload:") end)[1]
    eq(autoload.Text, "Autoload: main cfg", "autoload label")
    -- Delete (a double click) the autoload config: the label follows and nothing stays selected.
    local del = buttonIn(section, "Delete")
    M.click(del) M.click(del)
    eq(M.FS.files["CfgHub/configs/settings/main cfg.json"], nil, "config deleted")
    eq(table.concat(list.Values, ","), "second", "list after delete")
    eq(list.Value, nil, "no stale selection after delete")
    eq(autoload.Text, "Autoload: none", "autoload label cleared with its config")
    finish(L)
end)

test("theme UI: custom theme name trimmed, selected after saving, kept after refresh", function()
    local L, W, SM, TM = configWindow()
    local O = L.Options
    local section = O.ThemeManager_CustomName.Container.Frame
    M.type(O.ThemeManager_CustomName.Box, "  violet  ", { keepFocus = true })
    M.click(buttonIn(section, "Save custom"))
    check(M.FS.files["CfgHub/themes/violet.json"], "theme saved under the trimmed name")
    eq(O.ThemeManager_CustomList.Value, "violet", "saved theme selected")
    M.click(buttonIn(section, "Refresh list"))
    eq(O.ThemeManager_CustomList.Value, "violet", "selection kept after refresh")
    M.click(buttonIn(section, "Load"))
    eq(L.Theme, "violet", "custom theme loaded")
    finish(L)
end)

-- Some executors throw from isfile for a path whose folder does not exist yet.
test("config: an isfile that throws for a missing folder", function()
    local original = isfile
    isfile = function(path)
        local folder = string.match(path, "^(.*)/[^/]*$")
        if folder and not M.FS.folders[folder] then error("folder does not exist") end
        return original(path)
    end
    local ok, err = pcall(function()
        local L, W = fresh()
        local SM = addon("addons/SaveManager.lua")
        SM:SetLibrary(L)
        SM.Folder = "NoSuchHub"
        eq(SM:GetAutoloadConfig(), nil, "autoload on a missing folder")
        eq(SM:Load("x"), false, "load on a missing folder")
        SM:SetFolder("NoSuchHub")
        check(SM:Save("x"), "save after the folder is made")
        check(SM:Load("x"), "load")
        finish(L)
    end)
    isfile = original
    check(ok, "%s", tostring(err))
end)


-------------------------------------------------------------------------------------------------------
-- Minimised pill: corners at any scale, hide / show edge cases
-------------------------------------------------------------------------------------------------------
test("pill reaches every corner at 80% and 125% interface scale", function()
    local L, W = fresh()
    local vw, vh = M.viewport.X, M.viewport.Y
    for _, percent in ipairs({ 80, 125, 100 }) do
        L:SetDPIScale(percent)
        W:Minimize()
        M.advance(1)
        local hit = W._PillHit
        for _, corner in ipairs({ { 0, 0 }, { vw, 0 }, { 0, vh }, { vw, vh } }) do
            local x, y = M.center(hit)
            M.drag(hit, x, y, corner[1] == 0 and x - 3000 or x + 3000, corner[2] == 0 and y - 3000 or y + 3000, 3)
            M.advance(0.1)
            local px, py, pw, ph = M.absRect(W.Pill)
            local where = string.format("%d%% corner %d,%d", percent, corner[1], corner[2])
            check(math.abs((corner[1] == 0 and px or px + pw) - corner[1]) <= 1, "%s: x edge %s", where, tostring(corner[1] == 0 and px or px + pw))
            check(math.abs((corner[2] == 0 and py or py + ph) - corner[2]) <= 1, "%s: y edge %s", where, tostring(corner[2] == 0 and py or py + ph))
        end
        W:Restore()
        M.advance(1)
    end
    finish(L)
end)

test("pill: Toggle(true) while shown does nothing, clicks while it slides shut are ignored", function()
    local L, W = fresh()
    W:Minimize()
    M.advance(1)
    local before = W.Pill.Position
    L:Toggle(true)
    eq(W.Pill.AnchorPoint, Vector2.new(0.5, 0.5), "no slide replayed for a pill already showing")
    eq(W.Pill.Position, before, "pill stays put")
    M.click(W._PillButtons.Hide.Hit)
    eq(L.Toggled, false, "hidden")
    check(not W._PillHit.Interactable, "no dragging while it slides")
    M.click(W._PillButtons.Search.Hit)
    eq(W.Minimized, true, "search ignored while the pill slides shut")
    M.advance(1)
    check(not W.Pill.Visible, "pill gone")
    check(W._PillHit.Interactable, "drag back on once at rest")
    L:Toggle(true)
    M.advance(1)
    check(W.Pill.Visible and W.Minimized, "pill back")
    eq(W.Pill.Position, before, "pill back in place")
    finish(L)
end)

-- Regression (cleanup pass): each rebind left its two key-listening connections in Library.Signals.
test("rebinding a key picker many times does not pile up connections", function()
    local L, W = fresh()
    local tab = W:AddTab("Keys")
    local t = tab:AddLeftGroupbox("K"):AddToggle("RebindT", { Text = "t" })
    t:AddKeyPicker("RebindK", { Default = "F", Mode = "Toggle" })
    local picker = L.Options.RebindK
    show(W, tab)
    local base
    for i = 1, 6 do
        M.click(picker._ChipHit)
        M.flush()
        M.tapKey(i % 2 == 0 and "G" or "H")
        M.flush()
        if i == 2 then base = #L.Signals end
    end
    eq(picker.Value, "G", "last key bound")
    eq(#L.Signals, base, "Library.Signals after more rebinds")
    finish(L)
end)

-- Regression (cleanup pass): every title change added one more theme refresher for the pill title.
test("changing the title does not add theme refreshers", function()
    local L, W, F = fresh()
    W:SetTitle("One")
    local base = #F.Theme.Refreshers
    for i = 1, 5 do W:SetTitle("Title " .. i) end
    eq(#F.Theme.Refreshers, base, "theme refreshers after five title changes")
    L:SetTheme("Jade")
    M.advance(0.5)
    finish(L)
end)

-- Regression (cleanup pass): Toggle(true) on a window already open replayed its opening animation.
test("Toggle(true) on an open window changes nothing", function()
    local L, W = fresh()
    M.advance(1)
    local root = W._PopScale.Parent
    local before = root.Position
    local places = {}
    for _, child in ipairs(root:GetChildren()) do
        if child:IsA("GuiObject") then places[child] = child.Position end
    end
    L:Toggle(true)
    for child, place in pairs(places) do
        eq(child.Position, place, "contents of the window (" .. child.Name .. ") stay put")
    end
    eq(root.Position, before, "window stays put")
    eq(W._PopScale.Scale, 1, "no pop-in replayed")
    check(root.Visible and L.Toggled, "still open")
    finish(L)
end)

-- Regression (cleanup pass): a custom theme named like a built-in one replaced it on the next load.
test("ThemeManager will not save a custom theme under a built-in name", function()
    local L, W = fresh()
    local TM = addon("addons/ThemeManager.lua")
    TM:SetLibrary(L)
    TM:SetFolder("EdgeBuiltIn")
    local ok, err = TM:SaveCustomTheme("jade")
    eq(ok, false, "saving as 'jade'")
    check(tostring(err):find("built%-in"), "says why: %s", tostring(err))
    check(not table.find(TM:GetCustomThemeList(), "jade"), "nothing written")
    finish(L)
end)

-- Regression (cleanup pass): MaxLength cut by bytes, so it could split a letter like "é" in half.
test("input MaxLength counts characters, not bytes", function()
    local L, W = fresh()
    local i = W:AddTab("In"):AddLeftGroupbox("In"):AddInput("U8", { Text = "u", MaxLength = 3, Default = "ééé✓x" })
    eq(i.Value, "ééé", "three letters kept whole")
    i:SetValue("a✓bc")
    eq(i.Value, "a✓b", "an emoji-size character counts as one")
    finish(L)
end)

-- SetFont refits the pill (the mock measures every font alike, so this only checks it stays laid out).
test("SetFont with the pill showing keeps it laid out", function()
    local L, W = fresh({ PillText = "KEYLESS | Fable Hub" })
    W:Minimize()
    M.advance(1)
    local function width() return W._PillLabel.Size.X.Offset end
    local before = width()
    check(L:SetFont("Arcade"), "SetFont")
    eq(width(), before, "pill text width")
    check(W.Pill.Visible, "pill still showing")
    finish(L)
end)

-- Regression (second pass): a search cleared while another tab showed left the first tab's rows hidden.
test("a search cleared on another tab no longer hides rows on the first", function()
    local L, W = fresh()
    local a, b = W:AddTab("StaleA"), W:AddTab("StaleB")
    local keep = a:AddLeftGroupbox("A"):AddToggle("StaleKeep", { Text = "keep" })
    local drop = a:AddLeftGroupbox("A2"):AddToggle("StaleDrop", { Text = "other" })
    b:AddLeftGroupbox("B"):AddToggle("StaleB1", { Text = "bee" })
    show(W, a)
    M.type(W.SearchBox, "keep", { keepFocus = true })
    W.SearchBox:ReleaseFocus()
    check(not drop.Holder.Visible, "search filters tab A")
    M.click(hitOf(b.Button))
    M.advance(0.3)
    M.type(W.SearchBox, "", { keepFocus = false })
    M.click(hitOf(a.Button))
    M.advance(0.3)
    check(keep.Holder.Visible and drop.Holder.Visible, "tab A shows every row once the search is empty")
    finish(L)
end)

-- Regression (second pass): a touch drag followed any finger, so a thumb on the movement stick moved it.
test("a touch drag on a slider follows only the finger that started it", function()
    local L, W = fresh()
    local tab = W:AddTab("Touch")
    local sl = tab:AddLeftGroupbox("T"):AddSlider("TouchS", { Text = "t", Min = 0, Max = 100, Default = 50, Rounding = 0 })
    show(W, tab)
    M.advance(0.3)
    local UIS = game:GetService("UserInputService")
    local tx, ty = M.absRect(sl.Track)
    local _, _, tw, th = M.absRect(sl.Track)
    local hit = sl._Hit
    local finger = M.inputObject("Touch", "Begin", nil, tx + tw * 0.5, ty + th / 2)
    M.fireEvent(UIS, "InputBegan", finger, true)
    M.fireEvent(hit, "InputBegan", finger)
    M.flush()
    local before = sl.Value
    local thumb = M.inputObject("Touch", "Change", nil, tx + tw, ty + th / 2)
    M.fireEvent(UIS, "InputChanged", thumb, true)
    M.flush()
    eq(sl.Value, before, "another finger moving leaves the slider alone")
    local thumbUp = M.inputObject("Touch", "End", nil, tx + tw, ty + th / 2)
    M.fireEvent(UIS, "InputEnded", thumbUp, true)
    M.flush()
    M.fireEvent(UIS, "InputChanged", finger, true)
    finger.Position = Vector3.new(tx + 2, ty + th / 2, 0)
    M.fireEvent(UIS, "InputChanged", finger, true)
    M.flush()
    check(sl.Value < before, "the first finger still drags after the other lifts (%s)", tostring(sl.Value))
    M.fireEvent(UIS, "InputEnded", finger, true)
    finish(L)
end)

-- Regression (second pass): one-letter badges took one byte of a name like "Élan".
test("tab and mobile badges keep a whole first character", function()
    local L, W = fresh({ Title = "élan hub" })
    local tab = W:AddTab("Ölbad", "no-such-icon-zz")
    local whole = M.find(tab.Button, function(c, cls) return cls == "TextLabel" and c.Text == "Ö" end)
    local half = M.find(tab.Button, function(c, cls) return cls == "TextLabel" and c.Text == "\195" end)
    eq(#half, 0, "labels holding half of Ö")
    check(#whole > 0 or #M.find(tab.Button, function(c, cls) return cls == "ImageLabel" end) > 0, "tab shows Ö or an icon")
    finish(L)
end)

-- Regression (second pass): a theme.txt ending in a newline was ignored.
test("ThemeManager reads a saved theme name with a trailing newline", function()
    local L, W = fresh()
    local TM = addon("addons/ThemeManager.lua")
    TM:SetLibrary(L)
    TM:SetFolder("EdgeTrim/")
    eq(TM.Folder, "EdgeTrim", "folder cleaned")
    writefile("EdgeTrim/settings/theme.txt", "Jade\n")
    check(TM:LoadDefault(), "LoadDefault")
    eq(L.Theme, "Jade", "theme applied")
    TM:SetFolder(nil)
    eq(TM.Folder, "FableUI", "SetFolder(nil) falls back")
    finish(L)
end)

-- Regression (second pass): rejecting a character in a numeric box moved the caret one place right.
test("a numeric input keeps the caret in place when a letter is rejected", function()
    local L, W = fresh()
    local tab = W:AddTab("Caret")
    local i = tab:AddLeftGroupbox("C"):AddInput("CaretN", { Text = "n", Numeric = true, Default = "" })
    show(W, tab)
    local box = i.Box
    box:CaptureFocus()
    M.flush()
    box.Text = "123"
    M.flush()
    -- Typing "a" after the 2: the caret moves past it as the text changes.
    box.CursorPosition = 4
    box.Text = "12a3"
    M.flush()
    eq(box.Text, "123", "letter taken out")
    eq(box.CursorPosition, 3, "caret back after the 2")
    box:ReleaseFocus()
    finish(L)
end)

-- Speed (second pass): a config load updates dependency boxes once, and still lands every value.
test("SaveManager:Load batches dependency updates and lands every value", function()
    local L, W, SM = configWindow()
    local T, O = L.Toggles, L.Options
    T.CfgT:SetValue(true)
    O.CfgS:SetValue(55)
    O.CfgD:SetValue("C")
    check(SM:Save("batch"), "Save")
    T.CfgT:SetValue(false)
    O.CfgS:SetValue(5)
    O.CfgD:SetValue("A")
    local calls, original = 0, L.UpdateDependencyBoxes
    L.UpdateDependencyBoxes = function(self, ...)
        if not self._Batching then calls = calls + 1 end
        return original(self, ...)
    end
    check(SM:Load("batch"), "Load")
    L.UpdateDependencyBoxes = original
    eq(T.CfgT.Value, true, "toggle loaded")
    eq(O.CfgS.Value, 55, "slider loaded")
    eq(O.CfgD.Value, "C", "dropdown loaded")
    eq(calls, 1, "dependency box passes that did work during the load")
    eq(L._Batching, false, "batching ended")
    finish(L)
end)

-- Speed (second pass): a new value list keeps the rows of values it still has.
test("dropdown SetValues reuses rows for values it keeps", function()
    local L, W = fresh()
    local tab = W:AddTab("Reuse")
    local d = tab:AddLeftGroupbox("R"):AddDropdown("ReuseD", { Text = "d", Values = { "A", "B", "C" }, Default = "B" })
    show(W, tab)
    M.click(hitOf(d.Field))
    M.advance(0.3)
    local panel = popupPanel()
    local function row(value) return panel and M.find(panel, function(c, cls) return cls == "Frame" and c.Name == value end)[1] end
    local before = row("B")
    check(before, "row B exists")
    d:SetValues({ "B", "D", "A" })
    M.advance(0.2)
    eq(row("B"), before, "row B kept")
    check(row("D"), "row D made")
    eq(row("C"), nil, "row C removed")
    eq(row("B").LayoutOrder, 1, "row B moved first")
    eq(d.Value, "B", "value kept")
    finish(L)
end)

-- Speed (second pass): dragging an accent colour re-themes at most every 0.08 s, and the last lands.
test("accent changes from a picker are spaced out and the last colour lands", function()
    local L, W = fresh()
    local F = L.__test_Fable
    local count, original = 0, L.SetAccent
    L.SetAccent = function(self, c) count = count + 1 return original(self, c) end
    local last
    for i = 1, 20 do
        last = Color3.fromRGB(10 * i, 100, 200)
        F.QueueAccent(last)
        M.advance(0.01)
    end
    M.advance(0.2)
    L.SetAccent = original
    check(count <= 4, "re-themed %d times for 20 moves in 0.2 s", count)
    local accent = L:GetScheme().Accent
    check(colorNear(accent, last, 2 / 255), "last colour applied (%s vs %s)", tostring(accent), tostring(last))
    finish(L)
end)

return T
end
