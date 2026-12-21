-------------------------------------------------------------------------------------------------------
-- FableUI ThemeManager
--
-- Drop-in replacement for Obsidian's addon of the same name, so a script that already does
--
--     ThemeManager:SetLibrary(Library)
--     ThemeManager:SetFolder("MyHub")
--     ThemeManager:ApplyToTab(Tab)
--
-- keeps working with only the loadstring URL changed.
--
-- FableUI themes are seven base colours plus the two ends of the slider gradient. The built-ins are
-- selected by name; a custom theme is a flat table of colours written to disk, and both routes end at
-- Library:ApplyScheme.
-------------------------------------------------------------------------------------------------------
local ThemeManager = {
    Library = nil,
    Folder = "FableUI",
    Options = {},
}

-- Executor file helpers. Without an executor these all no-op, so the addon is safe in Studio.
-- Checked on each use, so an executor that adds its file functions after this loads still works.
local function hasFiles()
    return typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"
end

local function safeIsFolder(path)
    if typeof(isfolder) ~= "function" then return false end
    local ok, exists = pcall(isfolder, path)
    return ok and exists == true
end

-- Makes every level of a path such as "MyHub/game", so a nested folder works on a fresh install.
local function safeMakeFolder(path)
    if typeof(makefolder) ~= "function" then return end
    local built = ""
    for part in string.gmatch(path, "[^/\\]+") do
        built = built == "" and part or (built .. "/" .. part)
        if not safeIsFolder(built) then pcall(makefolder, built) end
    end
end

-- Some executors throw from isfile when a folder on the path is missing, instead of returning false.
local function safeIsFile(path)
    if typeof(isfile) ~= "function" then return false end
    local ok, exists = pcall(isfile, path)
    return ok and exists == true
end

local function safeListFiles(path)
    if typeof(listfiles) ~= "function" then return {} end
    local ok, list = pcall(listfiles, path)
    return (ok and typeof(list) == "table") and list or {}
end

-- Theme names become file names. Characters a file name can't hold (and "/" or "\", which would reach
-- outside the themes folder) are written as %XX, and "%" itself as %25, so the list shows the name typed.
local UNSAFE = "[%%/\\:*?\"<>|]"

local function encodeName(name)
    return (string.gsub(tostring(name), UNSAFE, function(char)
        return string.format("%%%02X", string.byte(char))
    end))
end

local function decodeName(name)
    return (string.gsub(name, "%%(%x%x)", function(hex)
        local char = string.char(tonumber(hex, 16))
        if string.find(char, UNSAFE) then return char end
        return nil
    end))
end

-------------------------------------------------------------------------------------------------------
-- Colour serialisation. Color3 has no JSON form, so every colour travels as a hex string.
-------------------------------------------------------------------------------------------------------
local function encodeValue(value)
    if typeof(value) == "Color3" then return "#" .. value:ToHex() end
    return value
end

local function decodeValue(value)
    if typeof(value) == "string" and value:sub(1, 1) == "#" then
        local ok, color = pcall(Color3.fromHex, value:sub(2))
        if ok then return color end
    end
    return value
end

-------------------------------------------------------------------------------------------------------
-- Setup
-------------------------------------------------------------------------------------------------------
function ThemeManager:SetLibrary(library)
    self.Library = library
    return self
end

function ThemeManager:ThemePath(name)
    return string.format("%s/themes/%s.json", self.Folder, encodeName(name))
end

-- The file for a custom theme: the encoded path, or the name as-is for a theme saved before names were
-- encoded (only when that raw name stays inside the folder).
function ThemeManager:FindTheme(name)
    local path = self:ThemePath(name)
    if safeIsFile(path) then return path end
    name = tostring(name)
    if not string.find(name, "[/\\]") then
        local legacy = string.format("%s/themes/%s.json", self.Folder, name)
        if legacy ~= path and safeIsFile(legacy) then return legacy end
    end
    return nil
