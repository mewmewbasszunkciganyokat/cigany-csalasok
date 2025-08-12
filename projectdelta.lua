-- Cute Girly Rayfield ESP & Aimbot (Full Implementation)
-- Paste into executor. Change Rayfield loader URL if needed.

-- Rayfield loader
local success, Rayfield = pcall(function()
    return loadstring(game:HttpGet('https://sirius.menu/rayfield'))()
end)
if not success or not Rayfield then
    error("Rayfield failed to load. Update the loader URL for your executor.")
end

-- Try apply Amethyst theme (safe)
pcall(function() Rayfield:ApplyTheme("Amethyst") Rayfield:LoadConfiguration() end)

-- Services
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Cam = Workspace.CurrentCamera
local LP = Players.LocalPlayer

-- Config defaults (these are mirrored in UI flags; UI saves/loads via Rayfield)
local Config = {
    -- ESP
    ShowName = false,
    ShowDistance = false,
    UseBox = false,
    UseTracer = false,
    UseHighlight = false,
    TextColor = Color3.new(1,1,1),
    BoxColor = Color3.fromRGB(255,182,193),
    TracerColor = Color3.fromRGB(255,150,200),
    Friends = {},
    FriendLabel = "Friend",

    -- Aimbot
    AimbotEnabled = false,
    LockPart = "Torso",
    LockStrength = 1, -- lerp alpha 0..1
    AimbotScale = 150,
    LockSound = "rbxassetid://131035807795532",

    -- Visuals
    FOVCircle = false,
    FOVRadius = 150,
    FOVRainbow = false,
    Crosshair = false,
    CrosshairRotation = 0,

    -- Gun mod
    GunColor = Color3.fromRGB(77,29,140),

    -- Inventory
    InventoryViewer = false,

    -- Fullbright
    Fullbright = false,
}

local MAX_METERS = 700
local STUDS_PER_METER = 3.571
local MAX_STUDS = MAX_METERS * STUDS_PER_METER
local TEXT_SIZE = 16

-- Resources tracker for clean start/stop
local Resources = {}
local function addResource(group, res)
    Resources[group] = Resources[group] or {}
    table.insert(Resources[group], res)
end
local function clearResources(group)
    if not Resources[group] then return end
    for _, r in ipairs(Resources[group]) do
        pcall(function()
            local t = typeof(r)
            if t == "RBXScriptConnection" then r:Disconnect()
            elseif t == "Instance" then r:Destroy()
            elseif type(r) == "table" and r.Remove then r:Remove()
            elseif type(r) == "function" then r()
            end
        end)
    end
    Resources[group] = nil
end

-- Drawing helpers
local function NewText(size)
    local t = Drawing.new("Text")
    t.Size = size or 16
    t.Center = true
    t.Outline = true
    t.Visible = false
    return t
end
local function NewSquare()
    local s = Drawing.new("Square")
    s.Thickness = 1
    s.Filled = false
    s.Visible = false
    return s
end
local function NewLine()
    local l = Drawing.new("Line")
    l.Thickness = 1
    l.Visible = false
    return l
end
local function NewCircle()
    local c = Drawing.new("Circle")
    c.Thickness = 1.5
    c.NumSides = 64
    c.Visible = false
    return c
end

-- Friend check utility
local function isFriend(plr)
    for _, name in ipairs(Config.Friends) do
        if plr.Name == name then return true end
    end
    return false
end

-- ============ ESP Implementation ============
local ESPs = {} -- map player -> {drawings, highlight, conns...}

local function cleanupESPForPlayer(plr)
    local esp = ESPs[plr]
    if not esp then return end
    if esp.highlight and esp.highlight.Parent then pcall(function() esp.highlight:Destroy() end) end
    if esp.drawings then
        for _, d in ipairs(esp.drawings) do pcall(function() if d.Remove then d:Remove() end end) end
    end
    ESPs[plr] = nil
end

