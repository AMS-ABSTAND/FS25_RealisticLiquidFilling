--
-- Realistic Liquid Filling — Core
--
-- Auto-applied to every vehicle whose fillUnits support
-- LIQUIDMANURE / DIGESTATE / LIQUIDFERTILIZER / HERBICIDE.
--
-- This file establishes the global namespace, default config and the
-- log helpers. Other source files in this mod attach themselves to
-- the RealisticLiquidFilling table.
--

RealisticLiquidFilling = {}
RealisticLiquidFilling.MOD_DIR  = g_currentModDirectory
RealisticLiquidFilling.MOD_NAME = g_currentModName
RealisticLiquidFilling.VERSION  = "1.6.1.0"

-- ------------------------------------------------------------
-- Tunables
-- ------------------------------------------------------------
RealisticLiquidFilling.RAMP_MIN_FACTOR    = 0.25
RealisticLiquidFilling.PUMP_END_GAP_MS    = 300
RealisticLiquidFilling.SAMPLE_LOG_GAP_MS  = 1000

-- ------------------------------------------------------------
-- Default config (overwritten by Config.lua at load time)
-- ------------------------------------------------------------
RealisticLiquidFilling.config = {
    enabled = true,
    debug   = false,
    pump = {
        rampUpSeconds     = 3,
        requireMotor      = true,
        consumePtoPower   = true,
        ptoLoadFactor     = 1.0,
        -- Rate scales with tractor RPM: 50 % at idle, 100 % at nominal working RPM,
        -- 110 % at max RPM. Idle/working/max are taken from the motor.
        rpmScaling        = true,
        rpmFactorIdle     = 0.5,
        rpmFactorMax      = 1.1,
        -- Pulsation: real pumps are not smooth. Adds a sine wave on top of the rate.
        pulsation         = true,
        pulsationStrength = 0.06,   -- ±6 %
        pulsationHz       = 1.5,    -- pulses per second
        -- Auto-throttle: while pumping, request a minimum PTO rpm from the engine
        -- so the tractor automatically revs up to working RPM (FS-internal mechanism).
        autoThrottle       = true,
        autoThrottlePtoRpm = 540,   -- 540 PTO ≈ 1500 motor RPM on a typical tractor
    },
    hud = {
        enabled = true,
    },
    fillTypes = {
        LIQUIDMANURE     = { fillRate = 100, dischargeRate = 250 },
        DIGESTATE        = { fillRate = 100, dischargeRate = 250 },
        LIQUIDFERTILIZER = { fillRate = 50,  dischargeRate = 150 },
        HERBICIDE        = { fillRate = 50,  dischargeRate = 150 },
    },
}

-- ------------------------------------------------------------
-- Logging
-- ------------------------------------------------------------
function RealisticLiquidFilling.log(msg, ...)
    print(string.format("[RealisticLiquidFilling] " .. msg, ...))
end

function RealisticLiquidFilling.dbg(msg, ...)
    if RealisticLiquidFilling.config.debug then
        RealisticLiquidFilling.log(msg, ...)
    end
end

-- ------------------------------------------------------------
-- Helpers
-- ------------------------------------------------------------
function RealisticLiquidFilling.shortName(vehicle)
    local cfn = vehicle.configFileName
    if cfn == nil then return "?" end
    return cfn:match("([^/\\]+)$") or cfn
end

function RealisticLiquidFilling.countTable(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end
