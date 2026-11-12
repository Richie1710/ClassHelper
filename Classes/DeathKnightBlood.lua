-- ClassHelper: Blood Death Knight (tank) rotation (see the spec's "Blood" part). Not written yet.
--
-- Contract (called every 0.1 s while the Blood bar is shown, from M.DkBloodChain in DeathKnight.lua,
-- after the defensive slot M.DkBloodDefensiveReco and the TankCore taunt):
--   M.DkBloodReco(S) -> key, urgent, note, prep, side
--     S     = M.DkState() (fields listed above M.DkState in DeathKnight.lua) plus the TankCore boss
--             fields (boss, bossRule, bossTarget, bossTargetIsMe, bossTargetStable, bossOnTarget, isTanking)
--     key   = a button key of M.ROTA_SETS.blood (dcmd, grip, ibf, vb, rt, ams, rs, it, ps, pest, ds, hs,
--             bb, dnd, how, bt, dc, erw) or nil (no glow, one-button idle)
--     urgent = red glow; note = info-line text (German key through M.L); prep = blue "not yet"
--     side  = { { key, state }, ... } extra highlights, e.g. { { "rs", "glow" } } for Rune Strike
-- Optional: redefine M.DkBloodDefensiveReco(S) here (staggered IBF -> VB + Rune Tap, health
-- thresholds cfg.dkRtPct / dkVbPct / dkIbfPct with cfg.dkDefHp), M.DkBloodCombatLog(...), M.DkBloodOnCast(name, now)
-- (own casts; this fight's casts are also in S.casts, for the opener).
local M = select(2, ...).M
if not M then return end

function M.DkBloodReco(S)
    return nil
end
