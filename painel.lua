local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- ==========================================
-- LIMPEZA DE INSTÂNCIAS ANTIGAS
-- ==========================================
local function getGuiParent()
	local ok, gui = pcall(function()
		return CoreGui
	end)
	if ok and gui then
		return gui
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local guiParent = getGuiParent()
local oldGui = guiParent:FindFirstChild("AxelStyleHub")
if oldGui then
	oldGui:Destroy()
end

-- ==========================================
-- ESTADO GLOBAL
-- ==========================================
local state = {
	panelOpen = false,
	noclip = false,
	wallEsp = false,
	lineEsp = false,
	boxEsp = false,
	healthEsp = false,
	skeletonEsp = false,
	nameEsp = false,
	inventoryEsp = false,
	itemListExpanded = false,
	fullbright = false,
	flyNoclip = false,
	flySpeed = 55,
	superSpeed = false,
	walkSpeed = 45,
	superJump = false,
	jumpHeight = 80
}

local savedLighting = {
	Brightness = Lighting.Brightness,
	ClockTime = Lighting.ClockTime,
	FogEnd = Lighting.FogEnd,
	GlobalShadows = Lighting.GlobalShadows,
	Ambient = Lighting.Ambient,
	OutdoorAmbient = Lighting.OutdoorAmbient
}

local espHighlights = {}
local espLines = {}
local espBoxes = {}
local espHealthBars = {}
local espSkeletons = {}
local espNameTags = {}
local espUnderItems = {}
local connections = {}

local function trackConnection(conn)
	table.insert(connections, conn)
	return conn
end

-- ==========================================
-- FUNÇÃO: VER NO ESCURO (FULLBRIGHT LOCAL)
-- ==========================================
local function applyFullbrightFrame()
	if not state.fullbright then return end
	Lighting.Brightness = 2.5
	Lighting.ClockTime = 14
	Lighting.FogEnd = 1e6
	Lighting.GlobalShadows = false
	Lighting.Ambient = Color3.fromRGB(210, 210, 210)
	Lighting.OutdoorAmbient = Color3.fromRGB(210, 210, 210)
end

local function toggleFullbright(enabled)
	state.fullbright = enabled
	if enabled then
		savedLighting.Brightness = Lighting.Brightness
		savedLighting.ClockTime = Lighting.ClockTime
		savedLighting.FogEnd = Lighting.FogEnd
		savedLighting.GlobalShadows = Lighting.GlobalShadows
		savedLighting.Ambient = Lighting.Ambient
		savedLighting.OutdoorAmbient = Lighting.OutdoorAmbient
		applyFullbrightFrame()
	else
		Lighting.Brightness = savedLighting.Brightness
		Lighting.ClockTime = savedLighting.ClockTime
		Lighting.FogEnd = savedLighting.FogEnd
		Lighting.GlobalShadows = savedLighting.GlobalShadows
		Lighting.Ambient = savedLighting.Ambient
		Lighting.OutdoorAmbient = savedLighting.OutdoorAmbient
	end
end

-- ==========================================
-- FUNÇÃO: PULO ALTO (SUPER JUMP)
-- ==========================================
local function applyJumpToHumanoid(hum)
	if not hum then return end
	if state.superJump then
		hum.UseJumpPower = true
		hum.JumpPower = state.jumpHeight
	else
		hum.JumpPower = 50
	end
end

-- ==========================================
-- FUNÇÃO: NOCLIP (ATRAVESSAR PAREDE)
-- ==========================================
local function setCharacterCanCollide(character, canCollide)
	if not character then return end
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = canCollide
		end
	end
end

local function toggleNoclip(enabled)
	state.noclip = enabled
	if not enabled and not state.flyNoclip and LocalPlayer.Character then
		setCharacterCanCollide(LocalPlayer.Character, true)
	end
end

-- ==========================================
-- FUNÇÃO: VER PESSOA ATRÁS DA PAREDE (HIGHLIGHT)
-- ==========================================
local function clearWallEsp()
	for plr, highlight in pairs(espHighlights) do
		if highlight and highlight.Parent then
			highlight:Destroy()
		end
		espHighlights[plr] = nil
	end
end

local function applyHighlightToPlayer(plr)
	if plr == LocalPlayer or not state.wallEsp then return end
	local char = plr.Character
	if not char then return end

	if espHighlights[plr] then
		espHighlights[plr]:Destroy()
	end

	local highlight = Instance.new("Highlight")
	highlight.Name = "HubWallHighlight"
	highlight.Adornee = char
	highlight.FillColor = Color3.fromRGB(0, 255, 120)
	highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
	highlight.FillTransparency = 0.55
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = guiParent

	espHighlights[plr] = highlight
end

local function toggleWallEsp(enabled)
	state.wallEsp = enabled
	if enabled then
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer then
				applyHighlightToPlayer(plr)
				trackConnection(plr.CharacterAdded:Connect(function()
					task.wait(0.2)
					if state.wallEsp then
						applyHighlightToPlayer(plr)
					end
				end))
			end
		end
	else
		clearWallEsp()
	end
end

-- ==========================================
-- DRAWING HELPER (LINHA VERDE, BOX, VIDA E ESQUELETO)
-- ==========================================
local hasDrawing = pcall(function()
	local testLine = Drawing.new("Line")
	testLine:Remove()
end)

local function makeLine(color, thickness)
	if not hasDrawing then return nil end
	local ok, l = pcall(function()
		local line = Drawing.new("Line")
		line.Visible = false
		line.Color = color or Color3.fromRGB(0, 255, 100)
		line.Thickness = thickness or 1.5
		line.Transparency = 1
		return line
	end)
	return ok and l or nil
end

local function safeRemoveLine(line)
	if line then
		pcall(function()
			line:Remove()
		end)
	end
end

local function getHealthColor(ratio)
	ratio = math.clamp(ratio, 0, 1)
	if ratio >= 0.5 then
		local t = (1 - ratio) * 2
		return Color3.fromRGB(math.floor(255 * t), 255, 60)
	else
		local t = ratio * 2
		return Color3.fromRGB(255, math.floor(255 * t), 40)
	end
end

local function getCharacterBoxScreen(char, cam)
	local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso"))
	if not root then return nil end

	local cf, size = char:GetBoundingBox()
	local halfX = math.max(size.X * 0.45, 1.35)
	local halfY = math.max(size.Y * 0.5, 2.2)
	local halfZ = math.max(size.Z * 0.45, 1.1)

	local corners = {
		cf * Vector3.new(-halfX, -halfY, -halfZ),
		cf * Vector3.new(halfX, -halfY, -halfZ),
		cf * Vector3.new(-halfX, halfY, -halfZ),
		cf * Vector3.new(halfX, halfY, -halfZ),
		cf * Vector3.new(-halfX, -halfY, halfZ),
		cf * Vector3.new(halfX, -halfY, halfZ),
		cf * Vector3.new(-halfX, halfY, halfZ),
		cf * Vector3.new(halfX, halfY, halfZ)
	}

	local minX, minY = math.huge, math.huge
	local maxX, maxY = -math.huge, -math.huge
	local anyInFront = false

	for _, cornerPos in ipairs(corners) do
		local sp = cam:WorldToViewportPoint(cornerPos)
		if sp.Z > 0 then
			anyInFront = true
		end
		local px = sp.X
		local py = sp.Y
		if sp.Z < 0 then
			px = cam.ViewportSize.X - px
			py = cam.ViewportSize.Y - py
		end
		if px < minX then minX = px end
		if py < minY then minY = py end
		if px > maxX then maxX = px end
		if py > maxY then maxY = py end
	end

	if not anyInFront then
		return nil
	end

	local width = math.clamp(maxX - minX, 14, cam.ViewportSize.X)
	local height = math.clamp(maxY - minY, 24, cam.ViewportSize.Y)
	local left = math.clamp(minX, -width, cam.ViewportSize.X)
	local top = math.clamp(minY, -height, cam.ViewportSize.Y)

	return {
		left = left,
		top = top,
		width = width,
		height = height,
		topCenter = Vector2.new(left + width * 0.5, top),
		bottomCenter = Vector2.new(left + width * 0.5, top + height)
	}
end