local function setupCharacterESP(plr, char)
    if plr == LP then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local head = char:FindFirstChild("Head")
    local humanoid = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not head or not humanoid then
        -- wait until character ready
        char.ChildAdded:Wait()
        task.wait()
        return setupCharacterESP(plr, char)
    end

    local hl
    if Config.UseHighlight then
        hl = char:FindFirstChildOfClass("Highlight")
        if not hl then
            hl = Instance.new("Highlight")
            hl.Parent = char
            hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        end
    end

    local nameTxt = NewText(TEXT_SIZE)
    local distTxt = NewText(TEXT_SIZE - 2)
    local friendTxt = NewText(TEXT_SIZE)
    local box = NewSquare()
    local tracer = NewLine()

    friendTxt.Color = Color3.new(0,1,0)
    local drawings = {nameTxt, distTxt, friendTxt, box, tracer}
    local friend = isFriend(plr)
    local alive = true

    local function hideDrawings()
        for _, d in ipairs(drawings) do pcall(function() d.Visible = false end) end
        if hl then hl.Enabled = false end
    end
    local function onDied()
        alive = false
        hideDrawings()
    end
    local diedConn = humanoid.Died:Connect(onDied)
    addResource("ESP", diedConn)

    local renderConn = RunService.RenderStepped:Connect(function()
        if not Config or not Config.ESP then
            hideDrawings()
            return
        end
        if not alive or not char:IsDescendantOf(Workspace) or not hrp:IsDescendantOf(Workspace) then
            hideDrawings()
            return
        end

        local camPos = Cam.CFrame.Position
        local dist = (hrp.Position - camPos).Magnitude
        local inRange = dist <= MAX_STUDS
        local scrHRP, onScreen = Cam:WorldToViewportPoint(hrp.Position)
        local scrHead = Cam:WorldToViewportPoint(head.Position + Vector3.new(0,0.5,0))
        local scrFeet = Cam:WorldToViewportPoint(hrp.Position - Vector3.new(0,3,0))
        local nameTxt, distTxt, friendTxt, box, tracer = unpack(drawings)

        if hl then
            hl.FillColor = friend and Color3.new(0,1,0) or Config.BoxColor
            hl.OutlineColor = Color3.new(1,1,1)
            hl.Enabled = Config.UseHighlight and onScreen and inRange
        end

        nameTxt.Visible = Config.ShowName and onScreen and inRange and not friend
        if nameTxt.Visible then
            nameTxt.Text = plr.Name
            nameTxt.Position = Vector2.new(scrHead.X, scrHead.Y - TEXT_SIZE)
            nameTxt.Color = Config.TextColor
        end

        friendTxt.Visible = friend and onScreen and inRange
        if friendTxt.Visible then
            friendTxt.Text = Config.FriendLabel
            friendTxt.Position = Vector2.new(scrHead.X, scrHead.Y - TEXT_SIZE)
            friendTxt.Color = Color3.new(0,1,0)
        end

        distTxt.Visible = Config.ShowDistance and onScreen and inRange
        if distTxt.Visible then
            distTxt.Text = math.floor(dist / STUDS_PER_METER).."m"
            distTxt.Position = Vector2.new(scrFeet.X, scrFeet.Y + TEXT_SIZE/2)
            distTxt.Color = Config.TextColor
        end

        box.Visible = Config.UseBox and onScreen and inRange and not friend
        if box.Visible then
            local sizeY = math.abs(scrFeet.Y - scrHead.Y)
            local sizeX = sizeY / 2
            box.Size = Vector2.new(sizeX, sizeY)
            box.Position = Vector2.new(scrHRP.X - sizeX/2, scrHead.Y)
            box.Color = Config.BoxColor
        end

        tracer.Visible = Config.UseTracer and onScreen and inRange and not friend
        if tracer.Visible then
            tracer.From = Vector2.new(Cam.ViewportSize.X/2, Cam.ViewportSize.Y)
            tracer.To = Vector2.new(scrHRP.X, scrHRP.Y)
            tracer.Color = Config.TracerColor
        end
    end)
    addResource("ESP", renderConn)

    ESPs[plr] = {
        highlight = hl,
        drawings = drawings,
        diedConn = diedConn,
        renderConn = renderConn,
    }
end

local function createESP(plr)
    if plr == LP then return end
    cleanupESPForPlayer(plr)
    ESPs[plr] = ESPs[plr] or {}
    local charAddedConn = plr.CharacterAdded:Connect(function(char) setupCharacterESP(plr, char) end)
    addResource("ESP", charAddedConn)
    if plr.Character then
        task.defer(function() setupCharacterESP(plr, plr.Character) end)
    end
end

