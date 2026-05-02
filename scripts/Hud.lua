--
-- Realistic Liquid Filling — HUD overlay (v1.4)
--
-- Drawn from FillUnit.onUpdateTick (see FillUnitHooks.lua) on every
-- client tick. Uses real overlays via g_overlayManager — same building
-- blocks the base game uses for AIModeHUDExtension, BaleCounter, …
--
--   * Background:   gui.shortcutBox2  (FS standard rounded panel)
--   * Bars/lines:   g_plainColorSliceId  (engine-provided 1×1 white)
--   * Text:         renderText with drop shadow
--

RealisticLiquidFilling.Hud = {}
local Hud = RealisticLiquidFilling.Hud

-- ============================================================
-- Tunables
-- ============================================================
local FADE_IN_MS       = 200
local FADE_OUT_MS      = 500
local DISPLAY_HOLD_MS  = 500   -- keep last frame visible after stop

-- Anchor in screen-space (origin = bottom-left).
-- Box top-left corner sits at (ANCHOR_X, ANCHOR_Y), grows downwards.
local ANCHOR_X = 0.795
local ANCHOR_Y = 0.86

-- Box dimensions
local BOX_W    = 0.190
local BOX_H    = 0.165

-- Inner padding from box edges
local PAD_X    = 0.010
local PAD_Y    = 0.010

-- Bar/separator dimensions
local SEP_H    = 0.0010
local BAR_H    = 0.0055
local BAR_W    = 0.150   -- slightly less than BOX_W - 2*PAD_X
local PCT_GAP  = 0.005

-- Text sizes
local SIZE_HEAD     = 0.014
local SIZE_BIG      = 0.022
local SIZE_SMALL    = 0.011
local SIZE_LABEL    = 0.012

-- Text shadow (for bright backgrounds)
local SHADOW_DX = 0.0008
local SHADOW_DY = -0.0012

-- Colors (R, G, B in 0..1)
local COLOR_BG          = {0, 0, 0, 0.80}
local COLOR_SEP         = {1, 1, 1, 0.25}
local COLOR_BAR_BG      = {1, 1, 1, 0.15}
local COLOR_TEXT_LABEL  = {0.70, 0.70, 0.70, 1}
local COLOR_TEXT_VALUE  = {1, 1, 1, 1}
local COLOR_TEXT_DIM    = {0.85, 0.85, 0.85, 1}

local FILLTYPE_COLORS = {
    LIQUIDMANURE     = {0.78, 0.55, 0.25},
    DIGESTATE        = {0.65, 0.72, 0.30},
    LIQUIDFERTILIZER = {0.40, 0.70, 1.00},
    HERBICIDE        = {1.00, 0.85, 0.30},
}

local FT_LABELS = {
    LIQUIDMANURE     = "Guelle",
    DIGESTATE        = "Gaerrest",
    LIQUIDFERTILIZER = "Fluessigduenger",
    HERBICIDE        = "Herbizid",
}

-- ============================================================
-- Lazy overlay creation (g_overlayManager only available after
-- mission init, not at source-load time).
-- ============================================================
local overlaysReady = false
local overlaysFailed = false
local bgOverlay, sepOverlay
local rampBarBg, rampBarFg
local tankBarBg, tankBarFg

local function ensureOverlays()
    if overlaysReady then return true end
    if overlaysFailed then return false end
    if g_overlayManager == nil or g_plainColorSliceId == nil then return false end

    bgOverlay  = g_overlayManager:createOverlay("gui.shortcutBox2", 0, 0, 0, 0)
    sepOverlay = g_overlayManager:createOverlay(g_plainColorSliceId, 0, 0, 0, 0)
    rampBarBg  = g_overlayManager:createOverlay(g_plainColorSliceId, 0, 0, 0, 0)
    rampBarFg  = g_overlayManager:createOverlay(g_plainColorSliceId, 0, 0, 0, 0)
    tankBarBg  = g_overlayManager:createOverlay(g_plainColorSliceId, 0, 0, 0, 0)
    tankBarFg  = g_overlayManager:createOverlay(g_plainColorSliceId, 0, 0, 0, 0)

    if bgOverlay == nil or rampBarFg == nil then
        RealisticLiquidFilling.log("HUD overlay creation failed — falling back to text-only")
        overlaysFailed = true
        return false
    end
    overlaysReady = true
    return true
end

-- ============================================================
-- Helpers
-- ============================================================
local function isControlledByPlayer(vehicle)
    local controlled = g_localPlayer
        and g_localPlayer.getCurrentVehicle
        and g_localPlayer:getCurrentVehicle()
    if controlled == nil then return false end
    return vehicle == controlled
        or vehicle.rootVehicle == controlled
        or vehicle.rootVehicle == controlled.rootVehicle
