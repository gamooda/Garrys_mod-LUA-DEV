include("shared.lua")

language.Add("weapon_reality_ripper", "Разломщик реальности")

function SWEP:DrawHUD()
    local owner = LocalPlayer()
    if not IsValid(owner) then return end

    local trace = owner:GetEyeTrace()
    if not trace.Hit or owner:GetShootPos():Distance(trace.HitPos) > 145 then return end

    local label = "ЦЕЛЬ НЕ ПОДДЕРЖИВАЕТСЯ"
    local target = trace.Entity

    if trace.HitWorld then
        label = "ГЕОМЕТРИЯ КАРТЫ"
    elseif IsValid(target) then
        local class = target:GetClass()

        if class == "func_breakable" or class == "func_breakable_surf" then
            label = "РАЗРУШАЕМАЯ СТЕНА"
        elseif class == "prop_physics" or class == "prop_physics_multiplayer" then
            label = "ФИЗИЧЕСКИЙ ОБЪЕКТ"
        end
    end

    local x = ScrW() * 0.5
    local y = ScrH() * 0.5 + 34

    draw.SimpleTextOutlined(label, "DermaDefaultBold", x, y, Color(220, 220, 230), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, Color(8, 8, 12, 220))
end
