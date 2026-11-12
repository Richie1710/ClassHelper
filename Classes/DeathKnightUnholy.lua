-- ClassHelper: Unholy Death Knight rotation (see the spec's "Unholy" part, SimC 46a72f29). Not written yet.
--
-- Contract (called by M.Dk.Update every 0.1 s while the Unholy bar is shown):
--   M.DkUnholyReco(S) -> key, urgent, note, prep, side
--     S     = M.DkState() (fields listed above M.DkState in DeathKnight.lua)
--     key   = a button key of M.ROTA_SETS.unholy (garg, bone, raise, army, it, ps, pest, bs, ss, dc, how,
--             erw, bt, dnd, bb, gfrenzy) or nil; buttons bpres / upres exist for the presence swap
--             (add them to the set out of combat when cfg.dkGargPresence is on)
--     urgent = red glow; note = info-line text (German key through M.L); prep = blue "not yet"
--     side  = { { key, state }, ... } extra highlights
-- The Gargoyle button macro (M.DkGargMacro) already uses the on-use gloves/trinkets and racials
-- before the summon; M.DkGargItems() = ready, remaining of the items in that macro.
-- Optional: M.DkUnholyCombatLog(...), M.DkUnholyOnCast(name, now).
local M = select(2, ...).M
if not M then return end

function M.DkUnholyReco(S)
    return nil
end