end

local function detectMode(vehicle, state)
    if state.isLtPumping or state.isFtPumping then
        if not RealisticLiquidFilling.State.isMotorOk(vehicle) then
            return "motorOff"
        end
        return "fill"
    end
    if state.isDischarging then
        return "discharge"
    end
    return nil
end

local function formatEta(remaining, rateLs)
    if rateLs <= 0 or remaining <= 0 then return "--:--" end
    local secs = remaining / rateLs
    if secs > 3600 then return "60+" end
    return string.format("%d:%02d", math.floor(secs / 60), math.floor(secs % 60))
end

local function formatLiters(n)
    n = math.floor(n + 0.5)
    local s = tostring(n)
    local out, i = "", 0
    for c in s:reverse():gmatch(".") do
        if i > 0 and i % 3 == 0 then out = "." .. out end
        out = c .. out
        i = i + 1
    end
    return out
end

local function modeHeader(mode, fillTypeName)
    local mapping = {
        fill      = "BEFUELLEN",
        discharge = "ENTLEEREN",
        motorOff  = "MOTOR AUS",
    }
    local prefix = {
        fill      = ">>",
        discharge = "<<",
        motorOff  = "!!",
    }
    local label = FT_LABELS[fillTypeName] or (fillTypeName or "?")
    return string.format("%s  %s  -  %s",
        prefix[mode] or "?", mapping[mode] or "?", label)
end

local function colorFor(fillTypeName)
    return FILLTYPE_COLORS[fillTypeName] or {1, 1, 1}
end

-- ============================================================
-- Snapshot
-- ============================================================
local function takeSnapshot(vehicle, state, mode)
    local State = RealisticLiquidFilling.State
    local fillRate, capRate
    if mode == "fill" or mode == "motorOff" then
        capRate  = state.rule.fillRate
        fillRate = state.isLtPumping and state.ltCurrentRateLs or state.ftCurrentRateLs
    elseif mode == "discharge" then
        capRate  = state.rule.dischargeRate
        fillRate = state.dischargeRateLs
    else
        capRate, fillRate = state.rule.fillRate, 0
    end

    local level, capacity = State.getFillLevelInfo(vehicle, state)
    return {
        mode         = mode,
        fillTypeName = state.fillTypeName,
        currentRate  = fillRate or 0,
        targetRate   = capRate or 0,
        level        = level or 0,
        capacity     = capacity or 0,
    }
end

-- ============================================================
-- Drawing primitives
-- ============================================================
local function drawText(x, y, size, text, color, alpha, alignment)
    setTextAlignment(alignment or RenderText.ALIGN_LEFT)
    setTextBold(false)
    -- shadow
    setTextColor(0, 0, 0, alpha * 0.85 * (color[4] or 1))
    renderText(x + SHADOW_DX, y + SHADOW_DY, size, text)
    -- foreground
    setTextColor(color[1], color[2], color[3], alpha * (color[4] or 1))
    renderText(x, y, size, text)
end

local function drawOverlay(overlay, x, y, w, h, r, g, b, a)
    overlay:setPosition(x, y)
    overlay:setDimension(w, h)
    overlay:setColor(r, g, b, a)
    overlay:render()
end

-- ============================================================
-- Update step: runs in onUpdateTick (NOT a draw callback).
-- Maintains hudAlpha and hudSnapshot. Renders nothing.
-- ============================================================
function Hud.update(vehicle, dt)
    local config = RealisticLiquidFilling.config
    if not (config.enabled and config.hud.enabled) then return end
    if not vehicle.isClient then return end

    local state = vehicle.rlfState
    if state == nil then return end

    local now = g_currentMission.time
    local mode = detectMode(vehicle, state)

    if mode ~= nil then
        state.hudLastActive = now
        state.hudAlpha = math.min(1, state.hudAlpha + dt / FADE_IN_MS)
        state.hudSnapshot = takeSnapshot(vehicle, state, mode)
    else
        local sinceStop = now - state.hudLastActive
        if sinceStop > DISPLAY_HOLD_MS then
            state.hudAlpha = math.max(0, state.hudAlpha - dt / FADE_OUT_MS)
        end
        if state.hudAlpha <= 0 then
            state.hudSnapshot = nil
        end
    end
end

