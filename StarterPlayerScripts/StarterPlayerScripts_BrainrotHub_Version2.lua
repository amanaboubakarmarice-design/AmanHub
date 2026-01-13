-- Brainrot Hub v2.0 (corrigé + keybind)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Configuration
local toggleKey = Enum.KeyCode.Insert -- change cette ligne pour utiliser une autre touche
local waitForPlotsTimeout = 30 -- secondes max à attendre pour workspace.Plots

-- Attendre le jeu (timeout safety)
local start = tick()
while not workspace:FindFirstChild("Plots") and tick() - start < waitForPlotsTimeout do
    task.wait(0.1)
end

-- Variables globales
local gui, mainFrame = nil, nil
local toggles = {}           -- stocke les boutons UI
local states = {             -- état ON/OFF logique
    autoTp = false,
    speed = false,
    fly = false,
    noclip = false,
}
local connections = {}       -- stocke connexions pour cleanup
local noclipConn, flyConn = nil, nil
local speedValue = 16
local flySpeed = 2

-- Fonction pour trouver la propre plot/base
local function getOwnPlot()
    if not workspace:FindFirstChild("Plots") then return nil end
    for _, plot in pairs(workspace.Plots:GetChildren()) do
        local owner = plot:FindFirstChild("Owner")
        if owner and owner.Value == player.Name then
            return plot
        end
    end
    return nil
end

-- Notification utilitaire
local function notify(text, time)
    time = time or 2
    if not (gui and gui:FindFirstChild("Notification")) then return end
    local notif = gui.Notification
    notif.TextTransparency = 0
    notif.Text = text
    TweenService:Create(notif, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {TextTransparency = 0}):Play()
    task.delay(time, function()
        if notif and notif.Parent then
            TweenService:Create(notif, TweenInfo.new(0.5, Enum.EasingStyle.Quad), {TextTransparency = 1}):Play()
        end
    end)
end

-- Téléport à la base (optimisée)
local function tpToBase()
    local plot = getOwnPlot()
    if not plot or not player.Character or not player.Character:FindFirstChild("HumanoidRootPart") then
        notify("Base introuvable.", 2)
        return
    end

    local hrp = player.Character.HumanoidRootPart
    local spawnPart = plot:FindFirstChild("Spawn") or plot:FindFirstChild("SpawnLocation") or plot:FindFirstChild("PlotSpawn") or plot.PrimaryPart or plot:FindFirstChildWhichIsA("BasePart")

    local targetCFrame
    if spawnPart and spawnPart:IsA("BasePart") then
        targetCFrame = spawnPart.CFrame + Vector3.new(0, 5, 0)
    else
        if plot.GetModelCFrame then
            local modelCFrame = plot:GetModelCFrame()
            targetCFrame = CFrame.new(modelCFrame.Position + Vector3.new(0, 10, 0))
        else
            targetCFrame = hrp.CFrame + CFrame.new(0, 10, 0)
        end
    end

    -- TP instant + reset velocity
    hrp.CFrame = targetCFrame
    pcall(function()
        hrp.Velocity = Vector3.new(0, 0, 0)
        hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
    end)

    notify("Téléporté à la base !", 2)
end

-- Détection brainrot volé (Owner.Value != player.Name)
local function setupBrainrotDetectionForCharacter(char)
    if not char then return end
    return char.ChildAdded:Connect(function(child)
        if states.autoTp and child:FindFirstChild("Owner") and child.Owner.Value ~= player.Name then
            task.wait(0.05)
            tpToBase()
        end
    end)
end

local function enableAutoTp(state)
    states.autoTp = state
    if connections.autoTpChar and connections.autoTpChar.Disconnect then
        connections.autoTpChar:Disconnect()
        connections.autoTpChar = nil
    end

    if state then
        if player.Character then
            connections.autoTpChar = setupBrainrotDetectionForCharacter(player.Character)
        end
        if connections.charAddedConn then connections.charAddedConn:Disconnect() end
        connections.charAddedConn = player.CharacterAdded:Connect(function(char)
            task.wait(0.1)
            connections.autoTpChar = setupBrainrotDetectionForCharacter(char)
        end)
    else
        if connections.charAddedConn then
            connections.charAddedConn:Disconnect()
            connections.charAddedConn = nil
        end
    end
end

-- Speed Toggle
local function updateSpeed(state)
    states.speed = state
    local char = player.Character
    if char and char:FindFirstChild("Humanoid") then
        char.Humanoid.WalkSpeed = state and speedValue or 16
    end
    if toggles.speed then
        toggles.speed.Text = "Speed: " .. tostring(speedValue) .. (state and " ON" or " OFF")
    end
end

