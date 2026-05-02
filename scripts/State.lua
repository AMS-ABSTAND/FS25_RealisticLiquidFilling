--
-- Realistic Liquid Filling — Per-vehicle state, rule lookup, ramp math
--
-- All per-vehicle data lives on `vehicle.rlfState`. Two named-spaced
-- tables on the namespace expose the helpers used elsewhere:
--   RealisticLiquidFilling.State : ensure/isMotorOk/rampFactor/ltRampFactor
--   RealisticLiquidFilling.Rules : findForFillUnit/findForVehicle
--

RealisticLiquidFilling.State = {}
RealisticLiquidFilling.Rules = {}
local State = RealisticLiquidFilling.State
local Rules = RealisticLiquidFilling.Rules

-- ------------------------------------------------------------
-- State lifecycle
-- ------------------------------------------------------------
function State.ensure(vehicle, rule, fillTypeName)
    if vehicle.rlfState == nil then
        vehicle.rlfState = {
            rule         = rule,
            fillTypeName = fillTypeName,
            fillUnitIndex = 1,  -- updated lazily from rule lookup
            -- LoadTrigger pump tracking
            ltRampStartMs   = 0,
            ltLastQueriedMs = -1000000,
            ltCurrentRateLs = 0,
            ltLastSampleMs  = 0,
            isLtPumping     = false,
            -- FillTrigger pump tracking
            ftRampStartMs   = 0,
            ftCurrentRateLs = 0,
            ftLastSampleMs  = 0,
            isFtPumping     = false,
            -- Discharge tracking (driven by Hud / FillUnitHooks each tick)
            isDischarging      = false,
            dischargeRateLs    = 0,
            -- HUD fade-state and last-frame snapshot
            hudAlpha       = 0,
            hudLastActive  = -1000000,
            hudSnapshot    = nil,
        }
    end
    return vehicle.rlfState
end

-- ------------------------------------------------------------
-- Discharge detection — reads Dischargeable spec when present.
-- Sets state.isDischarging + state.dischargeRateLs.
-- ------------------------------------------------------------
function State.updateDischargeState(vehicle, state)
    local ds = vehicle.spec_dischargeable
    if ds == nil or Dischargeable == nil then
        state.isDischarging = false
        state.dischargeRateLs = 0
        return
    end
    local current = ds.currentDischargeState
    if current == nil or current == Dischargeable.DISCHARGE_STATE_OFF then
        state.isDischarging = false
        state.dischargeRateLs = 0
        return
    end
    state.isDischarging = true
    local node = ds.currentDischargeNode
    if node ~= nil then
        -- emptySpeed is stored as L/ms — convert back to L/s for display
        state.dischargeRateLs = (node.emptySpeed or 0) * 1000
    end
end

-- ------------------------------------------------------------
-- Tank-level info for HUD: returns (level, capacity) for the
-- vehicle's primary fillUnit, or nil if not available.
-- ------------------------------------------------------------
function State.getFillLevelInfo(vehicle, state)
    local idx = state.fillUnitIndex or 1
    if vehicle.getFillUnitFillLevel == nil or vehicle.getFillUnitCapacity == nil then
        return nil, nil
    end
    return vehicle:getFillUnitFillLevel(idx), vehicle:getFillUnitCapacity(idx)
end

-- ------------------------------------------------------------
-- Motor presence check (engine running on root vehicle?)
-- ------------------------------------------------------------
function State.isMotorOk(vehicle)
    if not RealisticLiquidFilling.config.pump.requireMotor then return true end
    local rv = vehicle.rootVehicle
    if rv == nil then return true end
    if rv.getIsMotorStarted == nil then return true end
    return rv:getIsMotorStarted()
end

-- ------------------------------------------------------------
-- Ramp factor (FillTrigger and LoadTrigger have separate timers but
-- share the same ramp curve and minimum floor).
-- ------------------------------------------------------------
local function ramp(rampStartMs, now)
    local rampMs = RealisticLiquidFilling.config.pump.rampUpSeconds * 1000
    if rampMs <= 0 then return 1 end
    local elapsed = now - rampStartMs
    return math.max(RealisticLiquidFilling.RAMP_MIN_FACTOR,
                    math.min(1, math.max(0, elapsed) / rampMs))
end

function State.rampFactor(state, now)
    return ramp(state.ftRampStartMs, now)
end

function State.ltRampFactor(state, now)
    return ramp(state.ltRampStartMs, now)
end

-- ------------------------------------------------------------
-- Realism modifier: combined RPM-scaling and pulsation.
-- Multiplied on top of the ramp factor and target rate. Returns 1
-- when both settings are off → backward compatible.
-- ------------------------------------------------------------
function State.getRateModifier(vehicle, now)
    local pump = RealisticLiquidFilling.config.pump
    local result = 1

    if pump.rpmScaling then
        local rv = vehicle.rootVehicle
        if rv ~= nil and rv.getMotorRpmPercentage ~= nil then
            local pct = rv:getMotorRpmPercentage() or 0
            -- linear: pct=0 → idleFactor, pct=1 → maxFactor
            result = pump.rpmFactorIdle + pct * (pump.rpmFactorMax - pump.rpmFactorIdle)
        end
    end

    if pump.pulsation and pump.pulsationStrength > 0 then
        -- Three superimposed sine waves with non-rational frequency ratios
        -- (≈ 0.43 / 1.0 / 2.31). They never line up to the same phase, so the
        -- combined wave never produces an audibly/visibly repeating pattern.
        --   * 0.43 × hz : slow "breathing" drift (≈0.65 Hz at default 1.5 Hz)
        --   * 1.00 × hz : main lobe rhythm (matches lobe-pump cadence)
        --   * 2.31 × hz : fast micro-oscillation (≈3.5 Hz)
        -- Amplitudes 0.55 + 0.30 + 0.15 = 1.0, so peak deviation still
        -- equals pulsationStrength (e.g. ±6 % at default).
        local t = now * 0.001
        local twoPi = 2 * math.pi
        local hz = pump.pulsationHz or 1.5
        local p = math.sin(t * twoPi * hz       ) * 0.55
                + math.sin(t * twoPi * hz * 0.43) * 0.30
                + math.sin(t * twoPi * hz * 2.31) * 0.15
        result = result * (1 + pump.pulsationStrength * p)
    end

    return result
end

-- ------------------------------------------------------------
-- Rule lookup (which fillType rule applies to this fillUnit / vehicle?)
-- ------------------------------------------------------------
function Rules.findForFillUnit(fillUnit)
    if fillUnit == nil or fillUnit.supportedFillTypes == nil then return nil end
    for fillTypeName, rule in pairs(RealisticLiquidFilling.config.fillTypes) do
        local idx = g_fillTypeManager:getFillTypeIndexByName(fillTypeName)
        if idx ~= nil and fillUnit.supportedFillTypes[idx] then
            return rule, fillTypeName
        end
    end
    return nil
end

function Rules.findForVehicle(vehicle)
    if vehicle.spec_fillUnit == nil or vehicle.spec_fillUnit.fillUnits == nil then return nil end
    for _, fu in ipairs(vehicle.spec_fillUnit.fillUnits) do
        local rule, name = Rules.findForFillUnit(fu)
        if rule ~= nil then return rule, name end
    end
    return nil
end
