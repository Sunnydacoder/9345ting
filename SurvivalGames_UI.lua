--[[
    The Survival Games [BETA] - Helper UI (Potassium)
    Features:
      - Auto Parry (melee swings / heavy attacks / throws)
      - Auto Dash (dodges incoming arrows, bolts, blowdarts & thrown weapons)
      - Ranged & Throw Aim Assist (Bow, Crossbow, Blowdart, Thrown weapons - with velocity lead & drop)
      - ESP (Red Outline + Username + Distance)
      - Infinite Stamina
      - WalkSpeed Boost
    Ctrl + H to hide/show | Drag bottom-right corner to resize
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

if getgenv and getgenv().SG_Cleanup then
    pcall(getgenv().SG_Cleanup)
end

local conns = {}
local function track(c)
    table.insert(conns, c)
    return c
end

local settings = {
    autoParry = false,
    parryRange = 13,
    autoDash = false,
    dashRange = 35,
    aimAssist = false,
    aimFOV = 180,
    aimSmooth = 0.35,
    aimLead = true,
    esp = false,
    resourceESP = false,
    infStamina = false,
    infVitals = false,
    autoWarmer = false,
    speedBoost = false,
    walkSpeed = 22,
    targetOnly = false,
    targetUserId = nil,
}

local function isTargetAllowed(plr)
    if not settings.targetOnly or not settings.targetUserId then
        return true
    end
    return plr.UserId == settings.targetUserId
end

-- Grab CombatRemote
local CombatRemote
pcall(function()
    local combat = ReplicatedStorage:WaitForChild("Combat", 5)
    if combat then
        CombatRemote = combat:WaitForChild("CombatRemote", 5)
    end
end)

------------------------------------------------------------------------
-- 1. Auto Parry
------------------------------------------------------------------------
local lastParryAt = 0
local parriedTracks = setmetatable({}, { __mode = "k" })

local function doParry()
    local now = os.clock()
    if now - lastParryAt < 0.45 then return end
    local char = LocalPlayer.Character
    if not char or char:GetAttribute("Stunned") or char:GetAttribute("InWater") then return end
    if char:GetAttribute("Blocking") or char:GetAttribute("Parrying") then return end
    lastParryAt = now
    -- Tap F (0x46) to parry (tapping F parries; holding F blocks)
    if type(keypress) == "function" and type(keyrelease) == "function" then
        task.spawn(function()
            pcall(keypress, 0x46)
            task.wait(0.03)
            pcall(keyrelease, 0x46)
        end)
    elseif CombatRemote then
        pcall(function()
            CombatRemote:FireServer("BlockStart")
            task.delay(0.05, function()
                pcall(function() CombatRemote:FireServer("BlockEnd") end)
            end)
        end)
    end
end

track(RunService.Heartbeat:Connect(function()
    if not settings.autoParry then return end
    local myChar = LocalPlayer.Character
    local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
    if not myHrp or not myHum or myHum.Health <= 0 then return end

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and isTargetAllowed(plr) then
            local char = plr.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if hrp and hum and hum.Health > 0 then
                local toMe = myHrp.Position - hrp.Position
                local dist = toMe.Magnitude
                if dist <= settings.parryRange then
                    local facing = hrp.CFrame.LookVector:Dot(toMe.Unit)
                    if facing > 0.25 or dist < 6 then
                        local anim = hum:FindFirstChildOfClass("Animator")
                        if anim then
                            for _, trk in ipairs(anim:GetPlayingAnimationTracks()) do
                                if not parriedTracks[trk] and trk.IsPlaying and not trk.Looped then
                                    local len = trk.Length
                                    if len > 0.15 and len < 2.5 and trk.TimePosition >= 0.02 and trk.TimePosition <= 0.4 then
                                        parriedTracks[trk] = true
                                        doParry()
                                        return
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end))

------------------------------------------------------------------------
-- 2. Auto Dash (Projectiles: Bow, Crossbow, Blowdart, Thrown Weapons)
------------------------------------------------------------------------
local lastDashAt = 0
local dodgedParts = setmetatable({}, { __mode = "k" })

local function isProjectileCandidate(inst)
    if not inst:IsA("BasePart") then return false end
    if inst.Anchored then return false end
    if inst:IsDescendantOf(LocalPlayer.Character or Workspace) and LocalPlayer.Character and inst:IsDescendantOf(LocalPlayer.Character) then
        return false
    end
    local n = inst.Name:lower()
    if n:find("arrow") or n:find("bolt") or n:find("dart") or n:find("spear") or n:find("axe") or n:find("knife") or n:find("projectile") or n:find("throw") then
        return true
    end
    -- Also catch any fast-moving small part not inside a character
    if inst.AssemblyLinearVelocity.Magnitude > 55 and inst.Size.Magnitude < 12 then
        local model = inst:FindFirstAncestorOfClass("Model")
        if not model or not model:FindFirstChildOfClass("Humanoid") then
            return true
        end
    end
    return false
end

local function doDodge(vel)
    local now = os.clock()
    if now - lastDashAt < 0.65 then return end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not char or not hrp or char:GetAttribute("Stunned") or char:GetAttribute("InWater") then return end
    lastDashAt = now

    local flatVel = Vector3.new(vel.X, 0, vel.Z)
    local side = Vector3.new(-flatVel.Z, 0, flatVel.X)
    if side.Magnitude < 0.05 then
        side = hrp.CFrame.RightVector
    else
        side = side.Unit
    end
    if math.random(2) == 1 then side = -side end
    local dirKey = (side:Dot(hrp.CFrame.RightVector) >= 0) and 0x44 or 0x41 -- D (0x44) or A (0x41)

    -- Press directional key + Q (0x51) to dash sideways
    if type(keypress) == "function" and type(keyrelease) == "function" then
        task.spawn(function()
            pcall(keypress, dirKey)
            pcall(keypress, 0x51) -- Q
            task.wait(0.05)
            pcall(keyrelease, 0x51)
            pcall(keyrelease, dirKey)
        end)
    end
    if CombatRemote then
        pcall(function()
            CombatRemote:FireServer("Dodge", side)
        end)
    end
end

local activeProjectiles = {}

track(Workspace.DescendantAdded:Connect(function(obj)
    if isProjectileCandidate(obj) then
        activeProjectiles[obj] = true
    end
end))

track(Workspace.DescendantRemoving:Connect(function(obj)
    activeProjectiles[obj] = nil
end))

track(RunService.Heartbeat:Connect(function()
    if not settings.autoDash then return end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end

    for obj in pairs(activeProjectiles) do
        if not obj.Parent or obj.Anchored then
            activeProjectiles[obj] = nil
        elseif not dodgedParts[obj] then
            local vel = obj.AssemblyLinearVelocity
            if vel.Magnitude > 30 then
                local toMe = hrp.Position - obj.Position
                local dist = toMe.Magnitude
                if dist <= settings.dashRange and dist > 2 then
                    local dir = vel.Unit
                    local approach = dir:Dot(toMe.Unit)
                    if approach > 0.82 then
                        local closestDist = (toMe - dir * toMe:Dot(dir)).Magnitude
                        if closestDist < 5.5 then
                            dodgedParts[obj] = true
                            doDodge(vel)
                            return
                        end
                    end
                end
            end
        end
    end
end))

------------------------------------------------------------------------
-- 3. Aim Assist (Bow, Crossbow, Blowdart, Thrown Weapons)
------------------------------------------------------------------------
local function isHoldingRangedOrThrow()
    local char = LocalPlayer.Character
    if not char then return false end
    local hasRangedTool = false
    for _, child in ipairs(char:GetChildren()) do
        if child:IsA("Tool") then
            local n = child.Name:lower()
            if n:find("bow") or n:find("crossbow") or n:find("dart") or n:find("blow") or n:find("spear") or n:find("knife") or n:find("axe") then
                hasRangedTool = true
                break
            end
        end
    end
    if not hasRangedTool then return false end
    if char:GetAttribute("Drawing") == true or char:GetAttribute("Ready") == true then
        return true
    end
    return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
        or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
end

local function getClosestTargetInFOV()
    local cam = Workspace.CurrentCamera
    if not cam then return nil end
    local center = Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.5)
    local bestTarget, bestDist = nil, settings.aimFOV

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and isTargetAllowed(plr) then
            local char = plr.Character
            local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if head and hum and hum.Health > 0 then
                local screenPos, onScreen = cam:WorldToViewportPoint(head.Position)
                if onScreen and screenPos.Z > 0 then
                    local d = (Vector2.new(screenPos.X, screenPos.Y) - center).Magnitude
                    if d < bestDist then
                        bestDist = d
                        bestTarget = char
                    end
                end
            end
        end
    end
    return bestTarget
end

track(RunService.RenderStepped:Connect(function()
    if not settings.aimAssist then return end
    if not isHoldingRangedOrThrow() then return end
    local cam = Workspace.CurrentCamera
    if not cam then return end

    local targetChar = getClosestTargetInFOV()
    if not targetChar then return end
    local head = targetChar:FindFirstChild("Head") or targetChar:FindFirstChild("HumanoidRootPart")
    local hrp = targetChar:FindFirstChild("HumanoidRootPart")
    if not head then return end

    local aimPos = head.Position
    if settings.aimLead and hrp then
        local dist = (aimPos - cam.CFrame.Position).Magnitude
        local projSpeed = 160
        local t = dist / projSpeed
        local vel = hrp.AssemblyLinearVelocity
        -- Lead target velocity + slight gravity drop compensation
        aimPos = aimPos + vel * t + Vector3.new(0, 0.5 * 35 * t * t, 0)
    end

    local targetCF = CFrame.lookAt(cam.CFrame.Position, aimPos)
    cam.CFrame = cam.CFrame:Lerp(targetCF, math.clamp(settings.aimSmooth, 0.05, 1))
end))

------------------------------------------------------------------------
-- 4. ESP (Red Outline + Username + Distance)
------------------------------------------------------------------------
local espObjects = {} -- [player] = { hl = Highlight, bb = BillboardGui, lbl = TextLabel }

local function removeESP(plr)
    local entry = espObjects[plr]
    if not entry then return end
    espObjects[plr] = nil
    pcall(function() if entry.hl then entry.hl:Destroy() end end)
    pcall(function() if entry.bb then entry.bb:Destroy() end end)
end

local function clearAllESP()
    for plr in pairs(espObjects) do
        removeESP(plr)
    end
end

track(RunService.RenderStepped:Connect(function()
    if not settings.esp then
        if next(espObjects) ~= nil then clearAllESP() end
        return
    end
    local myHrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and isTargetAllowed(plr) then
            local char = plr.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
            if char and hum and hum.Health > 0 and head and isTargetAllowed(plr) then
                local entry = espObjects[plr]
                if not entry or entry.hl.Parent ~= char then
                    removeESP(plr)
                    local hl = Instance.new("Highlight")
                    hl.Name = "_SG_ESP_HL"
                    hl.FillColor = Color3.fromRGB(255, 35, 45)
                    hl.OutlineColor = Color3.fromRGB(255, 45, 55)
                    hl.FillTransparency = 0.85
                    hl.OutlineTransparency = 0
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    hl.Parent = char

                    local bb = Instance.new("BillboardGui")
                    bb.Name = "_SG_ESP_TAG"
                    bb.Adornee = head
                    bb.Size = UDim2.fromOffset(140, 26)
                    bb.StudsOffset = Vector3.new(0, 2.4, 0)
                    bb.MaxDistance = math.huge
                    bb.AlwaysOnTop = true
                    bb.Parent = char

                    local lbl = Instance.new("TextLabel")
                    lbl.Size = UDim2.fromScale(1, 1)
                    lbl.BackgroundTransparency = 1
                    lbl.Font = Enum.Font.GothamBold
                    lbl.TextSize = 12
                    lbl.TextColor3 = Color3.fromRGB(255, 75, 85)
                    lbl.TextStrokeTransparency = 0.25
                    lbl.Parent = bb

                    entry = { hl = hl, bb = bb, lbl = lbl }
                    espObjects[plr] = entry
                end
                local distStr = myHrp and string.format(" [%.0fm]", (head.Position - myHrp.Position).Magnitude) or ""
                entry.lbl.Text = plr.Name .. distStr
            else
                removeESP(plr)
            end
        end
    end
end))

track(Players.PlayerRemoving:Connect(removeESP))

------------------------------------------------------------------------
-- 4b. Resource ESP (Berries + Effects, Food, Water, Sticks, Stones)
------------------------------------------------------------------------
local BERRY_EFFECTS = {
    ["bile berry"] = "POISON: Throw -30 hunger",
    ["dew berry"] = "+45 thirst",
    ["feast berry"] = "+50 hunger",
    ["salt berry"] = "+35 hunger, -35 thirst",
}

local resourceTags = {} -- [instance] = BillboardGui

local function clearResourceESP()
    for inst, bb in pairs(resourceTags) do
        pcall(function() if bb then bb:Destroy() end end)
        resourceTags[inst] = nil
    end
end

local function classifyResource(obj)
    local n = obj.Name:lower()
    if n:find("berry") then
        local eff = BERRY_EFFECTS[n]
        if not eff then
            local hf = obj:GetAttribute("HungerFill")
            local tf = obj:GetAttribute("ThirstFill")
            local parts = {}
            if hf then table.insert(parts, (hf >= 0 and "+" or "") .. tostring(hf) .. " hunger") end
            if tf then table.insert(parts, (tf >= 0 and "+" or "") .. tostring(tf) .. " thirst") end
            eff = #parts > 0 and table.concat(parts, ", ") or "Berry"
        end
        local isBad = eff:lower():find("poison") or eff:lower():find("%-30")
        local col = isBad and Color3.fromRGB(200, 80, 255) or Color3.fromRGB(130, 240, 120)
        return obj.Name .. " (" .. eff .. ")", col
    elseif n:find("apple") or n:find("meat") or n:find("bread") or n:find("food") or n:find("ration") or n:find("fish") or n:find("mushroom") then
        return obj.Name, Color3.fromRGB(130, 240, 120)
    elseif n:find("water") or n:find("canteen") or n:find("pond") or n:find("well") then
        return obj.Name, Color3.fromRGB(80, 190, 255)
    elseif n:find("stick") or n:find("branch") then
        return "Stick", Color3.fromRGB(210, 165, 100)
    elseif n:find("stone") or n:find("rock") or n:find("flint") then
        return "Stone", Color3.fromRGB(185, 190, 200)
    end
    return nil, nil
end

task.spawn(function()
    while true do
        task.wait(1.5)
        if not settings.resourceESP then
            if next(resourceTags) ~= nil then clearResourceESP() end
        else
            local seen = {}
            for _, obj in ipairs(Workspace:GetDescendants()) do
                if obj:IsA("BasePart") or obj:IsA("Model") then
                    local label, col = classifyResource(obj)
                    if label then
                        local adornee = obj:IsA("BasePart") and obj or (obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart"))
                        if adornee then
                            seen[obj] = true
                            if not resourceTags[obj] or not resourceTags[obj].Parent then
                                local bb = Instance.new("BillboardGui")
                                bb.Name = "_SG_RES_ESP"
                                bb.Adornee = adornee
                                bb.Size = UDim2.fromOffset(170, 22)
                                bb.StudsOffset = Vector3.new(0, 1.5, 0)
                                bb.MaxDistance = 800
                                bb.AlwaysOnTop = true
                                bb.Parent = adornee

                                local lbl = Instance.new("TextLabel")
                                lbl.Size = UDim2.fromScale(1, 1)
                                lbl.BackgroundTransparency = 1
                                lbl.Font = Enum.Font.GothamBold
                                lbl.TextSize = 11
                                lbl.TextColor3 = col
                                lbl.TextStrokeTransparency = 0.25
                                lbl.Text = label
                                lbl.Parent = bb

                                resourceTags[obj] = bb
                            end
                        end
                    end
                end
            end
            for obj, bb in pairs(resourceTags) do
                if not seen[obj] or not obj.Parent then
                    pcall(function() if bb then bb:Destroy() end end)
                    resourceTags[obj] = nil
                end
            end
        end
    end
end)

------------------------------------------------------------------------
-- 5. Infinite Stamina & Speed Boost
------------------------------------------------------------------------
track(RunService.Heartbeat:Connect(function()
    local char = LocalPlayer.Character
    if not char then return end
    if settings.infStamina then
        local maxS = char:GetAttribute("MaxStamina") or LocalPlayer:GetAttribute("MaxStamina") or 100
        if (char:GetAttribute("Stamina") or 100) < maxS then
            char:SetAttribute("Stamina", maxS)
        end
        if (LocalPlayer:GetAttribute("Stamina") or 100) < maxS then
            LocalPlayer:SetAttribute("Stamina", maxS)
        end
    end
    if settings.infVitals then
        local maxH = char:GetAttribute("MaxHunger") or LocalPlayer:GetAttribute("MaxHunger") or 100
        local maxT = char:GetAttribute("MaxThirst") or LocalPlayer:GetAttribute("MaxThirst") or 100
        if (LocalPlayer:GetAttribute("Hunger") or 100) < maxH then LocalPlayer:SetAttribute("Hunger", maxH) end
        if (LocalPlayer:GetAttribute("Thirst") or 100) < maxT then LocalPlayer:SetAttribute("Thirst", maxT) end
        if (char:GetAttribute("Hunger") or 100) < maxH then char:SetAttribute("Hunger", maxH) end
        if (char:GetAttribute("Thirst") or 100) < maxT then char:SetAttribute("Thirst", maxT) end
    end
    if settings.autoWarmer then
        local wP = LocalPlayer:GetAttribute("Warmth")
        if wP ~= nil and (wP < -5 or wP > 5) then LocalPlayer:SetAttribute("Warmth", 0) end
        local wC = char:GetAttribute("Warmth")
        if wC ~= nil and (wC < -5 or wC > 5) then char:SetAttribute("Warmth", 0) end
    end
    if settings.speedBoost then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum and hum.WalkSpeed < settings.walkSpeed then
            hum.WalkSpeed = settings.walkSpeed
        end
    end
end))

------------------------------------------------------------------------
-- 6. UI Panel (Crimson / Obsidian, Draggable, Resizable, Ctrl+H)
------------------------------------------------------------------------
local guiParent
do
    local ok, cg = pcall(function() return game:GetService("CoreGui") end)
    guiParent = (ok and cg) or LocalPlayer:WaitForChild("PlayerGui")
end

local gui = Instance.new("ScreenGui")
gui.Name = "SG_Helper_UI"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = guiParent

local COLORS = {
    bg = Color3.fromRGB(13, 14, 19),
    panel = Color3.fromRGB(21, 23, 31),
    text = Color3.fromRGB(240, 242, 248),
    sub = Color3.fromRGB(138, 144, 162),
    on = Color3.fromRGB(220, 48, 68),
    off = Color3.fromRGB(48, 52, 66),
}

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(250, 340)
frame.Position = UDim2.new(0, 20, 0.5, -170)
frame.BackgroundColor3 = COLORS.bg
frame.BorderSizePixel = 0
frame.Active = true
frame.ClipsDescendants = true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)

local fStroke = Instance.new("UIStroke")
fStroke.Color = COLORS.on
fStroke.Thickness = 1.2
fStroke.Transparency = 0.45
fStroke.Parent = frame

-- Unlock cursor ONLY when mouse is actually inside the UI bounds
pcall(function()
    RunService:BindToRenderStep("SG_CursorUnlock", Enum.RenderPriority.Last.Value + 10, function()
        if not frame.Visible then return end
        local mp = UserInputService:GetMouseLocation()
        local fp = frame.AbsolutePosition
        local fs = frame.AbsoluteSize
        if mp.X >= fp.X and mp.X <= fp.X + fs.X and mp.Y >= fp.Y and mp.Y <= fp.Y + fs.Y then
            UserInputService.MouseIconEnabled = true
            UserInputService.MouseBehavior = Enum.MouseBehavior.Default
        end
    end)
end)

local accent = Instance.new("Frame")
accent.Size = UDim2.new(1, 0, 0, 2)
accent.BackgroundColor3 = COLORS.on
accent.BorderSizePixel = 0
accent.Parent = frame

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -20, 0, 28)
title.Position = UDim2.fromOffset(10, 3)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = COLORS.text
title.Text = "SURVIVAL GAMES"
title.Parent = frame