-- ==========================================
-- FUNÇÃO: ESP LINHA VERDE (DO TOPO CENTRAL ATÉ OPONENTES / TOPO DO BOX)
-- ==========================================
local function getOrCreateLine(plr)
	if espLines[plr] then return espLines[plr] end
	local l = makeLine(Color3.fromRGB(0, 255, 100), 1.5)
	espLines[plr] = l
	return l
end

local function clearAllLines()
	for plr, line in pairs(espLines) do
		safeRemoveLine(line)
		espLines[plr] = nil
	end
end

local function toggleLineEsp(enabled)
	state.lineEsp = enabled
	if not enabled then
		clearAllLines()
	end
end

-- ==========================================
-- FUNÇÃO: ESP BOX (QUADRADO AO REDOR DO PERSONAGEM)
-- ==========================================
local function getOrCreateBox(plr)
	if not hasDrawing then return nil end
	if espBoxes[plr] then return espBoxes[plr] end

	local box = {
		top = makeLine(Color3.fromRGB(0, 255, 120), 1.6),
		bottom = makeLine(Color3.fromRGB(0, 255, 120), 1.6),
		left = makeLine(Color3.fromRGB(0, 255, 120), 1.6),
		right = makeLine(Color3.fromRGB(0, 255, 120), 1.6)
	}
	if box.top and box.bottom and box.left and box.right then
		espBoxes[plr] = box
		return box
	end
	safeRemoveLine(box.top)
	safeRemoveLine(box.bottom)
	safeRemoveLine(box.left)
	safeRemoveLine(box.right)
	return nil
end

local function setBoxVisible(box, visible)
	if not box then return end
	box.top.Visible = visible
	box.bottom.Visible = visible
	box.left.Visible = visible
	box.right.Visible = visible
end

local function clearAllBoxes()
	for plr, box in pairs(espBoxes) do
		safeRemoveLine(box.top)
		safeRemoveLine(box.bottom)
		safeRemoveLine(box.left)
		safeRemoveLine(box.right)
		espBoxes[plr] = nil
	end
end

local function toggleBoxEsp(enabled)
	state.boxEsp = enabled
	if not enabled then
		clearAllBoxes()
	end
end

-- ==========================================
-- FUNÇÃO: HEALTH ESP (BARRA FINA AO LADO DO BOX)
-- ==========================================
local function getOrCreateHealthBar(plr)
	if not hasDrawing then return nil end
	if espHealthBars[plr] then return espHealthBars[plr] end

	local bar = {
		bg = makeLine(Color3.fromRGB(20, 20, 24), 4),
		fill = makeLine(Color3.fromRGB(0, 255, 90), 2)
	}
	if bar.bg and bar.fill then
		espHealthBars[plr] = bar
		return bar
	end
	safeRemoveLine(bar.bg)
	safeRemoveLine(bar.fill)
	return nil
end

local function setHealthBarVisible(bar, visible)
	if not bar then return end
	bar.bg.Visible = visible
	bar.fill.Visible = visible
end

local function clearAllHealthBars()
	for plr, bar in pairs(espHealthBars) do
		safeRemoveLine(bar.bg)
		safeRemoveLine(bar.fill)
		espHealthBars[plr] = nil
	end
end

local function toggleHealthEsp(enabled)
	state.healthEsp = enabled
	if not enabled then
		clearAllHealthBars()
	end
end

-- ==========================================
-- FUNÇÃO: ESP ESQUELETO (DENTRO DO CORPO / BOX)
-- ==========================================
local SKELETON_SEGMENTS = 10

local function getOrCreateSkeleton(plr)
	if not hasDrawing then return nil end
	if espSkeletons[plr] then return espSkeletons[plr] end

	local lines = {}
	for i = 1, SKELETON_SEGMENTS do
		local l = makeLine(Color3.fromRGB(255, 255, 255), 1.6)
		if not l then
			for _, created in ipairs(lines) do
				safeRemoveLine(created)
			end
			return nil
		end
		table.insert(lines, l)
	end
	espSkeletons[plr] = lines
	return lines
end

local function hideSkeleton(lines)
	if not lines then return end
	for _, l in ipairs(lines) do
		l.Visible = false
	end
end

local function clearAllSkeletons()
	for plr, lines in pairs(espSkeletons) do
		hideSkeleton(lines)
		for _, l in ipairs(lines) do
			safeRemoveLine(l)
		end
		espSkeletons[plr] = nil
	end
end

local function toggleSkeletonEsp(enabled)
	state.skeletonEsp = enabled
	if not enabled then
		clearAllSkeletons()
	end
end

local function projectPoint2D(worldPos, cam)
	local sp = cam:WorldToViewportPoint(worldPos)
	if sp.Z <= 0 then
		return nil
	end
	return Vector2.new(sp.X, sp.Y)
end

local function getSkeletonBonePairs(char)
	local head = char:FindFirstChild("Head")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	local upperTorso = char:FindFirstChild("UpperTorso")
	local lowerTorso = char:FindFirstChild("LowerTorso")
	local torso = char:FindFirstChild("Torso")

	if upperTorso and lowerTorso then
		local leftUpperArm = char:FindFirstChild("LeftUpperArm")
		local leftLowerArm = char:FindFirstChild("LeftLowerArm")
		local leftHand = char:FindFirstChild("LeftHand")
		local rightUpperArm = char:FindFirstChild("RightUpperArm")
		local rightLowerArm = char:FindFirstChild("RightLowerArm")
		local rightHand = char:FindFirstChild("RightHand")

		local leftUpperLeg = char:FindFirstChild("LeftUpperLeg")
		local leftLowerLeg = char:FindFirstChild("LeftLowerLeg")
		local leftFoot = char:FindFirstChild("LeftFoot")
		local rightUpperLeg = char:FindFirstChild("RightUpperLeg")
		local rightLowerLeg = char:FindFirstChild("RightLowerLeg")
		local rightFoot = char:FindFirstChild("RightFoot")

		local neckPos = head and head.Position or (upperTorso.Position + Vector3.new(0, 0.7, 0))
		local pelvisPos = lowerTorso.Position

		return {
			{ neckPos, upperTorso.Position },
			{ upperTorso.Position, pelvisPos },
			{ upperTorso.Position, leftUpperArm and leftUpperArm.Position or (upperTorso.Position - Vector3.new(1.1, 0, 0)) },
			{ leftUpperArm and leftUpperArm.Position or upperTorso.Position, leftHand and leftHand.Position or (leftLowerArm and leftLowerArm.Position or pelvisPos) },
			{ upperTorso.Position, rightUpperArm and rightUpperArm.Position or (upperTorso.Position + Vector3.new(1.1, 0, 0)) },
			{ rightUpperArm and rightUpperArm.Position or upperTorso.Position, rightHand and rightHand.Position or (rightLowerArm and rightLowerArm.Position or pelvisPos) },
			{ pelvisPos, leftUpperLeg and leftUpperLeg.Position or (pelvisPos - Vector3.new(0.5, 0.5, 0)) },
			{ leftUpperLeg and leftUpperLeg.Position or pelvisPos, leftFoot and leftFoot.Position or (leftLowerLeg and leftLowerLeg.Position or (pelvisPos - Vector3.new(0.5, 2.2, 0))) },
			{ pelvisPos, rightUpperLeg and rightUpperLeg.Position or (pelvisPos + Vector3.new(0.5, 0.5, 0)) },
			{ rightUpperLeg and rightUpperLeg.Position or pelvisPos, rightFoot and rightFoot.Position or (rightLowerLeg and rightLowerLeg.Position or (pelvisPos + Vector3.new(0.5, -2.2, 0))) }
		}
	elseif torso then
		local leftArm = char:FindFirstChild("Left Arm")
		local rightArm = char:FindFirstChild("Right Arm")
		local leftLeg = char:FindFirstChild("Left Leg")
		local rightLeg = char:FindFirstChild("Right Leg")

		local topSpine = torso.CFrame * Vector3.new(0, 0.85, 0)
		local botSpine = torso.CFrame * Vector3.new(0, -0.85, 0)
		local headPos = head and head.Position or (torso.CFrame * Vector3.new(0, 1.5, 0))

		return {
			{ headPos, topSpine },
			{ topSpine, botSpine },
			{ topSpine, leftArm and (leftArm.CFrame * Vector3.new(0, 0.7, 0)) or (topSpine - Vector3.new(1.2, 0, 0)) },
			{ leftArm and (leftArm.CFrame * Vector3.new(0, 0.7, 0)) or topSpine, leftArm and (leftArm.CFrame * Vector3.new(0, -0.85, 0)) or botSpine },
			{ topSpine, rightArm and (rightArm.CFrame * Vector3.new(0, 0.7, 0)) or (topSpine + Vector3.new(1.2, 0, 0)) },
			{ rightArm and (rightArm.CFrame * Vector3.new(0, 0.7, 0)) or topSpine, rightArm and (rightArm.CFrame * Vector3.new(0, -0.85, 0)) or botSpine },
			{ botSpine, leftLeg and (leftLeg.CFrame * Vector3.new(0, 0.75, 0)) or (botSpine - Vector3.new(0.5, 0.5, 0)) },
			{ leftLeg and (leftLeg.CFrame * Vector3.new(0, 0.75, 0)) or botSpine, leftLeg and (leftLeg.CFrame * Vector3.new(0, -0.95, 0)) or (botSpine - Vector3.new(0.5, 2.2, 0)) },
			{ botSpine, rightLeg and (rightLeg.CFrame * Vector3.new(0, 0.75, 0)) or (botSpine + Vector3.new(0.5, 0.5, 0)) },
			{ rightLeg and (rightLeg.CFrame * Vector3.new(0, 0.75, 0)) or botSpine, rightLeg and (rightLeg.CFrame * Vector3.new(0, -0.95, 0)) or (botSpine + Vector3.new(0.5, -2.2, 0)) }
		}
	elseif hrp then
		local topPos = hrp.Position + Vector3.new(0, 1.5, 0)
		local midPos = hrp.Position
		local botPos = hrp.Position - Vector3.new(0, 1.8, 0)
		return {
			{ topPos, midPos },
			{ midPos, botPos },
			{ midPos, midPos - Vector3.new(1, 0, 0) },
			{ midPos - Vector3.new(1, 0, 0), midPos - Vector3.new(1.2, 1, 0) },
			{ midPos, midPos + Vector3.new(1, 0, 0) },
			{ midPos + Vector3.new(1, 0, 0), midPos + Vector3.new(1.2, 1, 0) },
			{ botPos, botPos - Vector3.new(0.6, 0.8, 0) },
			{ botPos - Vector3.new(0.6, 0.8, 0), botPos - Vector3.new(0.6, 1.6, 0) },
			{ botPos, botPos + Vector3.new(0.6, 0.8, 0) },
			{ botPos + Vector3.new(0.6, 0.8, 0), botPos + Vector3.new(0.6, 1.6, 0) }
		}
	end

	return nil
