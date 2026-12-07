--[[
    xdd / main.lua
    Script de ejemplo que se carga con loadstring desde el enlace raw.

    Uso en el executor:
    loadstring(game:HttpGet("https://raw.githubusercontent.com/whoamiwhoareyou28-eng/xdd/main/main.lua"))()
]]

print("[xdd] script cargado correctamente")

-- Notificacion simple (solo funciona en Roblox)
pcall(function()
    game:GetService("StarterGui"):SetCore("SendNotification", {
        Title = "xdd",
        Text = "Script cargado correctamente",
        Duration = 5,
    })
end)

-- Escribe aqui tu codigo:
