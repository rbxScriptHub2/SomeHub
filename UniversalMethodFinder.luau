--!optimize 2
-- UniversalMethodFinder — Luacid-aware fork
-- Docs: https://luacid.dev/docs
--
-- Отличия от оригинала:
--   1) Не ищет `decompile` (Luacid грузится отдельно в saveinstance.txt).
--   2) Явно помечает `getscriptbytecode` как обязательный для Luacid.
--   3) Добавляет `getgenv().globalcontainer.decompileLoader` для отложенной загрузки Luacid.

local globalenv = getgenv and getgenv() or _G or shared
local globalcontainer = globalenv.globalcontainer

if not globalcontainer then
	globalcontainer = {}
	globalenv.globalcontainer = globalcontainer
end

local genvs = {}
if getgenv then table.insert(genvs, getgenv()) end
table.insert(genvs, shared)
table.insert(genvs, _G)
-- if getrenv then table.insert(genvs, 1, getrenv()) end
-- if debug and debug.getregistry then
--     table.insert(genvs, 1, debug.getregistry()._LOADED)
-- end

local calllimit = 0
do
	local function determineCalllimit()
		calllimit = calllimit + 1
		determineCalllimit()
	end
	pcall(determineCalllimit)
end

local function isEmpty(dict)
	for _ in next, dict do
		return
	end
	return true
end

local depth, printresults, hardlimit, query, antioverflow, matchedall
local function recurseEnv(env, envname)
	if globalcontainer == env then
		return
	end
	if antioverflow[env] then
		return
	end
	antioverflow[env] = true

	depth = depth + 1
	for name, val in next, env do
		if matchedall then
			break
		end

		local Type = type(val)

		if Type == "table" then
			if depth < hardlimit then
				recurseEnv(val, name)
			end
		elseif Type == "function" then
			name = string.lower(tostring(name))
			local matched
			for methodname, pattern in next, query do
				if pattern(name, envname) then
					globalcontainer[methodname] = val
					if not matched then
						matched = {}
					end
					table.insert(matched, methodname)
					if printresults then
						print(methodname, name)
					end
				end
			end
			if matched then
				for _, methodname in next, matched do
					query[methodname] = nil
				end
				matchedall = isEmpty(query)
				if matchedall then
					break
				end
			end
		end
	end
	depth = depth - 1
end

local function finder(Query, ForceSearch, CustomCallLimit, PrintResults)
	antioverflow = {}
	query = {}

	do
		local function Find(String, Pattern)
			return string.find(String, Pattern, nil, true)
		end
		for methodname, pattern in next, Query do
			if not globalcontainer[methodname] or ForceSearch then
				if not Find(pattern, "return") then
					pattern = "return " .. pattern
				end
				query[methodname] = loadstring(pattern)
			end
		end
	end

	depth = 0
	printresults = PrintResults
	hardlimit = CustomCallLimit or calllimit

	recurseEnv(genvs)

	-- fallback через __index
	do
		local env = getfenv()
		for methodname in next, Query do
			if not globalcontainer[methodname] then
				globalcontainer[methodname] = env[methodname]
			end
		end
	end

	hardlimit = nil
	depth = nil
	printresults = nil
	antioverflow = nil
	query = nil
end

-- ============================================================
--  Luacid loader (декомпилятор)
--  Загружает https://luacid.dev/script.lua и устанавливает
--  getgenv().decompile. Кэширует результат в globalcontainer.
-- ============================================================
function globalcontainer.loadLuacidDecompiler(options)
	if globalcontainer.decompile and not options then
		return globalcontainer.decompile
	end

	if type(getscriptbytecode) ~= "function" then
		warn("[Luacid] getscriptbytecode is not available in this executor")
		return nil
	end

	-- Пользовательские настройки
	globalenv.DecompilerKey = globalenv.DecompilerKey or nil
	globalenv.DecompilerOptions = globalenv.DecompilerOptions or {
		type_annotations = "functions",
		generated_names = "readable",
		indent = "tab",
	}
	if globalenv.DecompilerTelemetry == nil then
		globalenv.DecompilerTelemetry = false
	end
	if globalenv.DecompilerRuntimeContext == nil then
		globalenv.DecompilerRuntimeContext = false
	end

	local ok, err = pcall(function()
		local source = game:HttpGet("https://luacid.dev/script.lua", true)
		local chunk, loadErr = loadstring(source, "luacid_loader")
		if not chunk then
			error("loadstring failed: " .. tostring(loadErr))
		end
		chunk()
	end)

	if not ok then
		warn("[Luacid] Failed to load decompiler: " .. tostring(err))
		return nil
	end

	local decompile = globalenv.decompile
	if type(decompile) ~= "function" then
		warn("[Luacid] Luacid did not expose getgenv().decompile")
		return nil
	end

	globalcontainer.decompile = decompile
	return decompile
end

return finder, globalcontainer