end

function ThemeManager:BuildFolderTree()
    safeMakeFolder(self.Folder)
    safeMakeFolder(self.Folder .. "/themes")
    safeMakeFolder(self.Folder .. "/settings")
end

function ThemeManager:CheckFolderTree()
    self:BuildFolderTree()
end

function ThemeManager:SetFolder(folder)
    folder = string.gsub(tostring(folder or ""), "\\", "/")
    folder = string.gsub(string.gsub(string.gsub(folder, "/+", "/"), "^/", ""), "/$", "")
    self.Folder = folder ~= "" and folder or "FableUI"
    self:BuildFolderTree()
    return self
end

-------------------------------------------------------------------------------------------------------
-- Applying
-------------------------------------------------------------------------------------------------------
-- `theme` is either the name of a built-in or a flat table of tokens.
function ThemeManager:ApplyTheme(theme)
    local library = self.Library
    if not library then return false end

    if typeof(theme) == "string" then
        local custom = self:GetCustomTheme(theme)
        if custom then
            library:ApplyScheme(custom)
            -- Library.Theme names what is on screen, so a script (and SyncUI) reads the custom name.
            library.Theme = theme
            return true
        end
        return library:SetTheme(theme)
    end

    if typeof(theme) == "table" then
        library:ApplyScheme(theme)
        return true
    end
    return false
end

function ThemeManager:ThemeUpdate()
    -- Kept for API compatibility: FableUI repaints from its own registry the moment the palette changes,
    -- so there is nothing to push here.
    return true
end

function ThemeManager:GetCustomTheme(name)
    if not hasFiles() or not name or name == "" then return nil end
    local path = self:FindTheme(name)
    if not path then return nil end
    local ok, decoded = pcall(function()
        return game:GetService("HttpService"):JSONDecode(readfile(path))
    end)
    if not ok or typeof(decoded) ~= "table" then return nil end
    local theme = {}
    for key, value in pairs(decoded) do theme[key] = decodeValue(value) end
    return theme
end

function ThemeManager:SaveCustomTheme(name)
    if not hasFiles() or not name or name == "" then return false, "no file access" end
    local library = self.Library
    if not library then return false, "no library" end
    -- A custom theme named like a built-in one would replace it whenever that name is loaded.
    for _, builtIn in ipairs(library.ThemeOrder or {}) do
        if string.lower(builtIn) == string.lower(name) then return false, "that name is a built-in theme" end
    end
    local scheme = library:GetScheme()
    local encoded = {}
    for key, value in pairs(scheme) do encoded[key] = encodeValue(value) end
    self:BuildFolderTree()
    local ok, err = pcall(function()
        writefile(self:ThemePath(name),
            game:GetService("HttpService"):JSONEncode(encoded))
    end)
    return ok, err
end

function ThemeManager:Delete(name)
    if not hasFiles() or typeof(delfile) ~= "function" then return false, "no file access" end
    if not name or name == "" then return false, "no theme name" end
    local path = self:FindTheme(name)
    if not path then return false, "theme does not exist" end
    local ok, err = pcall(delfile, path)
    return ok, err
end

function ThemeManager:GetCustomThemeList()
    local list = {}
    for _, path in ipairs(safeListFiles(self.Folder .. "/themes")) do
        if typeof(path) == "string" and path:sub(-5) == ".json" then
            local name = path:match("([^/\\]+)%.json$")
            if name then table.insert(list, decodeName(name)) end
        end
    end
    table.sort(list)
    return list
end

-- Obsidian name for the same list.
function ThemeManager:ReloadCustomThemes()
    return self:GetCustomThemeList()
end

-- Obsidian: the theme to use when nothing has been saved yet. Takes a built-in name or a scheme table.
function ThemeManager:SetDefaultTheme(theme)
    self.DefaultTheme = theme
    local saved = hasFiles() and safeIsFile(self.Folder .. "/settings/theme.txt")
    if not saved and self.Library then
        self:ApplyTheme(theme)
        self:SyncUI()
    end
    return self