local function startESP()
    clearResources("ESP")
    ESPs = {}
    for _, p in ipairs(Players:GetPlayers()) do
        createESP(p)
    end
    addResource("ESP", Players.PlayerAdded:Connect(createESP))
    addResource("ESP", Players.PlayerRemoving:Connect(function(p) cleanupESPForPlayer(p) end))
end

local function stopESP()
    for p,_ in pairs(ESPs) do cleanupESPForPlayer(p) end
    clearResources("ESP")
    ESPs = {}
end

-- ============ Gun Color Modifier ============
local function modifyGunAppearance(itemModel)
    for _, part in ipairs(itemModel:GetChildren()) do
        if part:IsA("BasePart") then
            local sa = part:FindFirstChildOfClass("SurfaceAppearance")
            if sa then sa:Destroy() end
            part.Material = Enum.Material.Neon
            part.Color = Config.GunColor
        end
    end
end

local function handleViewModel(vm)
    if not vm then return end
    local itm = vm:FindFirstChild("Item", true)
    if itm then
        pcall(function() modifyGunAppearance(itm) end)
    end
    local childConn = vm.ChildAdded:Connect(function(child)
        if child.Name == "Item" then modifyGunAppearance(child) end
    end)
    addResource("GUNMOD", childConn)
end

local function startGunMod()
    clearResources("GUNMOD")
    -- hook existing view model
    if workspace.CurrentCamera:FindFirstChild("ViewModel") then
        handleViewModel(workspace.CurrentCamera.ViewModel)
    end
    -- listen for new viewmodels
    local camChild = workspace.CurrentCamera.ChildAdded:Connect(function(c)
        if c.Name == "ViewModel" then handleViewModel(c) end
    end)
    addResource("GUNMOD", camChild)
end
local function stopGunMod()
    clearResources("GUNMOD")
end

-- ============ Aimbot ============
local lockedTarget = nil
local function studsToMeters(studs) return studs / STUDS_PER_METER end

local function getTarget()
    local closest, cDist = nil, math.huge
    local mouse = UIS:GetMouseLocation()
    local mousePos = Vector2.new(mouse.X, mouse.Y - 36)
    local camPos = Cam.CFrame.Position

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LP then continue end
        local char = plr.Character
        if not char then continue end
        local tp = char:FindFirstChild(Config.LockPart) or char:FindFirstChild("HumanoidRootPart")
        if not tp then continue end
        local d = (tp.Position - camPos).Magnitude
        if d > MAX_STUDS then continue end
        local scrPos, onScreen = Cam:WorldToViewportPoint(tp.Position)
        if not onScreen then continue end
        local dmouse = (Vector2.new(scrPos.X, scrPos.Y) - mousePos).Magnitude
        if dmouse > Config.AimbotScale then continue end
        if dmouse < cDist then
            closest, cDist = tp, dmouse
        end
    end
    return closest
end

local function applyBulletDropCompensation(pos, camPos)
    local distanceStuds = (pos - camPos).Magnitude
    local distanceMeters = studsToMeters(distanceStuds)
    local elevationOffset = Vector3.zero
    if distanceMeters >= 200 then
        local factor = (distanceMeters - 200) / 200
        elevationOffset = Vector3.new(0, factor * 3, 0)
    end
    return pos + elevationOffset
end

local function aimAt(pos)
    local camPos = Cam.CFrame.Position
    local adjustedPos = applyBulletDropCompensation(pos, camPos)
    Cam.CFrame = Cam.CFrame:Lerp(CFrame.new(camPos, adjustedPos), Config.LockStrength)
end

-- Aimbot loop + input handlers
local function startAimbot()
    clearResources("AIMBOT")
    local rconn = RunService.RenderStepped:Connect(function()
        if lockedTarget and lockedTarget.Parent and lockedTarget:IsA("BasePart") then
            aimAt(lockedTarget.Position)
        else
            lockedTarget = nil
        end
    end)
    addResource("AIMBOT", rconn)

    local downConn = UIS.InputBegan:Connect(function(input, gpe)
        if gpe then return end
        if input.UserInputType == Enum.UserInputType.MouseButton2 and Config.AimbotEnabled then
            local tgt = getTarget()
            if tgt then
                lockedTarget = tgt
                -- play lock sound
                local sound = Instance.new("Sound")
                sound.SoundId = Config.LockSound
                sound.Volume = 1
                sound.PlayOnRemove = true
                sound.Parent = workspace
                sound:Destroy()
            end
        end
    end)
    addResource("AIMBOT", downConn)

    local upConn = UIS.InputEnded:Connect(function(input, gpe)
        if gpe then return end
        if input.UserInputType == Enum.UserInputType.MouseButton2 then
            lockedTarget = nil
        end
    end)
    addResource("AIMBOT", upConn)
