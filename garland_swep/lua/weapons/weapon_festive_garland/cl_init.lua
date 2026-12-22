include("shared.lua")

SWEP.PrintName = "Новогодняя гирлянда"
SWEP.DrawHUD = function()
end

language.Add("weapon_festive_garland", "Новогодняя гирлянда")

local hiddenBoneNames = {
    "ValveBiped.Bip01_L_Forearm",
    "ValveBiped.Bip01_R_Forearm",
    "ValveBiped.Bip01_L_Hand",
    "ValveBiped.Bip01_R_Hand"
}

hook.Add("PrePlayerDraw", "FestiveGarlandHideHands", function(owner)
    local weapon = owner:GetActiveWeapon()
    if not IsValid(weapon) or weapon:GetClass() ~= "weapon_festive_garland" then return end

    local saved = {}
    for _, name in ipairs(hiddenBoneNames) do
        local bone = owner:LookupBone(name)
        if bone then
            saved[#saved + 1] = {bone, owner:GetManipulateBoneScale(bone)}
            owner:ManipulateBoneScale(bone, vector_origin)
        end
    end
    owner.FestiveGarlandBoneScales = saved
end)

hook.Add("PostPlayerDraw", "FestiveGarlandRestoreHands", function(owner)
    local saved = owner.FestiveGarlandBoneScales
    if not saved then return end

    for _, item in ipairs(saved) do
        owner:ManipulateBoneScale(item[1], item[2])
    end
    owner.FestiveGarlandBoneScales = nil
end)