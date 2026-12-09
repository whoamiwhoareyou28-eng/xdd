--[[
    Cat Farm · Blox Fruits  (v2)
    ------------------------------------------------------------------
    Script de farm independiente y propio. No usa whitelist ni depende
    de ningun hub de pago.

    Uso en el executor:
        loadstring(game:HttpGet("https://raw.githubusercontent.com/whoamiwhoareyou28-eng/xdd/main/cat_farm.lua"))()

    Incluye:
      · Auto Farm SIN elegir mobs: sigue la quest activa y, si no hay
        quest, ataca al enemigo mas cercano de tu nivel. Funciona en
        todos los mares porque no depende de nombres de zonas.
      · Auto Click con intervalo configurable
      · Fast Attack (sin animacion) con velocidad configurable
      · Kill Aura, Auto Skills, equipado automatico
      · Farm de boss, teleport a enemigo, guardar posicion
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")
local TweenService = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer
local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
local CommF_ = Remotes and Remotes:FindFirstChild("CommF_")

-- Remotos de combate (mismos que usa el ataque sin animacion del juego)
local Net = ReplicatedStorage:FindFirstChild("Modules")
Net = Net and Net:FindFirstChild("Net")
local registerAttack = Net and Net:FindFirstChild("RE/RegisterAttack")
local registerHit = Net and Net:FindFirstChild("RE/RegisterHit")

if getgenv().CatFarmLoaded then
    warn("[Cat Farm] el script ya esta en ejecucion; cerrando la instancia anterior")
    pcall(function()
        getgenv().CatFarmUnload()
    end)
end
getgenv().CatFarmLoaded = true

--------------------------------------------------------------------
-- Estado
--------------------------------------------------------------------

local State = {
    autoFarm = false,
    followQuest = true,
    aura = false,
    bossFarm = false,
    boss = nil,
    radius = 150,
    farmDistance = 300,
    attackDelay = 0.15,
    autoClick = false,
    clickDelay = 0.05,
    fastAttack = false,
    fastAttackRate = 8,
    autoSkills = true,
    autoEquip = true,
    bringMob = true,
    notify = true,
    savedPosition = nil,
    running = true,
    selectedEnemy = nil,
}

-- Nivel de cada mob (solo para preferir enemigos acordes a tu nivel).
-- Si el mob no esta en la lista, el fallback usa al enemigo mas cercano,
-- por eso el farm funciona igual en el mar 1, 2 y 3.
local MOB_LEVEL = {
    ["Bandit"] = 1,
    ["Monkey"] = 10,
    ["Brutal Bandit"] = 20,
    ["Desert Bandit"] = 30,
    ["Desert Officer"] = 40,
    ["Snow Bandit"] = 55,
    ["Snowman"] = 60,
    ["Frost Officer"] = 80,
    ["Sky Bandit"] = 90,
    ["Prisoner"] = 100,
    ["Dangerous Prisoner"] = 115,
    ["Toga Warrior"] = 120,
    ["Gladiator"] = 130,
    ["Military Soldier"] = 150,
    ["Military Spy"] = 170,
    ["Fishman Warrior"] = 200,
    ["Fishman Commando"] = 220,
    ["God's Guard"] = 235,
    ["Shanda"] = 250,
    ["Royal Guard"] = 300,
    ["Vice Admiral"] = 400,
}

--------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------

local function character()
    return LocalPlayer.Character
end

local function rootPart()
    local char = character()
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function humanoid()
    local char = character()
    return char and char:FindFirstChildOfClass("Humanoid")
end

local function playerLevel()
    local data = LocalPlayer:FindFirstChild("Data")
    local level = data and data:FindFirstChild("Level")
    return level and level.Value or 1
end

local function alive(mob)
    if not mob or not mob.Parent then
        return false
    end
    local hum = mob:FindFirstChildOfClass("Humanoid")
    return hum ~= nil and hum.Health > 0 and mob:FindFirstChild("HumanoidRootPart") ~= nil
end

local function enemies()
    local folder = workspace:FindFirstChild("Enemies")
    return folder and folder:GetChildren() or {}
end

local function distanceTo(mob)
    local hrp = rootPart()
    local mhrp = mob and mob:FindFirstChild("HumanoidRootPart")
    if not hrp or not mhrp then
        return math.huge
    end
    return (mhrp.Position - hrp.Position).Magnitude
end

local function nearestMob(filter, maxDistance)
    local best, bestDistance
    for _, mob in ipairs(enemies()) do
        if alive(mob) and (filter == nil or filter(mob)) then
            local distance = distanceTo(mob)
            if distance <= maxDistance and (bestDistance == nil or distance < bestDistance) then
                best, bestDistance = mob, distance
            end
        end
    end
    return best
end

local function isBoss(mob)
    local hum = mob:FindFirstChildOfClass("Humanoid")
    return hum ~= nil and hum.MaxHealth >= 2000
end

--------------------------------------------------------------------
-- Quest activa (funciona en cualquier mar, sin nombres de zonas)
--------------------------------------------------------------------

local function questDescription()
    local gui = LocalPlayer:FindFirstChild("PlayerGui")
    local tracked = gui and gui:FindFirstChild("TrackedQuestFrame")
    local frame = tracked and tracked:FindFirstChild("Frame")
    local description = frame and frame:FindFirstChild("description")
    return description and description.Text or ""
end

local function trackedQuestMob()
    local text = questDescription()
    if text == "" then
        return nil
    end
    local name = text:match("[Dd]efeat%s*%d*%s*(.-)$") or text:match("[Dd]efeat%s*(.-)$")
    if not name then
        return nil
    end
    name = name:gsub("%s*%b()", ""):gsub("^%s*(.-)%s*$", "%1")
    if name == "" then
        return nil
    end
    return name
end

--------------------------------------------------------------------
-- Combate
--------------------------------------------------------------------

local function equipWeapon()
    local char = character()
    if not char then
        return
    end
    if char:FindFirstChildOfClass("Tool") then
        return
    end
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local hum = humanoid()
    if not backpack or not hum then
        return
    end
    for _, item in ipairs(backpack:GetChildren()) do
        if item:IsA("Tool") and item:FindFirstChild("Handle") then
            pcall(function()
                hum:EquipTool(item)
            end)
            return
        end
    end
end

-- Ataque normal: activa el arma equipada y hace clic
local function attack()
    local char = character()
    if not char then
        return
    end
    local tool = char:FindFirstChildOfClass("Tool")
    if tool then
        pcall(function()
            tool:Activate()
        end)
    end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton1(Vector2.new(960, 540))
    end)
end

-- Fast attack: manda el golpe directo, sin animacion ni cooldown de arma
local function fastAttack(target)
    if not (registerAttack and registerHit and target) then
        return false
    end
    local mhrp = target:FindFirstChild("HumanoidRootPart")
    if not mhrp then
        return false
    end
    return pcall(function()
        registerAttack:FireServer(0.4)
        registerHit:FireServer(mhrp, { { target, mhrp } })
    end)
end

local SKILL_KEYS = { "Z", "X", "C", "V", "F" }

local function pressKey(key)
    pcall(function()
        VirtualInputManager:SendKeyEvent(true, key, false, game)
        task.wait(0.03)
        VirtualInputManager:SendKeyEvent(false, key, false, game)
    end)
end

local function useSkills()
    for _, key in ipairs(SKILL_KEYS) do
        pressKey(key)
    end
end

-- Acerca el mob al jugador (o el jugador al mob si el mob esta anclado)
local function engage(mob)
    local hrp = rootPart()
    local mhrp = mob and mob:FindFirstChild("HumanoidRootPart")
    if not hrp or not mhrp then
        return false
    end
    if State.bringMob and not mhrp.Anchored then
        if distanceTo(mob) > 6 then
            mhrp.CFrame = hrp.CFrame * CFrame.new(0, 0, -2.5)
        end
    elseif distanceTo(mob) > 12 then
        hrp.CFrame = mhrp.CFrame * CFrame.new(0, 3, 6)
    end
    return true
end

local function teleportToMob(mob)
    local hrp = rootPart()
    local mhrp = mob and mob:FindFirstChild("HumanoidRootPart")
    if not hrp or not mhrp then
        return
    end
    local target = mhrp.CFrame * CFrame.new(0, 3, 6)
    pcall(function()
        local tween = TweenService:Create(hrp, TweenInfo.new(0.35), { CFrame = target })
        tween:Play()
    end)
end

--------------------------------------------------------------------
-- Eleccion automatica de objetivo (sin elegir mobs)
--------------------------------------------------------------------

local function autoFarmTarget()
    -- 1) si hay quest activa, el mob de la quest tiene prioridad
    if State.followQuest then
        local questMob = trackedQuestMob()
        if questMob then
            local target = nearestMob(function(mob)
                return mob.Name == questMob
            end, 4000)
            if target then
                return target
            end
        end
    end

    -- 2) mobs acordes a tu nivel
    local level = playerLevel()
    local target = nearestMob(function(mob)
        local mobLevel = MOB_LEVEL[mob.Name]
        if not mobLevel then
            return false
        end
        return mobLevel <= level + 60 and mobLevel >= math.max(1, level - 150)
    end, State.farmDistance)

    -- 3) cualquier enemigo cercano (lo que permite farmear en el mar 2 y 3)
    return target or nearestMob(nil, State.farmDistance)