-- Fly Toggle
local function toggleFly(state)
    states.fly = state
    if flyConn then
        flyConn:Disconnect()
        flyConn = nil
    end
    if state and player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
        local hrp = player.Character.HumanoidRootPart
        local bv = Instance.new("BodyVelocity")
        bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        bv.Velocity = Vector3.new(0, 0, 0)
        bv.Parent = hrp

        flyConn = RunService.Heartbeat:Connect(function()
            if not hrp.Parent then
                if flyConn then flyConn:Disconnect() end
                return
            end
            local cam = workspace.CurrentCamera
            local humanoid = player.Character and player.Character:FindFirstChild("Humanoid")
            local moveDir = humanoid and humanoid.MoveDirection or Vector3.new()
            bv.Velocity = (cam.CFrame.LookVector * moveDir.Z + cam.CFrame.RightVector * moveDir.X) * flySpeed + Vector3.new(0, moveDir.Y * flySpeed * 2, 0)
        end)

        connections.flyCleanup = player.CharacterRemoving:Connect(function()
            if bv and bv.Parent then bv:Destroy() end
            if flyConn then flyConn:Disconnect() flyConn = nil end
        end)
    end
    if toggles.fly then toggles.fly.Text = state and "Fly: ON" or "Fly: OFF" end
end