end

-- ==========================================
-- FUNÇÃO: VER NOME DA PESSOA (NAME ESP)
-- ==========================================
local function clearNameEsp()
	for plr, billboard in pairs(espNameTags) do
		if billboard and billboard.Parent then
			billboard:Destroy()
		end
		espNameTags[plr] = nil
	end
end

local function applyNameTagToPlayer(plr)
	if plr == LocalPlayer or not state.nameEsp then return end
	local char = plr.Character
	local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
	if not head then return end

	if espNameTags[plr] then
		espNameTags[plr]:Destroy()
	end

	local bb = Instance.new("BillboardGui")
	bb.Name = "HubNameTag"
	bb.Adornee = head
	bb.Size = UDim2.new(0, 180, 0, 36)
	bb.StudsOffset = Vector3.new(0, 2.6, 0)
	bb.AlwaysOnTop = true
	bb.Parent = guiParent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = plr.DisplayName
	lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	lbl.TextStrokeTransparency = 0.25
	lbl.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 12
	lbl.TextWrapped = true
	lbl.Parent = bb

	espNameTags[plr] = bb
end

local function toggleNameEsp(enabled)
	state.nameEsp = enabled
	if enabled then
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer then
				applyNameTagToPlayer(plr)
				trackConnection(plr.CharacterAdded:Connect(function()
					task.wait(0.2)
					if state.nameEsp then
						applyNameTagToPlayer(plr)
					end
				end))
			end
		end
	else
		clearNameEsp()
	end
end

-- ==========================================
-- INTERFACE PRINCIPAL + ITENS EMBAIXO DO OPONENTE + BARRA CLICÁVEL
-- ==========================================
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "AxelStyleHub"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = guiParent

-- Barra clicável que abre a lista de nomes de todos os itens dos oponentes
local itemsBarContainer = Instance.new("Frame")
itemsBarContainer.Name = "ItemsSelectorContainer"
itemsBarContainer.Size = UDim2.new(0, 236, 0, 34)
itemsBarContainer.Position = UDim2.new(0.5, -118, 0, 44)
itemsBarContainer.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
itemsBarContainer.BorderSizePixel = 0
itemsBarContainer.Visible = false
itemsBarContainer.Parent = screenGui
Instance.new("UICorner", itemsBarContainer).CornerRadius = UDim.new(0, 8)

local itemsBarStroke = Instance.new("UIStroke", itemsBarContainer)
itemsBarStroke.Color = Color3.fromRGB(52, 130, 246)
itemsBarStroke.Thickness = 1.2

local itemsToggleBarBtn = Instance.new("TextButton")
itemsToggleBarBtn.Name = "OpenItemsListBtn"
itemsToggleBarBtn.Size = UDim2.new(1, 0, 0, 34)
itemsToggleBarBtn.BackgroundTransparency = 1
itemsToggleBarBtn.Text = "🎒 Itens dos Oponentes (Clique)"
itemsToggleBarBtn.TextColor3 = Color3.fromRGB(240, 244, 255)
itemsToggleBarBtn.Font = Enum.Font.GothamBold
itemsToggleBarBtn.TextSize = 12
itemsToggleBarBtn.Parent = itemsBarContainer

local itemsDropdownFrame = Instance.new("ScrollingFrame")
itemsDropdownFrame.Name = "ItemsDropdown"
itemsDropdownFrame.Size = UDim2.new(1, -10, 0, 156)
itemsDropdownFrame.Position = UDim2.new(0, 5, 0, 38)
itemsDropdownFrame.BackgroundColor3 = Color3.fromRGB(22, 24, 32)
itemsDropdownFrame.BorderSizePixel = 0
itemsDropdownFrame.ScrollBarThickness = 3
itemsDropdownFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
itemsDropdownFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
itemsDropdownFrame.Visible = false
itemsDropdownFrame.Parent = itemsBarContainer
Instance.new("UICorner", itemsDropdownFrame).CornerRadius = UDim.new(0, 8)

local itemsDropLayout = Instance.new("UIListLayout", itemsDropdownFrame)
itemsDropLayout.Padding = UDim.new(0, 4)
itemsDropLayout.SortOrder = Enum.SortOrder.LayoutOrder

local function setItemsDropdownOpen(open)
	state.itemListExpanded = open
	itemsDropdownFrame.Visible = open
	itemsBarContainer.Size = open and UDim2.new(0, 236, 0, 200) or UDim2.new(0, 236, 0, 34)
	itemsToggleBarBtn.Text = open and "🎒 Fechar Lista de Itens" or "🎒 Itens dos Oponentes (Clique)"
end

itemsToggleBarBtn.MouseButton1Click:Connect(function()
	setItemsDropdownOpen(not state.itemListExpanded)
end)

local function giveToolToMyInventory(toolObj)
	if not toolObj or not toolObj:IsA("Tool") then return end
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")

	-- Tenta mover ou clonar a ferramenta para o inventário local
	local okClone, clone = pcall(function()
		return toolObj:Clone()
	end)

	if okClone and clone then
		if backpack then
			clone.Parent = backpack
		elseif char then
			clone.Parent = char
		end
		if hum and clone.Parent == backpack then
			pcall(function()
				hum:EquipTool(clone)
			end)
		end
	else
		pcall(function()
			if backpack then
				toolObj.Parent = backpack
			end
		end)
	end
end

local function clearUnderPlayerItems()
	for plr, bb in pairs(espUnderItems) do
		if bb and bb.Parent then
			bb:Destroy()
		end
		espUnderItems[plr] = nil
	end
end

local function collectOpponentTools()
	local list = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local sources = {}
			if plr.Character then
				table.insert(sources, plr.Character)
			end
			local okBp, bp = pcall(function()
				return plr:FindFirstChildOfClass("Backpack")
			end)
			if okBp and bp then
				table.insert(sources, bp)
			end

			for _, src in ipairs(sources) do
				for _, child in ipairs(src:GetChildren()) do
					if child:IsA("Tool") then
						table.insert(list, {
							owner = plr.DisplayName,
							tool = child,
							name = child.Name,
							icon = child.TextureId
						})
					end
				end
			end
		end
	end
	return list