end

local function stopAimbot()
    lockedTarget = nil
    clearResources("AIMBOT")
end

-- ============ FOV Circle ============
local fovCircle = nil
local function startFOVCircle()
    clearResources("FOV")
    fovCircle = NewCircle()
    fovCircle.Visible = true
    addResource("FOV", fovCircle)
    local conn = RunService.RenderStepped:Connect(function()
        if not Config.FOVCircle then
            if fovCircle then fovCircle.Visible = false end
            return
        end
        local vs = Cam.ViewportSize
        fovCircle.Position = Vector2.new(vs.X/2, vs.Y/2)
        fovCircle.Radius = Config.FOVRadius
        fovCircle.Color = Config.FOVRainbow and Color3.fromHSV((tick()%5)/5,1,1) or Config.TextColor
        fovCircle.Visible = true
    end)
    addResource("FOV", conn)
end
local function stopFOVCircle()
    clearResources("FOV")
    if fovCircle then pcall(function() fovCircle:Remove() end) end
    fovCircle = nil
end

-- ============ Crosshair ============
local crosshairLines = {}
local crosshairConn = nil
local function startCrosshair()
    clearResources("CROSSHAIR")
    -- create lines if not exist
    for i=1,4 do
        local ln = Drawing.new("Line")
        ln.Thickness = 2
        ln.Color = Config.TextColor
        ln.Visible = true
        crosshairLines[i] = ln
        addResource("CROSSHAIR", ln)
    end
    crosshairConn = RunService.RenderStepped:Connect(function(dt)
        if not Config.Crosshair then
            for i=1,4 do if crosshairLines[i] then crosshairLines[i].Visible = false end end
            return
        end
        local centerX = Cam.ViewportSize.X/2
        local centerY = Cam.ViewportSize.Y/2
        Config.CrosshairRotation = (Config.CrosshairRotation + 180 * dt) % 360
        local r = math.rad(Config.CrosshairRotation)
        local c,s = math.cos(r), math.sin(r)
        local armLen = 15
        crosshairLines[1].From = Vector2.new(centerX - armLen*c, centerY - armLen*s)
        crosshairLines[1].To   = Vector2.new(centerX - armLen*0.5*c, centerY - armLen*0.5*s)
        crosshairLines[2].From = Vector2.new(centerX + armLen*c, centerY + armLen*s)
        crosshairLines[2].To   = Vector2.new(centerX + armLen*0.5*c, centerY + armLen*0.5*s)
        crosshairLines[3].From = Vector2.new(centerX - armLen*s, centerY + armLen*c)
        crosshairLines[3].To   = Vector2.new(centerX - armLen*0.5*s, centerY + armLen*0.5*c)
        crosshairLines[4].From = Vector2.new(centerX + armLen*s, centerY - armLen*c)
        crosshairLines[4].To   = Vector2.new(centerX + armLen*0.5*s, centerY - armLen*0.5*c)
        for i=1,4 do crosshairLines[i].Color = Config.TextColor end
    end)
    addResource("CROSSHAIR", crosshairConn)
end
local function stopCrosshair()
    clearResources("CROSSHAIR")
    crosshairLines = {}
end