-- ============================================================
-- Render step: must be called from a draw callback (onDraw).
-- Reads hudSnapshot/hudAlpha set by Hud.update.
-- ============================================================
function Hud.render(vehicle)
    local config = RealisticLiquidFilling.config
    if not (config.enabled and config.hud.enabled) then return end
    if not vehicle.isClient then return end

    local state = vehicle.rlfState
    if state == nil then return end
    if not isControlledByPlayer(vehicle) then return end

    local snap = state.hudSnapshot
    if snap == nil or state.hudAlpha <= 0 then return end

    local alpha = state.hudAlpha
    local color = colorFor(snap.fillTypeName)
    local hasOverlays = ensureOverlays()

    -- ----- Background panel -----
    local boxX, boxY = ANCHOR_X, ANCHOR_Y - BOX_H
    if hasOverlays then
        drawOverlay(bgOverlay, boxX, boxY, BOX_W, BOX_H,
            COLOR_BG[1], COLOR_BG[2], COLOR_BG[3], COLOR_BG[4] * alpha)
    end

    local x = boxX + PAD_X
    local y = ANCHOR_Y - PAD_Y - SIZE_HEAD

    -- ----- Header (fillType-colored) -----
    drawText(x, y, SIZE_HEAD, modeHeader(snap.mode, snap.fillTypeName),
        {color[1], color[2], color[3], 1}, alpha)

    -- ----- Separator -----
    y = y - 0.008
    if hasOverlays then
        drawOverlay(sepOverlay, x, y, BOX_W - 2 * PAD_X, SEP_H,
            color[1], color[2], color[3], 0.6 * alpha)
    end

    -- ----- Big rate -----
    y = y - 0.030
    drawText(x, y, SIZE_BIG,
        string.format("%d L/s", math.floor(snap.currentRate + 0.5)),
        COLOR_TEXT_VALUE, alpha)
    drawText(x + 0.090, y + 0.005, SIZE_SMALL,
        string.format("Soll %d", math.floor(snap.targetRate + 0.5)),
        COLOR_TEXT_DIM, alpha * 0.8)

    -- ----- Ramp bar -----
    y = y - 0.012
    local ratePct = (snap.targetRate > 0) and (snap.currentRate / snap.targetRate) or 0
    if hasOverlays then
        drawOverlay(rampBarBg, x, y, BAR_W, BAR_H,
            COLOR_BAR_BG[1], COLOR_BAR_BG[2], COLOR_BAR_BG[3], COLOR_BAR_BG[4] * alpha)
        drawOverlay(rampBarFg, x, y, BAR_W * ratePct, BAR_H,
            1, 1, 1, alpha)
    end
    drawText(x + BAR_W + PCT_GAP, y - 0.001, SIZE_SMALL,
        string.format("%d %%", math.floor(ratePct * 100 + 0.5)),
        COLOR_TEXT_VALUE, alpha)

    -- ----- Tank values -----
    if snap.capacity > 0 then
        y = y - 0.022
        drawText(x, y, SIZE_LABEL, "Tank", COLOR_TEXT_LABEL, alpha)
        drawText(x + 0.026, y, SIZE_LABEL,
            string.format("%s / %s L", formatLiters(snap.level), formatLiters(snap.capacity)),
            COLOR_TEXT_VALUE, alpha)

        -- Tank bar
        y = y - 0.012
        local pct = snap.level / snap.capacity
        if hasOverlays then
            drawOverlay(tankBarBg, x, y, BAR_W, BAR_H,
                COLOR_BAR_BG[1], COLOR_BAR_BG[2], COLOR_BAR_BG[3], COLOR_BAR_BG[4] * alpha)
            drawOverlay(tankBarFg, x, y, BAR_W * pct, BAR_H,
                color[1], color[2], color[3], alpha)
        end
        drawText(x + BAR_W + PCT_GAP, y - 0.001, SIZE_SMALL,
            string.format("%d %%", math.floor(pct * 100 + 0.5)),
            COLOR_TEXT_VALUE, alpha)
    end

    -- ----- ETA -----
    if snap.mode ~= "motorOff" and snap.capacity > 0 then
        y = y - 0.022
        local remaining = (snap.mode == "discharge") and snap.level or (snap.capacity - snap.level)
        drawText(x, y, SIZE_LABEL, "ETA", COLOR_TEXT_LABEL, alpha)
        drawText(x + 0.026, y, SIZE_LABEL,
            formatEta(remaining, snap.currentRate),
            COLOR_TEXT_VALUE, alpha)
    end

    -- Reset render state
    setTextColor(1, 1, 1, 1)
    setTextBold(false)
    setTextAlignment(RenderText.ALIGN_LEFT)
end