-- Noclip Toggle
local function toggleNoclip(state)
    states.noclip = state
    if noclipConn then
        noclipConn:Disconnect()
        noclipConn = nil
    end
    if state then
        noclipConn = RunService.Stepped:Connect(function()
            if player.Character then
                for _, part in pairs(player.Character:GetDescendants()) do
                    if part:IsA("BasePart") then
                        part.CanCollide = false
                    end
                end
            end
        end)
        connections.noclipCleanup = player.CharacterRemoving:Connect(function()
            if noclipConn then noclipConn:Disconnect() noclipConn = nil end
        end)
    else
        if player.Character then
            for _, part in pairs(player.Character:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.CanCollide = true
                end
            end
        end
    end
    if toggles.noclip then toggles.noclip.Text = state and "Noclip: ON" or "Noclip: OFF" end
end

-- Re-apply états quand le personnage spawn
local function reapplyStatesToCharacter(char)
    if states.speed and char and char:FindFirstChild("Humanoid") then
        char.Humanoid.WalkSpeed = speedValue
    end
    if states.autoTp then
        if connections.autoTpChar and connections.autoTpChar.Disconnect then
            connections.autoTpChar:Disconnect()
        end
        connections.autoTpChar = setupBrainrotDetectionForCharacter(char)
    end
    if states.fly then toggleFly(true) end
    if states.noclip then toggleNoclip(true) end
end

-- Création GUI
local function createGui()
    gui = Instance.new("ScreenGui")
    gui.Name = "BrainrotHub"
    gui.ResetOnSpawn = false
    gui.Parent = playerGui

    local notif = Instance.new("TextLabel")
    notif.Name = "Notification"
    notif.Size = UDim2.new(0, 300, 0, 50)
    notif.Position = UDim2.new(0.5, -150, 0, 20)
    notif.BackgroundTransparency = 1
    notif.Text = ""
    notif.TextColor3 = Color3.new(1,1,1)
    notif.TextScaled = true
    notif.Font = Enum.Font.GothamBold
    notif.TextTransparency = 1
    notif.Parent = gui

    local toggleBtn = Instance.new("TextButton")
    toggleBtn.Size = UDim2.new(0, 60, 0, 60)
    toggleBtn.Position = UDim2.new(1, -70, 1, -70)
    toggleBtn.BackgroundColor3 = Color3.fromRGB(35, 35, 50)
    toggleBtn.Text = "🧠"
    toggleBtn.TextColor3 = Color3.new(1,1,1)
    toggleBtn.TextScaled = true
    toggleBtn.Font = Enum.Font.GothamBold
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 12)
    corner.Parent = toggleBtn
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(100, 150, 255)
    stroke.Thickness = 2
    stroke.Parent = toggleBtn
    toggleBtn.Parent = gui

    mainFrame = Instance.new("Frame")
    mainFrame.Size = UDim2.new(0, 320, 0, 380)
    mainFrame.Position = UDim2.new(0.5, -160, 0.5, -190)
    mainFrame.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
    mainFrame.Visible = false
    mainFrame.Active = true
    mainFrame.Draggable = true
    local frameCorner = Instance.new("UICorner")
    frameCorner.CornerRadius = UDim.new(0, 16)
    frameCorner.Parent = mainFrame
    local frameStroke = Instance.new("UIStroke")
    frameStroke.Color = Color3.fromRGB(60, 60, 80)
    frameStroke.Thickness = 1
    frameStroke.Parent = mainFrame
    mainFrame.Parent = gui

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 0, 50)
    title.BackgroundTransparency = 1
    title.Text = "🧠 Brainrot Hub v2.0"
    title.TextColor3 = Color3.new(1,1,1)
    title.TextScaled = true
    title.Font = Enum.Font.GothamBold
    title.Parent = mainFrame

    local yPos = 70
    local function addToggle(label, id, callback)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0.9, 0, 0, 45)
        btn.Position = UDim2.new(0.05, 0, 0, yPos)
        btn.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
        btn.Text = label .. ": OFF"
        btn.TextColor3 = Color3.new(1,1,1)
        btn.TextScaled = true
        btn.Font = Enum.Font.Gotham
        local btnCorner = Instance.new("UICorner")
        btnCorner.CornerRadius = UDim.new(0, 10)
        btnCorner.Parent = btn
        btn.Parent = mainFrame
        btn.MouseButton1Click:Connect(function()
            local newState = not states[id]
            states[id] = newState
            if callback then callback(newState) end
            btn.Text = label .. ": " .. (newState and "ON" or "OFF")
        end)
        toggles[id] = btn
        yPos = yPos + 55
        return btn
    end

    addToggle("Auto TP", "autoTp", function(s) enableAutoTp(s) end)
    addToggle("Speed", "speed", function(s) updateSpeed(s) end)
    addToggle("Fly", "fly", function(s) toggleFly(s) end)
    addToggle("Noclip", "noclip", function(s) toggleNoclip(s) end)

    local speedBtn = Instance.new("TextButton")
    speedBtn.Size = UDim2.new(0.44, 0, 0, 40)
    speedBtn.Position = UDim2.new(0.05, 0, 0, yPos)
    speedBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
    speedBtn.Text = "+"
    speedBtn.TextScaled = true
    speedBtn.Font = Enum.Font.Gotham
    speedBtn.Parent = mainFrame
    local speedCorner = Instance.new("UICorner")
    speedCorner.CornerRadius = UDim.new(0, 10)
    speedCorner.Parent = speedBtn
    speedBtn.MouseButton1Click:Connect(function()
        speedValue = math.min(100, speedValue + 8)
        if states.speed then updateSpeed(true) end
    end)

    local speedBtnM = Instance.new("TextButton")
    speedBtnM.Size = UDim2.new(0.44, 0, 0, 40)
    speedBtnM.Position = UDim2.new(0.52, 0, 0, yPos)
    speedBtnM.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
    speedBtnM.Text = "-"
    speedBtnM.TextScaled = true
    speedBtnM.Font = Enum.Font.Gotham
    speedBtnM.Parent = mainFrame
    local speedCornerM = Instance.new("UICorner")
    speedCornerM.CornerRadius = UDim.new(0, 10)
    speedCornerM.Parent = speedBtnM
    speedBtnM.MouseButton1Click:Connect(function()
        speedValue = math.max(16, speedValue - 8)
        if states.speed then updateSpeed(true) end
    end)
    yPos = yPos + 55

    local tpBtn = Instance.new("TextButton")
    tpBtn.Size = UDim2.new(0.9, 0, 0, 50)
    tpBtn.Position = UDim2.new(0.05, 0, 0, yPos)
    tpBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 255)
    tpBtn.Text = "TP to Base"
    tpBtn.TextColor3 = Color3.new(1,1,1)
    tpBtn.TextScaled = true
    tpBtn.Font = Enum.Font.GothamBold
    local tpCorner = Instance.new("UICorner")
    tpCorner.CornerRadius = UDim.new(0, 10)
    tpCorner.Parent = tpBtn
    tpBtn.Parent = mainFrame
    tpBtn.MouseButton1Click:Connect(function()
        tpToBase()
    end)
    yPos = yPos + 60

    toggleBtn.MouseButton1Click:Connect(function()
        mainFrame.Visible = not mainFrame.Visible
    end)

    -- Keybind: Insert pour toggle GUI
    connections.keyConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then return end
        if input.KeyCode == toggleKey then
            mainFrame.Visible = not mainFrame.Visible
        end
    end)

    connections.charAdded = player.CharacterAdded:Connect(function(char)
        task.wait(0.1)
        reapplyStatesToCharacter(char)
    end)

    if player.Character then
        reapplyStatesToCharacter(player.Character)
    end
end

-- Initialisation
createGui()

-- Cleanup utility
local function cleanupAll()
    for k, conn in pairs(connections) do
        if conn and conn.Disconnect then
            conn:Disconnect()
        end
        connections[k] = nil
    end
    if flyConn then flyConn:Disconnect() flyConn = nil end
    if noclipConn then noclipConn:Disconnect() noclipConn = nil end
    if gui then gui:Destroy() gui = nil end
end