end

--------------------------------------------------------------------
-- UI (Rayfield)
--------------------------------------------------------------------

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/rayfield"))()

local Window = Rayfield:CreateWindow({
    Name = "Cat Farm · Blox Fruits",
    Icon = 4483362458,
    LoadingTitle = "Cat Farm",
    LoadingSubtitle = "script propio de farm",
    Theme = "Default",
    ConfigurationSaving = {
        Enabled = true,
        FolderName = "CatFarm",
        FileName = "cat_farm",
    },
    KeySystem = false,
})

local function notify(title, content)
    if not State.notify then
        return
    end
    pcall(function()
        Rayfield:Notify({
            Title = title,
            Content = content,
            Duration = 4,
            Image = 4483362458,
        })
    end)
end

local FarmTab = Window:CreateTab("Farm", 4483362458)
local CombatTab = Window:CreateTab("Combate", 4483362458)
local BossTab = Window:CreateTab("Bosses", 4483362458)
local TeleportTab = Window:CreateTab("Teleport", 4483362458)

--------------------------------------------------------------------
-- Pestana Farm
--------------------------------------------------------------------

FarmTab:CreateParagraph({
    Title = "Auto Farm",
    Content = "No eliges mobs. El script sigue la quest activa; si no hay quest, ataca al enemigo mas cercano de tu nivel. Sirve en el mar 1, 2 y 3.",
})

