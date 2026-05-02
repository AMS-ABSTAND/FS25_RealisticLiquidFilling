--
-- Realistic Liquid Filling — FillUnit hooks
--
-- Two hooks plus a stack of per-instance overrides installed during
-- onLoad (because registerFunction-style methods are snapshotted onto
-- the vehicle at creation time and global Class overrides are tooLate):
--
--   FillUnit.onLoad (event, appendedFunction)
--     -> findRule, ensureState, set fillTrigger.litersPerSecond,
--        consumePtoPower flag, install instance overrides:
--          getConsumingLoad, getDoConsumePtoPower,
--          getIsPowerTakeOffActive, loadDischargeNode, showInfo,
--          getLoadTriggerMaxFillSpeed
--
--   FillUnit.onUpdateTick (event, manual pre-wrap)
--     -> drive FillTrigger ramp, detect LoadTrigger pump end,
--        invoke Hud.render
--

local log = RealisticLiquidFilling.log
local dbg = RealisticLiquidFilling.dbg
local shortName = RealisticLiquidFilling.shortName
local State = RealisticLiquidFilling.State
local Rules = RealisticLiquidFilling.Rules
local Hud   = RealisticLiquidFilling.Hud

-- ============================================================
-- Hook 1: FillUnit.onLoad
-- ============================================================
FillUnit.onLoad = Utils.appendedFunction(FillUnit.onLoad, function(self, savegame)
    local config = RealisticLiquidFilling.config
    if not config.enabled then return end

    local rule, name = Rules.findForVehicle(self)
    if rule == nil then return end

    local state = State.ensure(self, rule, name)
    local spec  = self.spec_fillUnit

    -- Remember which fillUnit index actually carries the matched fillType
    -- (HUD uses this to read fillLevel/capacity).
    if spec ~= nil and spec.fillUnits ~= nil then
        for i, fu in ipairs(spec.fillUnits) do
            if Rules.findForFillUnit(fu) ~= nil then
                state.fillUnitIndex = i
                break
            end
        end
    end

    -- Set FillTrigger target rate + consumePtoPower flag
    if spec ~= nil and spec.fillTrigger ~= nil then
        spec.fillTrigger.litersPerSecond = rule.fillRate
        if config.pump.consumePtoPower then
            spec.fillTrigger.consumePtoPower = true
        end
    end

    -- (a) PowerConsumer load — adds pump load to the avg consuming load
    if self.getConsumingLoad ~= nil and self.spec_powerConsumer ~= nil then
        local origGetConsumingLoad = self.getConsumingLoad
        self.getConsumingLoad = function(s)
            local origLoad, origCount = origGetConsumingLoad(s)
            if not RealisticLiquidFilling.config.enabled then return origLoad, origCount end
            local st = s.rlfState
            if st == nil then return origLoad, origCount end
            if st.isFtPumping or st.isLtPumping then
                local pumpLoad = RealisticLiquidFilling.config.pump.ptoLoadFactor or 1.0
                return origLoad + pumpLoad, origCount + 1
            end
            return origLoad, origCount
        end
    end

    -- (a2) Force PTO consumption while LoadTrigger pumping is active.
    if self.getDoConsumePtoPower ~= nil then
        local origGetDoConsumePtoPower = self.getDoConsumePtoPower
        self.getDoConsumePtoPower = function(s)
            if origGetDoConsumePtoPower(s) then return true end
            local cfg = RealisticLiquidFilling.config
            if not (cfg.enabled and cfg.pump.consumePtoPower) then return false end
            local st = s.rlfState
            return st ~= nil and (st.isLtPumping or st.isFtPumping) or false
        end
    end
    if self.getIsPowerTakeOffActive ~= nil then
        local origGetIsPowerTakeOffActive = self.getIsPowerTakeOffActive
        self.getIsPowerTakeOffActive = function(s)
            if origGetIsPowerTakeOffActive(s) then return true end
            local cfg = RealisticLiquidFilling.config
            if not (cfg.enabled and cfg.pump.consumePtoPower) then return false end
            local st = s.rlfState
            return st ~= nil and (st.isLtPumping or st.isFtPumping) or false
        end
    end

    -- (b) Dischargeable.loadDischargeNode (runs after FillUnit.onLoad due to prerequisite)
    if self.loadDischargeNode ~= nil then
        local origLoadDischargeNode = self.loadDischargeNode
        self.loadDischargeNode = function(s, xmlFile, key, entry)
            local result = origLoadDischargeNode(s, xmlFile, key, entry)
            if not result or not RealisticLiquidFilling.config.enabled then return result end
            if entry.fillUnitIndex == nil then return result end
            local fu = s.spec_fillUnit and s.spec_fillUnit.fillUnits and s.spec_fillUnit.fillUnits[entry.fillUnitIndex]
            if fu == nil then return result end
            local r = Rules.findForFillUnit(fu)
            if r == nil then return result end
            local oldLs = entry.emptySpeed * 1000
            local factor = (Platform and Platform.gameplay and Platform.gameplay.dischargeSpeedFactor) or 1
            entry.emptySpeed = r.dischargeRate / 1000 * factor
            dbg("%s: dischargeNode.emptySpeed %.1f -> %.1f L/s",
                shortName(s), oldLs, r.dischargeRate)
            return result
        end
    end

    -- (c) showInfo (left in case future code or other mods rely on it,
    -- in addition to the renderText overlay in Hud.lua)
    if self.showInfo ~= nil then
        local origShowInfo = self.showInfo
        self.showInfo = function(s, box)
            origShowInfo(s, box)
            local cfg = RealisticLiquidFilling.config
            if not (cfg.enabled and cfg.hud.enabled) then return end
            local st = s.rlfState
            if st == nil then return end
            if not (st.isFtPumping or st.isLtPumping) then return end
            local r = st.isLtPumping and st.ltCurrentRateLs or st.ftCurrentRateLs
            local target = st.rule.fillRate
            box:addLine("Pumprate",
                string.format("%d / %d L/s", math.floor(r + 0.5), math.floor(target + 0.5)))
        end
    end

    -- (d) LoadTrigger callback (slurry lagoon, fertilizer station, etc.)
    local prevFn = self.getLoadTriggerMaxFillSpeed
    self.getLoadTriggerMaxFillSpeed = function(s)
        local st = s.rlfState
        if st == nil then
            return prevFn ~= nil and prevFn(s) or math.huge
        end
        local now = g_currentMission.time

        if not State.isMotorOk(s) then
            st.isLtPumping = false
            st.ltCurrentRateLs = 0
            return 0
        end

        -- Ramp resets whenever isLtPumping flips from false to true.
        -- The flip is driven by onUpdateTick using PUMP_END_GAP_MS, so brief
        -- trigger hiccups (<300ms) keep the ramp; real stops reset it.
        if not st.isLtPumping then
            st.ltRampStartMs  = now
            st.ltLastSampleMs = 0
            log("LT cycle START on %s (target=%s L/s)", shortName(s), tostring(st.rule.fillRate))
        end
        st.ltLastQueriedMs = now
        st.isLtPumping = true

        local rampFactor = State.ltRampFactor(st, now)
        local modifier   = State.getRateModifier(s, now)
        local rateLs = st.rule.fillRate * rampFactor * modifier
        st.ltCurrentRateLs = rateLs

        local mineLPerMs = rateLs / 1000
        if prevFn ~= nil then
            local pv = prevFn(s)
            if pv ~= nil then mineLPerMs = math.min(mineLPerMs, pv) end
        end

        if now - st.ltLastSampleMs >= RealisticLiquidFilling.SAMPLE_LOG_GAP_MS then
            st.ltLastSampleMs = now
            log("LT %s -> %.1f L/s (ramp=%.2f, mod=%.2f, returning %.4f L/ms)",
                shortName(s), rateLs, rampFactor, modifier, mineLPerMs)
        end
        return mineLPerMs
    end

    log("hooked %s [%s]: fillRate=%s L/s, dischargeRate=%s L/s | hasPowerConsumer=%s",
        shortName(self), name, tostring(rule.fillRate), tostring(rule.dischargeRate),
        tostring(self.spec_powerConsumer ~= nil))
end)