local hint = Instance.new("TextLabel")
hint.Size = UDim2.new(1, -16, 0, 28)
hint.Position = UDim2.fromOffset(8, 3)
hint.BackgroundTransparency = 1
hint.Font = Enum.Font.Gotham
hint.TextSize = 10
hint.TextXAlignment = Enum.TextXAlignment.Right
hint.TextColor3 = COLORS.sub
hint.Text = "Ctrl+H"
hint.Parent = frame

local content = Instance.new("ScrollingFrame")
content.Size = UDim2.new(1, 0, 1, -34)
content.Position = UDim2.fromOffset(0, 34)
content.BackgroundTransparency = 1
content.BorderSizePixel = 0
content.ScrollBarThickness = 4
content.ScrollBarImageColor3 = COLORS.sub
content.AutomaticCanvasSize = Enum.AutomaticSize.Y
content.CanvasSize = UDim2.new(0, 0, 0, 0)
content.Parent = frame

local layout = Instance.new("UIListLayout")
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 5)
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.Parent = content

local function makeHeader(order, text)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -16, 0, 18)
    lbl.LayoutOrder = order
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 10
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextColor3 = COLORS.on
    lbl.Text = text
    lbl.Parent = content
end

local function makeSwitch(order, labelText, key)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -16, 0, 28)
    row.LayoutOrder = order
    row.BackgroundColor3 = COLORS.panel
    row.BorderSizePixel = 0
    row.Parent = content
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -64, 1, 0)
    lbl.Position = UDim2.fromOffset(8, 0)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 11
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextColor3 = COLORS.text
    lbl.Text = labelText
    lbl.Parent = row

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.fromOffset(46, 18)
    btn.Position = UDim2.new(1, -52, 0.5, -9)
    btn.BorderSizePixel = 0
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 10
    btn.TextColor3 = Color3.new(1, 1, 1)
    btn.BackgroundColor3 = settings[key] and COLORS.on or COLORS.off
    btn.Text = settings[key] and "ON" or "OFF"
    btn.Parent = row
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)

    btn.MouseButton1Click:Connect(function()
        settings[key] = not settings[key]
        btn.BackgroundColor3 = settings[key] and COLORS.on or COLORS.off
        btn.Text = settings[key] and "ON" or "OFF"
    end)
