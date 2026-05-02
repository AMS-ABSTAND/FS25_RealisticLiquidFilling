--
-- Realistic Liquid Filling — Config IO
--
-- Loads <userProfile>/modSettings/FS25_RealisticLiquidFilling.xml,
-- writes a default file from built-in values on first launch.
--

RealisticLiquidFilling.Config = {}
local Config = RealisticLiquidFilling.Config
local log = RealisticLiquidFilling.log

local USER_CONFIG_PATH = getUserProfileAppPath() .. "modSettings/FS25_RealisticLiquidFilling.xml"
local TEMPLATE_PATH    = RealisticLiquidFilling.MOD_DIR .. "config/modConfig.xml"

-- ------------------------------------------------------------
-- XML helpers
-- ------------------------------------------------------------
local function readBool(xmlFile, key, fallback)
    local v = getXMLBool(xmlFile, key)
    if v == nil then return fallback end
    return v
end

local function readFloat(xmlFile, key, fallback)
    local v = getXMLFloat(xmlFile, key)
    if v == nil then return fallback end
    return v
end

-- ------------------------------------------------------------
-- Writers
-- ------------------------------------------------------------
function Config.writeDefault(targetPath)
    -- Don't rely on copyFile (engine signature varies); write XML directly.
    local cfg = RealisticLiquidFilling.config
    local xmlFile = createXMLFile("RLF_writeDefault", targetPath, "realisticLiquidFilling")
    if xmlFile == nil or xmlFile == 0 then
        log("Could not create %s — using built-in defaults", targetPath)
        return false
    end
    setXMLBool(xmlFile, "realisticLiquidFilling.enabled#value", cfg.enabled)
    setXMLBool(xmlFile, "realisticLiquidFilling.debug#value",   cfg.debug)
    setXMLFloat(xmlFile, "realisticLiquidFilling.pump.rampUpSeconds#value",     cfg.pump.rampUpSeconds)
    setXMLBool (xmlFile, "realisticLiquidFilling.pump.requireMotor#value",      cfg.pump.requireMotor)
    setXMLBool (xmlFile, "realisticLiquidFilling.pump.consumePtoPower#value",   cfg.pump.consumePtoPower)
    setXMLFloat(xmlFile, "realisticLiquidFilling.pump.ptoLoadFactor#value",     cfg.pump.ptoLoadFactor)
    setXMLBool (xmlFile, "realisticLiquidFilling.pump.rpmScaling#value",        cfg.pump.rpmScaling)
    setXMLFloat(xmlFile, "realisticLiquidFilling.pump.rpmFactorIdle#value",     cfg.pump.rpmFactorIdle)
    setXMLFloat(xmlFile, "realisticLiquidFilling.pump.rpmFactorMax#value",      cfg.pump.rpmFactorMax)
    setXMLBool (xmlFile, "realisticLiquidFilling.pump.pulsation#value",          cfg.pump.pulsation)
    setXMLFloat(xmlFile, "realisticLiquidFilling.pump.pulsationStrength#value",  cfg.pump.pulsationStrength)
    setXMLFloat(xmlFile, "realisticLiquidFilling.pump.pulsationHz#value",        cfg.pump.pulsationHz)
    setXMLBool (xmlFile, "realisticLiquidFilling.pump.autoThrottle#value",       cfg.pump.autoThrottle)
    setXMLFloat(xmlFile, "realisticLiquidFilling.pump.autoThrottlePtoRpm#value", cfg.pump.autoThrottlePtoRpm)
    setXMLBool (xmlFile, "realisticLiquidFilling.hud.enabled#value",          cfg.hud.enabled)
    local i = 0
    for name, rule in pairs(cfg.fillTypes) do
        local key = string.format("realisticLiquidFilling.fillTypes.fillType(%d)", i)
        setXMLString(xmlFile, key .. "#name", name)
        setXMLFloat(xmlFile, key .. "#fillRate", rule.fillRate)
        setXMLFloat(xmlFile, key .. "#dischargeRate", rule.dischargeRate)
        i = i + 1
    end
    saveXMLFile(xmlFile)
    delete(xmlFile)
    log("Default config written to %s", targetPath)
    return true
end

