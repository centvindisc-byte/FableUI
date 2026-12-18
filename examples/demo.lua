-- FableUI demo. Run in an executor:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/examples/demo.lua"))()
local repo = "https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/"
local Library = loadstring(game:HttpGet(repo .. "Library.lua"))()
local SaveManager = loadstring(game:HttpGet(repo .. "addons/SaveManager.lua"))()
local ThemeManager = loadstring(game:HttpGet(repo .. "addons/ThemeManager.lua"))()

local Options, Toggles = Library.Options, Library.Toggles

local Window = Library:CreateWindow({
    Title = "Fable",
    Footer = "v" .. Library.Version,
    AutoShow = true,
    ToggleKeybind = Enum.KeyCode.RightControl,
})

local Tabs = {
    Main = Window:AddTab("Main", "house", "Everyday controls"),
    Combat = Window:AddTab("Combat", "swords", "Aim and targeting"),
    Visuals = Window:AddTab("Visuals", "eye", "ESP and world"),
    Settings = Window:AddTab("Settings", "settings", "Configs and themes"),
}

local Movement = Tabs.Main:AddLeftGroupbox("Movement", "footprints")
Movement:AddToggle("Speed", { Text = "Speed boost", Default = false, Tooltip = "Raises your walk speed" })
    :AddKeyPicker("SpeedKey", { Default = "F", Mode = "Toggle", Text = "Speed boost", SyncToggleState = true })
Movement:AddSlider("WalkSpeed", { Text = "Walk speed", Default = 16, Min = 0, Max = 120, Rounding = 0, Suffix = " st/s" })
Movement:AddSlider("JumpPower", { Text = "Jump power", Default = 50, Min = 0, Max = 200, Rounding = 1 })
Movement:AddCheckbox("InfJump", { Text = "Infinite jump", Default = false })
Movement:AddDivider()
Movement:AddButton({ Text = "Reset character", Variant = "Primary", Func = function()
    Library:Notify({ Title = "Fable", Description = "Character reset", Time = 3 })
end }):AddButton({ Text = "Rejoin", Risky = true, DoubleClick = true, Func = function() end })

local World = Tabs.Main:AddRightGroupbox("World", "globe")
World:AddDropdown("TimeOfDay", { Text = "Time of day", Values = { "Morning", "Noon", "Evening", "Night" }, Default = "Noon" })
World:AddDropdown("Hide", { Text = "Hide objects", Values = { "Trees", "Grass", "Water", "Clouds" }, Multi = true, Default = { "Clouds" } })
World:AddInput("Message", { Text = "Chat message", Placeholder = "Type something", Finished = true })
World:AddLabel("Fog colour"):AddColorPicker("FogColor", { Default = Color3.fromRGB(139, 92, 246), Title = "Fog colour" })

local Aim = Tabs.Combat:AddLeftGroupbox("Aim assist", "crosshair")
Aim:AddToggle("AimEnabled", { Text = "Enabled", Default = false })
local AimBox = Aim:AddDependencyBox()
AimBox:AddSlider("AimFov", { Text = "Field of view", Default = 120, Min = 10, Max = 360, Rounding = 0, Suffix = "°" })
AimBox:AddSlider("AimSmooth", { Text = "Smoothness", Default = 0.35, Min = 0, Max = 1, Rounding = 2 })
AimBox:AddDropdown("AimPart", { Text = "Target part", Values = { "Head", "Torso", "Closest" }, Default = 1 })
AimBox:SetupDependencies({ { Toggles.AimEnabled, true } })

local Targets = Tabs.Combat:AddRightTabbox()
local Players = Targets:AddTab("Players")
Players:AddDropdown("TargetPlayer", { Text = "Target", SpecialType = "Player", AllowNull = true })
local Teams = Targets:AddTab("Teams")
Teams:AddToggle("TeamCheck", { Text = "Ignore teammates", Default = true })

local Esp = Tabs.Visuals:AddLeftGroupbox("ESP", "scan-eye")
Esp:AddToggle("EspBoxes", { Text = "Boxes", Default = true })
Esp:AddToggle("EspNames", { Text = "Names", Default = true })
Esp:AddSlider("EspDistance", { Text = "Max distance", Default = 500, Min = 50, Max = 2000, Rounding = 0, Suffix = " st" })
Esp:AddLabel("Box colour"):AddColorPicker("EspColor", { Default = Color3.fromRGB(192, 132, 252), Transparency = 0 })

local Menu = Tabs.Settings:AddLeftGroupbox("Menu", "wrench")
Menu:AddLabel("Menu keybind"):AddKeyPicker("MenuKeybind", { Default = "RightControl", NoUI = true, Text = "Menu keybind" })
Menu:AddToggle("ShowKeybinds", { Text = "Show keybind list", Default = false, Callback = function(v) Library.KeybindFrame.Visible = v end })
Menu:AddButton({ Text = "Unload", Risky = true, Func = function() Library:Unload() end })
Library.ToggleKeybind = Options.MenuKeybind

ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKeybind" })
ThemeManager:SetFolder("FableUI")
SaveManager:SetFolder("FableUI/demo")
SaveManager:BuildConfigSection(Tabs.Settings)
ThemeManager:ApplyToTab(Tabs.Settings)
SaveManager:LoadAutoloadConfig()

Library:Notify({ Title = "FableUI loaded", Description = "Press Right Ctrl to hide or show the menu.", Time = 5 })