FarmTab:CreateToggle({
    Name = "Auto Farm (todos los mares)",
    CurrentValue = false,
    Flag = "auto_farm",
    Callback = function(value)
        State.autoFarm = value
        if value then
            equipWeapon()
            notify("Auto Farm", "Farm activado")
        end
    end,
})

FarmTab:CreateToggle({
    Name = "Seguir la quest activa",
    CurrentValue = true,
    Flag = "follow_quest",
    Callback = function(value)
        State.followQuest = value
    end,
})

FarmTab:CreateSlider({
    Name = "Distancia de busqueda",
    Range = { 20, 1500 },
    Increment = 10,
    Suffix = "studs",
    CurrentValue = 300,
    Flag = "farm_distance",
    Callback = function(value)
        State.farmDistance = value
    end,
})

FarmTab:CreateButton({
    Name = "Ir al mob de la quest",
    Callback = function()
        local questMob = trackedQuestMob()
        if not questMob then
            notify("Quest", "No hay quest activa")
            return
        end
        local target = nearestMob(function(mob)
            return mob.Name == questMob
        end, 10000)
        if target then
            teleportToMob(target)
            notify("Quest", "Mob de la quest: " .. questMob)
        else
            notify("Quest", "No encuentro " .. questMob .. " en el mapa")
        end
    end,
})

FarmTab:CreateToggle({
    Name = "Kill Aura",
    CurrentValue = false,
    Flag = "kill_aura",
    Callback = function(value)
        State.aura = value
        if value then
            notify("Kill Aura", "Aura activada")
        end
    end,
})

FarmTab:CreateSlider({
    Name = "Radio de Kill Aura",
    Range = { 20, 500 },
    Increment = 10,
    Suffix = "studs",
    CurrentValue = 150,
    Flag = "aura_radius",
    Callback = function(value)
        State.radius = value
    end,
})

