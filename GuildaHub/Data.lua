-- Data.lua: the activities a member can look for a group for.
-- `key` travels in addon messages, so never rename a key once the guild is using it.

local _, ns = ...

ns.DUNGEONS = {
  { key = "ANY",   name = "Qualquer masmorra" },
  { key = "RFC",   name = "Ragefire Chasm" },
  { key = "HOT",   name = "Hall of Thanes" },
  { key = "ROL",   name = "Ruins of Lordaeron" },
  { key = "DM",    name = "The Deadmines" },
  { key = "WC",    name = "Wailing Caverns" },
  { key = "SFK",   name = "Shadowfang Keep" },
  { key = "STK",   name = "The Stockade" },
  { key = "BFD",   name = "Blackfathom Deeps" },
  { key = "GNO",   name = "Gnomeregan" },
  { key = "RFK",   name = "Razorfen Kraul" },
  { key = "DAL",   name = "City of Dalaran" },
  { key = "EXC",   name = "Excavation Site: Wetlands" },
  { key = "SMG",   name = "Scarlet Monastery: Graveyard" },
  { key = "SML",   name = "Scarlet Monastery: Library" },
  { key = "SMA",   name = "Scarlet Monastery: Armory" },
  { key = "SMC",   name = "Scarlet Monastery: Cathedral" },
  { key = "RFD",   name = "Razorfen Downs" },
  { key = "ULD",   name = "Uldaman" },
  { key = "ZF",    name = "Zul'Farrak" },
  { key = "MAR",   name = "Maraudon" },
  { key = "ST",    name = "Sunken Temple" },
  { key = "BRD",   name = "Blackrock Depths" },
  { key = "LBRS",  name = "Lower Blackrock Spire" },
  { key = "UBRS",  name = "Upper Blackrock Spire" },
  { key = "DME",   name = "Dire Maul: East" },
  { key = "DMW",   name = "Dire Maul: West" },
  { key = "DMN",   name = "Dire Maul: North" },
  { key = "SCH",   name = "Scholomance" },
  { key = "STL",   name = "Stratholme: Living" },
  { key = "STU",   name = "Stratholme: Undead" },
  { key = "RAID",  name = "Raide" },
  { key = "QUEST", name = "Missões em grupo" },
  { key = "OTHER", name = "Outra atividade" },
}

ns.DUNGEON_BY_KEY = {}
for _, d in ipairs(ns.DUNGEONS) do ns.DUNGEON_BY_KEY[d.key] = d end

function ns.DungeonName(key)
  local d = ns.DUNGEON_BY_KEY[key]
  return d and d.name or "Outra atividade"
end