-- ============ Inventory Viewer ============
local invGui = nil
local function startInventoryViewer()
    clearResources("INV")
    if invGui and invGui.Parent then invGui:Destroy() end
    invGui = Instance.new("ScreenGui")
    invGui.Name = "InventoryViewer"
    invGui.ResetOnSpawn = false
    invGui.Parent = LP:WaitForChild("PlayerGui")

    local Frame = Instance.new("Frame")
    Frame.Size = UDim2.new(0, 260, 0, 160)
    Frame.Position = UDim2.new(0.7, 0, 0.25, 0)
    Frame.BackgroundColor3 = Color3.fromRGB(255,240,245)
    Frame.BackgroundTransparency = 0.12
    Frame.BorderSizePixel = 0
    Frame.Parent = invGui

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -10, 0, 24)
    title.Position = UDim2.new(0, 5, 0, 5)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.SourceSansBold
    title.TextSize = 16
    title.TextColor3 = Color3.fromRGB(120,40,120)
    title.Text = "Inventory Viewer"
    title.Parent = Frame

    local uiList = Instance.new("UIListLayout")
    uiList.Padding = UDim.new(0,6)
    uiList.Parent = Frame

    -- update loop
    local conn = RunService.RenderStepped:Connect(function()
        if not Config.InventoryViewer then return end
        for _, child in pairs(Frame:GetChildren()) do
            if child:IsA("TextLabel") and child ~= title then child:Destroy() end
        end
        -- find closest
        local center = Vector2.new(Cam.ViewportSize.X/2, Cam.ViewportSize.Y/2)
        local closest, cdist = nil, math.huge
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr == LP or not plr.Character then continue end
            local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
            if not hrp then continue end
            local sp, onS = Cam:WorldToViewportPoint(hrp.Position)
            if not onS then continue end
            local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
            if d < cdist then cdist = d; closest = plr end
        end
        if not closest then return end
        title.Text = "Inventory: " .. closest.Name
        local folder = ReplicatedStorage:FindFirstChild("Players") and ReplicatedStorage.Players:FindFirstChild(closest.Name)
        if not folder then return end
        local inventory = folder:FindFirstChild("Inventory")
        if not inventory then return end
        for _, item in ipairs(inventory:GetChildren()) do
            if item:IsA("StringValue") or item:IsA("IntValue") or item:IsA("NumberValue") then
                local lbl = Instance.new("TextLabel")
                lbl.Size = UDim2.new(1, -10, 0, 20)
                lbl.BackgroundTransparency = 1
                lbl.TextColor3 = Color3.fromRGB(120,40,120)
                lbl.Font = Enum.Font.SourceSans
                lbl.TextSize = 14
                lbl.Text = item.Name .. (item.Value and (": "..tostring(item.Value)) or "")
                lbl.Parent = Frame
            end
        end
    end)
    addResource("INV", conn)
    addResource("INV", invGui)
end
local function stopInventoryViewer()
    clearResources("INV")
    if invGui and invGui.Parent then invGui:Destroy() end
    invGui = nil
end

-- ============ Fullbright ============
local originalLighting = {Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime}
local function startFullbright()
    Lighting.Brightness = 2
    Lighting.ClockTime = 12
    addResource("FULLBRIGHT", function()
        Lighting.Brightness = originalLighting.Brightness
        Lighting.ClockTime = originalLighting.ClockTime
    end)
end
local function stopFullbright()
    clearResources("FULLBRIGHT")
    Lighting.Brightness = originalLighting.Brightness
    Lighting.ClockTime = originalLighting.ClockTime
end

-- Hook camera update on respawn
LP.CharacterAdded:Connect(function()
    Cam = Workspace.CurrentCamera
end)

-- ============ UI (Rayfield) ============
local Window = Rayfield:CreateWindow({
    Name = "💖 Cute ESP & Aimbot Menu 💖",
    LoadingTitle = "✨ Girly ESP/Aimbot Loader ✨",
    LoadingSubtitle = "by ur lil scripty boi",
    ConfigurationSaving = { Enabled = true, FolderName = "GirlyESPUI", FileName = "Settings" },
    KeySystem = false
})

-- Helper: safe setvalue wrapper (some executors expose :Set or :SetValue)
local function safeSet(control, val)
    if not control then return end
    pcall(function()
        if control.Set then control:Set(val) end
        if control.SetValue then control:SetValue(val) end
        if control.SetCurrentValue then control:SetCurrentValue(val) end
    end)
end

-- === ESP Tab ===
local ESP_Tab = Window:CreateTab("ESP", "eye")
ESP_Tab:CreateSection("ESP Main")

local esp_main = ESP_Tab:CreateToggle({
    Name = "Enable ESP",
    CurrentValue = false,
    Flag = "ESP_Main",
    Callback = function(val)
        Config.ESP = val
        if val then startESP() else
            -- disable subs visually & stop
            pcall(function() safeSet(esp_names, false); safeSet(esp_dist, false); safeSet(esp_box, false); safeSet(esp_tracer, false); safeSet(esp_hl, false) end)
            stopESP()
        end
    end
})