--------------------------------------------------------------------
-- Pestana Combate
--------------------------------------------------------------------

CombatTab:CreateParagraph({
    Title = "Auto Click y Fast Attack",
    Content = "Auto Click hace clic solo. Fast Attack manda el golpe directo al servidor, sin animacion ni espera del arma.",
})

CombatTab:CreateToggle({
    Name = "Auto Click",
    CurrentValue = false,
    Flag = "auto_click",
    Callback = function(value)
        State.autoClick = value
        if value then
            equipWeapon()
            notify("Auto Click", "Auto click activado")
        end
    end,
})

CombatTab:CreateSlider({
    Name = "Intervalo de click",
    Range = { 10, 1000 },
    Increment = 10,
    Suffix = "ms",
    CurrentValue = 50,
    Flag = "click_delay",
    Callback = function(value)
        State.clickDelay = value / 1000
    end,
})

CombatTab:CreateToggle({
    Name = "Fast Attack",
    CurrentValue = false,
    Flag = "fast_attack",
    Callback = function(value)
        State.fastAttack = value
        if value then
            notify("Fast Attack", "Fast attack activado")
        end
    end,
})

CombatTab:CreateSlider({
    Name = "Golpes por segundo",
    Range = { 1, 20 },
    Increment = 1,
    Suffix = "hits/s",
    CurrentValue = 8,
    Flag = "fast_attack_rate",
    Callback = function(value)
        State.fastAttackRate = value
    end,
})

CombatTab:CreateToggle({
    Name = "Auto Skills (Z X C V F)",
    CurrentValue = true,
    Flag = "auto_skills",
    Callback = function(value)
        State.autoSkills = value
    end,
})

CombatTab:CreateToggle({
    Name = "Equipar arma automaticamente",
    CurrentValue = true,
    Flag = "auto_equip",
    Callback = function(value)
        State.autoEquip = value
    end,
})

CombatTab:CreateToggle({
    Name = "Traer mobs al jugador",
    CurrentValue = true,
    Flag = "bring_mob",
    Callback = function(value)
        State.bringMob = value
    end,
})

CombatTab:CreateToggle({
    Name = "Notificaciones",
    CurrentValue = true,
    Flag = "notifications",
    Callback = function(value)
        State.notify = value
    end,
})

CombatTab:CreateButton({
    Name = "Detener todo",
    Callback = function()
        State.autoFarm = false
        State.aura = false
        State.bossFarm = false
        State.autoClick = false
        State.fastAttack = false
        notify("Cat Farm", "Todos los modulos detenidos")
    end,
})

--------------------------------------------------------------------
-- Pestana Bosses
--------------------------------------------------------------------

BossTab:CreateParagraph({
    Title = "Bosses",
    Content = "La lista se llena con los bosses que estan vivos en el mapa. Refresca despues de cambiar de isla.",
})

local bossDropdown

local function bossOptions()
    local options = {}
    for _, mob in ipairs(enemies()) do
        if alive(mob) and isBoss(mob) then
            table.insert(options, mob.Name)
        end
    end
    table.sort(options)
    return options
end

bossDropdown = BossTab:CreateDropdown({
    Name = "Boss",
    Options = bossOptions(),
    CurrentOption = {},
    MultipleOptions = false,
    Flag = "boss_select",
    Callback = function(option)
        State.boss = type(option) == "table" and option[1] or option
    end,
})

