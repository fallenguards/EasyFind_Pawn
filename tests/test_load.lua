-- The addon loaded offline: what it registers with EasyFind's API, that it
-- stays silent without Pawn, and that any gear on a row is rated, a boss
-- drop or not (2026-11-17: only EasyFind's boss loot was).
local Harness = require("Harness")
local Eq, True = Harness.Eq, Harness.True

local T = {}

function T.toc_requires_only_easyfind_pawn_optional()
    local fields = Harness.Toc()
    Eq(fields.Dependencies, "EasyFind", "Dependencies")
    Eq(fields.OptionalDeps, "Pawn", "OptionalDeps")
    Eq(fields.LoadWith, nil, "LoadWith")
    True(fields["X-Curse-Project-ID"] ~= nil, "the CurseForge project")
end

function T.toc_lists_retail_and_forever()
    local fields = Harness.Toc()
    local listed = {}
    for n in fields.Interface:gmatch("%d+") do listed[tonumber(n)] = true end
    for _, n in ipairs({ 120105, 16001 }) do True(listed[n], "Interface lists " .. n) end
end

function T.toc_files_all_exist()
    local _, files = Harness.Toc()
    True(#files >= 2, "the toc lists its files")
    for _, file in ipairs(files) do True(io.open(Harness.ROOT .. "/" .. file) ~= nil, file .. " exists") end
end

function T.registers_its_tile_opening_upgrades()
    local ext = Harness.Load().extension
    True(ext ~= nil, "the extension is registered")
    Eq(ext.id, "pawn", "id")
    Eq(ext.scope, "upgrades", "the tile opens @upgrades")
    True(type(ext.icon) == "string" and ext.icon:find("EasyFind_Pawn", 1, true) ~= nil, "its own glyph")
end

function T.without_pawn_registers_nothing()
    local ctx = Harness.Load({ pawn = false })
    Eq(ctx.extension, nil, "extension")
    Eq(ctx.decorator, nil, "decorator")
end

function T.any_gear_on_a_row_is_rated_not_only_boss_loot()
    local ctx = Harness.Load()
    ctx.Fire("PLAYER_ENTERING_WORLD")
    local d = ctx.decorator
    True(d ~= nil, "the row decorator is registered")
    d.applies({ itemID = 1001 })
    d.applies({ itemID = 1002 })
    ctx.Settle()
    True(d.applies({ itemID = 1001 }), "a robe no boss drops, rated an upgrade")
    True(not d.applies({ itemID = 1002 }), "cloth is no gear: no verdict")
    True(not d.applies({ itemID = 1003 }), "a hood Pawn rates no upgrade: no mark")
    True(ctx.judge ~= nil, "@upgrades is judged by Pawn")
end

function T.forever_leveling_bis_judges_while_its_switch_is_on()
    local ctx = Harness.Load({ flbis = true })
    ctx.Fire("PLAYER_ENTERING_WORLD")
    Eq(ctx.judge, nil, "Pawn stands aside while the other extension judges")
    local changed = ctx.listeners["flbis.judgeChanged"]
    True(changed ~= nil, "it hears the other extension's switch")
    changed(true)
    Eq(ctx.judge, nil, "still aside while on")
    changed(false)
    True(ctx.judge ~= nil and ctx.judge.extension == "pawn", "its switch off: Pawn judges again")
end

function T.judges_when_the_other_extension_does_not()
    local ctx = Harness.Load({ flbis = false })
    ctx.Fire("PLAYER_ENTERING_WORLD")
    True(ctx.judge ~= nil and ctx.judge.extension == "pawn", "Pawn judges")
end

-- A boss row says how many of its drops Pawn rates upgrades.
local LOOT = {
    { itemID = 1001, encounterID = 77, bossName = "Hollow King" },
    { itemID = 1003, encounterID = 77, bossName = "Hollow King" },
    { itemID = 1004, encounterID = 77, bossName = "Hollow King" },
    { itemID = 1005, encounterID = 78, bossName = "Gatekeeper" },
}

local function WithLoot()
    Harness.ITEMS[1004] = { equipLoc = "INVTYPE_ROBE", link = "|Hitem:1004|h[Second Robe]|h" }
    Harness.ITEMS[1005] = { equipLoc = "INVTYPE_HEAD", link = "|Hitem:1005|h[Hood of Gates]|h" }
    local ctx = Harness.Load({ loot = LOOT })
    ctx.Fire("PLAYER_ENTERING_WORLD")
    ctx.Settle()
    return ctx, ctx.decorators.pawnboss
end

function T.a_boss_row_counts_its_drops_that_are_upgrades()
    local ctx, d = WithLoot()
    True(d ~= nil and d.extension == "pawn" and d.categories[1] == "Boss", "a decorator of its own for boss rows")
    local boss = { name = "Hollow King", category = "Boss", encounterID = 77 }
    d.applies(boss)
    ctx.Settle()
    True(d.applies(boss), "two robes of three drops are upgrades")
    Eq(d.subtext(boss), "2 upgrades for you")
end

-- Hovered, the boss row names those drops with their gain.
function T.a_boss_rows_tooltip_lists_its_upgrades_biggest_first()
    Harness.ITEMS[1006] = { equipLoc = "INVTYPE_ROBE", link = "|Hitem:1006|h[Grand Robe]|h" }
    local loot = { { itemID = 1001, encounterID = 77 }, { itemID = 1003, encounterID = 77 }, { itemID = 1006, encounterID = 77 } }
    local ctx = Harness.Load({ loot = loot, gains = { ["|Hitem:1006|h[Grand Robe]|h"] = 0.3 } })
    ctx.Fire("PLAYER_ENTERING_WORLD")
    ctx.Settle()
    local d, boss = ctx.decorators.pawnboss, { name = "Hollow King", category = "Boss", encounterID = 77 }
    d.applies(boss)
    ctx.Settle()
    local lines = {}
    local tip = { AddLine = function(_, text) lines[#lines + 1] = text end,
                  AddDoubleLine = function(_, left, right) lines[#lines + 1] = left .. " " .. right end }
    d.tooltip(boss, nil, tip)
    Eq(#lines, 3, "a heading and the two upgrades")
    Eq(lines[1], "Upgrades, rated by Pawn")
    Eq(lines[2], "|Hitem:1006|h[Grand Robe]|h +30% Frost")
    Eq(lines[3], "|Hitem:1001|h[Robe]|h +12% Frost")
end

function T.a_boss_with_no_upgrade_gets_no_mark()
    local ctx, d = WithLoot()
    local boss = { name = "Gatekeeper", category = "Boss", encounterID = 78 }
    d.applies(boss)
    ctx.Settle()
    True(not d.applies(boss), "its one drop is no upgrade")
    Eq(d.subtext(boss), nil)
    True(not d.applies({ name = "Unknown", category = "Boss", encounterID = 99 }), "a boss with no drops listed")
end

function T.one_upgrade_reads_in_the_singular_and_a_drop_row_is_not_a_boss()
    WithLoot()
    Harness.ITEMS[1004].link = "|Hitem:1004|h[Plain Tunic]|h"
    local ctx = Harness.Load({ loot = LOOT })
    ctx.Fire("PLAYER_ENTERING_WORLD")
    ctx.Settle()
    local d = ctx.decorators.pawnboss
    local boss = { name = "Hollow King", category = "Boss", encounterID = 77 }
    d.applies(boss)
    ctx.Settle()
    Eq(d.subtext(boss), "1 upgrade for you")
    True(not d.applies({ itemID = 1001, encounterID = 77 }), "a drop's own row keeps its own mark")
end

return T