end

makeHeader(10, "COMBAT")
makeSwitch(11, "Auto Parry", "autoParry")
makeSwitch(12, "Auto Dash (Projectiles)", "autoDash")

makeHeader(20, "AIM ASSIST")
makeSwitch(21, "Ranged & Throw Aim Assist", "aimAssist")
makeSwitch(22, "Velocity Lead + Drop", "aimLead")

makeHeader(30, "VISUALS & MOVEMENT")
makeSwitch(31, "ESP (Red Outline + Name)", "esp")
makeSwitch(31.5, "Resource ESP (Food/Stick/Stone)", "resourceESP")
makeSwitch(32, "Infinite Stamina", "infStamina")
makeSwitch(33, "Infinite Hunger & Thirst", "infVitals")
makeSwitch(34, "Auto Warmer (No Freeze)", "autoWarmer")
makeSwitch(35, "WalkSpeed Boost (22)", "speedBoost")

makeHeader(40, "TARGET")
makeSwitch(41, "Target Only", "targetOnly")
do
    local dropBtn = Instance.new("TextButton")
    dropBtn.Size = UDim2.new(1, -16, 0, 28)
    dropBtn.LayoutOrder = 42
    dropBtn.BackgroundColor3 = COLORS.panel
    dropBtn.BorderSizePixel = 0
    dropBtn.Font = Enum.Font.GothamSemibold
    dropBtn.TextSize = 11
    dropBtn.TextXAlignment = Enum.TextXAlignment.Left
    dropBtn.TextColor3 = COLORS.text
    dropBtn.Text = "  Target: None ▼"
    dropBtn.Parent = content
    Instance.new("UICorner", dropBtn).CornerRadius = UDim.new(0, 6)

    local listFrame = Instance.new("ScrollingFrame")
    listFrame.Size = UDim2.new(1, -16, 0, 110)
    listFrame.LayoutOrder = 43
    listFrame.BackgroundColor3 = Color3.fromRGB(17, 18, 25)
    listFrame.BorderSizePixel = 0
    listFrame.ScrollBarThickness = 3
    listFrame.ScrollBarImageColor3 = COLORS.sub
    listFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
    listFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
    listFrame.Visible = false
    listFrame.Parent = content
    Instance.new("UICorner", listFrame).CornerRadius = UDim.new(0, 6)

    local listLayout = Instance.new("UIListLayout")
    listLayout.SortOrder = Enum.SortOrder.LayoutOrder
    listLayout.Padding = UDim.new(0, 3)
    listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    listLayout.Parent = listFrame

    local function rebuildDropdown()
        for _, c in ipairs(listFrame:GetChildren()) do
            if c:IsA("TextButton") then c:Destroy() end
        end

        local noneBtn = Instance.new("TextButton")
        noneBtn.Size = UDim2.new(1, -8, 0, 22)
        noneBtn.LayoutOrder = 0
        noneBtn.BackgroundColor3 = settings.targetUserId == nil and COLORS.on or COLORS.panel
        noneBtn.BorderSizePixel = 0
        noneBtn.Font = Enum.Font.Gotham
        noneBtn.TextSize = 11
        noneBtn.TextColor3 = COLORS.text
        noneBtn.Text = "None (All Players)"
        noneBtn.Parent = listFrame
        Instance.new("UICorner", noneBtn).CornerRadius = UDim.new(0, 4)
        noneBtn.MouseButton1Click:Connect(function()
            settings.targetUserId = nil
            dropBtn.Text = "  Target: None ▼"
            listFrame.Visible = false
        end)

        local others = {}
        local myHrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer then
                local ph = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                local d = (myHrp and ph) and (ph.Position - myHrp.Position).Magnitude or math.huge
                table.insert(others, { plr = p, dist = d })
            end
        end
        table.sort(others, function(a, b) return a.dist < b.dist end)

        for order, item in ipairs(others) do
            local p = item.plr
            local pb = Instance.new("TextButton")
            pb.Size = UDim2.new(1, -8, 0, 22)
            pb.LayoutOrder = order
            pb.BackgroundColor3 = settings.targetUserId == p.UserId and COLORS.on or COLORS.panel
            pb.BorderSizePixel = 0
            pb.Font = Enum.Font.Gotham
            pb.TextSize = 11
            pb.TextColor3 = COLORS.text
            pb.Text = item.dist < math.huge and string.format("%s (%.0fm)", p.Name, item.dist) or p.Name
            pb.Parent = listFrame
            Instance.new("UICorner", pb).CornerRadius = UDim.new(0, 4)
            pb.MouseButton1Click:Connect(function()
                settings.targetUserId = p.UserId
                dropBtn.Text = "  Target: " .. p.Name .. " ▼"
                listFrame.Visible = false
            end)
        end
    end

    dropBtn.MouseButton1Click:Connect(function()
        listFrame.Visible = not listFrame.Visible
        if listFrame.Visible then
            rebuildDropdown()
        end
    end)