end

local lastUnderSignature = ""
local lastListSignature = ""

local function updateOpponentItemsVisuals()
	if not state.inventoryEsp then
		itemsBarContainer.Visible = false
		setItemsDropdownOpen(false)
		clearUnderPlayerItems()
		lastUnderSignature = ""
		lastListSignature = ""
		return
	end

	itemsBarContainer.Visible = true
	local allTools = collectOpponentTools()

	-- Atualiza ícones logo embaixo de cada oponente
	local underSigParts = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local char = plr.Character
			local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso"))
			local pTools = {}
			if char then
				for _, c in ipairs(char:GetChildren()) do
					if c:IsA("Tool") then table.insert(pTools, c) end
				end
			end
			local okBp, bp = pcall(function() return plr:FindFirstChildOfClass("Backpack") end)
			if okBp and bp then
				for _, c in ipairs(bp:GetChildren()) do
					if c:IsA("Tool") then table.insert(pTools, c) end
				end
			end

			if root and #pTools > 0 then
				local names = {}
				for _, t in ipairs(pTools) do
					table.insert(names, t.Name .. ":" .. (t.TextureId or ""))
				end
				table.insert(underSigParts, plr.UserId .. "=" .. table.concat(names, ","))

				local bb = espUnderItems[plr]
				if not bb or not bb.Parent then
					bb = Instance.new("BillboardGui")
					bb.Name = "HubUnderPlayerItems"
					bb.AlwaysOnTop = true
					bb.StudsOffset = Vector3.new(0, -3.4, 0)
					bb.Parent = guiParent

					local holder = Instance.new("Frame")
					holder.Name = "Holder"
					holder.Size = UDim2.new(1, 0, 1, 0)
					holder.BackgroundTransparency = 1
					holder.Parent = bb

					local hLayout = Instance.new("UIListLayout", holder)
					hLayout.FillDirection = Enum.FillDirection.Horizontal
					hLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
					hLayout.VerticalAlignment = Enum.VerticalAlignment.Center
					hLayout.Padding = UDim.new(0, 4)

					espUnderItems[plr] = bb
				end

				bb.Adornee = root
				bb.Size = UDim2.new(0, math.max(#pTools * 34, 40), 0, 34)
				bb.Enabled = true

				local holder = bb:FindFirstChild("Holder")
				if holder then
					for _, child in ipairs(holder:GetChildren()) do
						if child:IsA("Frame") then
							child:Destroy()
						end
					end

					for _, t in ipairs(pTools) do
						local card = Instance.new("Frame")
						card.Size = UDim2.new(0, 30, 0, 30)
						card.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
						card.BackgroundTransparency = 0.15
						card.BorderSizePixel = 0
						card.Parent = holder
						Instance.new("UICorner", card).CornerRadius = UDim.new(0, 6)

						local cStroke = Instance.new("UIStroke", card)
						cStroke.Color = Color3.fromRGB(0, 255, 120)
						cStroke.Thickness = 1

						local img = Instance.new("ImageLabel")
						img.Size = UDim2.new(1, -6, 1, -6)
						img.Position = UDim2.new(0, 3, 0, 3)
						img.BackgroundTransparency = 1
						img.Image = (t.TextureId and t.TextureId ~= "") and t.TextureId or "rbxthumb://type=Asset&id=0&w=150&h=150"
						img.ScaleType = Enum.ScaleType.Fit
						img.Parent = card
					end
				end
			elseif espUnderItems[plr] then
				espUnderItems[plr].Enabled = false
			end
		end
	end

	for plr, bb in pairs(espUnderItems) do
		if not plr.Parent then
			if bb and bb.Parent then bb:Destroy() end
			espUnderItems[plr] = nil
		end
	end

	-- Atualiza lista suspensa com nome de todos os itens para clicar e pegar
	local listSigParts = {}
	for i, itemData in ipairs(allTools) do
		table.insert(listSigParts, i .. ":" .. itemData.owner .. ":" .. itemData.name)
	end
	local listSig = table.concat(listSigParts, "|")
	if listSig ~= lastListSignature then
		lastListSignature = listSig
		for _, child in ipairs(itemsDropdownFrame:GetChildren()) do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end

		if #allTools == 0 then
			local emptyBtn = Instance.new("TextButton")
			emptyBtn.Size = UDim2.new(1, -6, 0, 28)
			emptyBtn.BackgroundColor3 = Color3.fromRGB(30, 33, 42)
			emptyBtn.Text = "Nenhum item encontrado"
			emptyBtn.TextColor3 = Color3.fromRGB(160, 166, 180)
			emptyBtn.Font = Enum.Font.Gotham
			emptyBtn.TextSize = 11
			emptyBtn.Parent = itemsDropdownFrame
			Instance.new("UICorner", emptyBtn).CornerRadius = UDim.new(0, 6)
		else
			for idx, itemData in ipairs(allTools) do
				local pickBtn = Instance.new("TextButton")
				pickBtn.LayoutOrder = idx
				pickBtn.Size = UDim2.new(1, -6, 0, 30)
				pickBtn.BackgroundColor3 = Color3.fromRGB(30, 34, 46)
				pickBtn.Text = "  " .. itemData.name .. "  (" .. itemData.owner .. ")"
				pickBtn.TextColor3 = Color3.fromRGB(240, 244, 255)
				pickBtn.Font = Enum.Font.GothamBold
				pickBtn.TextSize = 11
				pickBtn.TextXAlignment = Enum.TextXAlignment.Left
				pickBtn.TextTruncate = Enum.TextTruncate.AtEnd
				pickBtn.Parent = itemsDropdownFrame
				Instance.new("UICorner", pickBtn).CornerRadius = UDim.new(0, 6)

				pickBtn.MouseButton1Click:Connect(function()
					giveToolToMyInventory(itemData.tool)
					TweenService:Create(pickBtn, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(0, 180, 100) }):Play()
					task.delay(0.18, function()
						if pickBtn and pickBtn.Parent then
							TweenService:Create(pickBtn, TweenInfo.new(0.15), { BackgroundColor3 = Color3.fromRGB(30, 34, 46) }):Play()
						end
					end)
				end)
			end
		end
	end
end

local function toggleInventoryEsp(enabled)
	state.inventoryEsp = enabled
	lastUnderSignature = ""
	lastListSignature = ""
	updateOpponentItemsVisuals()
end

-- ==========================================
-- LIMPEZA AO SAIR / REMOVER JOGADORES
-- ==========================================
trackConnection(Players.PlayerAdded:Connect(function(plr)
	trackConnection(plr.CharacterAdded:Connect(function()
		task.wait(0.2)
		if state.wallEsp then
			applyHighlightToPlayer(plr)
		end
		if state.nameEsp then
			applyNameTagToPlayer(plr)
		end
	end))
end))

trackConnection(Players.PlayerRemoving:Connect(function(plr)
	if espHighlights[plr] then
		espHighlights[plr]:Destroy()
		espHighlights[plr] = nil
	end
	if espNameTags[plr] then
		espNameTags[plr]:Destroy()
		espNameTags[plr] = nil
	end
	if espUnderItems[plr] then
		espUnderItems[plr]:Destroy()
		espUnderItems[plr] = nil
	end
	if espLines[plr] then
		safeRemoveLine(espLines[plr])
		espLines[plr] = nil
	end
	if espBoxes[plr] then
		clearAllBoxes()
		if state.boxEsp then
			for _, other in ipairs(Players:GetPlayers()) do
				if other ~= LocalPlayer then getOrCreateBox(other) end
			end
		end
	end
	if espHealthBars[plr] then
		clearAllHealthBars()
		if state.healthEsp then
			for _, other in ipairs(Players:GetPlayers()) do
				if other ~= LocalPlayer then getOrCreateHealthBar(other) end
			end
		end
	end
	if espSkeletons[plr] then
		for _, l in ipairs(espSkeletons[plr]) do
			safeRemoveLine(l)
		end
		espSkeletons[plr] = nil
	end
end))

-- ==========================================
-- FUNÇÃO: TELEPORTAR PARA A PESSOA MAIS PRÓXIMA
-- ==========================================
local function getClosestPlayer()
	local myChar = LocalPlayer.Character
	local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
	if not myRoot then return nil, math.huge end

	local closestPlr = nil
	local shortestDist = math.huge

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local targetChar = plr.Character
			local targetRoot = targetChar and targetChar:FindFirstChild("HumanoidRootPart")
			local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")
			if targetRoot and (not targetHum or targetHum.Health > 0) then
				local dist = (targetRoot.Position - myRoot.Position).Magnitude
				if dist < shortestDist then
					shortestDist = dist
					closestPlr = plr
				end
			end
		end
	end

	return closestPlr, shortestDist
end

local function teleportToClosestPlayer()
	local myChar = LocalPlayer.Character
	local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
	if not myRoot then return end

	local closestPlr = getClosestPlayer()
	if closestPlr and closestPlr.Character then
		local targetRoot = closestPlr.Character:FindFirstChild("HumanoidRootPart")
		if targetRoot then
			myRoot.CFrame = targetRoot.CFrame * CFrame.new(0, 0, 3.5)
		end
	end
end

-- ==========================================
-- FUNÇÃO: VOAR PARA FRENTE / TRÁS ATRAVESSANDO PAREDES
-- ==========================================
local flyBodyVelocity = nil
local flyBodyGyro = nil

local function stopFly()
	if flyBodyVelocity then
		flyBodyVelocity:Destroy()
		flyBodyVelocity = nil
	end
	if flyBodyGyro then
		flyBodyGyro:Destroy()
		flyBodyGyro = nil
	end
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.PlatformStand = false
	end
	if not state.noclip and char then
		setCharacterCanCollide(char, true)
	end
end

local function ensureFlyObjects(rootPart)
	if not flyBodyVelocity or not flyBodyVelocity.Parent then
		flyBodyVelocity = Instance.new("BodyVelocity")
		flyBodyVelocity.MaxForce = Vector3.new(1e6, 1e6, 1e6)
		flyBodyVelocity.Velocity = Vector3.zero
		flyBodyVelocity.Parent = rootPart
	end
	if not flyBodyGyro or not flyBodyGyro.Parent then
		flyBodyGyro = Instance.new("BodyGyro")
		flyBodyGyro.MaxTorque = Vector3.new(1e6, 1e6, 1e6)
		flyBodyGyro.P = 1e4
		flyBodyGyro.CFrame = rootPart.CFrame
		flyBodyGyro.Parent = rootPart
	end
end

local function toggleFlyNoclip(enabled)
	state.flyNoclip = enabled
	if not enabled then
		stopFly()
	end
end

-- ==========================================
-- LOOP PRINCIPAL
-- ==========================================
local invAccumulator = 0

trackConnection(RunService.RenderStepped:Connect(function(dt)
	Camera = workspace.CurrentCamera
	if not Camera then return end

	applyFullbrightFrame()

	local viewportSize = Camera.ViewportSize
	local topCenter = Vector2.new(viewportSize.X * 0.5, 0)

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local char = plr.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hrp = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Head"))
			local validTarget = char and hrp and (not hum or hum.Health > 0)

			local boxInfo = nil
			if validTarget and (state.boxEsp or state.healthEsp or state.lineEsp) then
				boxInfo = getCharacterBoxScreen(char, Camera)
			end

			if state.boxEsp and hasDrawing then
				local box = getOrCreateBox(plr)
				if box and boxInfo then
					local tl = Vector2.new(boxInfo.left, boxInfo.top)
					local tr = Vector2.new(boxInfo.left + boxInfo.width, boxInfo.top)
					local bl = Vector2.new(boxInfo.left, boxInfo.top + boxInfo.height)
					local br = Vector2.new(boxInfo.left + boxInfo.width, boxInfo.top + boxInfo.height)

					box.top.From = tl
					box.top.To = tr
					box.bottom.From = bl
					box.bottom.To = br
					box.left.From = tl
					box.left.To = bl
					box.right.From = tr
					box.right.To = br

					setBoxVisible(box, true)
				elseif box then
					setBoxVisible(box, false)
				end
			elseif hasDrawing and espBoxes[plr] then
				setBoxVisible(espBoxes[plr], false)
			end

			if state.healthEsp and hasDrawing then
				local hBar = getOrCreateHealthBar(plr)
				if hBar and boxInfo and hum and hum.MaxHealth > 0 then
					local ratio = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
					local barX = boxInfo.left - 5
					local topY = boxInfo.top
					local botY = boxInfo.top + boxInfo.height
					local filledTopY = botY - (botY - topY) * ratio

					hBar.bg.From = Vector2.new(barX, topY)
					hBar.bg.To = Vector2.new(barX, botY)

					hBar.fill.From = Vector2.new(barX, botY)
					hBar.fill.To = Vector2.new(barX, filledTopY)
					hBar.fill.Color = getHealthColor(ratio)

					setHealthBarVisible(hBar, true)
				elseif hBar then
					setHealthBarVisible(hBar, false)
				end
			elseif hasDrawing and espHealthBars[plr] then
				setHealthBarVisible(espHealthBars[plr], false)
			end

			if state.lineEsp and hasDrawing then
				local line = getOrCreateLine(plr)
				if line and validTarget then
					local target2D = nil
					if boxInfo then
						target2D = boxInfo.topCenter
					else
						local screenPos = Camera:WorldToViewportPoint(hrp.Position)
						target2D = Vector2.new(screenPos.X, screenPos.Y)
						if screenPos.Z < 0 then
							target2D = Vector2.new(viewportSize.X - screenPos.X, viewportSize.Y)
						end
					end

					line.From = topCenter
					line.To = target2D
					line.Color = Color3.fromRGB(0, 255, 100)
					line.Thickness = 1.5
					line.Visible = true
				elseif line then
					line.Visible = false
				end
			elseif hasDrawing and espLines[plr] then
				espLines[plr].Visible = false
			end

			if state.skeletonEsp and hasDrawing then
				local skelLines = getOrCreateSkeleton(plr)
				local pairsList = validTarget and getSkeletonBonePairs(char) or nil
				if skelLines and pairsList then
					for idx = 1, SKELETON_SEGMENTS do
						local line = skelLines[idx]
						local pair = pairsList[idx]
						if pair then
							local pA = projectPoint2D(pair[1], Camera)
							local pB = projectPoint2D(pair[2], Camera)
							if pA and pB then
								line.From = pA
								line.To = pB
								line.Color = Color3.fromRGB(255, 255, 255)
								line.Thickness = 1.6
								line.Visible = true
							else
								line.Visible = false
							end
						else
							line.Visible = false
						end
					end
				elseif skelLines then
					hideSkeleton(skelLines)
				end
			elseif hasDrawing and espSkeletons[plr] then
				hideSkeleton(espSkeletons[plr])
			end
		end
	end

	if state.nameEsp then
		local myChar = LocalPlayer.Character
		local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
		for plr, bb in pairs(espNameTags) do
			local lbl = bb:FindFirstChildOfClass("TextLabel")
			local tChar = plr.Character
			local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart")
			if lbl and myRoot and tRoot then
				local dist = math.floor((tRoot.Position - myRoot.Position).Magnitude)
				lbl.Text = plr.DisplayName .. " [" .. dist .. "m]"
			end
		end
	end

	if state.inventoryEsp then
		invAccumulator = invAccumulator + (dt or 0)
		if invAccumulator >= 0.3 then
			invAccumulator = 0
			updateOpponentItemsVisuals()
		end
	end

	if state.flyNoclip then
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")

		if char and hum and root then
			hum.PlatformStand = true
			setCharacterCanCollide(char, false)
			ensureFlyObjects(root)

			local moveDir = hum.MoveDirection
			local lookVec = Camera.CFrame.LookVector
			local rightVec = Camera.CFrame.RightVector

			local forwardAmount = moveDir:Dot(lookVec)
			local rightAmount = moveDir:Dot(rightVec)

			local desiredVelocity = Vector3.zero
			if moveDir.Magnitude > 0.05 then
				desiredVelocity = (lookVec * forwardAmount + rightVec * rightAmount).Unit * state.flySpeed
			end

			flyBodyVelocity.Velocity = desiredVelocity
			flyBodyGyro.CFrame = CFrame.lookAt(root.Position, root.Position + lookVec)
		end
	elseif state.noclip and LocalPlayer.Character then
		setCharacterCanCollide(LocalPlayer.Character, false)
	end

	local myChar = LocalPlayer.Character
	local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
	if myHum then
		if state.superSpeed and myHum.WalkSpeed ~= state.walkSpeed then
			myHum.WalkSpeed = state.walkSpeed
		end
		if state.superJump then
			if not myHum.UseJumpPower then
				myHum.UseJumpPower = true
			end
			if myHum.JumpPower ~= state.jumpHeight then
				myHum.JumpPower = state.jumpHeight
			end
		end
	end
end))

trackConnection(LocalPlayer.CharacterAdded:Connect(function(char)
	task.wait(0.25)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		if state.superSpeed then
			hum.WalkSpeed = state.walkSpeed
		end
		applyJumpToHumanoid(hum)
	end
end))

-- ==========================================
-- BOTÃO FLUTUANTE E JANELA NO ESTILO DA IMAGEM
-- ==========================================
local floatToggle = Instance.new("TextButton")
floatToggle.Name = "FloatToggle"
floatToggle.Size = UDim2.new(0, 128, 0, 38)
floatToggle.Position = UDim2.new(0, 14, 0.5, -19)
floatToggle.BackgroundColor3 = Color3.fromRGB(20, 21, 25)
floatToggle.TextColor3 = Color3.fromRGB(240, 242, 245)
floatToggle.Font = Enum.Font.GothamBold
floatToggle.TextSize = 13
floatToggle.Text = "Abrir Painel"
floatToggle.AutoButtonColor = false
floatToggle.Parent = screenGui
Instance.new("UICorner", floatToggle).CornerRadius = UDim.new(0, 9)

local floatStroke = Instance.new("UIStroke", floatToggle)
floatStroke.Color = Color3.fromRGB(48, 52, 62)
floatStroke.Thickness = 1.2

local mainWindow = Instance.new("Frame")
mainWindow.Name = "MainWindow"
mainWindow.Size = UDim2.new(0, 520, 0, 330)
mainWindow.Position = UDim2.new(0.5, -260, 0.5, -165)
mainWindow.BackgroundColor3 = Color3.fromRGB(16, 17, 20)
mainWindow.BorderSizePixel = 0
mainWindow.ClipsDescendants = true
mainWindow.Visible = false
mainWindow.Parent = screenGui
Instance.new("UICorner", mainWindow).CornerRadius = UDim.new(0, 14)

local winStroke = Instance.new("UIStroke", mainWindow)
winStroke.Color = Color3.fromRGB(36, 39, 46)
winStroke.Thickness = 1.2

local function setPanelVisible(open)
	state.panelOpen = open
	floatToggle.Text = open and "Fechar Painel" or "Abrir Painel"
	if open then
		mainWindow.Size = UDim2.new(0, 520, 0, 0)
		mainWindow.Visible = true
		TweenService:Create(mainWindow, TweenInfo.new(0.24, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = UDim2.new(0, 520, 0, 330)
		}):Play()
	else
		local tw = TweenService:Create(mainWindow, TweenInfo.new(0.18, Enum.EasingStyle.Quart, Enum.EasingDirection.In), {
			Size = UDim2.new(0, 520, 0, 0)
		})
		tw:Play()
		tw.Completed:Once(function()
			if not state.panelOpen then
				mainWindow.Visible = false
			end
		end)
	end
end

do
	local dragging, dragInput, dragStart, startPos, moved = false, nil, nil, nil, 0

	floatToggle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = floatToggle.Position
			moved = 0
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)

	floatToggle.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input == dragInput and dragging then
			local delta = input.Position - dragStart
			moved = math.max(moved, delta.Magnitude)
			floatToggle.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end)

	floatToggle.MouseButton1Click:Connect(function()
		if moved < 8 then
			setPanelVisible(not state.panelOpen)
		end
	end)