end

-- Points the addon's own controls at the live theme without their callbacks firing back into it.
function ThemeManager:SyncUI()
    local library = self.Library
    if not library then return end
    self.Syncing = true
    local dropdown = library.Options.ThemeManager_Theme
    if dropdown and library.Theme and dropdown.Value ~= library.Theme then
        pcall(function() dropdown:SetValue(library.Theme) end)
    end
    local picker = library.Options.ThemeManager_Accent
    local accent = library:GetScheme().Accent
    if picker and typeof(accent) == "Color3" then
        pcall(function() picker:SetValueRGB(accent) end)
    end
    self.Syncing = false
end

-- Keeps the addon's controls in step with theme changes made from a script: Library:SetTheme calls
-- Window.OnThemeChanged, and SetAccent / SetAccentGradient are wrapped once per library. Any handler a
-- script already set is still called first.
function ThemeManager:HookThemeChanges()
    local library = self.Library
    if not library then return end
    local manager = self
    local window = library.Window
    if window and self.HookedWindow ~= window then
        self.HookedWindow = window
        local previous = window.OnThemeChanged
        window.OnThemeChanged = function(...)
            if previous then previous(...) end
            if not manager.Syncing then manager:SyncUI() end
        end
    end
    library.FableThemeManager = self
    if not library.FableThemeManagerWrapped then
        library.FableThemeManagerWrapped = true
        for _, method in ipairs({ "SetAccent", "SetAccentGradient" }) do
            local original = library[method]
            if typeof(original) == "function" then
                library[method] = function(...)
                    local result = original(...)
                    local current = library.FableThemeManager
                    if current and not current.Syncing then current:SyncUI() end
                    return result
                end
            end
        end
    end
end

-------------------------------------------------------------------------------------------------------
-- The default theme, reapplied on the next run
-------------------------------------------------------------------------------------------------------
function ThemeManager:SaveDefault(name)
    if not hasFiles() then return false end
    self:BuildFolderTree()
    local ok = pcall(function()
        writefile(self.Folder .. "/settings/theme.txt", tostring(name))
    end)
    return ok
end

function ThemeManager:LoadDefault()
    if not hasFiles() then return false end
    local path = self.Folder .. "/settings/theme.txt"
    if not safeIsFile(path) then return false end
    local ok, name = pcall(readfile, path)
    if not ok or typeof(name) ~= "string" then return false end
    -- A file edited by hand often ends in a newline.
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return false end
    return self:ApplyTheme(name)
end

