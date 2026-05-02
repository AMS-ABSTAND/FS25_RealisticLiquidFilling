--
-- Realistic Liquid Filling — auxiliary hooks
--
-- * FillTriggerVehicle.onLoad : caps the rate at which THIS vehicle
--   (when used as a mobile filling station) fills OTHER vehicles.
-- * LoadTrigger.update spy    : diagnostic that logs which fillable
--   object the trigger is currently filling. Helps debug "filling but
--   nothing happens" reports — flip <debug value="true"/> to see it.
--

local log = RealisticLiquidFilling.log
local dbg = RealisticLiquidFilling.dbg
local shortName = RealisticLiquidFilling.shortName
local Rules = RealisticLiquidFilling.Rules

-- ============================================================
-- FillTriggerVehicle.onLoad : mobile slurry tanker filling others
--   Note: ramp not applied here — usage is rare and adds no value.
-- ============================================================
if FillTriggerVehicle ~= nil then
    FillTriggerVehicle.onLoad = Utils.appendedFunction(FillTriggerVehicle.onLoad, function(self, savegame)
        local config = RealisticLiquidFilling.config
        if not config.enabled then return end
        local rule, name = Rules.findForVehicle(self)
        if rule == nil then return end

        local spec = self.spec_fillTriggerVehicle
        if spec ~= nil and spec.fillTrigger ~= nil then
            spec.fillTrigger.fillLitersPerSecond = rule.fillRate
            spec.litersPerSecond = rule.fillRate
            dbg("%s [%s]: fillTriggerVehicle.litersPerSecond -> %s",
                shortName(self), name, tostring(rule.fillRate))
        end
    end)
end

-- ============================================================
-- LoadTrigger.update diagnostic spy
--   Throttled to one log per 2s per trigger so the file stays readable.
-- ============================================================
if LoadTrigger ~= nil and LoadTrigger.update ~= nil then
    local origLoadTriggerUpdate = LoadTrigger.update
    LoadTrigger.update = function(self, dt)
        if RealisticLiquidFilling.config.debug
                and self.isServer
                and self.isLoading
                and self.currentFillableObject ~= nil then
            local now = g_currentMission and g_currentMission.time or 0
            if (now - (self._rlfLogTime or 0)) > 2000 then
                self._rlfLogTime = now
                local cfo = self.currentFillableObject
                local cfn = cfo.configFileName or tostring(cfo)
                cfn = cfn:match("([^/\\]+)$") or cfn
                log("LoadTrigger fills %s | hasGetter=%s | rlfState=%s | fillType=%s",
                    cfn,
                    tostring(cfo.getLoadTriggerMaxFillSpeed ~= nil),
                    tostring(cfo.rlfState ~= nil),
                    tostring(self.selectedFillType))
            end
        end
        return origLoadTriggerUpdate(self, dt)
    end
    log("LoadTrigger.update spy installed")
end

-- Final init banner — last source file in load order.
log("Mod loaded (v%s) — %d active fillType rules",
    RealisticLiquidFilling.VERSION,
    RealisticLiquidFilling.countTable(RealisticLiquidFilling.config.fillTypes))