-- ------------------------------------------------------------
-- Readers
-- ------------------------------------------------------------
function Config.read(path)
    local cfg = RealisticLiquidFilling.config
    local xmlFile = loadXMLFile("RLF_config", path)
    if xmlFile == nil or xmlFile == 0 then
        log("Failed to load %s — using built-in defaults", path)
        return
    end

    cfg.enabled = readBool(xmlFile, "realisticLiquidFilling.enabled#value", cfg.enabled)
    cfg.debug   = readBool(xmlFile, "realisticLiquidFilling.debug#value",   cfg.debug)

    cfg.pump.rampUpSeconds     = readFloat(xmlFile, "realisticLiquidFilling.pump.rampUpSeconds#value",     cfg.pump.rampUpSeconds)
    cfg.pump.requireMotor      = readBool (xmlFile, "realisticLiquidFilling.pump.requireMotor#value",      cfg.pump.requireMotor)
    cfg.pump.consumePtoPower   = readBool (xmlFile, "realisticLiquidFilling.pump.consumePtoPower#value",   cfg.pump.consumePtoPower)
    cfg.pump.ptoLoadFactor     = readFloat(xmlFile, "realisticLiquidFilling.pump.ptoLoadFactor#value",     cfg.pump.ptoLoadFactor)
    cfg.pump.rpmScaling        = readBool (xmlFile, "realisticLiquidFilling.pump.rpmScaling#value",        cfg.pump.rpmScaling)
    cfg.pump.rpmFactorIdle     = readFloat(xmlFile, "realisticLiquidFilling.pump.rpmFactorIdle#value",     cfg.pump.rpmFactorIdle)
    cfg.pump.rpmFactorMax      = readFloat(xmlFile, "realisticLiquidFilling.pump.rpmFactorMax#value",      cfg.pump.rpmFactorMax)
    cfg.pump.pulsation         = readBool (xmlFile, "realisticLiquidFilling.pump.pulsation#value",         cfg.pump.pulsation)
    cfg.pump.pulsationStrength = readFloat(xmlFile, "realisticLiquidFilling.pump.pulsationStrength#value", cfg.pump.pulsationStrength)
    cfg.pump.pulsationHz       = readFloat(xmlFile, "realisticLiquidFilling.pump.pulsationHz#value",       cfg.pump.pulsationHz)
    cfg.pump.autoThrottle      = readBool (xmlFile, "realisticLiquidFilling.pump.autoThrottle#value",      cfg.pump.autoThrottle)
    cfg.pump.autoThrottlePtoRpm = readFloat(xmlFile, "realisticLiquidFilling.pump.autoThrottlePtoRpm#value", cfg.pump.autoThrottlePtoRpm)

    cfg.hud.enabled = readBool(xmlFile, "realisticLiquidFilling.hud.enabled#value", cfg.hud.enabled)

    local newRules = {}
    local i = 0
    while true do
        local key = string.format("realisticLiquidFilling.fillTypes.fillType(%d)", i)
        local name = getXMLString(xmlFile, key .. "#name")
        if name == nil then break end
        newRules[name:upper()] = {
            fillRate      = readFloat(xmlFile, key .. "#fillRate", 100),
            dischargeRate = readFloat(xmlFile, key .. "#dischargeRate", 250),
        }
        i = i + 1
    end
    if next(newRules) ~= nil then
        cfg.fillTypes = newRules
    end

    delete(xmlFile)
    log("Config loaded from %s — enabled=%s, ramp=%.1fs, requireMotor=%s, pto=%s (load=%.2f), hud=%s, %d rules",
        path, tostring(cfg.enabled), cfg.pump.rampUpSeconds,
        tostring(cfg.pump.requireMotor), tostring(cfg.pump.consumePtoPower),
        cfg.pump.ptoLoadFactor, tostring(cfg.hud.enabled),
        RealisticLiquidFilling.countTable(cfg.fillTypes))
end

-- ------------------------------------------------------------
-- Entry point
-- ------------------------------------------------------------
function Config.load()
    if fileExists(USER_CONFIG_PATH) then
        Config.read(USER_CONFIG_PATH)
        return
    end
    createFolder(getUserProfileAppPath() .. "modSettings")
    if Config.writeDefault(USER_CONFIG_PATH) then
        Config.read(USER_CONFIG_PATH)
    elseif fileExists(TEMPLATE_PATH) then
        Config.read(TEMPLATE_PATH)
    else
        log("No config found anywhere — using built-in defaults")
    end
end

-- Auto-load
Config.load()
