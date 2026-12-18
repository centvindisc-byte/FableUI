-------------------------------------------------------------------------------------------------------
-- FableUI end-to-end tests, run by tests/run.py inside the mock Roblox runtime (tests/mock_roblox.lua).
-- Each test drives the interface the way a player would (clicks, drags, typing, key presses) and then
-- checks the library's state and the instance tree.
-------------------------------------------------------------------------------------------------------
return function(M)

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
local function hitOf(frame)
    local hit = M.childOfClass(frame, "TextButton")
    check(hit, "no hitbox (TextButton) under %s", M.fullName(frame))
    return hit
end
local function U_find(list, value)
    for index, item in ipairs(list) do if item == value then return index end end
    return nil
end
local function sortedKeys(t)
    local keys = {}
    for k in pairs(t) do table.insert(keys, k) end
    table.sort(keys)
    return keys
end

local repo = "https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/"
local S = {} -- state shared between tests

local function lib() return check(S.L, "library not loaded (an earlier test failed)") end

local function runDemo()
    local fn, err = loadstring(game:HttpGet(repo .. "examples/demo.lua"))
    check(fn, "demo.lua failed to compile: %s", tostring(err))
    fn()
    -- The join popup has its own suite (tests/gate.lua); the demo's would sit over every test here.
    local loaded = getgenv().FableLibrary
    check(loaded and loaded.JoinGate, "the demo's window has a join popup")
    loaded.JoinGate:Destroy()
    M.advance(0.6)
    M.relayout()
    local L = check(getgenv().FableLibrary, "getgenv().FableLibrary was not set by the loader")
    S.L, S.F = L, L.__test_Fable
    return L
end

-- Brings an element on screen: selects its tab, its tabbox page.
local function reveal(element)
    local L = lib()
    local container = element.Container
    check(container, "element has no container")
    while container.Parent do container = container.Parent end
    local tab = container.Tab
    if L.Window.ActiveTab ~= tab then M.click(hitOf(tab.Button)) end
    if container.Button and not container.Content.Visible then M.click(container.Button) end
    M.relayout()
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

local function findButton(text, root)
    local L = lib()
    local found = M.find(root or L.ScreenGui, function(c, cls) return cls == "TextLabel" and c.Text == text and c.Parent.Name == "Button" end)
    check(#found > 0, "no button labelled '%s'", text)
    return hitOf(found[1].Parent)
end

-- Every themed property must hold its token's colour.
local function registryMismatches()
    local F = S.F
    local bad = {}
    for inst, entry in pairs(F.Theme.Registry) do
        if inst.Parent ~= nil then
            for prop, token in pairs(entry) do
                local want = F.Theme.Tokens[token]
                local have = inst[prop]
                local ok
                if typeof(want) == "Color3" then ok = typeof(have) == "Color3" and colorNear(have, want)
                else ok = have == want end
                if not ok then
                    table.insert(bad, M.fullName(inst) .. "." .. prop .. " (" .. tostring(token) .. ")")
                end
            end
        end
    end
    table.sort(bad)
    return bad
end

local COLOR_PROPS = { "BackgroundColor3", "TextColor3", "ImageColor3", "PlaceholderColor3", "ScrollBarImageColor3", "Color" }
local function colourKey(c) return string.format("%02x%02x%02x", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)) end
-- Instances still painted in a colour that belongs only to the previous theme.
local function staleColours(oldTokens, newTokens)
    local newSet, stale = {}, {}
    for _, v in pairs(newTokens) do if typeof(v) == "Color3" then newSet[colourKey(v)] = true end end
    for k, v in pairs(oldTokens) do
        if typeof(v) == "Color3" and not newSet[colourKey(v)] and k ~= "Shadow" and k ~= "Pattern" then stale[colourKey(v)] = k end
    end
    local hits = {}
    M.eachDescendant(S.L.ScreenGui, function(inst)
        local cls = M.classOf(inst)
        for _, prop in ipairs(COLOR_PROPS) do
            local ok, value = pcall(M.prop, inst, prop)
            if ok and typeof(value) == "Color3" and stale[colourKey(value)] then
                local visible = true
                if prop == "BackgroundColor3" and M.prop(inst, "BackgroundTransparency") >= 1 then visible = false end
                if visible and M.isShown(inst) ~= false then
                    table.insert(hits, M.fullName(inst) .. "." .. prop .. " = old " .. stale[colourKey(value)])
                end
            end
        end
        if cls == "UIGradient" then
            local seq = M.prop(inst, "Color")
            if seq then
                for _, kp in ipairs(seq.Keypoints) do
                    if stale[colourKey(kp.Value)] then table.insert(hits, M.fullName(inst) .. ".Color keypoint = old " .. stale[colourKey(kp.Value)]) break end
                end
            end
        end
    end)
    table.sort(hits)
    return hits
end

local function copyTokens()
    local out = {}
    for k, v in pairs(S.F.Theme.Tokens) do out[k] = v end
    return out
end

-------------------------------------------------------------------------------------------------------
test("Library.lua compiles as Lua 5.1 (no Luau-only syntax)", function()
    for _, path in ipairs({ "Library.lua", "addons/SaveManager.lua", "addons/ThemeManager.lua", "examples/demo.lua" }) do
        local fn, err = loadstring(game:HttpGet(repo .. path))
        check(fn, "%s failed to compile: %s", path, tostring(err))
    end
end)