-- ============================================================
-- Hook 2: FillUnit.onUpdateTick (manual pre-wrap)
--   Events are dispatched as spec[eventName](object, ...) without a
--   superFunc parameter, so Utils.overwrittenFunction doesn't fit;
--   appendedFunction is post-hook only. Manual closure for pre-hook.
-- ============================================================
local origOnUpdateTick = FillUnit.onUpdateTick
FillUnit.onUpdateTick = function(self, dt, ...)
    local state = self.rlfState
    local config = RealisticLiquidFilling.config
    if state ~= nil and config.enabled then
        local now  = g_currentMission.time
        local spec = self.spec_fillUnit
        local rule = state.rule

        -- LoadTrigger pump ended? (short gap = PTO/HUD/sound off immediately;
        -- ramp state is reset separately via the false->true transition in the getter)
        if state.isLtPumping and now - state.ltLastQueriedMs > RealisticLiquidFilling.PUMP_END_GAP_MS then
            state.isLtPumping = false
            state.ltCurrentRateLs = 0
        end

        -- Discharge state for the HUD ("⬆ ENTLEEREN" mode)
        State.updateDischargeState(self, state)

        -- FillTrigger ramp adjustment
        if spec ~= nil and spec.fillTrigger ~= nil then
            if spec.fillTrigger.isFilling then
                if not State.isMotorOk(self) then
                    spec.fillTrigger.litersPerSecond = 0
                    state.isFtPumping = false
                    state.ftCurrentRateLs = 0
                else
                    if not state.isFtPumping then
                        state.ftRampStartMs = now
                        state.isFtPumping = true
                    end
                    local rampFactor = State.rampFactor(state, now)
                    local modifier   = State.getRateModifier(self, now)
                    local rate = rule.fillRate * rampFactor * modifier
                    spec.fillTrigger.litersPerSecond = rate
                    state.ftCurrentRateLs = rate
                end
            else
                if state.isFtPumping then
                    state.isFtPumping = false
                    state.ftCurrentRateLs = 0
                end
                spec.fillTrigger.litersPerSecond = rule.fillRate  -- ready for next cycle
            end
        end
    end

    -- HUD update logic (alpha fade, snapshot). Actual rendering
    -- happens in Drivable.onDraw because renderOverlay is restricted
    -- to draw callbacks.
    Hud.update(self, dt)

    if origOnUpdateTick ~= nil then
        return origOnUpdateTick(self, dt, ...)
    end