end

local sidebar = Instance.new("Frame")
sidebar.Name = "Sidebar"
sidebar.Size = UDim2.new(0, 168, 1, 0)
sidebar.BackgroundColor3 = Color3.fromRGB(19, 20, 24)
sidebar.BorderSizePixel = 0
sidebar.Parent = mainWindow

local sideDivider = Instance.new("Frame")
sideDivider.Size = UDim2.new(0, 1, 1, 0)
sideDivider.Position = UDim2.new(1, -1, 0, 0)
sideDivider.BackgroundColor3 = Color3.fromRGB(32, 35, 42)
sideDivider.BorderSizePixel = 0
sideDivider.Parent = sidebar

local hubTitle = Instance.new("TextLabel")
hubTitle.Size = UDim2.new(1, -16, 0, 20)
hubTitle.Position = UDim2.new(0, 14, 0, 14)
hubTitle.BackgroundTransparency = 1
hubTitle.Text = "Lider Hub"
hubTitle.TextColor3 = Color3.fromRGB(245, 247, 250)
hubTitle.Font = Enum.Font.GothamBold
hubTitle.TextSize = 14
hubTitle.TextXAlignment = Enum.TextXAlignment.Left
hubTitle.Parent = sidebar

local hubSub = Instance.new("TextLabel")
hubSub.Size = UDim2.new(1, -16, 0, 14)
hubSub.Position = UDim2.new(0, 14, 0, 32)
hubSub.BackgroundTransparency = 1
hubSub.Text = "mobile & pc"
hubSub.TextColor3 = Color3.fromRGB(130, 136, 150)
hubSub.Font = Enum.Font.Gotham
hubSub.TextSize = 11
hubSub.TextXAlignment = Enum.TextXAlignment.Left
hubSub.Parent = sidebar

