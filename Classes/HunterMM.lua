-- ClassHelper: Marksmanship Hunter (Treffsicherheit, talent tree 2) - spec file (WotLK 3.3.5a).
-- Placeholder: the interface is in place, the rotation is not built yet (Reco returns nothing).
-- Contract: "Spec interface" at the top of Classes\Hunter.lua; state fields and helpers: the header of
-- Classes\HunterCommon.lua (M.HunState, M.HunReady, M.HunTargetAura, ...). This file only fills
-- M.HunSpec.mm, its own buttons (keys "mm_..."), buff entries (keys "hun_mm_..."), options
-- (M.CLASS_OPTIONS.hunter_mm.args), settings (M.DEFAULTS.profile.hunMm...) and texts (E["German"] = "English").
local M = select(2, ...).M
if not M or not M.HunSpec then return end

local spec = {
    key = "mm",
    buttons = {},       -- { { "mm_xyz", "Label", spellId, "[@target,harm,nodead]", bang }, ... }
    set = nil,          -- ordered bar keys (shared + own); nil = M.HUN_SET_HEAD + own buttons + M.HUN_SET_TAIL
    State = nil,        -- function(S, now) adds own fields to S
    Reco = function(S, now) return nil end, -- -> key, urgent, note, prep, side
    OnEvent = nil,      -- function(event, ...) while this spec is active
    BuffList = nil,     -- function() -> buff entries, shown only for this spec
    Slash = nil,        -- function(cmd, arg, rawArg) -> handled
    SlashHelp = nil,    -- function() prints the help lines
    Info = nil,         -- function(S, reco, note) -> extra info-line text
    Debug = nil,        -- function(S, reco, note) -> extra debug-line text
    Status = nil,       -- function(S) -> extra lines for /ch jaeger
}
M.HunSpec.mm = spec
