--[[
    Cat Farm · Blox Fruits
    ------------------------------------------------------------------
    Script de farm independiente y propio. No usa whitelist, no depende
    de ningun hub de pago y todo el codigo de farm esta escrito aqui.

    Uso en el executor:
        loadstring(game:HttpGet("https://raw.githubusercontent.com/TU_USUARIO/TU_REPO/main/cat_farm.lua"))()

    Incluye:
      · Auto Farm por zona (mobs) con auto skills y equipado automatico
      · Kill Aura con radio y velocidad configurables
      · Farm de boss (lista de bosses detectados en el mapa)
      · Auto Quest de la zona seleccionada
      · Teleport a enemigo y guardado de posicion
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")
local TweenService = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer

-- Remotes del juego (pueden no existir fuera de una partida de Blox Fruits)
local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
local CommF_ = Remotes and Remotes:FindFirstChild("CommF_")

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
    aura = false,
    bossFarm = false,
    autoQuest = false,
    area = "Bandits",
    boss = nil,
    radius = 150,
    attackDelay = 0.15,
    autoSkills = true,
    autoEquip = true,
    bringMob = true,
    notify = true,
    savedPosition = nil,
    farmDistance = 400,
    running = true,
    selectedEnemy = nil,
}

-- Zonas de farm: nombre mostrado -> mobs y quest
local AREAS = {
    { name = "Bandits",            mobs = { "Bandit" },            quest = "Bandit",        level = 1 },
    { name = "Monkeys",            mobs = { "Monkey" },            quest = "Monkey",        level = 10 },
    { name = "Brutal Bandits",     mobs = { "Brutal Bandit" },     quest = "Brutal Bandit", level = 20 },
    { name = "Desert Bandits",     mobs = { "Desert Bandit" },     quest = "Desert Bandit", level = 30 },
    { name = "Desert Officers",    mobs = { "Desert Officer" },    quest = "Desert Officer",level = 40 },
    { name = "Snow Bandits",       mobs = { "Snow Bandit" },       quest = "Snow Bandit",   level = 55 },
    { name = "Snowmen",            mobs = { "Snowman" },           quest = "Snowman",       level = 60 },
    { name = "Frost Officers",     mobs = { "Frost Officer" },     quest = "Frost Officer", level = 80 },
    { name = "Sky Bandits",        mobs = { "Sky Bandit" },        quest = "Sky Bandit",    level = 90 },
    { name = "Prisoners",          mobs = { "Prisoner" },          quest = "Prisoner",      level = 100 },
    { name = "Toga Warriors",      mobs = { "Toga Warrior" },      quest = "Toga Warrior",  level = 120 },
    { name = "Gladiators",         mobs = { "Gladiator" },         quest = "Gladiator",     level = 130 },
    { name = "Military Soldiers",  mobs = { "Military Soldier" },  quest = "Military Soldier", level = 150 },
    { name = "Military Spies",     mobs = { "Military Spy" },      quest = "Military Spy",  level = 170 },
    { name = "Fishman Warriors",   mobs = { "Fishman Warrior" },   quest = "Fishman Warrior", level = 200 },
    { name = "Fishman Commandos",  mobs = { "Fishman Commando" },  quest = "Fishman Commando", level = 220 },
    { name = "Royal Guards",       mobs = { "Royal Guard" },       quest = "Royal Guard",   level = 300 },
    { name = "Vice Admirals",      mobs = { "Vice Admiral" },      quest = "Vice Admiral",  level = 400 },
}

local areaByName = {}
for _, area in ipairs(AREAS) do
    areaByName[area.name] = area
end

local areaOptions = {}
for _, area in ipairs(AREAS) do
    table.insert(areaOptions, area.name)
end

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

local function mobIsInArea(mob)
    local area = areaByName[State.area]
    if not area then
        return false
    end
    for _, name in ipairs(area.mobs) do
        if mob.Name == name then
            return true
        end
    end
    return false
end

local function isBoss(mob)
    local hum = mob:FindFirstChildOfClass("Humanoid")
    return hum ~= nil and hum.MaxHealth >= 2000
end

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

local function hasActiveQuest()
    local gui = LocalPlayer:FindFirstChild("PlayerGui")
    local tracked = gui and gui:FindFirstChild("TrackedQuestFrame")
    local frame = tracked and tracked:FindFirstChild("Frame")
    local description = frame and frame:FindFirstChild("description")
    return description ~= nil and description.Text ~= ""
end

local function acceptQuest()
    local area = areaByName[State.area]
    if not area or not CommF_ then
        return false
    end
    local level = 1
    local data = LocalPlayer:FindFirstChild("Data")
    local levelValue = data and data:FindFirstChild("Level")
    if levelValue then
        level = levelValue.Value
    end
    local ok = pcall(function()
        CommF_:InvokeServer("StartQuest", area.quest, level)
    end)
    return ok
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
local BossTab = Window:CreateTab("Bosses", 4483362458)
local TeleportTab = Window:CreateTab("Teleport", 4483362458)
local SettingsTab = Window:CreateTab("Ajustes", 4483362458)

--------------------------------------------------------------------
-- Pestana Farm
--------------------------------------------------------------------

FarmTab:CreateParagraph({
    Title = "Auto Farm",
    Content = "Selecciona la zona, activa el farm y el script elige el mob mas cercano de esa zona para atacarlo.",
})

local areaDropdown = FarmTab:CreateDropdown({
    Name = "Zona",
    Options = areaOptions,
    CurrentOption = { State.area },
    MultipleOptions = false,
    Flag = "farm_area",
    Callback = function(option)
        State.area = type(option) == "table" and option[1] or option
    end,
})

FarmTab:CreateSlider({
    Name = "Distancia de busqueda",
    Range = { 20, 1000 },
    Increment = 10,
    Suffix = "studs",
    CurrentValue = 400,
    Flag = "farm_distance",
    Callback = function(value)
        State.farmDistance = value
    end,
})

FarmTab:CreateToggle({
    Name = "Auto Farm (zona)",
    CurrentValue = false,
    Flag = "auto_farm",
    Callback = function(value)
        State.autoFarm = value
        if value then
            equipWeapon()
            notify("Auto Farm", "Farm activado en " .. State.area)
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

FarmTab:CreateButton({
    Name = "Ir al mob de la zona",
    Callback = function()
        local target = nearestMob(mobIsInArea, 5000)
        if target then
            teleportToMob(target)
            notify("Teleport", "Mob encontrado: " .. target.Name)
        else
            notify("Teleport", "No hay mobs de " .. State.area .. " cerca")
        end
    end,
})

FarmTab:CreateButton({
    Name = "Recolectar quest de la zona",
    Callback = function()
        if acceptQuest() then
            notify("Quest", "Quest aceptada: " .. State.area)
        else
            notify("Quest", "No se pudo aceptar la quest")
        end
    end,
})

FarmTab:CreateToggle({
    Name = "Auto Quest",
    CurrentValue = false,
    Flag = "auto_quest",
    Callback = function(value)
        State.autoQuest = value
        if value then
            notify("Auto Quest", "Se aceptaran quests de " .. State.area)
        end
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
-- Pestana Ajustes
--------------------------------------------------------------------

SettingsTab:CreateSlider({
    Name = "Retraso entre ataques",
    Range = { 50, 1000 },
    Increment = 25,
    Suffix = "ms",
    CurrentValue = 150,
    Flag = "attack_delay",
    Callback = function(value)
        State.attackDelay = value / 1000
    end,
})

SettingsTab:CreateToggle({
    Name = "Auto Skills (Z X C V F)",
    CurrentValue = true,
    Flag = "auto_skills",
    Callback = function(value)
        State.autoSkills = value
    end,
})

SettingsTab:CreateToggle({
    Name = "Equipar arma automaticamente",
    CurrentValue = true,
    Flag = "auto_equip",
    Callback = function(value)
        State.autoEquip = value
    end,
})

SettingsTab:CreateToggle({
    Name = "Traer mobs al jugador",
    CurrentValue = true,
    Flag = "bring_mob",
    Callback = function(value)
        State.bringMob = value
    end,
})

SettingsTab:CreateToggle({
    Name = "Notificaciones",
    CurrentValue = true,
    Flag = "notifications",
    Callback = function(value)
        State.notify = value
    end,
})

SettingsTab:CreateButton({
    Name = "Detener todo",
    Callback = function()
        State.autoFarm = false
        State.aura = false
        State.bossFarm = false
        State.autoQuest = false
        notify("Cat Farm", "Todos los modulos detenidos")
    end,
})

--------------------------------------------------------------------
-- Bucle principal
--------------------------------------------------------------------

task.spawn(function()
    local lastSkill = 0
    local lastQuestTry = 0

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
            target = nearestMob(mobIsInArea, State.farmDistance or 400)
        end

        if target then
            engage(target)
            attack()
            if State.autoSkills and os.clock() - lastSkill > 0.9 then
                lastSkill = os.clock()
                useSkills()
            end
        end

        if State.autoQuest and os.clock() - lastQuestTry > 2 then
            lastQuestTry = os.clock()
            if not hasActiveQuest() then
                acceptQuest()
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
    State.autoQuest = false
    State.running = false
    getgenv().CatFarmLoaded = false
    pcall(function()
        Rayfield:Destroy()
    end)
end

notify("Cat Farm", "Script cargado. Elige zona y activa Auto Farm.")