local profileBox = Instance.new("Frame")
profileBox.Size = UDim2.new(1, -16, 0, 44)
profileBox.Position = UDim2.new(0, 8, 1, -52)
profileBox.BackgroundColor3 = Color3.fromRGB(25, 27, 32)
profileBox.BorderSizePixel = 0
profileBox.Parent = sidebar
Instance.new("UICorner", profileBox).CornerRadius = UDim.new(0, 8)

local avatarImg = Instance.new("ImageLabel")
avatarImg.Size = UDim2.new(0, 28, 0, 28)
avatarImg.Position = UDim2.new(0, 8, 0.5, -14)
avatarImg.BackgroundColor3 = Color3.fromRGB(40, 44, 54)
avatarImg.Image = "rbxthumb://type=AvatarHeadShot&id=" .. LocalPlayer.UserId .. "&w=150&h=150"
avatarImg.Parent = profileBox
Instance.new("UICorner", avatarImg).CornerRadius = UDim.new(1, 0)

local pName = Instance.new("TextLabel")
pName.Size = UDim2.new(1, -44, 0, 15)
pName.Position = UDim2.new(0, 42, 0, 6)
pName.BackgroundTransparency = 1
pName.Text = LocalPlayer.DisplayName
pName.TextColor3 = Color3.fromRGB(235, 238, 245)
pName.Font = Enum.Font.GothamBold
pName.TextSize = 11
pName.TextXAlignment = Enum.TextXAlignment.Left
pName.TextTruncate = Enum.TextTruncate.AtEnd
pName.Parent = profileBox

local pUser = Instance.new("TextLabel")
pUser.Size = UDim2.new(1, -44, 0, 14)
pUser.Position = UDim2.new(0, 42, 0, 21)
pUser.BackgroundTransparency = 1
pUser.Text = "@" .. LocalPlayer.Name
pUser.TextColor3 = Color3.fromRGB(130, 136, 150)
pUser.Font = Enum.Font.Gotham
pUser.TextSize = 10
pUser.TextXAlignment = Enum.TextXAlignment.Left
pUser.TextTruncate = Enum.TextTruncate.AtEnd
pUser.Parent = profileBox

local rightArea = Instance.new("Frame")
rightArea.Name = "RightArea"
rightArea.Size = UDim2.new(1, -168, 1, 0)
rightArea.Position = UDim2.new(0, 168, 0, 0)
rightArea.BackgroundColor3 = Color3.fromRGB(16, 17, 20)
rightArea.BorderSizePixel = 0
rightArea.Parent = mainWindow

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.new(0, 26, 0, 26)
minBtn.Position = UDim2.new(1, -64, 0, 10)
minBtn.BackgroundColor3 = Color3.fromRGB(26, 28, 34)
minBtn.TextColor3 = Color3.fromRGB(200, 205, 215)
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 14
minBtn.Text = "-"
minBtn.Parent = rightArea
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