BossTab:CreateButton({
    Name = "Refrescar lista",
    Callback = function()
        local options = bossOptions()
        if #options == 0 then
            notify("Bosses", "No se detectaron bosses vivos")
            return
        end
        pcall(function()
            bossDropdown:Refresh(options)
        end)
        notify("Bosses", "Bosses detectados: " .. #options)
    end,
})

BossTab:CreateButton({
    Name = "Teleport al boss",
    Callback = function()
        if not State.boss then
            notify("Bosses", "Elige un boss primero")
            return
        end
        local target = nearestMob(function(mob)
            return mob.Name == State.boss
        end, 10000)
        if target then
            teleportToMob(target)
        else
            notify("Bosses", State.boss .. " no esta en el mapa")
        end
    end,
})

BossTab:CreateToggle({
    Name = "Farm del boss seleccionado",
    CurrentValue = false,
    Flag = "boss_farm",
    Callback = function(value)
        if value and not State.boss then
            notify("Bosses", "Elige un boss antes de activar")
            return
        end
        State.bossFarm = value
    end,
})

--------------------------------------------------------------------
-- Pestana Teleport
--------------------------------------------------------------------

local enemyDropdown = TeleportTab:CreateDropdown({
    Name = "Enemigo en el mapa",
    Options = {},
    CurrentOption = {},
    MultipleOptions = false,
    Flag = "tp_enemy",
    Callback = function(option)
        State.selectedEnemy = type(option) == "table" and option[1] or option
    end,
})

local function currentEnemyNames()
    local names = {}
    for _, mob in ipairs(enemies()) do
        if alive(mob) then
            table.insert(names, mob.Name)
        end
    end
    table.sort(names)
    return names
end

TeleportTab:CreateButton({
    Name = "Refrescar enemigos",
    Callback = function()
        local names = currentEnemyNames()
        pcall(function()
            enemyDropdown:Refresh(names)
        end)
        notify("Teleport", "Enemigos en el mapa: " .. #names)
    end,
})

TeleportTab:CreateButton({
    Name = "Ir al enemigo seleccionado",
    Callback = function()
        local names = currentEnemyNames()
        if #names == 0 then
            notify("Teleport", "No hay enemigos vivos")
            return
        end
        local chosen = State.selectedEnemy or names[1]
        local target = nearestMob(function(mob)
            return mob.Name == chosen
        end, 10000)
        if target then
            teleportToMob(target)
        else
            notify("Teleport", "No encontrado: " .. chosen)
        end
    end,
})

TeleportTab:CreateButton({
    Name = "Guardar posicion",
    Callback = function()
        local hrp = rootPart()
        if not hrp then
            return
        end
        State.savedPosition = hrp.CFrame
        notify("Teleport", "Posicion guardada")
    end,
})

TeleportTab:CreateButton({
    Name = "Volver a la posicion guardada",
    Callback = function()
        local hrp = rootPart()
        if not hrp or not State.savedPosition then
            notify("Teleport", "Guarda una posicion primero")
            return
        end
        pcall(function()
            local tween = TweenService:Create(hrp, TweenInfo.new(0.35), { CFrame = State.savedPosition })
            tween:Play()
        end)
    end,
})

--------------------------------------------------------------------
-- Auto Click (bucle propio, funciona tambien sin farm)
--------------------------------------------------------------------

task.spawn(function()
    while State.running do
        task.wait(State.clickDelay)
        if State.autoClick and State.running then
            if State.autoEquip then
                equipWeapon()
            end
            attack()
        end
    end
end)

--------------------------------------------------------------------
-- Bucle principal de farm
--------------------------------------------------------------------

task.spawn(function()
    local lastSkill = 0
    local lastFastHit = 0

    while State.running do
        task.wait(State.attackDelay)

        if State.autoEquip and (State.autoFarm or State.aura or State.bossFarm) then
            equipWeapon()
        end

        local target
        if State.bossFarm and State.boss then
            target = nearestMob(function(mob)
                return mob.Name == State.boss
            end, 10000)
        elseif State.aura then
            target = nearestMob(isBoss, State.radius) or nearestMob(nil, State.radius)
        elseif State.autoFarm then
            target = autoFarmTarget()
        end

        if target then
            engage(target)

            if State.fastAttack then
                if os.clock() - lastFastHit >= (1 / State.fastAttackRate) then
                    lastFastHit = os.clock()
                    fastAttack(target)
                end
            elseif not State.autoClick then
                attack()
            end

            if State.autoSkills and os.clock() - lastSkill > 0.9 then
                lastSkill = os.clock()
                useSkills()
            end
        end
    end
end)

--------------------------------------------------------------------
-- Salida limpia
--------------------------------------------------------------------

getgenv().CatFarmUnload = function()
    State.autoFarm = false
    State.aura = false
    State.bossFarm = false
    State.autoClick = false
    State.fastAttack = false
    State.running = false
    getgenv().CatFarmLoaded = false
    pcall(function()
        Rayfield:Destroy()
    end)
end

notify("Cat Farm", "Script cargado. Activa Auto Farm y Fast Attack.")
