--[[
	Banana Cat Hub · loader sin whitelist

	Uso:
	loadstring(game:HttpGet("https://raw.githubusercontent.com/whoamiwhoareyou28-eng/xdd/main/banana_nolock.lua"))()

	Que hace:
	  1. Descarga el hub original desde tu repo (raw).
	  2. Corta la verificacion de sesion contra banana-hub.xyz con una respuesta aprobada local.
	  3. Sustituye el "val" que valida el servidor por el valor calculado en el cliente.
	  4. Cambia el Kick del rechazo por un aviso en consola.

	El hub original (Banana cat Hub.lua) NO se modifica; el parche se aplica en memoria.
]]

local HUB_URL = "https://raw.githubusercontent.com/whoamiwhoareyou28-eng/xdd/main/Banana%20cat%20Hub.lua"
local SALT = "c6949ccd512754b94f27f4029fc0acc15de67945a0d401721f1c2abe46c4a8c3"

local function replaceAll(source, needle, replacement)
	local pieces, index = {}, 1
	while true do
		local first, last = string.find(source, needle, index, true)
		if not first then
			pieces[#pieces + 1] = string.sub(source, index)
			return table.concat(pieces)
		end
		pieces[#pieces + 1] = string.sub(source, index, first - 1)
		pieces[#pieces + 1] = replacement
		index = last + 1
	end
end

local function patchWhitelist(source)
	local marker = '\n        Runtime.updateWhitelistStatus("Verifying whitelist...")\n'
	local injected = marker
		.. '        Runtime.verificationResponse = {Body = "patched", StatusCode = 200}\n'
		.. '        return sharedState, sharedState2, sharedState3, sharedState4, sharedState5, sharedState6, 0, true, Runtime.verificationResponse, nil, true\n'

	local decodeLine = "Runtime.value585 = Runtime.handler8(Runtime.verificationResponse.Body, Runtime.guardState20 - 912365675)"
	local decodedTable = 'Runtime.value585 = {success = true, val = Runtime.encodeHex(289181186, Runtime.transformWhitelistField("'
		.. SALT
		.. '", "val", "val", tostring(Runtime.whitelistKey) .. tostring(Runtime.hardwareId)))}'

	source = replaceAll(source, marker, injected)
	source = replaceAll(source, decodeLine, decodedTable)
	source = replaceAll(source, "Players.LocalPlayer:Kick(inputValue)", 'warn("[patched] " .. tostring(inputValue))')

	-- Si el hub cambio de formato, avisamos en vez de arrancar con whitelist activa.
	if string.find(source, decodeLine, 1, true) then
		error("[Banana Cat] el hub cambio de formato; el parche no se aplico", 0)
	end
	return source
end

-- Clave de relleno: el parche ya no la valida, pero el wrapper exige 24 o 32 caracteres.
local genv = type(getgenv) == "function" and getgenv() or _G
local key = genv.Key
if type(key) ~= "string" or (#key ~= 24 and #key ~= 32) then
	key = string.rep("a", 24)
	genv.Key = key
	_G.Key = key
end

local ok, source = pcall(game.HttpGet, game, HUB_URL, true)
if not ok or type(source) ~= "string" or #source < 100000 then
	error("[Banana Cat] no se pudo descargar el hub: " .. tostring(source), 0)
end

source = patchWhitelist(source)

local chunk, compileError = loadstring(source)
if not chunk then
	error("[Banana Cat] error al compilar el hub parcheado: " .. tostring(compileError), 0)
end

return chunk()