local closeWinBtn = Instance.new("TextButton")
closeWinBtn.Size = UDim2.new(0, 26, 0, 26)
closeWinBtn.Position = UDim2.new(1, -34, 0, 10)
closeWinBtn.BackgroundColor3 = Color3.fromRGB(36, 26, 28)
closeWinBtn.TextColor3 = Color3.fromRGB(240, 110, 110)
closeWinBtn.Font = Enum.Font.GothamBold
closeWinBtn.TextSize = 13
closeWinBtn.Text = "X"
closeWinBtn.Parent = rightArea
Instance.new("UICorner", closeWinBtn).CornerRadius = UDim.new(0, 6)

minBtn.MouseButton1Click:Connect(function()
	setPanelVisible(false)
end)

closeWinBtn.MouseButton1Click:Connect(function()
	setPanelVisible(false)
end)

do
	local dragging, dragInput, dragStart, startPos = false, nil, nil, nil
	local dragBar = Instance.new("Frame")
	dragBar.Size = UDim2.new(1, -74, 0, 42)
	dragBar.BackgroundTransparency = 1
	dragBar.Parent = rightArea

	dragBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = mainWindow.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)

	dragBar.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input == dragInput and dragging then
			local delta = input.Position - dragStart
			mainWindow.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end)
end

local sectionTitle = Instance.new("TextLabel")
sectionTitle.Size = UDim2.new(1, -90, 0, 26)
sectionTitle.Position = UDim2.new(0, 16, 0, 12)
sectionTitle.BackgroundTransparency = 1
sectionTitle.Text = "Main Menu"
sectionTitle.TextColor3 = Color3.fromRGB(240, 243, 248)
sectionTitle.Font = Enum.Font.GothamBold
sectionTitle.TextSize = 15
sectionTitle.TextXAlignment = Enum.TextXAlignment.Left
sectionTitle.Parent = rightArea

local pageMain = Instance.new("ScrollingFrame")
pageMain.Name = "Page_Main"
pageMain.Size = UDim2.new(1, -24, 1, -50)
pageMain.Position = UDim2.new(0, 12, 0, 44)
pageMain.BackgroundTransparency = 1
pageMain.BorderSizePixel = 0
pageMain.ScrollBarThickness = 3
pageMain.ScrollBarImageColor3 = Color3.fromRGB(60, 130, 240)
pageMain.CanvasSize = UDim2.new(0, 0, 0, 0)
pageMain.AutomaticCanvasSize = Enum.AutomaticSize.Y
pageMain.Visible = true
pageMain.Parent = rightArea

local listMain = Instance.new("UIListLayout", pageMain)
listMain.Padding = UDim.new(0, 8)
listMain.SortOrder = Enum.SortOrder.LayoutOrder

local pageVisual = Instance.new("ScrollingFrame")
pageVisual.Name = "Page_Visual"
pageVisual.Size = UDim2.new(1, -24, 1, -50)
pageVisual.Position = UDim2.new(0, 12, 0, 44)
pageVisual.BackgroundTransparency = 1
pageVisual.BorderSizePixel = 0
pageVisual.ScrollBarThickness = 3
pageVisual.ScrollBarImageColor3 = Color3.fromRGB(60, 130, 240)
pageVisual.CanvasSize = UDim2.new(0, 0, 0, 0)
pageVisual.AutomaticCanvasSize = Enum.AutomaticSize.Y
pageVisual.Visible = false
pageVisual.Parent = rightArea

local listVisual = Instance.new("UIListLayout", pageVisual)
listVisual.Padding = UDim.new(0, 8)
listVisual.SortOrder = Enum.SortOrder.LayoutOrder

local tabButtons = {}

local function createTabButton(order, labelText, targetPage, sectionLabel)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -16, 0, 34)
	btn.Position = UDim2.new(0, 8, 0, 56 + (order - 1) * 40)
	btn.BackgroundColor3 = order == 1 and Color3.fromRGB(31, 33, 40) or Color3.fromRGB(19, 20, 24)
	btn.TextColor3 = order == 1 and Color3.fromRGB(245, 247, 250) or Color3.fromRGB(150, 156, 170)
	btn.Font = Enum.Font.GothamMedium
	btn.TextSize = 13
	btn.Text = "  " .. labelText
	btn.TextXAlignment = Enum.TextXAlignment.Left
	btn.AutoButtonColor = false
	btn.Parent = sidebar
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)

	table.insert(tabButtons, { button = btn, page = targetPage, title = sectionLabel })

	btn.MouseButton1Click:Connect(function()
		sectionTitle.Text = sectionLabel
		for _, item in ipairs(tabButtons) do
			local selected = (item.button == btn)
			item.page.Visible = selected
			TweenService:Create(item.button, TweenInfo.new(0.15), {
				BackgroundColor3 = selected and Color3.fromRGB(31, 33, 40) or Color3.fromRGB(19, 20, 24),
				TextColor3 = selected and Color3.fromRGB(245, 247, 250) or Color3.fromRGB(150, 156, 170)
			}):Play()
		end
	end)
end

createTabButton(1, "Main", pageMain, "Main Menu")
createTabButton(2, "Visual & ESP", pageVisual, "Visual & ESP")

-- ==========================================
-- COMPONENTES DE CARTÃO (TOGGLE / ACTION / SLIDER)
-- ==========================================
local function createToggleCard(parent, order, title, subtitle, initialState, onToggle)
	local active = initialState or false

	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.Size = UDim2.new(1, -6, 0, 52)
	card.BackgroundColor3 = Color3.fromRGB(23, 25, 31)
	card.BorderSizePixel = 0
	card.Parent = parent
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)

	local stroke = Instance.new("UIStroke", card)
	stroke.Color = Color3.fromRGB(35, 38, 46)
	stroke.Thickness = 1

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(1, -76, 0, 20)
	tLbl.Position = UDim2.new(0, 12, 0, 7)
	tLbl.BackgroundTransparency = 1
	tLbl.Text = title
	tLbl.TextColor3 = Color3.fromRGB(240, 243, 248)
	tLbl.Font = Enum.Font.GothamBold
	tLbl.TextSize = 13
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Parent = card

	local sLbl = Instance.new("TextLabel")
	sLbl.Size = UDim2.new(1, -76, 0, 16)
	sLbl.Position = UDim2.new(0, 12, 0, 27)
	sLbl.BackgroundTransparency = 1
	sLbl.Text = subtitle
	sLbl.TextColor3 = Color3.fromRGB(135, 142, 156)
	sLbl.Font = Enum.Font.Gotham
	sLbl.TextSize = 11
	sLbl.TextXAlignment = Enum.TextXAlignment.Left
	sLbl.Parent = card

	local switchBg = Instance.new("TextButton")
	switchBg.Size = UDim2.new(0, 44, 0, 24)
	switchBg.Position = UDim2.new(1, -56, 0.5, -12)
	switchBg.BackgroundColor3 = active and Color3.fromRGB(52, 130, 246) or Color3.fromRGB(42, 45, 54)
	switchBg.Text = ""
	switchBg.AutoButtonColor = false
	switchBg.Parent = card
	Instance.new("UICorner", switchBg).CornerRadius = UDim.new(1, 0)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0, 18, 0, 18)
	knob.Position = active and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9)
	knob.BackgroundColor3 = Color3.fromRGB(245, 247, 250)
	knob.BorderSizePixel = 0
	knob.Parent = switchBg
	Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

	local function applySwitch()
		TweenService:Create(switchBg, TweenInfo.new(0.16), {
			BackgroundColor3 = active and Color3.fromRGB(52, 130, 246) or Color3.fromRGB(42, 45, 54)
		}):Play()
		TweenService:Create(knob, TweenInfo.new(0.16), {
			Position = active and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9)
		}):Play()
		onToggle(active)
	end

	switchBg.MouseButton1Click:Connect(function()
		active = not active
		applySwitch()
	end)
end

