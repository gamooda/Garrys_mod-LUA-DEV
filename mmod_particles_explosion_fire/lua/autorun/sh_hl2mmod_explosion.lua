if SERVER then
    local function CreateGrenadeExplosion(pos)
        return ParticleEffect("hl2mmod_explosion_grenade", pos, Angle(-90, math.random(0, 360), 0))
    end

    local function CreateRPGExplosion(pos)
        return ParticleEffect("hl2mmod_explosion_rpg", pos, Angle(-90, math.random(0, 360), 0))
    end

    timer.Simple(0, function()
        TRACKING_EXPLOSIVES_AR2 = {}
        TRACKING_EXPLOSIVES_RPGS = {}
        TRACKING_EXPLOSIVES_GRENADES = {}
        hook.Add("Tick", "MModExplosion2", function()
            for k, v in pairs(TRACKING_EXPLOSIVES_AR2) do
                if not k:IsValid() then
                    CreateGrenadeExplosion(v)
                    TRACKING_EXPLOSIVES_AR2[k] = nil
                end
            end

            for k, v in pairs(TRACKING_EXPLOSIVES_RPGS) do
                if not k:IsValid() then
                    CreateRPGExplosion(v)
                    TRACKING_EXPLOSIVES_RPGS[k] = nil
                end
            end

            for k, v in pairs(TRACKING_EXPLOSIVES_GRENADES) do
                if not k:IsValid() then
                    CreateGrenadeExplosion(v)
                    TRACKING_EXPLOSIVES_GRENADES[k] = nil
                end
            end

            for _, v in pairs(ents.FindByClass("grenade_ar2")) do
                TRACKING_EXPLOSIVES_AR2[v] = v:GetPos()
            end

            for _, v in pairs(ents.FindByClass("sent_grenade_ar2")) do
                TRACKING_EXPLOSIVES_AR2[v] = v:GetPos()
            end

            for _, v in pairs(ents.FindByClass("rpg_missile")) do
                TRACKING_EXPLOSIVES_RPGS[v] = v:GetPos()
            end

            for _, v in pairs(ents.FindByClass("npc_grenade_frag")) do
                TRACKING_EXPLOSIVES_RPGS[v] = v:GetPos()
            end
        end)

        hook.Add("Tick", "MModExplosion1", function()
            for _, v in pairs(ents.FindByClass("env_explosion")) do
                ParticleEffect("hl2mmod_explosion_rpg", v:GetPos(), Angle(-90, math.random(0, 360), 0))
                v:Remove()
            end
        end)
    end)
end