ESP_Tab:CreateDivider()

local esp_names = ESP_Tab:CreateToggle({
    Name = "Show Names",
    CurrentValue = false,
    Flag = "ESP_Names",
    Callback = function(v) Config.ShowName = v end
})
local esp_dist = ESP_Tab:CreateToggle({
    Name = "Show Distance",
    CurrentValue = false,
    Flag = "ESP_Distance",
    Callback = function(v) Config.ShowDistance = v end
})
local esp_box = ESP_Tab:CreateToggle({
    Name = "Boxes",
    CurrentValue = false,
    Flag = "ESP_Boxes",
    Callback = function(v) Config.UseBox = v end
})
local esp_tracer = ESP_Tab:CreateToggle({
    Name = "Tracers",
    CurrentValue = true,
    Flag = "ESP_Tracers",
    Callback = function(v) Config.UseTracer = v end
})
local esp_hl = ESP_Tab:CreateToggle({
    Name = "Highlights",
    CurrentValue = false,
    Flag = "ESP_Highlight",
    Callback = function(v) Config.UseHighlight = v end
})

ESP_Tab:CreateDivider()
ESP_Tab:CreateInput({
    Name = "Friends (comma separated)",
    PlaceholderText = "Friend1,Friend2",
    RemoveTextAfterFocusLost = false,
    Flag = "ESP_Friends",
    Callback = function(txt)
        local t = {}
        for name in string.gmatch(txt, "([^,]+)") do
            name = name:gsub("%s+","")
            if name ~= "" then table.insert(t, name) end
        end
        Config.Friends = t
    end
})
ESP_Tab:CreateInput({
    Name = "Friend Label Text",
    PlaceholderText = "Friend",
    RemoveTextAfterFocusLost = false,
    Flag = "ESP_FriendLabel",
    Callback = function(txt) Config.FriendLabel = txt end
})
ESP_Tab:CreateColorPicker({
    Name = "Text Color",
    Color = Config.TextColor,
    Flag = "ESP_TextColor",
    Callback = function(c) Config.TextColor = c end
})
ESP_Tab:CreateColorPicker({
    Name = "Box Color",
    Color = Config.BoxColor,
    Flag = "ESP_BoxColor",
    Callback = function(c) Config.BoxColor = c end
})
ESP_Tab:CreateColorPicker({
    Name = "Tracer Color",
    Color = Config.TracerColor,
    Flag = "ESP_TracerColor",
    Callback = function(c) Config.TracerColor = c end
})

-- === Aimbot Tab ===
local AIM_Tab = Window:CreateTab("Aimbot", "target")
AIM_Tab:CreateSection("Aimbot")

local aim_main = AIM_Tab:CreateToggle({
    Name = "Enable Aimbot (Right-click)",
    CurrentValue = false,
    Flag = "AIM_Main",
    Callback = function(v)
        Config.AimbotEnabled = v
        if v then startAimbot() else stopAimbot() end
    end
})
AIM_Tab:CreateDivider()
AIM_Tab:CreateDropdown({
    Name = "Lock Part",
    Options = {"Head","Torso","HumanoidRootPart"},
    CurrentOption = Config.LockPart,
    Flag = "AIM_Part",
    Callback = function(opt) Config.LockPart = opt end
})
AIM_Tab:CreateSlider({
    Name = "Lock Strength",
    Range = {0, 1},
    Increment = 0.01,
    CurrentValue = Config.LockStrength,
    Flag = "AIM_Strength",
    Callback = function(v) Config.LockStrength = v end
})
AIM_Tab:CreateSlider({
    Name = "Aimbot Scale (FOV)",
    Range = {30, 500},
    Increment = 1,
    CurrentValue = Config.AimbotScale,
    Flag = "AIM_Scale",
    Callback = function(v) Config.AimbotScale = v end
})
AIM_Tab:CreateDropdown({
    Name = "Lock Mode",
    Options = {"Closest To Mouse","Closest To Center"},
    CurrentOption = "Closest To Mouse",
    Flag = "AIM_Mode",
    Callback = function(opt) Config.LockMode = opt end
})
AIM_Tab:CreateColorPicker({
    Name = "Lock Sound (not color) - leave blank to use default sound",
    Color = Color3.fromRGB(255,255,255),
    Flag = "AIM_dummy",
    Callback = function() end
})

