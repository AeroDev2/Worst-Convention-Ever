-- Future merchandise behavior registry. Never trust scripts embedded in assets.
-- Handler signature: function(npcRecord, targetPlayer, targetHumanoid) -> boolean
-- A handler may only run for an item the NPC really acquired. Return true if a
-- configured in-game attack/consumable action replaced the normal melee attack.
-- For v0.10.0 all garments are cosmetic/passive. Weapons, potions, pets and spells
-- will get explicit trusted behavior handlers in later versions.
return {}