end

-- ============================================================
-- Hook 3: Drivable.onDraw — renders the HUD in the draw pass.
-- Drivable is on the player's tractor / selfpropelled. We walk
-- the whole vehicle chain (rootVehicle + attached implements)
-- and let Hud.render decide whether to draw for each.
-- ============================================================
-- ============================================================
-- Hook 4: PowerConsumer.getMaxPtoRpm — auto-throttle the tractor.
--   This static function is recursively walked by Motorized to find
--   the highest PTO RPM any attached implement currently demands.
--   By injecting our config.pump.autoThrottlePtoRpm whenever a vehicle
--   in the chain is actively pumping, the tractor revs up automatically
--   (same mechanism the game uses for active cultivators/balers/etc).
-- ============================================================
if PowerConsumer ~= nil and PowerConsumer.getMaxPtoRpm ~= nil then
    local origGetMaxPtoRpm = PowerConsumer.getMaxPtoRpm
    PowerConsumer.getMaxPtoRpm = function(self)
        local rpm = origGetMaxPtoRpm(self)
        local cfg = RealisticLiquidFilling.config
        if cfg.enabled and cfg.pump.autoThrottle then
            local st = self.rlfState
            if st ~= nil and (st.isLtPumping or st.isFtPumping) then
                rpm = math.max(rpm, cfg.pump.autoThrottlePtoRpm or 540)
            end
        end
        return rpm
    end
end

if Drivable ~= nil and Drivable.onDraw ~= nil then
    Drivable.onDraw = Utils.appendedFunction(Drivable.onDraw, function(self, ...)
        if not self.isClient then return end
        local controlled = g_localPlayer
            and g_localPlayer.getCurrentVehicle
            and g_localPlayer:getCurrentVehicle()
        if controlled == nil or self ~= controlled then return end
        if self.getChildVehicles == nil then return end

        for _, v in pairs(self:getChildVehicles()) do
            if v.rlfState ~= nil then
                Hud.render(v)
            end
        end
    end)
end