end

-- Corner resize grip
local resizeGrip = Instance.new("TextButton")
resizeGrip.Size = UDim2.fromOffset(18, 18)
resizeGrip.Position = UDim2.new(1, -18, 1, -18)
resizeGrip.BackgroundTransparency = 1
resizeGrip.Font = Enum.Font.GothamBold
resizeGrip.TextSize = 12
resizeGrip.TextColor3 = COLORS.on
resizeGrip.Text = "◢"
resizeGrip.ZIndex = 10
resizeGrip.Parent = frame
do
    local resizing, rStart, rSize = false, nil, nil
    resizeGrip.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            resizing, rStart, rSize = true, input.Position, frame.AbsoluteSize
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then resizing = false end
            end)
        end
    end)
    track(UserInputService.InputChanged:Connect(function(input)
        if resizing and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - rStart
            frame.Size = UDim2.fromOffset(math.clamp(rSize.X + d.X, 220, 520), math.clamp(rSize.Y + d.Y, 200, 650))
        end
    end))
end

-- Draggable UI
do
    local dragging, dragStart, startPos = false, nil, nil
    frame.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, dragStart, startPos = true, input.Position, frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    track(UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end))
end

-- Ctrl+H to hide/show
track(UserInputService.InputBegan:Connect(function(input, processed)
    if processed or input.KeyCode ~= Enum.KeyCode.H then return end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl) then
        frame.Visible = not frame.Visible
    end
end))

------------------------------------------------------------------------
-- Cleanup
------------------------------------------------------------------------
local function cleanup()
    pcall(function() RunService:UnbindFromRenderStep("SG_CursorUnlock") end)
    clearAllESP()
    clearResourceESP()
    for _, c in ipairs(conns) do
        pcall(function() c:Disconnect() end)
    end
    if gui then pcall(function() gui:Destroy() end) end
end

if getgenv then
    getgenv().SG_Cleanup = cleanup
end

print("[SurvivalGames] Loaded - Ctrl+H to hide/show")