test("demo runs end to end in a strict environment", function()
    local L = runDemo()
    check(L.Window, "Library.Window missing")
    eq(L.Toggled, true, "Library.Toggled after AutoShow")
    check(M.isShown(L.Window.Root), "window root is not on screen")
    check(M.isShown(L.Window.Root) and L.ScreenGui.Parent == M.hiddenUI, "ScreenGui should mount in gethui()")
    check(#L.Window.TabOrder >= 4, "expected the demo's tabs, got %d", #L.Window.TabOrder)
end)

test("icons fall back cleanly when the Lucide fetch fails", function()
    local L = lib()
    local failed = false
    for _, entry in ipairs(M.httpLog) do if not entry.ok and entry.url:find("lucide", 1, true) then failed = true end end
    check(failed, "expected the Lucide HttpGet to be attempted and refused")
    check(S.F.Lucide == nil, "Fable.Lucide should be nil after a failed fetch")
    for _, tab in ipairs(L.Window.TabOrder) do
        local tile = tab.Button:FindFirstChild("Icon")
        check(tile, "tab %s has no icon tile", tab.Name)
        local letter = M.childOfClass(tile, "TextLabel")
        check(letter and letter.Text == string.upper(string.sub(tab.Name, 1, 1)), "tab %s should show its initial", tab.Name)
    end
end)

test("click every tab", function()
    local L = lib()
    for _, tab in ipairs(L.Window.TabOrder) do
        local hit = hitOf(tab.Button)
        M.hover(hit)
        M.click(hit)
        M.leave(hit)
        eq(L.Window.ActiveTab, tab, "active tab after clicking " .. tab.Name)
        check(tab.Page.Visible, "page of %s not visible", tab.Name)
        for _, other in ipairs(L.Window.TabOrder) do
            if other ~= tab then check(not other.Page.Visible, "page of %s still visible", other.Name) end
        end
        eq(L.Window._Labels.TabTitle.Text, tab.Name, "header title")
        eq(L.Window._Labels.TabDescription.Text, tab.Description or "", "header description")
    end
    L.Window:SelectTab("Main")
    eq(L.Window.ActiveTab.Name, "Main", "SelectTab")
end)

test("toggle every toggle", function()
    local L = lib()
    for _, idx in ipairs(sortedKeys(L.Toggles)) do
        local toggle = L.Toggles[idx]
        reveal(toggle)
        local hit = hitOf(toggle.Holder)
        check(M.isShown(hit), "toggle %s is not on screen", idx)
        local fired = {}
        local oldChanged = toggle.Changed
        toggle.Changed = function(v) table.insert(fired, v) end
        local before = toggle.Value
        M.hover(hit)
        M.click(hit)
        if toggle.Disabled then
            eq(toggle.Value, before, "disabled Toggles." .. idx .. " must ignore clicks")
            eq(#fired, 0, "disabled Toggles." .. idx .. " changed handler calls")
            M.leave(hit)
            toggle.Changed = oldChanged
        else
        eq(toggle.Value, not before, "Toggles." .. idx .. ".Value after click")
        eq(#fired, 1, "Toggles." .. idx .. " changed handler calls")
        eq(fired[1], not before, "Toggles." .. idx .. " changed handler value")
        if toggle.Style == "Switch" then
            local knob = toggle.Control:FindFirstChild("Knob")
            eq(knob.Position.X.Offset, toggle.Value and (toggle.Control.Size.X.Offset - knob.Size.X.Offset - 3) or 3, "knob position for " .. idx)
        end
        M.click(hit)
        M.leave(hit)
        eq(toggle.Value, before, "Toggles." .. idx .. ".Value after second click")
        toggle.Changed = oldChanged
        end
    end
    -- Side effects wired in the demo.
    reveal(L.Toggles.ShowKeybinds)
    M.click(hitOf(L.Toggles.ShowKeybinds.Holder))
    eq(L.KeybindFrame.Visible, true, "keybind list after ShowKeybinds on")
    M.click(hitOf(L.Toggles.ShowKeybinds.Holder))
    eq(L.KeybindFrame.Visible, false, "keybind list after ShowKeybinds off")
end)

test("dependency box follows its toggle", function()
    local L = lib()
    local fov = L.Options.AimFov
    reveal(L.Toggles.AimEnabled)
    eq(L.Toggles.AimEnabled.Value, false, "AimEnabled default")
    check(not M.isShown(fov.Holder), "AimFov should be hidden while AimEnabled is off")
    M.click(hitOf(L.Toggles.AimEnabled.Holder))
    check(M.isShown(fov.Holder), "AimFov should show once AimEnabled is on")
    M.click(hitOf(L.Toggles.AimEnabled.Holder))
    check(not M.isShown(fov.Holder), "AimFov should hide again")
end)

test("drag a slider", function()
    local L = lib()
    local slider = L.Options.WalkSpeed
    reveal(slider)
    eq(slider.Value, 16, "WalkSpeed default")
    local hit = hitOf(slider.Track.Parent)
    local thumb = check(slider.Track:FindFirstChild("Thumb"), "slider has no Thumb")
    local x, y, w, h = M.absRect(slider.Track)
    check(w > 0, "slider track has no width (geometry broken)")
    local cy = y + h / 2
    local fired = {}
    slider.Changed = function(v) table.insert(fired, v) end
    local function thumbX() local tx, _, tw = M.absRect(thumb) return tx + tw / 2 end
    local step = w / (slider.Max - slider.Min)
    M.press(hit, 1, x + w * 0.3, cy)
    check(math.abs(thumbX() - (x + w * 0.3)) <= step + 1, "thumb should sit under the pointer (thumb %.1f, pointer %.1f)", thumbX(), x + w * 0.3)
    local v30 = slider.Value
    M.moveMouse(x + w * 0.75, cy)
    check(slider.Value > v30, "value should grow when dragging right (%s -> %s)", tostring(v30), tostring(slider.Value))
    check(math.abs(thumbX() - (x + w * 0.75)) <= step + 1, "thumb should follow the pointer")
    M.moveMouse(x + w * 2, cy)
    eq(slider.Value, 120, "value past the end")
    M.moveMouse(x - 50, cy)
    eq(slider.Value, 0, "value before the start")
    M.moveMouse(x + w * 0.5, cy)
    eq(slider.Value, 60, "value at the centre")
    M.release(hit, 1, x + w * 0.5, cy, false)
    M.moveMouse(x + w * 0.9, cy)
    eq(slider.Value, 60, "moving after release must not change the value")
    check(#fired >= 4, "changed handler should fire on every step (got %d)", #fired)
    eq(slider.ValueBox.Text, "60 st/s", "value text")
    slider.Changed = nil
    -- A compact slider drags the same way.
    local gravity = L.Options.Gravity
    if gravity then
        local gx, gy, gw, gh = M.absRect(gravity.Track)
        M.drag(hitOf(gravity.Track.Parent), gx + gw / 2, gy + gh / 2, gx + gw * 2, gy + gh / 2)
        eq(gravity.Value, gravity.Max, "compact slider dragged past the end")
        gravity:SetValue(196.2)
    end
    slider:SetValue(16)
end)

test("slider fill flows and sparkles", function()
    local L = lib()
    local slider = L.Options.WalkSpeed
    reveal(slider)
    slider:SetValue(80)
    M.advance(0.1)
    local fill = check(slider.Track:FindFirstChild("Fill"), "slider has no Fill")
    local gradient = check(fill:FindFirstChild("Gradient"), "fill has no Gradient")
    local ui = check(M.childOfClass(gradient, "UIGradient"), "gradient frame has no UIGradient")
    local before = ui.Offset.X
    M.advance(0.4)
    check(math.abs(ui.Offset.X - before) > 1e-4, "slider gradient should flow while on screen")
    local pixels = check(fill:FindFirstChild("Pixels"), "fill has no pixel grid")
    local columns = 0
    M.eachDescendant(pixels, function(inst) if M.classOf(inst) == "Frame" and inst.Visible then columns = columns + 1 end end)
    check(columns >= 10, "pixel grid should have columns (got %d)", columns)
    local count = 0
    M.eachDescendant(slider.Track, function() count = count + 1 end)
    check(count < 150, "slider should stay under 150 instances (got %d)", count)
    slider:SetValue(16)
end)

test("type into slider value boxes", function()
    local L = lib()
    local walk = L.Options.WalkSpeed
    reveal(walk)
    M.type(walk.ValueBox, "42")
    eq(walk.Value, 42, "typed 42")
    eq(walk.ValueBox.Text, "42 st/s", "display after typing")
    M.type(walk.ValueBox, "abc")
    eq(walk.Value, 42, "non-number leaves value")
    eq(walk.ValueBox.Text, "42 st/s", "display restored after bad input")
    M.type(walk.ValueBox, "999")
    eq(walk.Value, 120, "typed value clamps to max")
    M.type(walk.ValueBox, "-5")
    eq(walk.Value, 0, "typed negative clamps to min")
    local jump = L.Options.JumpPower
    M.type(jump.ValueBox, "12.34")
    eq(jump.Value, 12.3, "rounding to one place")
    eq(jump.ValueBox.Text, "12.3", "one-place display")
    walk:SetValue(16)
    jump:SetValue(50)
end)

test("single dropdown: open and pick", function()
    local L = lib()
    local dd = L.Options.TimeOfDay
    reveal(dd)
    eq(dd.Value, "Noon", "TimeOfDay default")
    eq(L.Options.AimPart.Value, "Head", "index default (Default = 1)")
    local fired = {}
    dd.Changed = function(v) table.insert(fired, v) end
    M.click(hitOf(dd.Field))
    local panel = check(popupPanel(), "dropdown did not open a popup")
    check(M.isShown(panel), "dropdown panel not visible")
    check(panel.Size.Y.Offset > 0, "dropdown panel has no height")
    M.click(itemHit(panel, "Night"))
    eq(dd.Value, "Night", "picked value")
    check(popupPanel() == nil, "single dropdown should close after a pick")
    eq(dd.Display.Text, "Night", "display text")
    eq(#fired, 1, "changed calls")
    -- Re-picking the same value keeps it (AllowNull is off).
    M.click(hitOf(dd.Field))
    M.click(itemHit(popupPanel(), "Night"))
    eq(dd.Value, "Night", "re-pick keeps value")
    -- Clicking the field again toggles the list closed.
    M.click(hitOf(dd.Field))
    check(popupPanel() ~= nil, "reopen")
    M.click(hitOf(dd.Field))
    check(popupPanel() == nil, "second click on the field closes the list")
    dd.Changed = nil
    dd:SetValue("Noon")
end)

test("multi dropdown: pick several, click outside", function()
    local L = lib()
    local dd = L.Options.Hide
    reveal(dd)
    check(dd.Value.Clouds == true, "Hide default should contain Clouds")
    M.click(hitOf(dd.Field))
    local panel = check(popupPanel(), "multi dropdown did not open")
    M.click(itemHit(panel, "Trees"))
    M.click(itemHit(panel, "Water"))
    check(popupPanel() == panel, "multi dropdown should stay open while picking")
    check(dd.Value.Trees and dd.Value.Water and dd.Value.Clouds, "Trees, Water, Clouds should be selected")
    M.click(itemHit(panel, "Clouds"))
    check(dd.Value.Clouds == nil, "clicking a selected value should clear it")
    local active = dd:GetActiveValues()
    eq(table.concat(active, ","), "Trees,Water", "GetActiveValues")
    eq(dd.Display.Text, "Trees, Water", "display text")
    M.clickAt(1275, 715)
    check(popupPanel() == nil, "click outside should close the list")
    dd:SetValue({ "Clouds" })
end)

test("player dropdown follows players joining and leaving", function()
    local L = lib()
    local dd = L.Options.TargetPlayer
    reveal(dd)
    check(not table.find(dd.Values, "FishyTester"), "ExcludeLocalPlayer: local player should not be listed")
    local zed = M.addPlayer("Zed")
    M.flush()
    check(table.find(dd.Values, "Zed"), "new player missing from list")
    M.click(hitOf(dd.Field))
    M.click(itemHit(popupPanel(), "Zed"))
    eq(dd.Value, "Zed", "picked player")
    M.click(hitOf(dd.Field))
    M.click(itemHit(popupPanel(), "Zed"))
    eq(dd.Value, nil, "AllowNull: re-pick clears")
    M.removePlayer(zed)
    M.flush()
    check(not table.find(dd.Values, "Zed"), "player who left is still listed")
    local teams = L.Options.TargetTeam
    if teams then
        M.addTeam("Red")
        teams:Refresh()
        check(table.find(teams.Values, "Red"), "team dropdown should list Red after Refresh")
    end
end)

test("text input (Finished)", function()
    local L = lib()
    local input = L.Options.Message
    reveal(input)
    local fired = {}
    input.Changed = function(v) table.insert(fired, v) end
    M.type(input.Box, "hello", { enter = true })
    eq(input.Value, "hello", "value after Enter")
    eq(#fired, 1, "changed fires once on Enter")
    M.type(input.Box, "kept", { enter = false })
    eq(input.Value, "kept", "Finished input commits when focus is lost without Enter")
    eq(input.Box.Text, "kept", "box text kept after focus lost")
    input:SetValue("set by code")
    eq(input.Box.Text, "set by code", "SetValue updates the box")
    input.Changed = nil
    local live = L.Options.Live
    if live then
        local seen = {}
        live.Changed = function(v) table.insert(seen, v) end
        M.type(live.Box, "abc", { enter = false })
        eq(live.Value, "abc", "live input value")
        eq(table.concat(seen, "|"), "a|ab|abc", "live input fires as you type")
        live.Changed = nil
    end
    local amount = L.Options.Amount
    if amount then
        M.type(amount.Box, "12a3.4.5x678")
        eq(amount.Value, "123.45", "numeric input keeps digits and one point, MaxLength 6")
    end
end)

test("colour picker: open, hex, field, hue, alpha", function()
    local L = lib()
    local picker = L.Options.FogColor
    local label = picker.Parent
    reveal(label)
    local swatch = check(label._strip:FindFirstChild("ColorPicker"), "no swatch")
    M.click(hitOf(swatch))
    local panel = check(popupPanel(), "colour picker did not open")
    eq(panel.Name, "ColorPicker", "popup name")
    check(M.isShown(panel), "picker panel not visible")
    local hex = M.find(panel, function(_, cls) return cls == "TextBox" end)[1]
    M.type(hex, "#FF0000")
    check(colorNear(picker.Value, Color3.new(1, 0, 0)), "hex #FF0000 -> %s", tostring(picker.Value))
    check(colorNear(swatch.BackgroundColor3, Color3.new(1, 0, 0)), "swatch colour follows value")
    local fieldHit
    for _, b in ipairs(M.find(panel, function(_, cls) return cls == "TextButton" end)) do
        if b.Parent.Size.Y.Offset == 150 then fieldHit = b end
    end
    check(fieldHit, "no saturation/value field")
    local x, y, w, h = M.absRect(fieldHit.Parent)
    M.press(fieldHit, 1, x + w / 2, y + h / 2)
    M.release(fieldHit, 1, x + w / 2, y + h / 2, false)
    check(colorNear(picker.Value, Color3.fromHSV(0, 0.5, 0.5)), "field centre -> %s", tostring(picker.Value))
    local hueHit = hitOf(panel:FindFirstChild("Hue"))
    x, y, w, h = M.absRect(hueHit.Parent)
    M.drag(hueHit, x, y + h / 2, x + w / 2, y + h / 2)
    check(near(picker.Hue, 0.5, 0.01), "hue after drag: %s", tostring(picker.Hue))
    M.click(hitOf(swatch))
    check(popupPanel() == nil, "second swatch click closes")
    picker:SetValueRGB(Color3.fromRGB(0, 255, 0))
    check(colorNear(picker.Value, Color3.new(0, 1, 0)), "SetValueRGB")

    local esp = L.Options.EspTracerColor or L.Options.EspColor
    reveal(esp.Parent)
    check(esp.HasAlpha, "a colour picker given Transparency should have an alpha bar")
    local espSwatch = esp.Parent._strip:FindFirstChild("ColorPicker")
    M.click(hitOf(espSwatch))
    local espPanel = check(popupPanel(), "EspColor did not open")
    local alphaHit = hitOf(check(espPanel:FindFirstChild("Alpha"), "no alpha bar"))
    x, y, w, h = M.absRect(alphaHit.Parent)
    M.drag(alphaHit, x, y + h / 2, x + w / 2, y + h / 2)
    eq(esp.Transparency, 0.5, "transparency after alpha drag")
    eq(espSwatch.BackgroundTransparency, 0.5, "swatch transparency")
    M.clickAt(1275, 715)
    check(popupPanel() == nil, "click outside closes the picker")
end)

test("key picker: rebind, toggle, modes", function()
    local L = lib()
    local picker = L.Options.SpeedKey
    local toggle = L.Toggles.Speed
    reveal(toggle)
    eq(picker.Value, "F", "SpeedKey default")
    local before = toggle.Value
    M.tapKey("F")
    eq(toggle.Value, not before, "pressing F toggles Speed (SyncToggleState)")
    eq(picker.Toggled, toggle.Value, "picker state follows toggle")
    M.tapKey("F")
    eq(toggle.Value, before, "pressing F again")
    local chip = check(toggle._strip:FindFirstChild("KeyPicker"), "no key chip")
    local chipLabel = M.childOfClass(chip, "TextLabel")
    M.click(hitOf(chip))
    eq(chipLabel.Text, "···", "chip shows listening state")
    M.tapKey("G")
    eq(picker.Value, "G", "rebound to G")
    eq(chipLabel.Text, "G", "chip label after rebind")
    M.tapKey("F")
    eq(toggle.Value, before, "old key F no longer toggles")
    M.tapKey("G")
    eq(toggle.Value, not before, "new key G toggles")
    M.tapKey("G")
    -- Escape cancels a rebind.
    M.click(hitOf(chip))
    M.tapKey("Escape")
    eq(picker.Value, "G", "Escape keeps the old key")
    -- Mode menu.
    M.rightClick(hitOf(chip))
    local menu = check(popupPanel(), "right click should open the mode menu")
    eq(menu.Name, "KeyModes", "mode menu")
    M.click(hitOf(menu:FindFirstChild("Hold")))
    eq(picker.Mode, "Hold", "mode after picking Hold")
    check(popupPanel() == nil, "mode menu closes after a pick")
    M.keyDown("G")
    eq(picker:GetState(), true, "Hold: state while held")
    M.keyUp("G")
    eq(picker:GetState(), false, "Hold: state after release")
    picker:SetValue({ "G", "Always" })
    eq(picker:GetState(), true, "Always mode")
    picker:SetValue({ "F", "Toggle" })
    -- Backspace clears.
    M.click(hitOf(chip))
    M.tapKey("Backspace")
    eq(picker.Value, "None", "Backspace unbinds")
    picker:SetValue({ "F", "Toggle" })
    eq(picker.Value, "F", "restored")
    -- A Hold picker on the right mouse button (demo: AimKey).
    local aim = L.Options.AimKey
    if aim then
        local held = {}
        local oldCb = aim.Callback
        aim.Callback = function(v) table.insert(held, v) if oldCb then oldCb(v) end end
        M.mouseDown(2)
        eq(aim:GetState(), true, "AimKey held")
        M.mouseUp(2)
        eq(aim:GetState(), false, "AimKey released")
        eq(table.concat({ tostring(held[1]), tostring(held[2]) }, ","), "true,false", "Hold callback on press and release")
        aim.Callback = oldCb
    end
    -- Keybind list shows bound keys.
    L.KeybindFrame.Visible = true
    L:UpdateKeybindFrame()
    check(picker._listRow.Visible, "SpeedKey should be listed in the keybind panel")
    L.KeybindFrame.Visible = false
end)

test("key picker: stray click cancels, MB1 bind, mode reset, Hold clicks", function()
    local L = lib()
    local picker = L.Options.SpeedKey
    local toggle = L.Toggles.Speed
    reveal(toggle)
    local chip = check(toggle._strip:FindFirstChild("KeyPicker"), "no key chip")
    local chipLabel = M.childOfClass(chip, "TextLabel")
    local before = picker.Value
    M.click(hitOf(chip))
    eq(chipLabel.Text, "···", "listening")
    M.clickAt(1275, 715)
    eq(picker.Value, before, "a stray click elsewhere keeps the key")
    eq(chipLabel.Text, before, "a stray click elsewhere stops listening")
    M.click(hitOf(chip))
    M.advance(0.3)
    local value = toggle.Value
    M.click(hitOf(chip))
    eq(picker.Value, "MB1", "a deliberate click on the chip binds MB1")
    eq(chipLabel.Text, "MB1", "chip shows MB1, not listening again")
    eq(toggle.Value, value, "binding MB1 does not fire the bind")
    picker:SetValue({ before, "Toggle" })
    local aim = L.Options.AimKey
    if aim then
        local oldKey, oldMode, oldClicked = aim.Value, aim.Mode, aim.Clicked
        aim:SetValue({ "K", "Toggle" })
        M.tapKey("K")
        eq(aim.Toggled, true, "toggle mode flips Toggled")
        aim:SetValue({ "K", "Hold" })
        eq(aim.Toggled, false, "changing the mode resets Toggled")
        local clicks = {}
        aim.Clicked = function(v) table.insert(clicks, tostring(v)) end
        M.keyDown("K")
        M.keyUp("K")
        eq(table.concat(clicks, ","), "true,false", "Hold: Clicked gets true then false")
        aim.Clicked = oldClicked
        aim:SetValue({ oldKey, oldMode })
    end
end)

test("brand corner, footer discord line and the game name marquee", function()
    local L = lib()
    local W = L.Window
    local labels = W._Labels
    eq(labels.BrandDiscord.Text, "discord.gg/fablehub", "discord line under the logo")
    eq(labels.Footer.Text, "discord.gg/fablehub", "footer second line")
    check(labels.BrandDiscord.Visible and labels.Footer.Visible, "discord lines shown")
    W:SetFooter("FableUI v1 · Fishy Studios")
    eq(labels.Footer.Text, "discord.gg/fablehub", "SetFooter keeps the discord line")
    W:SetDiscord(false)
    check(not labels.BrandDiscord.Visible and not labels.Footer.Visible, "Discord = false hides both lines")
    W:SetDiscord("discord.gg/fablehub")
    check(labels.BrandDiscord.Visible and labels.Footer.Visible, "discord lines back")
    -- The window shadow sits behind the window, not inside it.
    local shadow = S.F.Shadows[W.Root]
    check(shadow and shadow.Parent == S.F.WindowLayer, "window shadow is a sibling in the window layer")
    for _, child in ipairs(W.Root:GetChildren()) do
        check(child ~= shadow and not (child:IsA("ImageLabel") and child.ScaleType == Enum.ScaleType.Slice), "no shadow inside the window root")
    end
    -- A long game name glides to its end and back instead of being cut off.
    local name = labels.GameName
    W:_SetGameName("[5x WEEKEND] Farm Eggs Simulator: Golden Hatchery Update")
    eq(name.Position.X.Offset, 0, "long name starts at rest")
    M.advance(4)
    check(name.Position.X.Offset < 0, "long name scrolls (offset %s)", tostring(name.Position.X.Offset))
    W:_SetGameName("Roblox")
    M.advance(4)
    eq(name.Position.X.Offset, 0, "short name stays still")
    W:SetFooter("")
end)

test("menu keybind hides and shows the window", function()
    local L = lib()
    eq(L.ToggleKeybind, L.Options.MenuKeybind, "ToggleKeybind swapped for the MenuKeybind picker")
    M.tapKey("RightControl")
    eq(L.Toggled, false, "Toggled after RightControl")
    M.advance(0.5)
    eq(L.Window.Root.Visible, false, "root hidden after the close tween")
    M.tapKey("RightControl")
    eq(L.Toggled, true, "Toggled after second RightControl")
    M.advance(0.5)
    eq(L.Window.Root.Visible, true, "root visible again")
    -- Typing in a text box must not toggle the menu.
    reveal(L.Options.Message)
    L.Options.Message.Box:CaptureFocus()
    M.tapKey("RightControl")
    eq(L.Toggled, true, "keybind ignored while a TextBox has focus")
    L.Options.Message.Box:ReleaseFocus()
    M.flush()
    -- The minimise button.
    local controls = L.Window._Labels.TabTitle.Parent
    local closeHit
    for _, b in ipairs(M.find(controls, function(_, cls) return cls == "TextButton" end)) do
        if b.Parent.Size.X.Offset == 30 and b.Parent.Size.Y.Offset == 30 then closeHit = b end
    end
    if closeHit then
        M.click(closeHit)
        M.advance(0.6)
        eq(L.Window.Minimized, true, "minimise button minimises")
        eq(L.Window.Root.Visible, false, "window hidden while minimised")
        check(M.isShown(L.Window.Pill), "pill shown after minimising")
        check(L.Window.Pill:FindFirstChild("FableMorph") == nil and S.F.WindowLayer:FindFirstChild("FableMorph") == nil, "morph capsule cleaned up")
        -- The menu key hides and shows the pill while minimised.
        M.tapKey("RightControl")
        M.advance(0.5)
        check(not M.isShown(L.Window.Pill), "menu key hides the pill")
        M.tapKey("RightControl")
        M.advance(0.5)
        check(M.isShown(L.Window.Pill), "menu key shows the pill again")
        eq(L.Window.Root.Visible, false, "window stays folded while the pill shows")
        -- Clicking the pill restores the window where it was.
        local before = L.Window.Root.Position
        M.click(L.Window._PillHit)
        M.advance(0.6)
        eq(L.Window.Minimized, false, "pill click restores")
        eq(L.Window.Root.Visible, true, "window visible after restore")
        check(not L.Window.Pill.Visible, "pill hidden after restore")
        eq(L.Window.Root.Position, before, "window keeps its position")
        L.Window:Minimize()
        L.Window:Restore()
        M.advance(0.6)
        eq(L.Window.Root.Visible, true, "Minimize then Restore leaves the window open")
    else
        M.note("menu keybind test: could not identify the minimise button (window header redesigned?)")
    end
end)

test("minimise pill: gradient fill, lettering, search and hide buttons", function()
    local L = lib()
    local W = L.Window
    W:Minimize()
    M.advance(0.8)
    check(M.isShown(W.Pill), "pill shown after minimising")
    check(W.Pill:FindFirstChild("Ping", true) == nil and W.Pill:FindFirstChild("PingLabel", true) == nil, "ping removed from the pill")
    eq(W._PillLabel.Text, "discord.gg/fablehub", "pill text after the chip")
    eq(W._PillChip.ChipLabel.Text, "KEYLESS", "lead text")
    eq(W._PillChip.BackgroundTransparency, 1, "no badge behind the lead text")
    check(W._PillChip:FindFirstChildOfClass("UIStroke") == nil, "no badge outline")
    for _, name in ipairs({ "Search", "Hide" }) do
        local face = W._PillButtons[name].Face
        eq(face.BackgroundTransparency, 1, name .. " icon has no background")
        check(face:FindFirstChildOfClass("UIStroke") == nil, name .. " icon has no outline")
    end
    check(W._PillLabel:FindFirstChildOfClass("UIGradient"), "pill lettering has its tint")
    check(W._PillLabel.Parent:FindFirstChild("PillLabelShadow"), "pill lettering has its shadow")
    local buttons = W._PillButtons
    check(buttons and buttons.Search and buttons.Hide, "pill has search and hide buttons")
    check(M.isShown(buttons.Search.Hit) and M.isShown(buttons.Hide.Hit), "pill buttons on screen")
    -- Sibling ZIndex: the buttons' column must sit above the pill's own click area, or Roblox would
    -- send every click on them to the pill (restore) instead.
    local actions = buttons.Hide.Face.Parent
    eq(actions.Parent, W._PillHit.Parent, "buttons' column and the pill's click area are siblings")
    check(actions.ZIndex > W._PillHit.ZIndex, "pill buttons above the pill's click area (%d vs %d)", actions.ZIndex, W._PillHit.ZIndex)
    local fill = W._PillFill
    check(fill and fill.Name == "Fill", "pill has a gradient fill")
    check(fill and fill:FindFirstChild("Gradient") and fill:FindFirstChild("Pixels"), "pill gradient and pixel layers exist")
    if fill and fill:FindFirstChild("Gradient") then
        local g = fill.Gradient:FindFirstChildOfClass("UIGradient")
        local o1 = g.Offset.X
        M.advance(0.4)
        check(g.Offset.X ~= o1, "pill gradient flows while shown")
        eq(fill.Gradient.Size.X.Offset, W.Pill.Size.X.Offset * 2, "pill gradient is twice the pill width")
    end
    eq(W.Pill.Size.X.Offset % 2, 0, "pill width is even (whole-pixel edges)")
    -- The shadow is drawn from the capsule's own shape: rounded layers, each a true capsule (radius =
    -- half its height), larger and fainter outward, and no 9-slice image left showing.
    for _, child in ipairs(W.Pill:GetChildren()) do
        if child:IsA("ImageLabel") and child.ScaleType == Enum.ScaleType.Slice then
            check(not child.Visible, "no 9-slice image shadow under the pill")
        end
    end
    local layers = {}
    for _, child in ipairs(W.Pill:GetChildren()) do
        if child.Name == "ShadowLayer" then table.insert(layers, child) end
    end
    check(#layers >= 3, "pill has its layered shadow (%d layers)", #layers)
    local lastSize, lastT = 0, -1
    for _, layer in ipairs(layers) do
        local _, _, _, h = M.absRect(layer)
        eq(layer:FindFirstChildOfClass("UICorner").CornerRadius.Offset, h / 2, "shadow layer is a capsule")
        check(h > lastSize and layer.BackgroundTransparency > lastT, "shadow layers grow and fade outward")
        check(layer.BackgroundTransparency > 0.85 and layer.BackgroundTransparency < 1, "shadow layer is faint (%s)", tostring(layer.BackgroundTransparency))
        lastSize, lastT = h, layer.BackgroundTransparency
    end
    local before = W.Pill.Size.X.Offset
    W:SetPillText("Hi")
    check(W.Pill.Size.X.Offset < before, "pill narrows for shorter text")
    check(not W._PillChip.Visible, "no chip without a '|'")
    W:SetPillText("KEYLESS | discord.gg/fablehub")
    eq(W.Pill.Size.X.Offset, before, "pill width back to default")

    -- Hide: the pill slides shut toward its left end, then disappears; the menu key brings it back.
    local x0 = M.absRect(W.Pill)
    M.click(buttons.Hide.Hit)
    eq(L.Toggled, false, "hide button hides the interface")
    eq(W.Minimized, true, "still minimised after hiding the pill")
    -- (The mock jumps a tween to its goal at once and completes it after its duration, so mid-slide the
    -- pill already has the knob's width; Roblox eases it there.)
    M.advance(0.2)
    local mx, _, mw = M.absRect(W.Pill)
    check(W.Pill.Visible and mw == 44, "pill mid-slide narrows to the knob (%s)", tostring(mw))
    eq(W.Pill.AnchorPoint.X, 0, "slides about its left end")
    check(math.abs(mx - x0) <= 1, "the left end stays put while it slides shut (%s vs %s)", tostring(mx), tostring(x0))
    M.advance(0.6)
    check(not W.Pill.Visible, "pill gone after sliding shut")
    eq(W.Pill.AnchorPoint, Vector2.new(0.5, 0.5), "pill back on its centre anchor")
    M.tapKey("RightControl")
    M.advance(0.04)
    local sx, _, sw = M.absRect(W.Pill)
    check(W.Pill.Visible and sw == 44, "pill opens from the knob (%s)", tostring(sw))
    eq(sx, x0, "the knob appears at the pill's left end")
    eq(W.Pill.AnchorPoint.X, 0, "slides open about its left end")
    M.advance(0.8)
    local ox, _, fw = M.absRect(W.Pill)
    eq(fw, before, "pill back to full width")
    eq(ox, x0, "pill back where it was")
    eq(W.Pill.AnchorPoint, Vector2.new(0.5, 0.5), "centre anchor after opening")
    eq(W._PillChip.ChipLabel.TextTransparency, 0, "pill lead text shown after opening")
    eq(W._PillLabel.TextTransparency, 0.12, "pill text shown (a shade softer) after opening")

    -- Hide mid-open and open mid-hide settle cleanly.
    M.click(buttons.Hide.Hit) M.advance(0.05) M.tapKey("RightControl") M.advance(0.05)
    M.tapKey("RightControl") M.advance(0.05) M.tapKey("RightControl")
    M.advance(1)
    check(W.Pill.Visible and L.Toggled, "pill shown after a hide/show burst")
    eq(M.absRect(W.Pill), x0, "pill in place after the burst")
    local _, _, bw = M.absRect(W.Pill)
    eq(bw, before, "pill full width after the burst")

    -- Search: restores the window and puts the cursor in its search box.
    M.click(buttons.Search.Hit)
    M.advance(1)
    eq(W.Minimized, false, "search button restores the window")
    eq(W.Root.Visible, true, "window back after search")
    eq(M.focusedBox(), W.SearchBox, "search box focused")
    W.SearchBox:ReleaseFocus()
    M.flush()
    check(not W.Pill.Visible, "pill hidden after restore")
end)

test("liquid glass: translucent fill, blur only while open, SetGlass", function()
    local L = lib()
    local W = L.Window
    local Lighting = game:GetService("Lighting")
    local G = W._Glass
    if not G then M.note("glass test skipped: no glass") return end
    check(G.Enabled, "glass on by default")
    check(G.Fill.Enabled and G.Fill.Transparency, "window fill has the glass gradient")
    local kp = G.Fill.Transparency.Keypoints
    check(kp[1].Value < kp[#kp].Value, "sidebar more solid than the content")
    check(kp[#kp].Value > 0.05 and kp[#kp].Value < 0.3, "content glass is subtle, got " .. tostring(kp[#kp].Value))
    L:Toggle(false)
    M.advance(0.6)
    check(Lighting:FindFirstChild("FableUIBlur") == nil, "blur removed when the window hides")
    L:Toggle(true)
    M.advance(0.6)
    local blur = Lighting:FindFirstChild("FableUIBlur")
    check(blur and blur.Size > 5 and blur.Size <= 16, "subtle blur while open")
    W:Minimize()
    M.advance(0.8)
    check(Lighting:FindFirstChild("FableUIBlur") == nil, "blur removed while minimised")
    W:Restore()
    M.advance(0.8)
    check(Lighting:FindFirstChild("FableUIBlur") ~= nil, "blur back after restore")
    L:SetGlass(false)
    M.advance(0.4)
    check(not G.Fill.Enabled, "SetGlass(false) makes the window solid")
    check(Lighting:FindFirstChild("FableUIBlur") == nil, "SetGlass(false) removes the blur")
    L:SetTheme("Paper")
    M.advance(0.4)
    L:SetGlass(true)
    M.advance(0.4)
    check(G.Fill.Enabled and Lighting:FindFirstChild("FableUIBlur") ~= nil, "glass back on (Paper theme)")
    L:SetTheme("Fable")
    M.advance(0.4)
    eq(W.Root.BackgroundTransparency, 0, "fill transparency stays on the gradient")
end)

test("window open/close motion settles exactly at rest", function()
    local L = lib()
    local W = L.Window
    local rest = W.Root.Position
    local sidebarPos = W.Sidebar.Position
    L:Toggle(false)
    M.advance(0.05)
    L:Toggle(true)
    M.advance(0.02)
    L:Toggle(false)
    M.advance(0.5)
    eq(W.Root.Visible, false, "window hidden after close")
    L:Toggle(true)
    M.advance(0.6)
    eq(W.Root.Visible, true, "window shown after open")
    eq(W.Root.Position, rest, "window back at its resting position")
    eq(W.Sidebar.Position, sidebarPos, "contents back in place")
    eq(W._PopScale.Scale, 1, "scale back to 1")
    eq(W.Root.BackgroundTransparency, 0, "window fill opaque again")
end)

-- Walks every GuiObject under the ScreenGui and fails on anything visible and opaque that floats where
-- nothing should be: outside the window (apart from the surfaces meant to float), under Roblox's top bar,
-- spanning the screen like a strip, or a cover / morph capsule left behind after its animation.
-- Rectangles honour UIPadding and clipping ancestors (the mock's own geometry ignores padding).
local function strayCheck(label)
    local L, F = lib(), S.F
    -- The mock fires AbsolutePosition signals only when relayout sees a change, and its tweens jump
    -- straight to their goal, so a motion that ends where it started never re-syncs the shadow. Roblox
    -- lays out every frame of the motion; a 1 px nudge and back stands in for that.
    local rest = L.Window.Root.Position
    L.Window.Root.Position = rest + UDim2.fromOffset(1, 1)
    M.relayout()
    L.Window.Root.Position = rest
    M.relayout()
    local viewport = workspace.CurrentCamera.ViewportSize
    local inset = F.TopInset()
    local root = L.Window.Root
    local rects = {}
    local function rectOf(obj)
        if rects[obj] then return rects[obj] end
        local parent = obj.Parent
        local px, py, pw, ph = 0, 0, viewport.X, viewport.Y
        local cx0, cy0, cx1, cy1 = -1e9, -1e9, 1e9, 1e9
        if parent and parent:IsA("GuiObject") then
            local pr = rectOf(parent)
            px, py, pw, ph = pr.x, pr.y, pr.w, pr.h
            cx0, cy0, cx1, cy1 = pr.cx0, pr.cy0, pr.cx1, pr.cy1
            if parent.ClipsDescendants or parent:IsA("ScrollingFrame") then
                cx0, cy0 = math.max(cx0, pr.x), math.max(cy0, pr.y)
                cx1, cy1 = math.min(cx1, pr.x + pr.w), math.min(cy1, pr.y + pr.h)
            end
            if parent:IsA("ScrollingFrame") then
                px, py = px - parent.CanvasPosition.X, py - parent.CanvasPosition.Y
            end
            local pad = parent:FindFirstChildOfClass("UIPadding")
            if pad then
                px, py = px + pad.PaddingLeft.Offset, py + pad.PaddingTop.Offset
                pw = pw - pad.PaddingLeft.Offset - pad.PaddingRight.Offset
                ph = ph - pad.PaddingTop.Offset - pad.PaddingBottom.Offset
            end
        elseif parent and parent:IsA("LayerCollector") == false then
            local _, _, w, h = M.absRect(obj)
            px, py, pw, ph = 0, 0, w, h
        end
        local size, pos, anchor = obj.Size, obj.Position, obj.AnchorPoint
        local w = pw * size.X.Scale + size.X.Offset
        local h = ph * size.Y.Scale + size.Y.Offset
        local x = px + pw * pos.X.Scale + pos.X.Offset - anchor.X * w
        local y = py + ph * pos.Y.Scale + pos.Y.Offset - anchor.Y * h
        local r = { x = x, y = y, w = w, h = h, cx0 = cx0, cy0 = cy0, cx1 = cx1, cy1 = cy1 }
        rects[obj] = r
        return r
    end
    local function visibleRect(obj)
        local r = rectOf(obj)
        local x0, y0 = math.max(r.x, r.cx0), math.max(r.y, r.cy0)
        local x1, y1 = math.min(r.x + r.w, r.cx1), math.min(r.y + r.h, r.cy1)
        if x1 - x0 < 0.5 or y1 - y0 < 0.5 then return nil end
        return x0, y0, x1, y1
    end
    local function opaque(g)
        local cls = M.classOf(g)
        if cls == "CanvasGroup" and g.GroupTransparency >= 0.99 then return false end
        if g.BackgroundTransparency < 0.99 then return true end
        if (cls == "ImageLabel" or cls == "ImageButton") and g.Image ~= "" and g.ImageTransparency < 0.99 then return true end
        return false
    end
    local function under(g, ancestor) return g == ancestor or g:IsDescendantOf(ancestor) end
    -- Nothing that grouped transparency hides (a faded CanvasGroup) is drawn.
    local function hiddenByGroup(g)
        local node = g.Parent
        while node and node:IsA("GuiObject") do
            if node:IsA("CanvasGroup") and node.GroupTransparency >= 0.99 then return true end
            node = node.Parent
        end
        return false
    end
    local rr = rectOf(root)
    local windowShadow = F.Shadows[root]
    local problems = {}
    local function bad(g, why, x0, y0, x1, y1)
        table.insert(problems, string.format("%s %s [%d,%d .. %d,%d]: %s", M.classOf(g), M.fullName(g), x0, y0, x1, y1, why))
    end
    for _, g in ipairs(M.find(L.ScreenGui, function(c) return c:IsA("GuiObject") end)) do
        if M.isShown(g) and opaque(g) and not hiddenByGroup(g) then
            local x0, y0, x1, y1 = visibleRect(g)
            if x0 then
                if x1 - x0 >= viewport.X * 0.8 then bad(g, "spans the screen", x0, y0, x1, y1) end
                if under(g, F.WindowLayer) then
                    if under(g, root) then
                        if x0 < rr.x - 1 or y0 < rr.y - 1 or x1 > rr.x + rr.w + 1 or y1 > rr.y + rr.h + 1 then
                            bad(g, "outside the window", x0, y0, x1, y1)
                        end
                    elseif g == windowShadow then
                        -- The window's shadow hugs it: at most 20 px of it above the window, 30 at the sides.
                        if y0 < rr.y - 21 or x0 < rr.x - 31 or x1 > rr.x + rr.w + 31 then
                            bad(g, "window shadow reaches too far out", x0, y0, x1, y1)
                        end
                    elseif under(g, L.Window.Pill) then
                        if not L.Window.Minimized then bad(g, "pill shown while the window is open", x0, y0, x1, y1) end
                        -- Placed automatically the pill stays below the top bar; dragged, it may go anywhere.
                        if g.Name ~= "ImageLabel" and y0 < inset and not S.pillDragged then bad(g, "pill under the top bar", x0, y0, x1, y1) end
                    else
                        bad(g, "stray surface in the window layer (a morph capsule left behind?)", x0, y0, x1, y1)
                    end
                elseif under(g, F.OverlayLayer) or under(g, F.NotifyLayer) then
                    -- Floating surfaces (watermark, keybind list, popups, tooltip, toasts) stay below the
                    -- top bar; only their soft shadows may reach into it.
                    local isShadow = M.classOf(g) == "ImageLabel" and g.ScaleType == Enum.ScaleType.Slice
                    if not isShadow and y0 < inset - 0.5 then bad(g, "under Roblox's top bar", x0, y0, x1, y1) end
                    if isShadow and y1 <= inset then bad(g, "shadow entirely under the top bar", x0, y0, x1, y1) end
                else
                    bad(g, "outside every layer", x0, y0, x1, y1)
                end
            end
        end
        -- Covers rest hidden once their fade is over.
        if g.Name == "Veil" and M.isShown(g) and g.BackgroundTransparency < 0.99 then
            bad(g, "veil left covering its box", 0, 0, 0, 0)
        end
    end
    check(F.WindowLayer:FindFirstChild("FableMorph") == nil, "%s: morph capsule left in the window layer", label)
    for _, child in ipairs(root:GetChildren()) do
        if child:IsA("GuiObject") then
            check(math.abs(child.Position.Y.Offset) < 5000, "%s: %s still moved out of view", label, child.Name)
        end
    end
    if windowShadow then
        eq(windowShadow.Visible, root.Visible, label .. ": window shadow visibility follows the window")
    end
    check(#problems == 0, "%s: %d stray surface(s):\n  %s", label, #problems, table.concat(problems, "\n  "))
end

-- Advances frame by frame with a layout pass each frame, as Roblox does, so trackers driven by
-- AbsolutePosition / AbsoluteSize signals (the window shadow) follow every step of a motion.
local function settle(seconds)
    local frames = math.max(1, math.floor(seconds * 60 + 0.5))
    for _ = 1, frames do
        M.advance(1 / 60)
        M.relayout()
    end
end

test("no stray or leftover surfaces around the window (open, tabs, popups, minimise, toggle)", function()
    local L, F = lib(), S.F
    local W = L.Window
    check(F.TopInset() > 0, "the mock reports a top bar inset")
    settle(0.6)
    strayCheck("open")
    -- The tooltip hugs its text instead of keeping Roblox's default 100 x 100 frame size.
    eq(F.Tooltip.Frame.Size, UDim2.fromOffset(0, 0), "tooltip base size")
    for _, tab in ipairs(W.TabOrder) do
        W:SelectTab(tab.Name)
        settle(0.5)
        strayCheck("tab " .. tab.Name)
    end
    -- Popups: a dropdown list, a colour picker and a key picker's mode menu, open and then closed.
    local dd = L.Options.TimeOfDay
    reveal(dd)
    M.click(hitOf(dd.Field))
    settle(0.3)
    check(popupPanel(), "dropdown opened")
    strayCheck("dropdown open")
    M.click(hitOf(dd.Field))
    settle(0.3)
    strayCheck("dropdown closed")
    local label = L.Options.FogColor.Parent
    reveal(label)
    M.click(hitOf(label._strip:FindFirstChild("ColorPicker")))
    settle(0.3)
    check(popupPanel(), "colour picker opened")
    strayCheck("colour picker open")
    S.F.Popup.Close()
    settle(0.3)
    strayCheck("colour picker closed")
    local toggle = L.Toggles.Speed
    reveal(toggle)
    M.rightClick(hitOf(toggle._strip:FindFirstChild("KeyPicker")))
    settle(0.3)
    check(popupPanel(), "mode menu opened")
    strayCheck("mode menu open")
    S.F.Popup.Close()
    settle(0.3)
    strayCheck("mode menu closed")
    -- A tooltip.
    local hit = W._PillHit
    local minimiseHit
    for _, b in ipairs(M.find(W.Root, function(_, cls) return cls == "TextButton" end)) do
        if b.Parent.Size.X.Offset == 30 and b.Parent.Size.Y.Offset == 30 then minimiseHit = b end
    end
    if minimiseHit then
        M.hover(minimiseHit)
        settle(0.5)
        check(F.Tooltip.Frame.Visible, "minimise tooltip shows")
        strayCheck("tooltip")
        M.leave(minimiseHit)
        settle(0.1)
    end
    -- Minimise (the pill lands below the top bar), then drag it into the top-left corner: it goes all
    -- the way, flush with both edges. Restore.
    W:Minimize()
    settle(0.8)
    strayCheck("minimised")
    local x, y = M.center(W._PillHit)
    M.drag(W._PillHit, x, y, 0, 0, 4)
    settle(0.3)
    S.pillDragged = true
    local px, py = M.absRect(W.Pill)
    eq(px, 0, "pill dragged to the corner: left edge")
    eq(py, 0, "pill dragged to the corner: top edge")
    strayCheck("pill dragged to the top")
    W:Restore()
    settle(0.8)
    strayCheck("restored")
    check(not hit.Parent or not M.isShown(hit), "pill gone after restore")
    -- Menu key: close and open again, then a quick close/open/close/open burst.
    L:Toggle(false)
    settle(0.6)
    strayCheck("closed")
    L:Toggle(true)
    settle(0.6)
    strayCheck("reopened")
    L:Toggle(false) settle(0.03) L:Toggle(true) settle(0.02) L:Toggle(false) settle(0.04) L:Toggle(true)
    settle(0.8)
    strayCheck("after a toggle burst")
    W:Minimize() settle(0.05) W:Restore() settle(0.05) W:Minimize() settle(0.02) W:Restore()
    settle(1)
    strayCheck("after a minimise burst")
end)

test("notifications", function()
    local L = lib()
    local note = check(L:Notify({ Title = "Hello", Description = "World", Time = 2 }), "Notify returned nothing")
    check(note.Holder.Parent == S.F.NotifyStack, "toast not in the notify stack")
    M.advance(0.5)
    check(not M.isDestroyed(note.Holder), "toast gone too early")
    M.advance(2.5)
    check(M.isDestroyed(note.Holder), "toast should be destroyed after its time")
    local plain = L:Notify("plain text", 1)
    check(plain, "Notify(text, time)")
    local anchor = Instance.new("Folder")
    local pinned = L:Notify({ Description = "pinned", Time = anchor })
    M.advance(10)
    check(not M.isDestroyed(pinned.Holder), "instance-timed toast closed early")
    anchor:Destroy()
    M.advance(1)
    check(M.isDestroyed(pinned.Holder), "instance-timed toast should close when its instance is destroyed")
    L:Notify({ Description = "with sound", SoundId = 12345, Time = 1 })
    L:SetNotifySide("Left")
    L:Notify({ Description = "left side", Time = 1 })
    L:SetNotifySide("Right")
    M.advance(5)
end)

test("search filters the active tab", function()
    local L = lib()
    L.Window:SelectTab("Main")
    M.flush()
    local box = L.Window.SearchBox
    M.type(box, "jump", { enter = false, keepFocus = true })
    check(L.Options.JumpPower.Holder.Visible, "Jump power should match 'jump'")
    check(L.Toggles.InfJump.Holder.Visible, "Infinite jump should match 'jump'")
    check(not L.Options.WalkSpeed.Holder.Visible, "Walk speed should be filtered out")
    local world = check(L.Window.ActiveTab.Groupboxes.Actions, "Main tab has no Actions groupbox")
    check(not world.Frame.Visible, "Actions groupbox should be hidden (no matches)")
    M.type(box, "", { keepFocus = true })
    box:ReleaseFocus()
    M.flush()
    check(L.Options.WalkSpeed.Holder.Visible, "cleared search shows everything")
    check(world.Frame.Visible, "cleared search shows the Actions groupbox")
end)

test("SaveManager: save and load round trip through the demo's config UI", function()
    local L = lib()
    local O, Tg = L.Options, L.Toggles
    reveal(O.SaveManager_ConfigName)
    M.type(O.SaveManager_ConfigName.Box, "alpha")
    eq(O.SaveManager_ConfigName.Value, "alpha", "config name")

    local function setA()
        Tg.EspBoxes:SetValue(false)
        Tg.InfJump:SetValue(true)
        O.WalkSpeed:SetValue(77)
        O.AimSmooth:SetValue(0.8)
        O.TimeOfDay:SetValue("Evening")
        O.Hide:SetValue({ Grass = true, Water = true })
        O.Message:SetValue("saved text")
        O.FogColor:SetValueRGB(Color3.fromRGB(255, 0, 0))
        O.EspTracerColor:SetValue(Color3.fromRGB(0, 0, 255), 0.3)
        O.Mode:SetValue("Rage")
        O.Amount:SetValue("42")
        O.SpeedKey:SetValue({ "K", "Hold" })
        O.AimPart:SetValue("Torso")
    end
    local function checkA(stage)
        eq(Tg.EspBoxes.Value, false, stage .. " EspBoxes")
        eq(Tg.InfJump.Value, true, stage .. " InfJump")
        eq(O.WalkSpeed.Value, 77, stage .. " WalkSpeed")
        eq(O.AimSmooth.Value, 0.8, stage .. " AimSmooth")
        eq(O.TimeOfDay.Value, "Evening", stage .. " TimeOfDay")
        check(O.Hide.Value.Grass and O.Hide.Value.Water and not O.Hide.Value.Clouds and not O.Hide.Value.Trees, stage .. " Hide set")
        eq(O.Message.Value, "saved text", stage .. " Message")
        check(colorNear(O.FogColor.Value, Color3.new(1, 0, 0)), stage .. " FogColor %s", tostring(O.FogColor.Value))
        check(colorNear(O.EspTracerColor.Value, Color3.new(0, 0, 1)), stage .. " EspTracerColor")
        check(near(O.EspTracerColor.Transparency, 0.3), stage .. " EspTracerColor transparency %s", tostring(O.EspTracerColor.Transparency))
        eq(O.Mode.Value, "Rage", stage .. " Mode")
        eq(O.Amount.Value, "42", stage .. " Amount")
        eq(O.SpeedKey.Value, "K", stage .. " SpeedKey key")
        eq(O.SpeedKey.Mode, "Hold", stage .. " SpeedKey mode")
        eq(O.AimPart.Value, "Torso", stage .. " AimPart")
    end
    setA()
    checkA("before save")
    local section = O.SaveManager_ConfigName.Container.Frame
    M.click(findButton("Create", section))
    check(M.FS.files["FableDemo/configs/settings/alpha.json"], "config file was not written")

    -- Scramble everything.
    Tg.EspBoxes:SetValue(true)
    Tg.InfJump:SetValue(false)
    O.WalkSpeed:SetValue(5)
    O.AimSmooth:SetValue(0.1)
    O.TimeOfDay:SetValue("Morning")
    O.Hide:SetValue({})
    O.Message:SetValue("other")
    O.FogColor:SetValueRGB(Color3.fromRGB(0, 255, 0))
    O.EspTracerColor:SetValue(Color3.fromRGB(255, 255, 0), 0)
    O.Mode:SetValue("Legit")
    O.Amount:SetValue("1")
    O.SpeedKey:SetValue({ "J", "Toggle" })
    O.AimPart:SetValue("Head")

    local list = O.SaveManager_ConfigList
    check(table.find(list.Values, "alpha"), "config list should offer 'alpha' after Create")
    eq(list.Value, "alpha", "Create selects the new config")
    list:SetValue(nil)
    M.click(hitOf(list.Field))
    M.click(itemHit(popupPanel(), "alpha"))
    eq(list.Value, "alpha", "config list selection")
    M.click(findButton("Load", section))
    checkA("after load")

    M.click(findButton("Set as autoload", section))
    eq(M.FS.files["FableDemo/configs/settings/autoload.txt"], "alpha", "autoload file")
    local autoload = M.find(L.ScreenGui, function(c, cls) return cls == "TextLabel" and tostring(c.Text):find("^Autoload:") end)[1]
    eq(autoload and autoload.Text, "Autoload: alpha", "autoload label")
    -- MenuKeybind is ignored by the demo; the theme manager's own settings must not be saved either.
    local saved = game:GetService("HttpService"):JSONDecode(M.FS.files["FableDemo/configs/settings/alpha.json"])
    for _, entry in ipairs(saved.objects) do
        check(entry.idx ~= "MenuKeybind" and entry.idx ~= "DPI" and entry.idx ~= "NotifySide", "%s should be ignored", tostring(entry.idx))
        check(not tostring(entry.idx):find("^ThemeManager_"), "theme setting %s leaked into the config", tostring(entry.idx))
        check(not tostring(entry.idx):find("^SaveManager_"), "SaveManager's own field %s leaked into the config", tostring(entry.idx))
    end
end)

test("SaveManager: API on a fresh instance", function()
    local L = lib()
    local SM = loadstring(game:HttpGet(repo .. "addons/SaveManager.lua"))()
    SM:SetLibrary(L)
    SM:SetFolder("FableDemo/configs")
    SM:IgnoreThemeSettings()
    L.Options.WalkSpeed:SetValue(33)
    local ok, err = SM:Save("beta")
    check(ok, "Save failed: %s", tostring(err))
    L.Options.WalkSpeed:SetValue(1)
    ok, err = SM:Load("beta")
    check(ok, "Load failed: %s", tostring(err))
    eq(L.Options.WalkSpeed.Value, 33, "WalkSpeed after load")
    local names = table.concat(SM:RefreshConfigList(), ",")
    eq(names, "alpha,beta", "RefreshConfigList")
    ok = SM:Load("missing")
    eq(ok, false, "loading a missing config fails cleanly")
    ok = SM:Delete("beta")
    check(ok, "Delete failed")
    eq(table.concat(SM:RefreshConfigList(), ","), "alpha", "after delete")
    eq(SM:GetAutoloadConfig(), "alpha", "GetAutoloadConfig")
    L.Options.WalkSpeed:SetValue(77)
end)

test("ThemeManager: switch through every theme", function()
    local L = lib()
    local dd = L.Options.ThemeManager_Theme
    reveal(dd)
    local initial = registryMismatches()
    check(#initial == 0, "registry out of sync before switching: %s", table.concat(initial, "; "))
    local order = {}
    for _, name in ipairs(L.ThemeOrder) do table.insert(order, name) end
    table.insert(order, "Fable")
    local problems = {}
    for _, name in ipairs(order) do
        local before = copyTokens()
        if dd.Value ~= name then
            M.click(hitOf(dd.Field))
            M.click(itemHit(popupPanel(), name))
        end
        eq(L.Theme, name, "Library.Theme")
        eq(dd.Value, name, "theme dropdown value")
        M.advance(0.5)
        local bad = registryMismatches()
        if #bad > 0 then table.insert(problems, name .. ": registry " .. table.concat(bad, ", ")) end
        local stale = staleColours(before, S.F.Theme.Tokens)
        if #stale > 0 then table.insert(problems, name .. ": stale colours " .. table.concat(stale, ", ")) end
        local accent = L.Options.ThemeManager_Accent
        check(colorNear(accent.Value, S.F.Theme.Tokens.Accent), "%s: accent picker should follow the theme", name)
        check(colorNear(L.Window.Root.BackgroundColor3, L.Themes[name].Background), "%s: window background", name)
    end
    check(#problems == 0, "%s", table.concat(problems, "\n      "))
    local prefs = game:GetService("HttpService"):JSONDecode(M.FS.files["FableUI/prefs.json"])
    eq(prefs.Theme, "Fable", "remembered theme")
end)

test("SetAccent repaints everything bound to the accent", function()
    local L = lib()
    local green = Color3.fromRGB(10, 200, 120)
    check(L:SetAccent(green), "SetAccent returned false")
    check(colorNear(S.F.Theme.Tokens.Accent, green), "accent token")
    check(colorNear(L.Scheme.AccentColor, green), "Library.Scheme.AccentColor")
    local bad = registryMismatches()
    check(#bad == 0, "registry out of sync after SetAccent: %s", table.concat(bad, "; "))
    check(L:SetAccentGradient(ColorSequence.new(Color3.fromRGB(200, 50, 50), Color3.new(1, 1, 1))), "SetAccentGradient")
    local red, white = Color3.fromRGB(200, 50, 50), Color3.new(1, 1, 1)
    check(colorNear(S.F.Theme.Tokens.Accent, red:Lerp(white, 0.5)), "accent is a blend of the gradient")
    check(colorNear(S.F.Theme.Tokens.SliderStart, red), "SliderStart from first keypoint")
    check(colorNear(S.F.Theme.Tokens.SliderEnd, white), "SliderEnd from last keypoint")
    check(typeof(L.AccentGradient) == "ColorSequence", "Library.AccentGradient stored")
    check(L:SetAccentGradient(Color3.new(0, 0, 1), Color3.new(0, 1, 0)), "two Color3 gradient")
    check(colorNear(S.F.Theme.Tokens.SliderEnd, Color3.new(0, 1, 0)), "two Color3 SliderEnd")
    check(L:SetAccent(green), "SetAccent after gradient")
    eq(L.AccentGradient, nil, "SetAccent clears the gradient")
    check(not colorNear(S.F.Theme.Tokens.SliderEnd, Color3.new(0, 1, 0)), "slider gradient follows the new accent")
    L:SetTheme("Fable")
    check(L:SetAccentGradient(nil), "reset gradient")
    check(colorNear(S.F.Theme.Tokens.SliderStart, L.Themes.Fable.SliderStart), "nil resets to the preset gradient")
    check(L:SetTheme("Amethyst"), "FishyUI theme alias")
    eq(L.Theme, "Fable", "Amethyst maps to Fable")
    check(L:SetTheme("Glacier") and L.Theme == "Graphite", "Glacier maps to Graphite")
    L:SetTheme("Fable")
    M.advance(0.5)
end)

test("FishyUI parity: palette, buttons, dropdown values, OnChanged, notify", function()
    local L = lib()
    local W = L.Window
    local tab = W:AddTab({ Name = "Parity", Icon = "component" })
    local box = tab:AddLeftGroupbox("Parity")
    -- Library fields
    check(L.LocalPlayer ~= nil, "Library.LocalPlayer")
    check(typeof(L.CornerRadius) == "number" and L.Language == "en" and L.Cursor ~= nil, "parity fields")
    check(typeof(L.CursorStyles) == "table" and typeof(L.ActivityLog) == "table", "CursorStyles / ActivityLog")
    -- Palette
    local palette = box:AddPalette("XPalette", { Text = "Accent" })
    eq(L.Options.XPalette, palette, "palette registered")
    eq(palette.Type, "Palette", "palette type")
    check(typeof(palette.SetVisible) == "function" and typeof(palette.Open) == "function", "palette methods")
    local blue = Color3.fromRGB(40, 120, 255)
    palette:SetValue(blue)
    check(colorNear(S.F.Theme.Tokens.Accent, blue, 3 / 255), "palette sets the accent")
    L:SetTheme("Jade")
    check(colorNear(palette.Picker.Value, L.Themes.Jade.Accent, 3 / 255), "palette follows the theme")
    L:SetTheme("Fable")
    -- Buttons: idx form and a chain of three
    local hits = {}
    local b1 = box:AddButton("XBtn", { Text = "One", Func = function() table.insert(hits, 1) end })
    eq(L.Buttons.XBtn, b1, "AddButton(idx, info) registers")
    eq(b1.Text, "One", "AddButton(idx, info) text")
    local b3 = b1:AddButton("XBtn2", { Text = "Two" }):AddButton({ Text = "Three" })
    eq(#b1.Subs, 2, "chain of three buttons")
    eq(b3.Text, "Three", "third button")
    -- OnChanged stores only
    local fired = 0
    local t = box:AddToggle("XParityToggle", { Text = "t", Default = true })
    local d = box:AddDropdown("XParityDrop", { Values = { a = "Alpha", b = "Beta" }, Placeholder = "Pick one" })
    d:OnChanged(function() fired = fired + 1 end)
    eq(fired, 0, "OnChanged does not fire on registration")
    eq(d.Display.Text, "Pick one", "placeholder")
    d:SetValue("b")
    eq(d.Display.Text, "Beta", "dictionary display text")
    d:SetValue("b")
    eq(fired, 2, "SetValue fires even when unchanged")
    d:SetValue("later")
    eq(d.Value, "later", "keeps a value not in the list yet")
    local m = box:AddDropdown("XParityMulti", { Values = { "x" }, Multi = true, Default = { "x", "pending" } })
    check(m.Value.pending, "multi default keeps a value not in the list yet")
    local cp
    t:AddColorPicker("XParityColor", { Default = Color3.new(1, 0, 0) })
    cp = L.Options.XParityColor
    local cpFired = 0
    cp:OnChanged(function() cpFired = cpFired + 1 end)
    eq(cpFired, 0, "colour picker OnChanged stores only")
    -- Player list shows display names
    local pd = box:AddDropdown("XPlayers", { SpecialType = "Player" })
    local me = game:GetService("Players").LocalPlayer
    check(U_find(pd.Values, me.Name), "local player listed")
    local excl = box:AddDropdown("XPlayersEx", { SpecialType = "Player", ExcludeLocalPlayer = true })
    check(not U_find(excl.Values, me.Name), "ExcludeLocalPlayer")
    -- Warning box
    tab:UpdateWarningBox({ Text = "hello" })
    check(tab._warning.Frame.Visible, "warning shows unless Visible == false")
    eq(tab._warning.Title.Text, "Notice", "default warning title")
    tab:UpdateWarningBox({ Visible = false })
    check(not tab._warning.Frame.Visible, "warning hides")
    -- SetupDependencies skips nil
    local dep = box:AddDependencyBox()
    dep:SetupDependencies({ { nil, true }, { t, true } })
    eq(#dep.Dependencies, 1, "nil dependency skipped")
    -- Notify(table, seconds)
    local note = L:Notify({ Title = "Timed" }, 1)
    check(note, "Notify(table, seconds)")
    eq(L.ActivityLog[1].title, "Timed", "notify feeds the activity log")
    M.advance(1.6)
    check(note.Holder.Parent == nil, "Notify honours the seconds argument")
    local shadows, cards = 0, 0
    for _, child in ipairs(S.F.NotifyLayer:GetChildren()) do
        if child.Name == "Shadow" then shadows = shadows + 1 end
    end
    for _, child in ipairs(S.F.NotifyStack:GetChildren()) do
        if child:IsA("GuiObject") then cards = cards + 1 end
    end
    eq(shadows, cards, "toast shadows go away with their toasts")
end)

test("API smoke test on an extra tab", function()
    local L = lib()
    local W = L.Window
    local tab = W:AddTab({ Name = "Extras", Icon = "component", Description = "Coverage" })
    local box = tab:AddLeftGroupbox("Everything")
    local calls = {}
    local function cb(name) return function(...) table.insert(calls, name) end end
    box:AddLabel("A wrapped label that goes on for a while", true)
    box:AddLabel("Lbl", { Text = "Indexed label" })
    box:AddDivider("Caption")
    box:AddDivider()
    local button = box:AddButton({ Text = "Primary", Variant = "Primary", Func = cb("primary"), Tooltip = "tip" })
    local sub = button:AddButton({ Text = "Confirm", DoubleClick = true, Func = cb("confirm") })
    local t = box:AddToggle("XToggle", { Text = "Extra toggle", Default = true, Risky = true, Callback = cb("toggle") })
    t:AddColorPicker("XColor", { Default = Color3.new(1, 0, 1) }):AddKeyPicker("XKey", { Default = "MB2", Mode = "Hold" })
    local c = box:AddCheckbox("XCheck", { Text = "Extra checkbox", Default = false })
    local s = box:AddSlider("XSlider", { Text = "Compact", Min = -10, Max = 10, Default = 3, Compact = true, Prefix = "$", ShowMax = true })
    local s2 = box:AddSlider("XSlider2", { Text = "Formatted", Min = 0, Max = 1, Default = 0.5, Rounding = 2,
        FormatDisplayValue = function(_, v) return math.floor(v * 100) .. "%" end })
    local d = box:AddDropdown("XDrop", { Values = { "a", "b", "c" }, Searchable = true, Default = "b" })
    local dm = box:AddDropdown("XMulti", { Values = { "x", "y" }, Multi = true, Default = { x = true } })
    local i = box:AddInput("XInput", { Text = "Numeric", Numeric = true, Default = "1", MaxLength = 5, AllowEmpty = false, EmptyReset = "0" })
    local dep = box:AddDependencyBox()
    dep:AddLabel("only when checked")
    local nested = dep:AddDependencyBox()
    nested:AddLabel("nested")
    dep:SetupDependencies({ { c, true } })
    nested:SetupDependencies({ { dm, "y" } })
    local tb = tab:AddRightTabbox("Tabbox")
    local p1, p2 = tb:AddTab("One"), tb:AddTab("Two")
    p1:AddLabel("page one")
    p2:AddToggle("XPageToggle", { Text = "page two toggle" })
    tab:UpdateWarningBox({ Title = "Heads up", Text = "Something", Visible = true })
    M.flush()

    W:SelectTab(tab)
    M.relayout()
    eq(W.ActiveTab, tab, "extra tab active")
    -- Buttons
    M.click(hitOf(button.Frame))
    eq(calls[#calls], "primary", "primary button")
    local n = #calls
    M.click(hitOf(sub.Frame))
    eq(#calls, n, "double-click button needs a second click")
    eq(sub.Label.Text, "Click again to confirm", "confirm prompt")
    M.click(hitOf(sub.Frame))
    eq(calls[#calls], "confirm", "confirmed")
    button:SetDisabled(true)
    M.click(hitOf(button.Frame))
    eq(calls[#calls], "confirm", "disabled button does nothing")
    button:SetDisabled(false)
    sub:SetVisible(false)
    sub:SetVisible(true)
    -- Toggle / checkbox / dependency
    t:SetRisky(false)
    t:SetDisabled(true)
    M.click(hitOf(t.Holder))
    eq(t.Value, true, "disabled toggle ignores clicks")
    t:SetDisabled(false)
    check(not M.isShown(dep.Holder), "dependency box hidden while unchecked")
    M.click(hitOf(c.Holder))
    eq(c.Value, true, "checkbox")
    check(M.isShown(dep.Holder), "dependency box shown when checked")
    check(not M.isShown(nested.Holder), "nested box needs y")
    dm:SetValue({ "x", "y" })
    check(M.isShown(nested.Holder), "nested box shows with y")
    c:SetValue(false)
    check(not M.isShown(nested.Holder), "nested box hidden when its parent hides")
    -- Hold key on MB2 (mouse key picker).
    local xkey = L.Options.XKey
    eq(xkey.Value, "MB2", "mouse key name")
    -- Sliders
    eq(s.Value, 3, "compact slider default")
    check(s.ValueBox.Text:find("/"), "ShowMax display: %s", s.ValueBox.Text)
    s:SetMin(5)
    eq(s.Value, 5, "SetMin raises value")
    s:SetMax(6)
    s:SetValue(100)
    eq(s.Value, 6, "SetMax clamps")
    s:SetPrefix("")
    s:SetSuffix("u")
    s:SetDisabled(true)
    s:SetDisabled(false)
    eq(s2.ValueBox.Text, "50%", "FormatDisplayValue")
    -- Searchable dropdown
    M.click(hitOf(d.Field))
    local panel = check(popupPanel(), "searchable dropdown open")
    M.flush()
    local search = M.find(panel, function(_, cls) return cls == "TextBox" end)[1]
    check(M.focusedBox() == search, "search box should take focus on open")
    M.type(search, "c", { keepFocus = true })
    check(itemHit(panel, "c").Parent.Visible, "c matches")
    check(not itemHit(panel, "a").Parent.Visible, "a filtered out")
    M.click(itemHit(panel, "c"))
    eq(d.Value, "c", "searchable pick")
    d:SetValues({ "c", "d" })
    eq(d.Value, "c", "SetValues keeps a value that is still present")
    d:AddValues("e")
    d:SetDisabledValues({ "d" })
    M.click(hitOf(d.Field))
    M.click(itemHit(popupPanel(), "d"))
    eq(d.Value, "c", "disabled value cannot be picked")
    M.clickAt(1275, 715)
    d:SetValues({ "z" })
    eq(d.Value, nil, "SetValues drops a vanished value")
    d:SetText("Renamed")
    d:SetDisabled(true)
    d:SetDisabled(false)
    -- Numeric input
    M.type(i.Box, "-12.5.3abc")
    eq(i.Value, "-12.5", "numeric cleaning + MaxLength")
    -- Backspace everything, then retype without leaving the box: the reset
    -- must wait for FocusLost instead of jamming "0" in front of the new text.
    M.type(i.Box, "7", { keepFocus = true })
    i.Box.Text = ""
    M.flush()
    eq(i.Box.Text, "", "emptied box stays empty while still focused")
    M.type(i.Box, "-3", { replace = false })
    eq(i.Value, "-3", "retyping after clearing the box")
    M.type(i.Box, "")
    eq(i.Value, "0", "EmptyReset when AllowEmpty is false")
    i:SetPlaceholder("type")
    i:SetDisabled(true)
    check(not M.type(i.Box, "9"), "disabled input should refuse focus")
    i:SetDisabled(false)
    -- Tabbox
    M.click(p2.Button)
    check(p2.Content.Visible and not p1.Content.Visible, "tabbox page switch")
    -- Window API
    W:SetTitle("Renamed")
    W:SetFooter("footer")
    W:SetCornerRadius(4)
    W:SetSize(UDim2.fromOffset(900, 560))
    W:SetAlwaysOnTop(false)
    local order = W:GetTabOrder()
    eq(order[#order], "Extras", "GetTabOrder")
    W:SetTabOrder({ "Extras", "Main", "Combat", "Visuals", "Settings" })
    eq(W:GetTabOrder()[1], "Extras", "SetTabOrder")
    tab:SelectSection("Everything")
    -- Library API
    L:SetWatermark("FableUI")
    L:SetWatermarkVisibility(true)
    L:SetWatermarkVisibility(false)
    check(L:SetFont("Gotham"), "SetFont by name")
    check(L:SetFont(Enum.Font.SourceSans), "SetFont by enum")
    check(L:SetFont(Font.fromName("Ubuntu")), "SetFont by Font")
    check(not L:SetFont("NotAFont"), "SetFont rejects an unknown name")
    L:SetDPIScale(90)
    eq(L.DPIScale, 0.9, "DPI")
    L:SetDPIScale(100)
    L:AddTheme("Custom", { MainColor = Color3.fromRGB(20, 20, 30), AccentColor = Color3.fromRGB(0, 200, 255), FontColor = Color3.new(1, 1, 1) })
    check(L:SetTheme("Custom"), "SetTheme custom")
    check(L:ApplyScheme(L:GetScheme()), "ApplyScheme")
    L.Scheme.AccentColor = Color3.fromRGB(255, 0, 0)
    L:UpdateColorsUsingRegistry()
    L:FactoryReset()
    M.advance(1)
    local bad = registryMismatches()
    check(#bad == 0, "registry out of sync after API calls: %s", table.concat(bad, "; "))
    -- Tooltips appear after hovering.
    M.hover(hitOf(button.Frame))
    M.advance(0.5)
    check(S.F.Tooltip.Frame.Visible, "tooltip should show after hovering")
    eq(S.F.Tooltip.Label.Text, "tip", "tooltip text")
    M.leave(hitOf(button.Frame))
    check(not S.F.Tooltip.Frame.Visible, "tooltip hides on leave")
    M.relayout()
    W:SelectTab("Main")
end)

test("form rows share one grid; long lists, many keybinds and long values stay tidy", function()
    local L = lib()
    local W = L.Window
    local tab = W:AddTab({ Name = "Grid", Icon = "grid" })
    local box = tab:AddLeftGroupbox("Grid")
    local G = S.F.Metrics
    local labelled = box:AddDropdown("GridDrop", { Text = "Caption", Values = { "a" } })
    local bare = box:AddDropdown("GridBare", { Values = {} })
    local input = box:AddInput("GridInput", { Text = "Caption" })
    local slider = box:AddSlider("GridSlider", { Text = "Caption", Min = 0, Max = 1, Default = 0 })
    W:SelectTab(tab)
    M.relayout()
    -- Labelled fields are as tall as a slider row and their field is the slider's 28 px track.
    eq(labelled.Holder.Size.Y.Offset, slider.Holder.Size.Y.Offset, "dropdown row height = slider row height")
    eq(input.Holder.Size.Y.Offset, slider.Holder.Size.Y.Offset, "input row height = slider row height")
    eq(labelled.Field.Size.Y.Offset, G.Field, "dropdown field height")
    eq(input.Field.Size.Y.Offset, G.Field, "input field height")
    eq(bare.Holder.Size.Y.Offset, G.Row, "a dropdown without a caption sits in a standard row")
    -- No values: the list opens with a one-row "No options" note.
    M.click(hitOf(bare.Field))
    local panel = check(popupPanel(), "empty dropdown opens")
    local note = M.find(panel, function(c, cls) return cls == "TextLabel" and c.Text == "No options" end)[1]
    check(note and note.Visible, "empty list says No options")
    M.clickAt(1275, 715)
    -- 200 values: the list caps at eight rows and opens scrolled to the chosen value.
    local many = {}
    for index = 1, 200 do many[index] = "Value " .. index end
    local big = box:AddDropdown("GridBig", { Values = many, Default = 150 })
    M.relayout()
    M.click(hitOf(big.Field))
    panel = check(popupPanel(), "200-value dropdown opens")
    eq(panel.Size.Y.Offset, 8 * 30 - 2 + 8, "list height caps at eight rows")
    local list = M.find(panel, function(_, cls) return cls == "ScrollingFrame" end)[1]
    M.flush()
    check(list.CanvasPosition.Y > 0, "long list opens scrolled to the chosen value")
    M.clickAt(1275, 715)
    -- Multi select with more names than fit: a count takes over instead of a cut-off list.
    local names = {}
    for index = 1, 12 do names[index] = "A rather long option " .. index end
    local multi = box:AddDropdown("GridMulti", { Values = names, Multi = true, Default = names })
    M.relayout()
    multi:SetValue(names)
    check(string.find(multi.Display.Text, "+", 1, true), "multi summary shows a count: %s", multi.Display.Text)
    -- Values render as plain text.
    eq(multi.Display.RichText, false, "display text is plain")
    -- Keycaps centre their text and the keybind list stops growing at eight rows.
    local t = box:AddToggle("GridToggle", { Text = string.rep("Very long toggle label ", 6) })
    for index = 1, 14 do
        box:AddLabel("Bind " .. index):AddKeyPicker("GridKey" .. index, { Default = "F" .. ((index % 12) + 1), Mode = "Hold" })
    end
    t:AddKeyPicker("GridToggleKey", { Default = "KeypadEight" })
    L:UpdateKeybindFrame()
    M.relayout()
    local body = L.KeybindContainer
    check(body.Size.Y.Offset <= 250, "keybind list body caps at 250 px, got %d", body.Size.Y.Offset)
    local chip = t._strip:FindFirstChild("KeyPicker")
    local key = M.childOfClass(chip, "TextLabel")
    eq(key.Size.X.Scale, 1, "keycap label spans the cap so its text is centred")
    local _, _, lw = M.absRect(t.Label)
    local sx = M.absRect(t._strip)
    local lx = M.absRect(t.Label)
    check(lx + lw <= sx, "long toggle label ends before its keycap")
    W:SelectTab(W.TabOrder[1])
end)

test("Unload disconnects every signal and destroys the ScreenGui", function()
    local L = lib()
    local ran = false
    L:OnUnload(function() ran = true end)
    L.Window:SelectTab("Settings")
    M.flush()
    M.click(findButton("Unload"))
    M.flush()
    eq(L.Unloaded, true, "Library.Unloaded")
    check(M.isDestroyed(L.ScreenGui), "ScreenGui should be destroyed")
    eq(L.ScreenGui.Parent, nil, "ScreenGui parent")
    check(ran, "OnUnload callback did not run")
    local total, detail = M.serviceConnections()
    if total > 0 then
        local lines = {}
        for _, entry in ipairs(detail) do table.insert(lines, entry.name .. " x" .. entry.count .. " from " .. table.concat(entry.sites, ", ")) end
        error("service connections left after Unload: " .. table.concat(lines, "; "))
    end
    -- Nothing may misbehave after unloading.
    M.tapKey("RightControl")
    M.tapKey("F")
    M.clickAt(10, 10)
    M.advance(2)
    eq(L:Notify("after unload"), nil, "Notify after unload")
    L:Toggle()
    eq(getgenv().FableLibrary, nil, "getgenv().FableLibrary cleared")
end)

test("reload after unload restores theme and autoload config", function()
    local old = S.L
    local L = runDemo()
    check(L ~= old, "a new library instance should load")
    eq(L.Options.WalkSpeed.Value, 77, "autoload config 'alpha' applied on start")
    eq(L.Options.SpeedKey.Value, "K", "autoload restored SpeedKey")
    eq(L.Theme, "Fable", "remembered theme")
    -- Running the loader again without unloading replaces the copy on screen.
    local first = L
    local second = runDemo()
    check(first.Unloaded, "re-running the loader should unload the previous copy")
    check(M.isDestroyed(first.ScreenGui), "previous ScreenGui should be destroyed")
    local guis = M.find(M.hiddenUI, function(c, cls) return cls == "ScreenGui" and not M.isDestroyed(c) end)
    eq(#guis, 1, "live FableUI ScreenGuis")
    check(second.Toggled, "new copy is shown")
end)

test("touch device: floating button opens the window", function()
    S.L:Unload()
    M.flush()
    M.setTouch(true)
    local L = runDemo()
    local button = check(S.F.MobileButton, "no mobile toggle button on a touch device")
    eq(L.DPIScale, 0.8, "mobile DPI scale")
    check(not button.Visible, "mobile button hidden while the window is open")
    L:Toggle(false)
    M.advance(0.5)
    check(button.Visible, "mobile button shows when the window is hidden")
    M.click(button)
    eq(L.Toggled, true, "tapping the mobile button opens the window")
    L:Unload()
    M.flush()
    check(game:GetService("Lighting"):FindFirstChild("FableUIBlur") == nil, "Unload removes the glass blur")
    M.setTouch(false)
    local total = M.serviceConnections()
    eq(total, 0, "service connections after the mobile unload")
end)

return T
end