local function createActionCard(parent, order, title, subtitle, btnText, onClick)
	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.Size = UDim2.new(1, -6, 0, 52)
	card.BackgroundColor3 = Color3.fromRGB(23, 25, 31)
	card.BorderSizePixel = 0
	card.Parent = parent
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)

	local stroke = Instance.new("UIStroke", card)
	stroke.Color = Color3.fromRGB(35, 38, 46)
	stroke.Thickness = 1

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(1, -116, 0, 20)
	tLbl.Position = UDim2.new(0, 12, 0, 7)
	tLbl.BackgroundTransparency = 1
	tLbl.Text = title
	tLbl.TextColor3 = Color3.fromRGB(240, 243, 248)
	tLbl.Font = Enum.Font.GothamBold
	tLbl.TextSize = 13
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Parent = card

	local sLbl = Instance.new("TextLabel")
	sLbl.Size = UDim2.new(1, -116, 0, 16)
	sLbl.Position = UDim2.new(0, 12, 0, 27)
	sLbl.BackgroundTransparency = 1
	sLbl.Text = subtitle
	sLbl.TextColor3 = Color3.fromRGB(135, 142, 156)
	sLbl.Font = Enum.Font.Gotham
	sLbl.TextSize = 11
	sLbl.TextXAlignment = Enum.TextXAlignment.Left
	sLbl.Parent = card

	local actBtn = Instance.new("TextButton")
	actBtn.Size = UDim2.new(0, 92, 0, 28)
	actBtn.Position = UDim2.new(1, -104, 0.5, -14)
	actBtn.BackgroundColor3 = Color3.fromRGB(52, 130, 246)
	actBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	actBtn.Font = Enum.Font.GothamBold
	actBtn.TextSize = 11
	actBtn.Text = btnText
	actBtn.Parent = card
	Instance.new("UICorner", actBtn).CornerRadius = UDim.new(0, 6)

	actBtn.MouseButton1Click:Connect(function()
		TweenService:Create(actBtn, TweenInfo.new(0.08), { BackgroundColor3 = Color3.fromRGB(80, 155, 255) }):Play()
		task.delay(0.1, function()
			if actBtn and actBtn.Parent then
				TweenService:Create(actBtn, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(52, 130, 246) }):Play()
			end
		end)
		onClick()
	end)
end

local function createSliderCard(parent, order, title, subtitle, minVal, maxVal, defaultVal, onChanged)
	local currentVal = defaultVal

	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.Size = UDim2.new(1, -6, 0, 56)
	card.BackgroundColor3 = Color3.fromRGB(23, 25, 31)
	card.BorderSizePixel = 0
	card.Parent = parent
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)

	local stroke = Instance.new("UIStroke", card)
	stroke.Color = Color3.fromRGB(35, 38, 46)
	stroke.Thickness = 1

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(0.55, 0, 0, 20)
	tLbl.Position = UDim2.new(0, 12, 0, 7)
	tLbl.BackgroundTransparency = 1
	tLbl.Text = title
	tLbl.TextColor3 = Color3.fromRGB(240, 243, 248)
	tLbl.Font = Enum.Font.GothamBold
	tLbl.TextSize = 13
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Parent = card

	local sLbl = Instance.new("TextLabel")
	sLbl.Size = UDim2.new(0.55, 0, 0, 16)
	sLbl.Position = UDim2.new(0, 12, 0, 28)
	sLbl.BackgroundTransparency = 1
	sLbl.Text = subtitle
	sLbl.TextColor3 = Color3.fromRGB(135, 142, 156)
	sLbl.Font = Enum.Font.Gotham
	sLbl.TextSize = 11
	sLbl.TextXAlignment = Enum.TextXAlignment.Left
	sLbl.Parent = card

	local valLbl = Instance.new("TextLabel")
	valLbl.Size = UDim2.new(0, 38, 0, 20)
	valLbl.Position = UDim2.new(1, -154, 0.5, -10)
	valLbl.BackgroundTransparency = 1
	valLbl.Text = tostring(currentVal)
	valLbl.TextColor3 = Color3.fromRGB(220, 226, 238)
	valLbl.Font = Enum.Font.GothamBold
	valLbl.TextSize = 12
	valLbl.TextXAlignment = Enum.TextXAlignment.Right
	valLbl.Parent = card

	local track = Instance.new("Frame")
	track.Size = UDim2.new(0, 102, 0, 5)
	track.Position = UDim2.new(1, -110, 0.5, -2.5)
	track.BackgroundColor3 = Color3.fromRGB(46, 50, 60)
	track.BorderSizePixel = 0
	track.Parent = card
	Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

	local ratio = math.clamp((currentVal - minVal) / (maxVal - minVal), 0, 1)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(ratio, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(52, 130, 246)
	fill.BorderSizePixel = 0
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

	local thumb = Instance.new("TextButton")
	thumb.Size = UDim2.new(0, 14, 0, 14)
	thumb.Position = UDim2.new(ratio, -7, 0.5, -7)
	thumb.BackgroundColor3 = Color3.fromRGB(245, 247, 250)
	thumb.Text = ""
	thumb.AutoButtonColor = false
	thumb.Parent = track
	Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)

	local draggingSlider = false

	local function updateFromX(posX)
		local absX = track.AbsolutePosition.X
		local absW = math.max(track.AbsoluteSize.X, 1)
		local r = math.clamp((posX - absX) / absW, 0, 1)
		local snapped = math.floor(minVal + r * (maxVal - minVal) + 0.5)
		currentVal = snapped
		local realR = (snapped - minVal) / (maxVal - minVal)
		fill.Size = UDim2.new(realR, 0, 1, 0)
		thumb.Position = UDim2.new(realR, -7, 0.5, -7)
		valLbl.Text = tostring(snapped)
		onChanged(snapped)
	end

	thumb.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingSlider = true
			updateFromX(input.Position.X)
		end
	end)

	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingSlider = true
			updateFromX(input.Position.X)
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if draggingSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			updateFromX(input.Position.X)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingSlider = false
		end
	end)
end

-- ==========================================
-- PREENCHENDO AS ABAS
-- ==========================================
createToggleCard(pageMain, 1, "Super Speed", "Aumenta velocidade de corrida", false, function(enabled)
	state.superSpeed = enabled
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = enabled and state.walkSpeed or 16
	end
end)

createSliderCard(pageMain, 2, "Run Speed", "Ajustar velocidade de corrida", 16, 150, state.walkSpeed, function(val)
	state.walkSpeed = val
	if state.superSpeed then
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.WalkSpeed = val
		end
	end
end)

createToggleCard(pageMain, 3, "Super Jump", "Aumenta a altura do pulo", false, function(enabled)
	state.superJump = enabled
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	applyJumpToHumanoid(hum)
end)

createSliderCard(pageMain, 4, "Jump Height", "Aumentar ou diminuir altura do pulo", 50, 250, state.jumpHeight, function(val)
	state.jumpHeight = val
	if state.superJump then
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		applyJumpToHumanoid(hum)
	end
end)

createActionCard(pageMain, 5, "TP Closest Player", "Teleporta para o jogador mais próximo", "Teleportar", function()
	teleportToClosestPlayer()
end)

createToggleCard(pageMain, 6, "Fly + Noclip", "Voa frente/trás pelo analógico e passa paredes", false, function(enabled)
	toggleFlyNoclip(enabled)
end)

createToggleCard(pageMain, 7, "Noclip", "Desativa colisão para atravessar parede", false, function(enabled)
	toggleNoclip(enabled)
end)

createToggleCard(pageVisual, 1, "Box ESP", "Quadrado no tamanho do personagem atrás de paredes", false, function(enabled)
	toggleBoxEsp(enabled)
end)

createToggleCard(pageVisual, 2, "Health ESP", "Barra fina ao lado do quadrado (verde/amarelo/vermelho)", false, function(enabled)
	toggleHealthEsp(enabled)
end)

createToggleCard(pageVisual, 3, "Skeleton ESP", "Esqueleto dentro do corpo/caixa do personagem", false, function(enabled)
	toggleSkeletonEsp(enabled)
end)

createToggleCard(pageVisual, 4, "Line ESP (Verde)", "Linha verde do topo central até o topo do box", false, function(enabled)
	toggleLineEsp(enabled)
end)

createToggleCard(pageVisual, 5, "Name ESP", "Mostra nome e distância da pessoa", false, function(enabled)
	toggleNameEsp(enabled)
end)

createToggleCard(pageVisual, 6, "Inventory ESP", "Itens embaixo de cada oponente + barra para pegar", false, function(enabled)
	toggleInventoryEsp(enabled)
end)

createToggleCard(pageVisual, 7, "Fullbright (Ver no Escuro)", "Deixa claro só para você quando estiver escuro", false, function(enabled)
	toggleFullbright(enabled)
end)