-------------------------------------------------------------------------------------------------------
-- UI
-------------------------------------------------------------------------------------------------------
function ThemeManager:CreateThemeManager(groupbox)
    local library = self.Library
    if not library or not groupbox then return end

    local builtIn = {}
    for _, name in ipairs(library.ThemeOrder) do table.insert(builtIn, name) end

    groupbox:AddDropdown("ThemeManager_Theme", {
        Text = "Theme",
        Values = builtIn,
        Default = library.Theme,
        Callback = function(value)
            if self.Syncing or not value then return end
            library:SetTheme(value)
            self:SaveDefault(value)
            self:SyncUI()
        end,
    })

    groupbox:AddLabel("Accent colour"):AddColorPicker("ThemeManager_Accent", {
        Default = library:GetScheme().Accent,
        Title = "Accent colour",
        Callback = function(color)
            if self.Syncing or typeof(color) ~= "Color3" then return end
            -- The picker already shows this colour; syncing it back mid-drag would fight the user.
            local function apply(c)
                self.Syncing = true
                pcall(library.SetAccent, library, c)
                self.Syncing = false
            end
            -- Dragging re-themes at most every 0.08 s (the last colour always lands).
            if library._QueueAccent then library:_QueueAccent(color, apply) else apply(color) end
        end,
    })

    groupbox:AddDivider()

    groupbox:AddInput("ThemeManager_CustomName", {
        Text = "Custom theme name",
        Placeholder = "my theme",
        Finished = true,
    })

    local customList = self:GetCustomThemeList()
    groupbox:AddDropdown("ThemeManager_CustomList", {
        Text = "Saved themes",
        Values = customList,
        AllowNull = true,
        Default = customList[1],
    })

    local function notify(text)
        library:Notify({ Title = "Theme", Description = text, Time = 4 })
    end

    -- Reloads the saved themes. The selection stays when that theme still exists; otherwise it moves to
    -- `prefer`, or the first theme left.
    local function refreshList(prefer)
        local list = self:GetCustomThemeList()
        local dropdown = self.Options.CustomList
        local keep = prefer or dropdown.Value
        dropdown:SetValues(list)
        if keep ~= nil and table.find(list, keep) then
            dropdown:SetValue(keep)
        elseif list[1] ~= nil then
            dropdown:SetValue(list[1])
        else
            dropdown:SetValue(nil)
        end
    end

    -- The typed name, read from the box too so text typed a moment ago is never missed, trimmed.
    local function typedName()
        local field = self.Options.CustomName
        local text = field.Value
        local box = field.Box
        if box and typeof(box.Text) == "string" and box.Text ~= "" then text = box.Text end
        text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
        return text
    end

    local function selected(action)
        local name = self.Options.CustomList.Value
        if name == nil or name == "" then
            notify("Pick a theme in Saved themes to " .. action .. ".")
            return nil
        end
        return name
    end

    groupbox:AddButton({
        Text = "Save custom",
        Func = function()
            local name = typedName()
            if name == "" then
                notify("Type a name in Custom theme name first.")
                return
            end
            local ok, err = self:SaveCustomTheme(name)
            refreshList(ok and name or nil)
            notify(ok and ("Saved " .. name) or ("Could not save " .. name .. ": " .. tostring(err)))
        end,
    }):AddButton({
        Text = "Load",
        Func = function()
            local name = selected("load")
            if not name then return end
            if not self:ApplyTheme(name) then
                notify("Could not load " .. name .. ".")
                return
            end
            self:SaveDefault(name)
            self:SyncUI()
            notify("Loaded " .. name)
        end,
    })

    groupbox:AddButton({
        Text = "Delete custom",
        Risky = true,
        DoubleClick = true,
        Func = function()
            local name = selected("delete")
            if not name then return end
            local ok, err = self:Delete(name)
            refreshList()
            notify(ok and ("Deleted " .. name) or ("Could not delete " .. name .. ": " .. tostring(err)))
        end,
    }):AddButton({
        Text = "Refresh list",
        Func = function() refreshList() end,
    })

    groupbox:AddButton({
        Text = "Reset to Fable",
        Func = function()
            library:SetTheme("Fable")
            self:SaveDefault("Fable")
            self:SyncUI()
        end,
    })

    -- Mirror the elements the addon created so its own methods can read them back.
    self.Options.Theme = library.Options.ThemeManager_Theme
    self.Options.Accent = library.Options.ThemeManager_Accent
    self.Options.CustomName = library.Options.ThemeManager_CustomName
    self.Options.CustomList = library.Options.ThemeManager_CustomList

    self:HookThemeChanges()

    -- Like Obsidian, building the section brings back the theme saved for this folder.
    if not self:LoadDefault() and self.DefaultTheme ~= nil then
        self:ApplyTheme(self.DefaultTheme)
    end
    self:SyncUI()
end

function ThemeManager:CreateGroupBox(tab)
    return tab:AddLeftGroupbox("Themes")
end

function ThemeManager:ApplyToGroupbox(groupbox)
    self:CreateThemeManager(groupbox)
end

function ThemeManager:ApplyToTab(tab)
    self:CreateThemeManager(self:CreateGroupBox(tab))
end

return ThemeManager