-- FOV circle sub controls (visuals, separate tab also controls)
AIM_Tab:CreateDivider()
local aim_fov_circle = AIM_Tab:CreateToggle({
    Name = "Show FOV Circle (visual)",
    CurrentValue = false,
    Flag = "AIM_FOV_CIRCLE",
    Callback = function(v)
        Config.FOVCircle = v
        if v then startFOVCircle() else stopFOVCircle() end
    end
})
AIM_Tab:CreateSlider({
    Name = "FOV Radius",
    Range = {10, 500},
    Increment = 1,
    CurrentValue = Config.FOVRadius,
    Flag = "AIM_FOV_RADIUS",
    Callback = function(v) Config.FOVRadius = v end
})
AIM_Tab:CreateToggle({
    Name = "FOV Rainbow",
    CurrentValue = false,
    Flag = "AIM_FOV_RAINBOW",
    Callback = function(v) Config.FOVRainbow = v end
})

-- === Visuals Tab ===
local VIS_Tab = Window:CreateTab("Visuals", "paintbrush")
VIS_Tab:CreateSection("Visuals")

local vis_fullbright = VIS_Tab:CreateToggle({
    Name = "Fullbright",
    CurrentValue = false,
    Flag = "VIS_Fullbright",
    Callback = function(v)
        Config.Fullbright = v
        if v then startFullbright() else stopFullbright() end
    end
})

VIS_Tab:CreateDivider()
local vis_crosshair = VIS_Tab:CreateToggle({
    Name = "Enable Crosshair",
    CurrentValue = false,
    Flag = "VIS_Crosshair",
    Callback = function(v)
        Config.Crosshair = v
        if v then startCrosshair() else stopCrosshair() end
    end
})
VIS_Tab:CreateColorPicker({
    Name = "Gun Color",
    Color = Config.GunColor,
    Flag = "VIS_GunColor",
    Callback = function(c)
        Config.GunColor = c
        -- reapply to any viewmodels
        pcall(function()
            if workspace.CurrentCamera:FindFirstChild("ViewModel") then
                handleViewModel(workspace.CurrentCamera.ViewModel)
            end
        end)
    end
})

-- === Misc Tab ===
local MISC_Tab = Window:CreateTab("Misc", "sparkles")
MISC_Tab:CreateSection("Misc Utilities")

MISC_Tab:CreateToggle({
    Name = "Inventory Viewer",
    CurrentValue = false,
    Flag = "MISC_INV",
    Callback = function(v)
        Config.InventoryViewer = v
        if v then startInventoryViewer() else stopInventoryViewer() end
    end
})

MISC_Tab:CreateDivider()
MISC_Tab:CreateButton({
    Name = "Rehook Gun Mod",
    Callback = function()
        stopGunMod(); startGunMod()
        Rayfield:Notify({Title = "Gun Mod", Content = "Rehooked viewmodel gun colors", Duration = 3})
    end
})
MISC_Tab:CreateButton({
    Name = "Force Refresh ESP",
    Callback = function()
        stopESP(); startESP()
        Rayfield:Notify({Title = "ESP", Content = "Refreshed ESP for all players", Duration = 3})
    end
})
MISC_Tab:CreateDivider()
MISC_Tab:CreateButton({
    Name = "Unload / Cleanup",
    Callback = function()
        for g,_ in pairs(Resources) do clearResources(g) end
        ESPs = {}
        Rayfield:Notify({Title = "Unload", Content = "Cleaned up visuals.", Duration = 3})
    end
})
MISC_Tab:CreateKeybind({
    Name = "Menu Toggle",
    CurrentKeybind = "RightShift",
    HoldToInteract = false,
    Flag = "UI_TOGGLE",
    Callback = function()
        Rayfield:Toggle()
    end
})

-- Auto start/stop some global bits: gun mod is optional (toggle from visuals)
-- But we listen for camera viewmodel by default only when gunmod enabled via visuals color change
-- Start nothing by default (all off)

-- Keep camera ref updated
LP.CharacterAdded:Connect(function()
    Cam = Workspace.CurrentCamera
end)

-- Save config on close (Rayfield handles saving, but ensure cleanup)
game:BindToClose(function()
    for g,_ in pairs(Resources) do clearResources(g) end
end)

-- Done. Enjoy your cute & functional menu.
