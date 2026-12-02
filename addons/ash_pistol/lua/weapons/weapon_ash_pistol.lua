AddCSLuaFile()

SWEP.Base = "weapon_base"
SWEP.PrintName = "Ashen Dissolver"
SWEP.Author = "OpenAI"
SWEP.Instructions = "LMB: spray flames. RMB: draw in ash. Watch nozzle heat."
SWEP.Category = "#spawnmenu.category.other"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.Primary.ClipSize = 150
SWEP.Primary.DefaultClip = 150
SWEP.Primary.Automatic = true
SWEP.Primary.Ammo = "Pistol"
SWEP.Primary.Delay = 0.06

SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = true
SWEP.Secondary.Ammo = "none"
SWEP.Secondary.Delay = 0.05

SWEP.ViewModel = "models/weapons/c_flamethr0wer.mdl"
SWEP.WorldModel = "models/weapons/w_flamethr0wer.mdl"
SWEP.ViewModelFOV = 75
SWEP.ViewModelFlip = false
SWEP.UseHands = false
SWEP.ShowWorldModel = false
SWEP.BobScale = 1.0
SWEP.SwayScale = 1.0
SWEP.DrawAmmo = true
SWEP.IconOverride = "entities/weapon_ash_pistol.png"
SWEP.DrawWeaponInfoBox = false
SWEP.BounceWeaponIcon = false
SWEP.DrawCrosshair = true

SWEP.Slot = 1
SWEP.SlotPos = 1
SWEP.HoldType = "shotgun"

SWEP.Sounds = {
    Empty = Sound("Weapon_Pistol.Empty"),
    Reload = Sound("Weapon_Pistol.Reload")
}

local FlammableMaterials = {}
local matList = {
    MAT_WOOD, MAT_FLESH, MAT_BLOODYFLESH, MAT_ALIENFLESH,
    MAT_ANTLION, MAT_FOLIAGE, MAT_DIRT, MAT_GRASS,
    MAT_PAPER, MAT_CARDBOARD, MAT_CLOTH, MAT_PLASTIC
}
for _, m in ipairs(matList) do
    if m then
        FlammableMaterials[m] = true
    end
end

local FlammableKeywords = {
    "wood", "plank", "crate", "cardboard", "paper", "book", "cloth",
    "fabric", "carpet", "couch", "sofa", "chair", "table", "bed",
    "mattress", "tree", "bush", "foliage", "plant", "leaf", "leaves",
    "hay", "straw", "barrel_wood", "fence", "palet", "pallet", "flesh",
    "body", "corpse", "ragdoll", "zombie", "headcrab", "antlion", "plastic"
}

local NonFlammableKeywords = {
    "metal", "steel", "iron", "concrete", "brick", "stone", "rock",
    "glass", "tile", "marble", "granite", "pipe", "beam", "girder",
    "armor", "combine", "strider", "gunship", "helicopter", "roller"
}

local MaterialProfiles = {
    wood = {effect = 1, heat = 1.6, threshold = 1.0, duration = 0.88, damage = 4},
    cloth = {effect = 2, heat = 2.0, threshold = 0.9, duration = 0.72, damage = 4},
    plastic = {effect = 3, heat = 1.0, threshold = 1.55, duration = 1.35, damage = 3},
    flesh = {effect = 4, heat = 1.9, threshold = 1.0, duration = 1.0, damage = 5},
    foliage = {effect = 5, heat = 2.1, threshold = 0.9, duration = 0.78, damage = 4},
    metal = {effect = 6, flammable = false},
    stone = {effect = 7, flammable = false},
    glass = {effect = 8, flammable = false}
}

local MaterialKeywordGroups = {
    {"glass", {"glass"}},
    {"metal", {"metal", "steel", "iron", "pipe", "beam", "girder", "armor", "combine", "strider", "gunship", "helicopter", "roller"}},
    {"stone", {"concrete", "brick", "stone", "rock", "tile", "marble", "granite"}},
    {"plastic", {"plastic", "rubber", "vinyl"}},
    {"cloth", {"cloth", "fabric", "carpet", "couch", "sofa", "mattress", "curtain", "paper", "cardboard", "book"}},
    {"wood", {"wood", "plank", "crate", "chair", "table", "bed", "tree", "fence", "pallet", "palet"}},
    {"foliage", {"bush", "foliage", "plant", "leaf", "leaves", "hay", "straw"}},
    {"flesh", {"flesh", "body", "corpse", "ragdoll", "zombie", "headcrab", "antlion"}}
}

local function GetMaterialReaction(ent)
    if not IsValid(ent) then return "unknown" end
    if ent:IsPlayer() or ent:IsNPC() then return "flesh" end

    local class = ent:GetClass()
    if class == "prop_ragdoll" or class == "class C_ClientRagdoll" or class == "class C_HL2MPRagdoll" then
        return "flesh"
    end

    if class ~= "prop_physics" and class ~= "prop_physics_multiplayer" and class ~= "prop_dynamic" then
        return "unknown"
    end

    local matType = ent:GetMaterialType()
    if matType == MAT_METAL then return "metal" end
    if matType == MAT_GLASS then return "glass" end
    if matType == MAT_CONCRETE or matType == MAT_TILE then return "stone" end
    if matType == MAT_FLESH or matType == MAT_BLOODYFLESH or matType == MAT_ALIENFLESH or matType == MAT_ANTLION then return "flesh" end
    if matType == MAT_WOOD then return "wood" end
    if matType == MAT_CLOTH or matType == MAT_PAPER or matType == MAT_CARDBOARD then return "cloth" end
    if matType == MAT_PLASTIC then return "plastic" end
    if matType == MAT_FOLIAGE or matType == MAT_GRASS or matType == MAT_DIRT then return "foliage" end

    local model = string.lower(ent:GetModel() or "")
    local material = string.lower(ent:GetMaterial() or "")
    local combined = model .. " " .. material

    for _, group in ipairs(MaterialKeywordGroups) do
        for _, word in ipairs(group[2]) do
            if string.find(combined, word, 1, true) then
                return group[1]
            end
        end
    end

    return "unknown"
end

local function IsTargetFlammable(ent)
    if not IsValid(ent) then return false end
    if ent:IsPlayer() or ent:IsNPC() then return true end

    local class = ent:GetClass()
    if class == "prop_ragdoll" or class == "class C_ClientRagdoll" or class == "class C_HL2MPRagdoll" then
        return true
    end

    if class ~= "prop_physics" and class ~= "prop_physics_multiplayer" and class ~= "prop_dynamic" then
        return false
    end

    local matType = ent:GetMaterialType()
    if FlammableMaterials[matType] then
        return true
    end

    local model = string.lower(ent:GetModel() or "")
    local matOverride = string.lower(ent:GetMaterial() or "")
    local combined = model .. " " .. matOverride

    for _, word in ipairs(NonFlammableKeywords) do
        if string.find(combined, word, 1, true) then
            return false
        end
    end

    for _, word in ipairs(FlammableKeywords) do
        if string.find(combined, word, 1, true) then
            return true
        end
    end

    if matType == MAT_DEFAULT or matType == MAT_CONCRETE or matType == MAT_METAL or matType == MAT_GLASS or matType == MAT_TILE then
        return false
    end

    return false
end

local function ComputeBurnDuration(ent)
    if not IsValid(ent) then return 2.5 end

    local profile = MaterialProfiles[GetMaterialReaction(ent)] or MaterialProfiles.wood
    local multiplier = profile.duration or 1

    if ent:IsPlayer() or ent:IsNPC() or ent:GetClass() == "prop_ragdoll" or ent:GetClass() == "class C_ClientRagdoll" or ent:GetClass() == "class C_HL2MPRagdoll" then
        return 3.4 * multiplier
    end

    local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
    local size = maxs - mins
    local area = 2 * (size.x * size.y + size.x * size.z + size.y * size.z)
    local scale = math.Clamp(area / 6000, 0.35, 2.5)
    return math.Clamp((1.1 + scale * 1.6) * multiplier, 0.9, 7.5)
end

local function GetRequiredAshHeat(ent, profile)
    local required = 2
    if IsValid(ent) and ent:GetClass() == "prop_physics" then
        local area = (ent:OBBMaxs() - ent:OBBMins()):Length()
        required = math.Clamp(math.floor(area / 35), 2, 6)
    end
    return math.max(2, math.ceil(required * ((profile and profile.threshold) or 1)))
end

if SERVER then
    util.AddNetworkString("AshPistol_DissolveEffect")
    util.AddNetworkString("AshPistol_TransferRagdoll")
    util.AddNetworkString("AshPistol_StopEffect")
    util.AddNetworkString("AshPistol_FootstepKick")
    util.AddNetworkString("AshPistol_FireStream")
    util.AddNetworkString("AshPistol_SuckAsh")
    util.AddNetworkString("AshPistol_MaterialHit")
    util.AddNetworkString("AshPistol_AshCloud")
    util.AddNetworkString("AshPistol_AshCloudIgnite")

    net.Receive("AshPistol_SuckAsh", function(_, ply)
        local requested = net.ReadUInt(4)
        if requested < 1 or requested > 7 then return end
        if not IsValid(ply) or not ply:Alive() or not ply:KeyDown(IN_ATTACK2) then return end

        local weapon = ply:GetActiveWeapon()
        if not IsValid(weapon) or weapon:GetClass() ~= "weapon_ash_pistol" then return end
        if weapon.AshReloadingUntil and CurTime() < weapon.AshReloadingUntil then return end
        if weapon:UpdateAshInputMode() ~= "suction" then return end

        local maxClip = math.max(weapon.Primary.ClipSize or 0, 0)
        local currentClip = math.max(weapon:Clip1(), 0)
        local ammoType = weapon.Primary.Ammo or "Pistol"
        local ammoID = game.GetAmmoID(ammoType)
        local reserveMax = ammoID and game.GetAmmoMax(ammoID) or 9999
        local maxAmmoOverride = GetConVar("gmod_maxammo")
        if maxAmmoOverride and maxAmmoOverride:GetInt() > 0 then
            reserveMax = maxAmmoOverride:GetInt()
        end
        if reserveMax < 0 then reserveMax = 999999 end

        local currentReserve = ply:GetAmmoCount(ammoType)
        local totalSpace = math.max(maxClip - currentClip, 0) + math.max(reserveMax - currentReserve, 0)
        if totalSpace <= 0 then return end

        local now = CurTime()
        local lastUpdate = weapon.AshSuctionLastUpdate or now
        local elapsed = math.Clamp(now - lastUpdate, 0, 1)
        weapon.AshSuctionLastUpdate = now
        weapon.AshSuctionTokens = math.min(40, (weapon.AshSuctionTokens or 40) + elapsed * 40)

        local accepted = math.min(requested, math.floor(weapon.AshSuctionTokens + 0.0001), totalSpace)
        if accepted <= 0 then return end

        local clipGiven = math.min(accepted, math.max(maxClip - currentClip, 0))
        local reserveRequested = accepted - clipGiven
        local reserveGiven = 0

        if reserveRequested > 0 then
            reserveGiven = ply:GiveAmmo(reserveRequested, ammoType, true) or 0
        end

        local actuallyGiven = clipGiven + reserveGiven
        if actuallyGiven <= 0 then return end

        if clipGiven > 0 then
            weapon:SetClip1(currentClip + clipGiven)
        end

        weapon.AshSuctionTokens = math.max(0, (weapon.AshSuctionTokens or 0) - actuallyGiven)
    end)

    hook.Add("PlayerFootstep", "AshPistol_ServerFootstep", function(ply, pos)
        if not IsValid(ply) or not ply:Alive() then return end

        local velocity = ply:GetVelocity()
        velocity.z = 0
        if velocity:LengthSqr() < 900 then return end

        net.Start("AshPistol_FootstepKick")
        net.WriteVector(pos)
        net.WriteVector(velocity)
        net.SendPVS(pos)
    end)

    local ActiveBurnTimers = {}
    local ActiveAshClouds = {}
    local NextAshCloudId = 0

    local function CreateAshCloud(pos, attacker, weapon, source)
        if not pos then return end

        local cloudPos = Vector(pos.x, pos.y, pos.z)
        if IsValid(source) then
            local ground = util.TraceLine({
                start = cloudPos + Vector(0, 0, 30),
                endpos = cloudPos - Vector(0, 0, 110),
                filter = source,
                mask = MASK_SOLID
            })
            if ground.Hit and not ground.HitSky then
                cloudPos = ground.HitPos + ground.HitNormal * 7
            end
        end

        NextAshCloudId = NextAshCloudId % 65535 + 1
        local cloud = {
            id = NextAshCloudId,
            pos = cloudPos,
            radius = 88,
            expires = CurTime() + 8.5,
            attacker = attacker,
            weapon = weapon,
            source = source
        }

        ActiveAshClouds[#ActiveAshClouds + 1] = cloud
        while #ActiveAshClouds > 24 do
            table.remove(ActiveAshClouds, 1)
        end

        net.Start("AshPistol_AshCloud")
        net.WriteUInt(cloud.id, 16)
        net.WriteVector(cloud.pos)
        net.WriteUInt(cloud.radius, 8)
        net.WriteFloat(8.5)
        net.SendPVS(cloud.pos)
    end

    local function ZeroRagdollVelocity(ragdoll)
        if not IsValid(ragdoll) then return end

        pcall(function()
            ragdoll:SetVelocity(Vector(0, 0, 0))
        end)

        local ok, physCount = pcall(function() return ragdoll:GetPhysicsObjectCount() end)
        if not ok or not physCount or physCount <= 0 then return end

        for i = 0, physCount - 1 do
            local physOk, phys = pcall(function() return ragdoll:GetPhysicsObjectNum(i) end)
            if physOk and IsValid(phys) then
                pcall(function()
                    phys:SetVelocity(Vector(0, 0, 0))
                    phys:SetAngleVelocity(Vector(0, 0, 0))
                end)
            end
        end
    end

    local function StartAshDissolve(target, attacker, weapon, initialProgress)
        if not IsValid(target) then return end
        if IsValid(attacker) and target == attacker then return end
        if target.IsAshDissolving then return end
        if not IsTargetFlammable(target) then return end

        initialProgress = math.Clamp(tonumber(initialProgress) or 0, 0, 0.99)
        target.IsAshDissolving = true
        local originalColor = target:GetColor()
        local originalRenderMode = target:GetRenderMode()
        if target:IsPlayer() then
            target.AshDissolveOriginalColor = originalColor
            target.AshDissolveOriginalRenderMode = originalRenderMode
        end
        local duration = ComputeBurnDuration(target)
        local startOffset = initialProgress * duration
        local startTime = CurTime() - startOffset

        if target:IsNPC() and target.SetShouldServerRagdoll then
            target:SetShouldServerRagdoll(true)
        end

        target:SetRenderMode(RENDERMODE_TRANSCOLOR)

        net.Start("AshPistol_DissolveEffect")
        net.WriteEntity(target)
        net.WriteFloat(duration)
        net.WriteFloat(initialProgress or 0)
        net.Broadcast()

        local timerName = "AshDissolve_Server_" .. target:EntIndex() .. "_" .. math.random(1, 999999)
        ActiveBurnTimers[target] = {
            timerName = timerName,
            startTime = startTime,
            duration = duration,
            attacker = attacker,
            weapon = weapon,
            originalColor = originalColor,
            originalRenderMode = originalRenderMode
        }

        local collisionDisabled = false

        timer.Create(timerName, 0.03, 0, function()
            if not IsValid(target) then
                timer.Remove(timerName)
                return
            end

            local elapsed = CurTime() - startTime
            local progress = math.Clamp(elapsed / duration, 0, 1)

            local charProgress = math.Clamp(progress / 0.88, 0, 1)
            charProgress = charProgress * charProgress * (3 - 2 * charProgress)

            local charR = Lerp(charProgress, originalColor.r, math.min(originalColor.r, 62))
            local charG = Lerp(charProgress, originalColor.g, math.min(originalColor.g, 48))
            local charB = Lerp(charProgress, originalColor.b, math.min(originalColor.b, 38))

            local fadeProgress = math.Clamp((progress - 0.82) / 0.18, 0, 1)
            fadeProgress = fadeProgress * fadeProgress * (3 - 2 * fadeProgress)
            local alpha = Lerp(fadeProgress, originalColor.a, 0)

            target:SetColor(Color(charR, charG, charB, alpha))

            if progress >= 0.82 and not collisionDisabled then
                collisionDisabled = true
                if not target:IsPlayer() then
                    target:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
                    target:CollisionRulesChanged()
                end
            end

            if progress >= 0.35 then
                if target:IsPlayer() and target:Alive() then
                    local dmg = DamageInfo()
                    dmg:SetDamage(math.max(target:Health() + target:Armor() + 1, 1))
                    dmg:SetDamageType(DMG_DIRECT)
                    dmg:SetAttacker(IsValid(attacker) and attacker or target)
                    dmg:SetInflictor(IsValid(weapon) and weapon or target)
                    target:TakeDamageInfo(dmg)
                elseif target:IsNPC() and target:Health() > 0 then
                    local dmg = DamageInfo()
                    dmg:SetDamage(math.max(1, target:Health()))
                    dmg:SetDamageType(DMG_DIRECT)
                    dmg:SetAttacker(IsValid(attacker) and attacker or target)
                    dmg:SetInflictor(IsValid(weapon) and weapon or target)
                    target:TakeDamageInfo(dmg)
                end
            end

            if progress >= 1 then
                timer.Remove(timerName)
                ActiveBurnTimers[target] = nil
                if IsValid(target) then
                    CreateAshCloud(target:WorldSpaceCenter(), attacker, weapon, target)
                    if target:IsPlayer() then
                        target:SetColor(originalColor)
                        target:SetRenderMode(originalRenderMode)
                        target.IsAshDissolving = false
                        target.AshDissolveOriginalColor = nil
                        target.AshDissolveOriginalRenderMode = nil
                    else
                        target:Remove()
                    end
                end
            end
        end)
    end

    local function IgniteAshCloud(cloud)
        if not cloud or cloud.ignited then return end
        cloud.ignited = true

        local pos = cloud.pos
        local attacker = IsValid(cloud.attacker) and cloud.attacker or game.GetWorld()
        local inflictor = IsValid(cloud.weapon) and cloud.weapon or attacker
        local radius = 148

        net.Start("AshPistol_AshCloudIgnite")
        net.WriteUInt(cloud.id, 16)
        net.WriteVector(pos)
        net.WriteUInt(radius, 8)
        net.SendPVS(pos)

        sound.Play("ambient/explosions/explode_4.wav", pos, 78, 96, 0.72)
        util.ScreenShake(pos, 3.2, 8, 0.38, radius + 80)

        for _, ent in ipairs(ents.FindInSphere(pos, radius)) do
            if IsValid(ent) and ent ~= attacker and ent ~= inflictor and ent ~= cloud.source then
                local center = ent:WorldSpaceCenter()
                local distance = center:Distance(pos)
                if distance <= radius then
                    local filter = {attacker, inflictor, ent}
                    local visibility = util.TraceLine({
                        start = pos,
                        endpos = center,
                        filter = filter,
                        mask = MASK_SHOT
                    })

                    if not visibility.Hit then
                        local falloff = 1 - distance / radius
                        local baseDamage = ent:IsPlayer() and 36 or ent:IsNPC() and 46 or 24
                        local damage = math.max(1, baseDamage * falloff)
                        local dmg = DamageInfo()
                        dmg:SetDamage(damage)
                        dmg:SetDamageType(bit.bor(DMG_BLAST, DMG_BURN))
                        dmg:SetAttacker(attacker)
                        dmg:SetInflictor(inflictor)
                        dmg:SetDamagePosition(center)
                        dmg:SetDamageForce((center - pos):GetNormalized() * damage * 65)
                        ent:TakeDamageInfo(dmg)

                        if IsValid(ent) then
                            local phys = ent:GetPhysicsObject()
                            if IsValid(phys) then
                                phys:ApplyForceCenter((center - pos):GetNormalized() * math.Clamp(damage * 55, 350, 3200))
                            end

                            if ent:GetClass() == "prop_physics" and IsTargetFlammable(ent) and not ent.IsAshDissolving then
                                local profile = MaterialProfiles[GetMaterialReaction(ent)] or MaterialProfiles.wood
                                ent.AshBurnHeat = (ent.AshBurnHeat or 0) + (profile.heat or 1.5) * 1.4
                                ent.AshLastBurnTime = CurTime()
                                ent.LastAshAttacker = attacker
                                ent.LastAshWeapon = inflictor
                                if ent.AshBurnHeat >= GetRequiredAshHeat(ent, profile) then
                                    StartAshDissolve(ent, attacker, inflictor, 0)
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local function TryIgniteAshClouds(owner, weapon, startPos, direction, maxRange)
        local now = CurTime()

        for i = #ActiveAshClouds, 1, -1 do
            local cloud = ActiveAshClouds[i]
            if not cloud or cloud.expires <= now then
                table.remove(ActiveAshClouds, i)
            else
                local offset = cloud.pos - startPos
                local along = offset:Dot(direction)
                if along > 0 and along <= maxRange then
                    local closest = startPos + direction * along
                    if closest:DistToSqr(cloud.pos) <= cloud.radius * cloud.radius then
                        local filter = {owner, weapon}
                        if IsValid(cloud.source) then
                            filter[#filter + 1] = cloud.source
                        end

                        local visibility = util.TraceLine({
                            start = startPos,
                            endpos = cloud.pos,
                            filter = filter,
                            mask = MASK_SHOT
                        })

                        if not visibility.Hit then
                            table.remove(ActiveAshClouds, i)
                            IgniteAshCloud(cloud)
                            return true
                        end
                    end
                end
            end
        end

        return false
    end

    hook.Add("CreateEntityRagdoll", "AshPistol_TransferToRagdoll", function(ownerEnt, ragdoll)
        if not IsValid(ownerEnt) or not IsValid(ragdoll) then return end

        local burnData = ActiveBurnTimers[ownerEnt]
        local heat = ownerEnt.AshBurnHeat or 0

        if burnData or heat > 0 then
            ZeroRagdollVelocity(ragdoll)

            local progress = 0
            if burnData then
                timer.Remove(burnData.timerName)
                ActiveBurnTimers[ownerEnt] = nil
                progress = math.Clamp((CurTime() - burnData.startTime) / burnData.duration, 0, 0.75)

                if ownerEnt:IsPlayer() then
                    ownerEnt:SetColor(burnData.originalColor or color_white)
                    ownerEnt:SetRenderMode(burnData.originalRenderMode or RENDERMODE_NORMAL)
                    ownerEnt.IsAshDissolving = false
                    ownerEnt.AshDissolveOriginalColor = nil
                    ownerEnt.AshDissolveOriginalRenderMode = nil
                end
            end

            net.Start("AshPistol_TransferRagdoll")
            net.WriteEntity(ownerEnt)
            net.WriteEntity(ragdoll)
            net.Broadcast()

            local attacker = (burnData and burnData.attacker) or ownerEnt.LastAshAttacker
            local weapon = (burnData and burnData.weapon) or ownerEnt.LastAshWeapon

            timer.Simple(0, function()
                if IsValid(ragdoll) then
                    ZeroRagdollVelocity(ragdoll)
                    timer.Simple(0, function()
                        if IsValid(ragdoll) then
                            ZeroRagdollVelocity(ragdoll)
                        end
                    end)
                    StartAshDissolve(ragdoll, attacker, weapon, progress)
                end
            end)
        end
    end)

    hook.Add("EntityRemoved", "AshPistol_CleanupRemoved", function(ent)
        local burnData = ActiveBurnTimers[ent]
        if burnData then
            timer.Remove(burnData.timerName)
            ActiveBurnTimers[ent] = nil
        end
    end)

    hook.Add("PlayerSpawn", "AshPistol_RestorePlayerBurnState", function(ply)
        local burnData = ActiveBurnTimers[ply]
        if burnData then
            timer.Remove(burnData.timerName)
            ActiveBurnTimers[ply] = nil
        end

        local originalColor = burnData and burnData.originalColor or ply.AshDissolveOriginalColor
        local originalRenderMode = burnData and burnData.originalRenderMode or ply.AshDissolveOriginalRenderMode

        if originalColor then
            ply:SetColor(originalColor)
            ply:SetRenderMode(originalRenderMode or RENDERMODE_NORMAL)
        end

        ply.IsAshDissolving = false
        ply.AshBurnHeat = 0
        ply.AshLastBurnTime = nil
        ply.AshDissolveOriginalColor = nil
        ply.AshDissolveOriginalRenderMode = nil

        net.Start("AshPistol_StopEffect")
        net.WriteEntity(ply)
        net.Broadcast()
    end)

    SWEP.StartAshDissolveServer = StartAshDissolve
    SWEP.ZeroRagdollVelocity = ZeroRagdollVelocity
    SWEP.TryIgniteAshClouds = TryIgniteAshClouds
end



function SWEP:UpdateAshInputMode()
    local owner = self:GetOwner()
    if not IsValid(owner) then
        self.AshInputMode = nil
        return nil
    end

    local fireDown = owner:KeyDown(IN_ATTACK)
    local suctionDown = owner:KeyDown(IN_ATTACK2)

    if not fireDown and not suctionDown then
        self.AshInputMode = nil
        return nil
    end

    if self.AshInputMode == "fire" and not fireDown then
        self.AshInputMode = suctionDown and "suction" or nil
    elseif self.AshInputMode == "suction" and not suctionDown then
        self.AshInputMode = fireDown and "fire" or nil
    end

    if not self.AshInputMode then
        if owner:KeyPressed(IN_ATTACK) then
            self.AshInputMode = "fire"
        elseif owner:KeyPressed(IN_ATTACK2) then
            self.AshInputMode = "suction"
        elseif fireDown then
            self.AshInputMode = "fire"
        else
            self.AshInputMode = "suction"
        end
    end

    return self.AshInputMode
end

function SWEP:Think()
    self:UpdateAshInputMode()

    local now = CurTime()
    if self.AshReloadingUntil and now >= self.AshReloadingUntil then
        self.AshReloadingUntil = nil
        self.AshReloadStartedAt = nil
        self.AshReloadDuration = nil
    end

    if SERVER then
        local lastThink = self.AshHeatLastThink or now
        local dt = math.Clamp(now - lastThink, 0, 0.25)
        self.AshHeatLastThink = now

        local owner = self:GetOwner()
        if self.AshOverheatedUntil and self.AshOverheatedUntil > 0 and now >= self.AshOverheatedUntil then
            self.AshOverheatedUntil = 0
            self.AshNozzleHeat = math.min(self.AshNozzleHeat or 0, 22)
        end

        local overheated = now < (self.AshOverheatedUntil or 0)
        local firing = IsValid(owner) and owner:Alive() and owner:KeyDown(IN_ATTACK)
            and self.AshInputMode == "fire" and self:Clip1() > 0 and not self.AshReloadingUntil

        if not firing or overheated then
            local coolingRate = overheated and 38 or 25
            self.AshNozzleHeat = math.max(0, (self.AshNozzleHeat or 0) - dt * coolingRate)
        end

        if now >= (self.AshHeatNextSync or 0) then
            self.AshHeatNextSync = now + 0.08
            self:SetNW2Float("AshPistol_Heat", self.AshNozzleHeat or 0)
            self:SetNW2Float("AshPistol_OverheatedUntil", self.AshOverheatedUntil or 0)
        end
    end
end

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
    if SERVER then
        self.AshNozzleHeat = 0
        self.AshOverheatedUntil = 0
        self.AshHeatLastThink = CurTime()
        self:SetNW2Float("AshPistol_Heat", 0)
        self:SetNW2Float("AshPistol_OverheatedUntil", 0)
    end
end

function SWEP:Precache()
    util.PrecacheSound(self.Sounds.Empty)
    util.PrecacheSound(self.Sounds.Reload)
end

function SWEP:CanPrimaryAttack()
    if self:Clip1() <= 0 then
        self:EmitSound(self.Sounds.Empty)
        self:SetNextPrimaryFire(CurTime() + 0.3)
        return false
    end
    return true
end

function SWEP:PrimaryAttack()
    if self:UpdateAshInputMode() == "suction" then
        self:SetNextPrimaryFire(CurTime() + self.Primary.Delay)
        return
    end

    if self.AshReloadingUntil and CurTime() < self.AshReloadingUntil then
        self:SetNextPrimaryFire(self.AshReloadingUntil)
        return
    end

    if SERVER and self.AshOverheatedUntil and self.AshOverheatedUntil > 0 and CurTime() >= self.AshOverheatedUntil then
        self.AshOverheatedUntil = 0
        self.AshNozzleHeat = math.min(self.AshNozzleHeat or 0, 22)
        self:SetNW2Float("AshPistol_Heat", self.AshNozzleHeat)
        self:SetNW2Float("AshPistol_OverheatedUntil", 0)
    end

    local overheatUntil = SERVER and (self.AshOverheatedUntil or 0) or self:GetNW2Float("AshPistol_OverheatedUntil", 0)
    if CurTime() < overheatUntil then
        self:SetNextPrimaryFire(overheatUntil)
        return
    end

    if not self:CanPrimaryAttack() then return end

    self:SetNextPrimaryFire(CurTime() + self.Primary.Delay)
    self:TakePrimaryAmmo(1)

    if SERVER then
        self.AshNozzleHeat = math.min(100, (self.AshNozzleHeat or 0) + 2)
        if self.AshNozzleHeat >= 100 and (self.AshOverheatedUntil or 0) <= CurTime() then
            self.AshNozzleHeat = 100
            self.AshOverheatedUntil = CurTime() + 2.8
            self:SetNW2Float("AshPistol_Heat", 100)
            self:SetNW2Float("AshPistol_OverheatedUntil", self.AshOverheatedUntil)

            local owner = self:GetOwner()
            if IsValid(owner) then
                if self.AshOverheatSoundPatch then
                    self.AshOverheatSoundPatch:Stop()
                    self.AshOverheatSoundPatch = nil
                end

                local soundPatch = CreateSound(owner, "ambient/gas/steam_loop1.wav")
                if soundPatch then
                    self.AshOverheatSoundPatch = soundPatch
                    soundPatch:PlayEx(0.68, 92)
                    timer.Simple(2.35, function()
                        soundPatch:FadeOut(0.55)
                        timer.Simple(0.6, function()
                            soundPatch:Stop()
                            if IsValid(self) and self.AshOverheatSoundPatch == soundPatch then
                                self.AshOverheatSoundPatch = nil
                            end
                        end)
                    end)
                end
            end
        end
    end

    if CLIENT then
        self:StartFlameSound()
    end

    if SERVER then
        local owner = self:GetOwner()
        if not IsValid(owner) then return end

        local shootPos = owner:GetShootPos()
        local aimVec = owner:GetAimVector()

        local maxRange = 280

        local tr = util.TraceHull({
            start = shootPos,
            endpos = shootPos + aimVec * maxRange,
            mins = Vector(-3, -3, -3),
            maxs = Vector(3, 3, 3),
            filter = owner,
            mask = MASK_SHOT
        })

        local hitPos = tr.HitPos
        local streamLength = maxRange

        if self.TryIgniteAshClouds then
            self.TryIgniteAshClouds(owner, self, shootPos, aimVec, maxRange)
        end

        if IsValid(tr.Entity) and tr.Entity ~= owner then
            local reaction = GetMaterialReaction(tr.Entity)
            local profile = MaterialProfiles[reaction]
            if profile and profile.effect and CurTime() >= (tr.Entity.AshNextMaterialEffect or 0) then
                tr.Entity.AshNextMaterialEffect = CurTime() + 0.12
                net.Start("AshPistol_MaterialHit")
                net.WriteVector(tr.HitPos)
                net.WriteVector(tr.HitNormal)
                net.WriteUInt(profile.effect, 4)
                net.SendPVS(tr.HitPos)
            end
        end

        if owner:IsPlayer() then
            net.Start("AshPistol_FireStream")
            net.WriteVector(aimVec)
            net.WriteFloat(streamLength)
            net.WriteBool(tr.Hit and not tr.HitSky)
            if tr.Hit and not tr.HitSky then
                net.WriteVector(hitPos)
                net.WriteVector(tr.HitNormal)
            end
            net.Send(owner)
        end

        local targets = ents.FindInSphere(hitPos, 55)

        if IsValid(tr.Entity) and tr.Entity ~= owner then
            table.insert(targets, tr.Entity)
        end

        local processed = {}
        for _, ent in ipairs(targets) do
            if IsValid(ent) and ent ~= owner and not processed[ent] then
                processed[ent] = true

                local visible = true
                if ent ~= tr.Entity then
                    local visibilityTrace = util.TraceLine({
                        start = shootPos,
                        endpos = ent:WorldSpaceCenter(),
                        filter = owner,
                        mask = MASK_SHOT
                    })
                    visible = not visibilityTrace.StartSolid
                        and (not visibilityTrace.Hit or visibilityTrace.Entity == ent)
                end

                if visible and IsTargetFlammable(ent) and not ent.IsAshDissolving then
                    local profile = MaterialProfiles[GetMaterialReaction(ent)] or MaterialProfiles.wood
                    local burnTime = CurTime()
                    if burnTime - (ent.AshLastBurnTime or 0) > 1.5 then
                        ent.AshBurnHeat = 0
                    end
                    ent.AshLastBurnTime = burnTime
                    ent.AshBurnHeat = (ent.AshBurnHeat or 0) + (profile.heat or 1.5)
                    ent.LastAshAttacker = owner
                    ent.LastAshWeapon = self

                    if ent:IsNPC() and ent.SetShouldServerRagdoll then
                        ent:SetShouldServerRagdoll(true)
                    end

                    if ent:IsNPC() or ent:IsPlayer() then
                        local dmg = DamageInfo()
                        dmg:SetDamage(profile.damage or 4)
                        dmg:SetAttacker(owner)
                        dmg:SetInflictor(self)
                        dmg:SetDamageType(DMG_BURN)
                        ent:TakeDamageInfo(dmg)
                    end

                    local requiredHeat = GetRequiredAshHeat(ent, profile)

                    if ent.AshBurnHeat >= requiredHeat and self.StartAshDissolveServer then
                        self.StartAshDissolveServer(ent, owner, self, 0)
                    end
                end
            end
        end
    end
end

function SWEP:SecondaryAttack()
    local mode = self:UpdateAshInputMode()
    self:SetNextSecondaryFire(CurTime() + self.Secondary.Delay)
    if self.AshReloadingUntil and CurTime() < self.AshReloadingUntil then
        self:SetNextSecondaryFire(self.AshReloadingUntil)
        return
    end
    if mode == "fire" then return end
end

local function AshReloadEase(value)
    value = math.Clamp(value, 0, 1)
    return value * value * (3 - 2 * value)
end

function SWEP:Reload()
    if self.AshReloadingUntil and CurTime() < self.AshReloadingUntil then return end
    if self:Clip1() >= self.Primary.ClipSize or self:Ammo1() <= 0 then return end

    if CLIENT then
        self:StopFlameSound()
        self:StopSuctionSound()
    end

    local reloadStarted = CurTime()
    local duration = 4.15
    if not self:DefaultReload(ACT_VM_RELOAD) then return end

    local owner = self:GetOwner()
    if IsValid(owner) then
        owner:SetAnimation(PLAYER_RELOAD)
    end

    local nextFire = math.max(self:GetNextPrimaryFire(), reloadStarted + duration)
    self.AshReloadStartedAt = reloadStarted
    self.AshReloadDuration = nextFire - reloadStarted
    self.AshReloadingUntil = nextFire
    self.AshReloadSoundStage = 0
    self.AshReloadNextParticle = 0
    self.AshReloadVented = false
    self.AshReloadSealed = false
    self:SetNextPrimaryFire(nextFire)
    self:SetNextSecondaryFire(nextFire)
    self:EmitSound(self.Sounds.Reload, 60, 92, 0.42)
end

function SWEP:GetViewModelPosition(pos, ang)
    if not CLIENT or not self.AshReloadStartedAt or not self.AshReloadingUntil then
        return pos, ang
    end

    local duration = math.max(self.AshReloadDuration or 4.15, 0.1)
    local progress = math.Clamp((CurTime() - self.AshReloadStartedAt) / duration, 0, 1)
    if progress >= 1 then return pos, ang end

    local lower = AshReloadEase(progress / 0.11)
        * (1 - AshReloadEase((progress - 0.84) / 0.16))
    local turn = AshReloadEase((progress - 0.06) / 0.16)
        * (1 - AshReloadEase((progress - 0.78) / 0.15))
    local unlock = AshReloadEase((progress - 0.16) / 0.09)
        * (1 - AshReloadEase((progress - 0.3) / 0.08))
    local drawCell = AshReloadEase((progress - 0.27) / 0.1)
        * (1 - AshReloadEase((progress - 0.41) / 0.09))
    local refill = AshReloadEase((progress - 0.39) / 0.13)
        * (1 - AshReloadEase((progress - 0.67) / 0.11))
    local lock = AshReloadEase((progress - 0.66) / 0.09)
        * (1 - AshReloadEase((progress - 0.79) / 0.09))

    local forward = ang:Forward()
    local right = ang:Right()
    local up = ang:Up()
    local vibration = math.sin(CurTime() * 29) * 0.22 * refill

    local position = pos
        + right * (7.2 * lower + 2.8 * unlock - 4.4 * drawCell + 1.1 * refill)
        + up * (-10.5 * lower + 1.8 * unlock - 2.0 * drawCell + vibration + 1.4 * lock)
        + forward * (-4.5 * lower - 2.2 * unlock + 2.6 * drawCell + 2.4 * refill - 1.6 * lock)

    local resultAngles = Angle(ang.p, ang.y, ang.r)
    resultAngles:RotateAroundAxis(right, 13 * lower + 7 * unlock - 8 * drawCell - 3 * refill)
    resultAngles:RotateAroundAxis(up, -17 * turn - 7 * unlock + 8 * drawCell + 4 * refill)
    resultAngles:RotateAroundAxis(forward, 32 * turn + 10 * unlock - 17 * drawCell + 8 * refill - 8 * lock)

    return position, resultAngles
end

function SWEP:Holster()
    self.AshInputMode = nil
    self.AshReloadingUntil = nil
    self.AshReloadStartedAt = nil
    self.AshReloadDuration = nil
    self.AshReloadSoundStage = nil
    if CLIENT then
        self:StopFlameSound()
        self:StopSuctionSound()
        if self.AshReloadEmitter then
            self.AshReloadEmitter:Finish()
            self.AshReloadEmitter = nil
        end
        local heatEffect = self.AshNozzleHeatPCF
        if heatEffect then
            pcall(function()
                if heatEffect:IsValid() then
                    heatEffect:StopEmission(false, false, false)
                end
            end)
        end
        self.AshNozzleHeatPCF = nil
        self.AshNozzleHeatPCFViewModel = nil
        self.AshNozzleHeatPCFAttachment = nil
        local windEffect = self.AshSuctionWindPCF
        if windEffect then
            pcall(function()
                if windEffect:IsValid() then
                    windEffect:StopEmission(false, false, false)
                end
            end)
        end
        self.AshSuctionWindPCF = nil
        self.AshSuctionWindPCFViewModel = nil
        self.AshSuctionWindPCFAttachment = nil
    end
    self.AshHeatLastThink = CurTime()
    return true
end

function SWEP:OnRemove()
    self.AshReloadingUntil = nil
    self.AshReloadStartedAt = nil
    self.AshReloadDuration = nil
    if self.AshOverheatSoundPatch then
        self.AshOverheatSoundPatch:Stop()
        self.AshOverheatSoundPatch = nil
    end
    if CLIENT then
        self:StopFlameSound()
        self:StopSuctionSound()
        if self.AshReloadEmitter then
            self.AshReloadEmitter:Finish()
            self.AshReloadEmitter = nil
        end
        local heatEffect = self.AshNozzleHeatPCF
        if heatEffect then
            pcall(function()
                if heatEffect:IsValid() then
                    heatEffect:StopEmission(false, true, false)
                end
            end)
        end
        self.AshNozzleHeatPCF = nil
        self.AshNozzleHeatPCFViewModel = nil
        self.AshNozzleHeatPCFAttachment = nil
        local windEffect = self.AshSuctionWindPCF
        if windEffect then
            pcall(function()
                if windEffect:IsValid() then
                    windEffect:StopEmission(false, true, false)
                end
            end)
        end
        self.AshSuctionWindPCF = nil
        self.AshSuctionWindPCFViewModel = nil
        self.AshSuctionWindPCFAttachment = nil
        if IsValid(self.AshWorldModel) then
            self.AshWorldModel:Remove()
            self.AshWorldModel = nil
        end
    end
end

if CLIENT then
    function SWEP:DrawWorldModel()
        if not IsValid(self.AshWorldModel) then
            self.AshWorldModel = ClientsideModel(self.WorldModel, RENDERGROUP_OPAQUE)
            if not IsValid(self.AshWorldModel) then
                self.AshWorldModel = nil
                return
            end
            self.AshWorldModel:SetNoDraw(true)
        end

        local owner = self:GetOwner()
        if IsValid(owner) then
            local boneId = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            if not boneId then return end

            local matrix = owner:GetBoneMatrix(boneId)
            if not matrix then return end

            local pos, ang = LocalToWorld(
                Vector(22, 0, 0),
                Angle(180, 90, 0),
                matrix:GetTranslation(),
                matrix:GetAngles()
            )

            self.AshWorldModel:SetPos(pos)
            self.AshWorldModel:SetAngles(ang)
            self.AshWorldModel:SetupBones()
        else
            self.AshWorldModel:SetPos(self:GetPos())
            self.AshWorldModel:SetAngles(self:GetAngles())
        end

        local heat = self:GetAshVisualHeat()
        local heatRatio = math.Clamp((heat - 5) / 95, 0, 1)
        heatRatio = heatRatio * heatRatio * (3 - 2 * heatRatio)
        self.AshWorldModel:SetColor(Color(
            255,
            math.floor(Lerp(heatRatio, 255, 64)),
            math.floor(Lerp(heatRatio, 255, 28)),
            255
        ))
        self.AshWorldModel:DrawModel()

        if heat > 0.5 and self.DrawAshHeatIndicator then
            local attachments = self.AshWorldModel:GetAttachments()
            if attachments then
                for _, info in pairs(attachments) do
                    local name = string.lower(info.name or "")
                    if string.find(name, "muzzle", 1, true) or string.find(name, "flash", 1, true) then
                        local attachment = self.AshWorldModel:GetAttachment(info.id)
                        if attachment and attachment.Pos and attachment.Ang then
                            self:DrawAshHeatIndicator(attachment.Pos, attachment.Ang:Forward())
                            break
                        end
                    end
                end
            end
        end
    end

    local ashMat = Material("particle/smokesprites_0001")
    local smokeMat = Material("particle/particle_smokegrenade")
    if smokeMat:IsError() then smokeMat = ashMat end
    local emberMat = Material("sprites/light_glow02_add")
    local heatWaveMat = Material("sprites/heatwave")
    local suctionWindMat = Material("trails/smoke")
    if suctionWindMat:IsError() then suctionWindMat = Material("trails/laser") end
    if suctionWindMat:IsError() then suctionWindMat = Material("cable/blue_elec") end
    if suctionWindMat:IsError() then suctionWindMat = emberMat end
    local fireGlowMat = Material("effects/fire_cloud1")
    if fireGlowMat:IsError() then
        fireGlowMat = emberMat
    end

    local AshNozzleHeatPCFReady = false
    local AshSuctionWindPCFReady = false
    pcall(function()
        game.AddParticles("particles/ash_pistol_heat.pcf")
        PrecacheParticleSystem("ash_pistol_nozzle_heat")
        AshNozzleHeatPCFReady = true
    end)
    pcall(function()
        game.AddParticles("particles/ash_pistol_wind.pcf")
        PrecacheParticleSystem("ash_pistol_suction_wind")
        AshSuctionWindPCFReady = true
    end)

    local flameMats = {}

    function SWEP:GetAshVisualHeat()
        local now = RealTime()
        local target = math.Clamp(self:GetNW2Float("AshPistol_Heat", 0), 0, 100)
        local current = self.AshVisualHeat or 0
        local last = self.AshVisualHeatUpdate or now
        local dt = math.Clamp(now - last, 0, 0.1)
        local speed = target > current and 11 or 4.2
        local fraction = 1 - math.exp(-dt * speed)

        self.AshVisualHeat = Lerp(fraction, current, target)
        self.AshVisualHeatUpdate = now

        return self.AshVisualHeat
    end

    killicon.Add("weapon_ash_pistol", "entities/weapon_ash_pistol.png", color_white)
    SWEP.WepSelectIcon = surface.GetTextureID("weapons/swep")

    local candidateFlames = {
        "sprites/flamelet1",
        "sprites/flamelet2",
        "sprites/flamelet3",
        "sprites/flamelet4",
        "sprites/flamelet5",
        "particles/flamelet1",
        "particles/flamelet2",
        "particles/flamelet3"
    }

    for _, path in ipairs(candidateFlames) do
        local m = Material(path)
        if m and not m:IsError() then
            table.insert(flameMats, m)
        end
    end

    if #flameMats == 0 then
        table.insert(flameMats, emberMat)
    end

    local CurrentThrottle = 1.0

    local ThrottleEMA = {
        value = 1.0,
        lastUpdate = RealTime()
    }

    local GroundHash = {}
    local GROUND_CELL_SIZE = 100
    local GroundSpawnFrame = -1
    local GroundSpawnFrameCount = 0

    local function GetCellKey(pos)
        local cx = math.floor(pos.x / GROUND_CELL_SIZE)
        local cy = math.floor(pos.y / GROUND_CELL_SIZE)
        return cx .. "_" .. cy
    end

    local function RegisterGroundParticle(pos, deathTime, particle)
        local key = GetCellKey(pos)
        local cell = GroundHash[key]
        if not cell then
            cell = {}
            GroundHash[key] = cell
        end
        cell[#cell + 1] = {
            pos = Vector(pos.x, pos.y, pos.z),
            deathTime = deathTime,
            particle = particle,
            lastKick = 0
        }
    end

    local function CleanupGroundHash()
        local now = CurTime()
        for key, cell in pairs(GroundHash) do
            local newList = {}
            for i = 1, #cell do
                if cell[i].deathTime > now then
                    newList[#newList + 1] = cell[i]
                end
            end
            if #newList == 0 then
                GroundHash[key] = nil
            else
                GroundHash[key] = newList
            end
        end

    end

    local function GetInstantThrottle()
        local fps = 1 / math.max(FrameTime(), 0.001)
        local minFps = 25
        if fps <= minFps then return 0.1 end
        if fps >= 120 then return 1.0 end
        local t = (fps - minFps) / (120 - minFps)
        return math.Clamp(0.1 + t * 0.9, 0.1, 1.0)
    end

    local function GetGlobalThrottle()
        local now = RealTime()
        local dt = now - ThrottleEMA.lastUpdate
        ThrottleEMA.lastUpdate = now
        if dt < 0 then dt = 0 end
        if dt > 0.5 then dt = 0.5 end

        local instant = GetInstantThrottle()

        local alpha
        if instant > ThrottleEMA.value then
            alpha = math.Clamp(dt / 0.12, 0, 1)
        else
            alpha = math.Clamp(dt / 0.4, 0, 1)
        end

        ThrottleEMA.value = ThrottleEMA.value * (1 - alpha) + instant * alpha
        return ThrottleEMA.value
    end

    local GlobalTick = {
        remaining = 0,
        maxPerTick = 220,
        lastFrame = -1
    }

    local function ResetGlobalTickForFrame(throttle)
        if GlobalTick.lastFrame == FrameNumber() then return end
        GlobalTick.lastFrame = FrameNumber()
        GlobalTick.remaining = GlobalTick.maxPerTick * throttle
    end

    function SWEP:StartFlameSound()
        if not self.FlameSound then
            self.FlameSound = CreateSound(self, "ambient/fire/fire_big_loop1.wav")
        end
        if self.FlameSound and not self.FlameSound:IsPlaying() then
            self.FlameSound:PlayEx(0.65, 115)
        end
    end

    function SWEP:StopFlameSound()
        if self.FlameSound and self.FlameSound:IsPlaying() then
            self.FlameSound:Stop()
        end
    end

    function SWEP:StartSuctionSound()
        if not self.SuctionHumSound then
            self.SuctionHumSound = CreateSound(self, "ambient/machines/air_conditioner_loop_1.wav")
        end
        if not self.SuctionAirSound then
            self.SuctionAirSound = CreateSound(self, "ambient/gas/cannister_loop.wav")
        end

        if not self.AshSuctionSoundActive then
            self.AshSuctionSoundActive = true
            self.AshSuctionSoundToken = (self.AshSuctionSoundToken or 0) + 1
            local humPitch = math.random(96, 102)
            local airPitch = math.random(94, 104)

            if self.SuctionHumSound then
                if self.SuctionHumSound:IsPlaying() then
                    self.SuctionHumSound:ChangePitch(humPitch, 0.16)
                else
                    self.SuctionHumSound:PlayEx(0.01, humPitch)
                end
                self.SuctionHumSound:ChangeVolume(0.25, 0.34)
            end

            if self.SuctionAirSound then
                if self.SuctionAirSound:IsPlaying() then
                    self.SuctionAirSound:ChangePitch(airPitch, 0.16)
                else
                    self.SuctionAirSound:PlayEx(0.01, airPitch)
                end
                self.SuctionAirSound:ChangeVolume(0.13, 0.32)
            end
        end
    end

    function SWEP:StopSuctionSound()
        if not self.AshSuctionSoundActive then return end

        self.AshSuctionSoundActive = false
        self.AshSuctionSoundToken = (self.AshSuctionSoundToken or 0) + 1
        local token = self.AshSuctionSoundToken

        if self.SuctionHumSound and self.SuctionHumSound:IsPlaying() then
            self.SuctionHumSound:ChangeVolume(0, 0.20)
        end
        if self.SuctionAirSound and self.SuctionAirSound:IsPlaying() then
            self.SuctionAirSound:ChangeVolume(0, 0.20)
        end

        timer.Simple(0.23, function()
            if not IsValid(self) then return end
            if self.AshSuctionSoundToken ~= token or self.AshSuctionSoundActive then return end
            if self.SuctionHumSound and self.SuctionHumSound:IsPlaying() then
                self.SuctionHumSound:Stop()
            end
            if self.SuctionAirSound and self.SuctionAirSound:IsPlaying() then
                self.SuctionAirSound:Stop()
            end
        end)
    end

    local ActiveDepthEmitters = {}
    local PersistentAshEmitter = nil

    local function GetPersistentAshEmitter()
        if not PersistentAshEmitter or not PersistentAshEmitter:IsValid() then
            PersistentAshEmitter = ParticleEmitter(vector_origin, false)
            PersistentAshEmitter:SetNoDraw(true)
        end
        return PersistentAshEmitter
    end

    local function GetEmitterCount()
        if PersistentAshEmitter and PersistentAshEmitter:IsValid() then
            local ok, count = pcall(function() return PersistentAshEmitter:GetNumActiveParticles() end)
            if ok and count then return count end
        end
        return 0
    end

    hook.Add("PreDrawTranslucentRenderables", "AshPistol_RenderParticles", function(bDrawingDepth, bDrawingSkybox)
        if bDrawingDepth or bDrawingSkybox then return end

        if PersistentAshEmitter and PersistentAshEmitter:IsValid() then
            PersistentAshEmitter:Draw()
        end

        for i = #ActiveDepthEmitters, 1, -1 do
            local em = ActiveDepthEmitters[i]
            if em and em:IsValid() then
                em:Draw()
            else
                table.remove(ActiveDepthEmitters, i)
            end
        end
    end)

    local MeshCache = {}
    local PhysicsMeshCache = {}
    local SamplePoolCache = {}

    local function GetModelTriangles(modelPath)
        if not modelPath or modelPath == "" then return nil end
        if MeshCache[modelPath] then
            return MeshCache[modelPath]
        end

        Model(modelPath)

        local meshes = util.GetModelMeshes(modelPath)
        if not meshes or #meshes == 0 then
            return nil
        end

        local triangles = {}
        local totalArea = 0

        for _, meshData in ipairs(meshes) do
            local verts = meshData.triangles
            if verts then
                for i = 1, #verts - 2, 3 do
                    local v1 = verts[i].pos
                    local v2 = verts[i + 1].pos
                    local v3 = verts[i + 2].pos

                    local cross = (v2 - v1):Cross(v3 - v1)
                    local area = cross:Length() * 0.5
                    if area > 0.001 then
                        totalArea = totalArea + area
                        table.insert(triangles, {
                            v1 = v1,
                            v2 = v2,
                            v3 = v3,
                            cumArea = totalArea
                        })
                    end
                end
            end
        end

        if #triangles == 0 then
            return nil
        end

        local data = {
            triangles = triangles,
            totalArea = totalArea
        }
        MeshCache[modelPath] = data
        return data
    end

    local function ResolveMeshTransformMode(ent, meshData)
        if not IsValid(ent) then return "local" end
        if ent.AshTransformMode then return ent.AshTransformMode end

        ent:SetupBones()

        local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
        local pad = Vector(3, 3, 3)
        local bMin, bMax = mins - pad, maxs + pad
        local mat = ent:GetBoneMatrix(0)
        local tris = meshData.triangles
        local hitsLocal = 0
        local hitsBone = 0

        local function insideBounds(pos)
            return pos.x >= bMin.x and pos.x <= bMax.x
                and pos.y >= bMin.y and pos.y <= bMax.y
                and pos.z >= bMin.z and pos.z <= bMax.z
        end

        for i = 1, 24 do
            local r = math.Rand(0, meshData.totalArea)
            local low, high = 1, #tris
            while low < high do
                local mid = math.floor((low + high) * 0.5)
                if tris[mid].cumArea < r then
                    low = mid + 1
                else
                    high = mid
                end
            end

            local tri = tris[low]
            local root = math.sqrt(math.random())
            local second = math.random()
            local point = tri.v1 * (1 - root) + tri.v2 * (root * (1 - second)) + tri.v3 * (root * second)

            if insideBounds(point) then
                hitsLocal = hitsLocal + 1
            end

            if mat then
                local worldPoint = LocalToWorld(point, angle_zero, mat:GetTranslation(), mat:GetAngles())
                if insideBounds(ent:WorldToLocal(worldPoint)) then
                    hitsBone = hitsBone + 1
                end
            end
        end

        if hitsBone > hitsLocal then
            ent.AshTransformMode = "bone0"
        elseif hitsLocal > 0 then
            ent.AshTransformMode = "local"
        else
            ent.AshTransformMode = "phys"
        end

        return ent.AshTransformMode
    end

    local function SampleLocalMeshPoint(meshData)
        local tris = meshData.triangles
        local r = math.Rand(0, meshData.totalArea)

        local low, high = 1, #tris
        while low < high do
            local mid = math.floor((low + high) / 2)
            if tris[mid].cumArea < r then
                low = mid + 1
            else
                high = mid
            end
        end

        local tri = tris[low]
        local r1 = math.sqrt(math.random())
        local r2 = math.random()

        local a = 1 - r1
        local b = r1 * (1 - r2)
        local c = r1 * r2

        return tri.v1 * a + tri.v2 * b + tri.v3 * c
    end

    local function GetPhysicsTriangles(ent)
        if not IsValid(ent) then return nil end

        local modelPath = ent:GetModel() or ""
        if PhysicsMeshCache[modelPath] then
            return PhysicsMeshCache[modelPath]
        end

        local phys = ent:GetPhysicsObject()
        if not IsValid(phys) then return nil end

        local ok, mesh = pcall(function()
            return phys:GetMesh()
        end)
        if not ok or not mesh or #mesh < 3 then return nil end

        local triangles = {}
        local totalArea = 0

        for i = 1, #mesh - 2, 3 do
            local v1 = mesh[i].pos
            local v2 = mesh[i + 1].pos
            local v3 = mesh[i + 2].pos

            if v1 and v2 and v3 then
                local area = (v2 - v1):Cross(v3 - v1):Length() * 0.5
                if area > 0.001 then
                    totalArea = totalArea + area
                    triangles[#triangles + 1] = {
                        v1 = v1,
                        v2 = v2,
                        v3 = v3,
                        cumArea = totalArea
                    }
                end
            end
        end

        if #triangles == 0 then return nil end

        local data = {
            triangles = triangles,
            totalArea = totalArea
        }
        PhysicsMeshCache[modelPath] = data
        return data
    end

    local function GetOrBuildSamplePool(ent, meshData, mode, count)
        local modelPath = ent:GetModel()
        local key = modelPath .. "|" .. mode .. "|" .. count

        if SamplePoolCache[key] then
            return SamplePoolCache[key]
        end

        local pool = {}
        for i = 1, count do
            table.insert(pool, SampleLocalMeshPoint(meshData))
        end
        SamplePoolCache[key] = pool
        return pool
    end

    local function LocalToWorldByMode(ent, localPos, mode)
        if mode == "bone0" then
            local mat = ent:GetBoneMatrix(0)
            if mat then
                return LocalToWorld(localPos, angle_zero, mat:GetTranslation(), mat:GetAngles())
            end
        end
        return ent:LocalToWorld(localPos)
    end

    local function RefreshSkeletonCache(ent)
        ent:SetupBones()
        local boneCount = ent:GetBoneCount()
        if not boneCount or boneCount <= 1 then
            ent.AshSamplePoints = {}
            return
        end

        if not ent.AshSurfaceBones then
            local bones = {}
            for b = 0, boneCount - 1 do
                local name = ent:GetBoneName(b)
                if name and name ~= "__INVALIDBONE__" then
                    table.insert(bones, b)
                end
            end
            if #bones == 0 then bones = {0} end
            ent.AshSurfaceBones = bones
        end

        local origin = ent:GetPos()
        local points = {}

        for _, b in ipairs(ent.AshSurfaceBones) do
            local mat = ent:GetBoneMatrix(b)
            if mat then
                local pos = mat:GetTranslation()
                if pos and pos:DistToSqr(origin) > 25 then
                    table.insert(points, pos)

                    local parent = ent:GetBoneParent(b)
                    if parent and parent >= 0 then
                        local pMat = ent:GetBoneMatrix(parent)
                        if pMat then
                            local pPos = pMat:GetTranslation()
                            if pPos and pPos:DistToSqr(pos) > 25 and pPos:DistToSqr(pos) < 5000 then
                                table.insert(points, (pos + pPos) * 0.5)
                            end
                        end
                    end
                end
            end
        end

        ent.AshSamplePoints = points
    end

    local function GetCachedSkeletonPoints(ent)
        local now = CurTime()
        if not ent.AshSamplePoints or not ent.AshCacheTime or (now - ent.AshCacheTime) > 0.1 then
            RefreshSkeletonCache(ent)
            ent.AshCacheTime = now
        end
        return ent.AshSamplePoints
    end

    local function GetPhysicsFallbackPoint(ent)
        if not IsValid(ent) then return vector_origin, Vector(0, 0, 1) end

        local center = ent:WorldSpaceCenter()
        local mins, maxs = ent:WorldSpaceAABB()
        local direction = VectorRand()
        if direction:LengthSqr() < 0.001 then
            direction = Vector(0, 0, 1)
        end
        direction:Normalize()

        local radius = math.max((maxs - center):Length(), (mins - center):Length()) + 12
        local point
        local ok = pcall(function()
            point = ent:NearestPoint(center + direction * radius)
        end)

        if ok and isvector(point) and point:DistToSqr(center) > 0.01 then
            local normal = point - center
            normal:Normalize()
            return point + normal * 5, normal
        end

        return center + direction * math.max(radius - 5, 8), direction
    end

    local function BuildCollisionSurfacePool(ent, count)
        if not IsValid(ent) then return nil end

        local center = ent:WorldSpaceCenter()
        local mins, maxs = ent:WorldSpaceAABB()
        local radius = math.max((maxs - center):Length(), (mins - center):Length()) + 32
        local pool = {}
        local attempts = 0
        local maxAttempts = count * 8

        while #pool < count and attempts < maxAttempts do
            attempts = attempts + 1

            local direction = VectorRand()
            if direction:LengthSqr() > 0.001 then
                direction:Normalize()

                local tr = util.TraceLine({
                    start = center + direction * radius,
                    endpos = center - direction * radius,
                    mask = MASK_SOLID
                })

                if tr.Hit and not tr.StartSolid and tr.Entity == ent and tr.HitNormal:LengthSqr() > 0.5 then
                    local localPos = ent:WorldToLocal(tr.HitPos)
                    local localNormal = ent:WorldToLocal(tr.HitPos + tr.HitNormal) - localPos

                    if localNormal:LengthSqr() > 0.001 then
                        localNormal:Normalize()
                        pool[#pool + 1] = {
                            pos = localPos,
                            normal = localNormal
                        }
                    end
                end
            end
        end

        if #pool == 0 then return nil end
        return pool
    end

    local function SamplePointOnEntity(ent, samplePool, sampleMode, skeletonPoints)
        if skeletonPoints and #skeletonPoints > 0 then
            local pos = skeletonPoints[math.random(1, #skeletonPoints)] + VectorRand() * 2.5
            local normal = pos - ent:WorldSpaceCenter()
            if normal:LengthSqr() < 0.001 then
                normal = Vector(0, 0, 1)
            end
            normal:Normalize()
            return pos + normal * 3, normal
        end

        if samplePool and #samplePool > 0 then
            local sample = samplePool[math.random(1, #samplePool)]

            if sampleMode == 3 then
                local pos = ent:LocalToWorld(sample.pos)
                local normalEnd = ent:LocalToWorld(sample.pos + sample.normal)
                local normal = normalEnd - pos

                if normal:LengthSqr() > 0.001 then
                    normal:Normalize()
                else
                    normal = pos - ent:WorldSpaceCenter()
                    if normal:LengthSqr() < 0.001 then normal = Vector(0, 0, 1) end
                    normal:Normalize()
                end

                return pos + normal * 5, normal
            end

            local pos = LocalToWorldByMode(ent, sample, sampleMode)
            local normal = pos - ent:WorldSpaceCenter()
            if normal:LengthSqr() < 0.001 then normal = Vector(0, 0, 1) end
            normal:Normalize()
            return pos + normal * 5, normal
        end

        return GetPhysicsFallbackPoint(ent)
    end

    local function SampleAshContourPoint(ent, meshData, physicsMeshData, transformMode, samplePool, sampleMode, skeletonPoints)
        if not IsValid(ent) then return nil end

        if skeletonPoints and #skeletonPoints > 0 then
            return skeletonPoints[math.random(1, #skeletonPoints)] + VectorRand() * 2.5
        end

        if samplePool and #samplePool > 0 then
            local sample = samplePool[math.random(1, #samplePool)]
            if sampleMode == 3 then
                return ent:LocalToWorld(sample.pos)
            end
            return LocalToWorldByMode(ent, sample, sampleMode)
        end

        if transformMode == "phys" and physicsMeshData and physicsMeshData.totalArea > 0 then
            return ent:LocalToWorld(SampleLocalMeshPoint(physicsMeshData))
        end

        if meshData and meshData.totalArea > 0 then
            local localPos = SampleLocalMeshPoint(meshData)
            return LocalToWorldByMode(ent, localPos, transformMode)
        end

        local pos = SamplePointOnEntity(ent, nil, 1, nil)
        return pos
    end

    local ActiveClientEffects = {}

    local function GetViewLOD(ent)
        local ply = LocalPlayer()
        if not IsValid(ply) then return 1.0 end

        local eyePos = ply:EyePos()
        local center = ent:WorldSpaceCenter()
        local toEnt = center - eyePos
        local dist = toEnt:Length()

        if dist < 50 then return 1.0 end

        local distFactor
        if dist < 400 then distFactor = 1.0
        elseif dist < 900 then distFactor = 0.85
        elseif dist < 1800 then distFactor = 0.6
        else distFactor = 0.35 end

        local viewDir = ply:GetAimVector()
        toEnt:Mul(1 / dist)
        local dot = viewDir:Dot(toEnt)
        local frustumFactor
        if dot > 0.3 then frustumFactor = 1.0
        elseif dot > -0.2 then frustumFactor = 0.75
        elseif dot > -0.6 then frustumFactor = 0.4
        else frustumFactor = 0.15 end

        return math.max(0.15, distFactor * frustumFactor)
    end

    local function SpawnFallingAsh(pos, scale)
        local cap = 6000
        if cap > 0 and GetEmitterCount() >= cap then
            return
        end

        local em = GetPersistentAshEmitter()
        if not em then return end

        local ash = em:Add(ashMat, pos)
        if not ash then return end

        local lifeMult = 1.0
        local dieTime = math.Rand(3.0, 4.5) * math.max(0.5, lifeMult * 0.8)

        ash:SetVelocity(Vector(math.Rand(-6, 6), math.Rand(-6, 6), math.Rand(-18, -6)))
        ash:SetDieTime(dieTime)
        ash:SetStartAlpha(math.Rand(205, 245))
        ash:SetEndAlpha(0)
        ash:SetStartSize(math.Rand(2.0, 3.8) * scale)
        ash:SetEndSize(math.Rand(1.8, 3.0) * scale)
        ash:SetRoll(math.Rand(0, 360))
        ash:SetRollDelta(math.Rand(-2, 2))
        ash:SetGravity(Vector(0, 0, -120))
        ash:SetAirResistance(15)
        ash:SetCollide(true)
        ash:SetBounce(0.01)
        local shade = math.random(48, 88)
        ash:SetColor(shade, shade, shade)
        RegisterGroundParticle(pos, CurTime() + dieTime, ash)
    end

    local function SpawnGroundPileParticle(pos, isFinal)
        local cap = 6000
        if cap > 0 and GetEmitterCount() >= cap then
            return
        end

        local em = GetPersistentAshEmitter()
        if not em then return end

        local ash = em:Add(ashMat, pos)
        if not ash then return end

        local dieMin, dieMax
        if isFinal then
            dieMin, dieMax = 16, 22
        else
            dieMin, dieMax = 18, 26
        end
        local dieTime = math.Rand(dieMin, dieMax)

        ash:SetVelocity(Vector(math.Rand(-0.8, 0.8), math.Rand(-0.8, 0.8), math.Rand(-0.3, 0.4)))
        ash:SetDieTime(dieTime)
        ash:SetStartAlpha(math.Rand(200, 235))
        ash:SetEndAlpha(0)
        ash:SetStartSize(isFinal and math.Rand(1.45, 2.3) or math.Rand(2.0, 3.6))
        ash:SetEndSize(isFinal and math.Rand(0.9, 1.5) or math.Rand(1.5, 2.8))
        ash:SetRoll(math.Rand(0, 360))
        ash:SetRollDelta(0)
        local shade = math.random(55, 88)
        ash:SetColor(shade, shade, shade)
        ash:SetGravity(Vector(0, 0, -0.5))
        ash:SetAirResistance(400)

        RegisterGroundParticle(pos, CurTime() + dieTime, ash)
    end

    local function SpawnVisualGroundAsh(pos, scale, spread)
        if GetEmitterCount() >= 5900 then return end

        local em = GetPersistentAshEmitter()
        if not em then return end

        local sizeScale = math.Clamp(scale or 1, 0.5, 1.5)
        spread = math.max(spread or 3, 0)
        local offset = Vector(
            math.Rand(-spread, spread),
            math.Rand(-spread, spread),
            math.Rand(0, 3)
        )
        local ash = em:Add(ashMat, pos + offset)
        if not ash then return end

        ash:SetVelocity(Vector(math.Rand(-6, 6), math.Rand(-6, 6), math.Rand(-2, 3)))
        ash:SetDieTime(math.Rand(12, 18))
        ash:SetStartAlpha(math.Rand(230, 255))
        ash:SetEndAlpha(0)
        ash:SetStartSize(math.Rand(3.0, 5.8) * sizeScale)
        ash:SetEndSize(math.Rand(2.0, 4.2) * sizeScale)
        ash:SetRoll(math.Rand(0, 360))
        ash:SetRollDelta(0)
        local shade = math.random(58, 96)
        ash:SetColor(shade, shade, shade)
        ash:SetGravity(Vector(0, 0, -18))
        ash:SetCollide(true)
        ash:SetBounce(0.02)
        ash:SetAirResistance(120)
    end

    local function SpawnAshResidueParticle(pos, scale)
        if GetEmitterCount() >= 5900 then return end

        local em = GetPersistentAshEmitter()
        if not em then return end

        local sizeScale = math.Clamp(scale or 1, 0.5, 1.35)
        local ashPos = pos + Vector(
            math.Rand(-1.35, 1.35),
            math.Rand(-1.35, 1.35),
            math.Rand(0.1, 0.75)
        )
        local ash = em:Add(ashMat, ashPos)
        if not ash then return end

        local dieTime = math.Rand(11, 15)
        ash:SetVelocity(Vector(math.Rand(-0.45, 0.45), math.Rand(-0.45, 0.45), math.Rand(0.05, 0.55)))
        ash:SetDieTime(dieTime)
        ash:SetStartAlpha(math.Rand(175, 215))
        ash:SetEndAlpha(0)
        ash:SetStartSize(math.Rand(1.45, 2.45) * sizeScale)
        ash:SetEndSize(math.Rand(0.85, 1.45) * sizeScale)
        ash:SetRoll(math.Rand(0, 360))
        ash:SetRollDelta(math.Rand(-0.25, 0.25))
        local shade = math.random(48, 77)
        ash:SetColor(shade, shade, shade)
        ash:SetGravity(Vector(0, 0, -0.8))
        ash:SetAirResistance(180)

        RegisterGroundParticle(ashPos, CurTime() + dieTime, ash)
    end

    local function SpawnFinalAshCloud(pos, scale, isCharacter)
        local em = GetPersistentAshEmitter()
        if not em then return end

        scale = math.Clamp(scale or 1, 0.45, 1.4)
        local center = pos + Vector(0, 0, 8)
        local smokeCount = isCharacter and 4 or 5
        local ashCount = isCharacter and 7 or 8

        for i = 1, smokeCount do
            if GetEmitterCount() >= 5900 then break end

            local offset = VectorRand() * math.Rand(1.5, 7) * scale
            local smoke = em:Add(smokeMat, center + offset)
            if smoke then
                local dieTime = math.Rand(1.3, 2.2)
                smoke:SetVelocity(Vector(math.Rand(-10, 10), math.Rand(-10, 10), math.Rand(14, 32)) * scale)
                smoke:SetDieTime(dieTime)
                smoke:SetStartAlpha(math.Rand(65, 100))
                smoke:SetEndAlpha(0)
                smoke:SetStartSize(math.Rand(7, 12) * scale)
                smoke:SetEndSize(math.Rand(20, 34) * scale)
                smoke:SetRoll(math.Rand(0, 360))
                smoke:SetRollDelta(math.Rand(-1.5, 1.5))
                smoke:SetColor(math.random(75, 105), math.random(70, 95), math.random(65, 88))
                smoke:SetGravity(Vector(0, 0, -5))
                smoke:SetAirResistance(18)
                RegisterGroundParticle(center + offset, CurTime() + dieTime, smoke)
            end
        end

        for i = 1, ashCount do
            if GetEmitterCount() >= 5900 then break end

            local offset = VectorRand() * math.Rand(2, 9) * scale
            local ash = em:Add(ashMat, center + offset)
            if ash then
                local dieTime = math.Rand(1.4, 2.4)
                ash:SetVelocity(Vector(math.Rand(-20, 20), math.Rand(-20, 20), math.Rand(8, 32)) * scale)
                ash:SetDieTime(dieTime)
                ash:SetStartAlpha(math.Rand(115, 165))
                ash:SetEndAlpha(0)
                ash:SetStartSize(math.Rand(1.2, 2.2) * scale)
                ash:SetEndSize(math.Rand(0.35, 0.8) * scale)
                ash:SetRoll(math.Rand(0, 360))
                ash:SetRollDelta(math.Rand(-3, 3))
                ash:SetColor(math.random(50, 92), math.random(48, 86), math.random(45, 78))
                ash:SetGravity(Vector(0, 0, -88))
                ash:SetAirResistance(12)
                RegisterGroundParticle(center + offset, CurTime() + dieTime, ash)
            end
        end
    end

    local function TraceToGround(fromPos)
        local tr = util.TraceLine({
            start = fromPos + Vector(0, 0, 10),
            endpos = fromPos - Vector(0, 0, 300),
            mask = MASK_SOLID_BRUSHONLY
        })
        if not tr.Hit then return nil end
        return tr.HitPos + Vector(0, 0, 0.55) + VectorRand() * 1.1
    end

    local function SpawnFinalAshPile(samples, fallbackPos, spread, isCharacter, ent, areaScale, sizeScale)
        local sampleCount = samples and #samples or 0
        local collectibleCount = isCharacter and 4 or 5

        if sampleCount > 0 then
            local rewardCount = math.min(collectibleCount, sampleCount)
            for i = 1, rewardCount do
                local index = math.floor((i - 0.5) * sampleCount / rewardCount) + 1
                local sample = samples[index]
                local samplePos = sample.worldPos
                if IsValid(ent) and sample.localPos then
                    samplePos = ent:LocalToWorld(sample.localPos)
                end

                if samplePos then
                    local groundPos = TraceToGround(samplePos)
                    if groundPos then
                        SpawnGroundPileParticle(groundPos + VectorRand() * 0.8, true)
                    end
                end
            end
        else
            local groundTrace = util.TraceLine({
                start = fallbackPos + Vector(0, 0, 20),
                endpos = fallbackPos - Vector(0, 0, 200),
                mask = MASK_SOLID_BRUSHONLY
            })

            local groundPos = groundTrace.Hit and (groundTrace.HitPos + Vector(0, 0, 0.7)) or fallbackPos
            for i = 1, 12 do
                SpawnAshResidueParticle(groundPos + VectorRand() * 2.2, sizeScale)
            end

            for i = 1, 3 do
                SpawnGroundPileParticle(groundPos + VectorRand() * 1.5, true)
            end
        end
    end

    local function EndEffect(ent, state, reason)
        if not state then return end
        if state.emitter then state.emitter:Finish() end
        if state.isClientOnlyRagdoll and IsValid(ent) then
            ent:SetColor(state.originalColor)
            ent:SetRenderMode(state.originalRenderMode)
        end
        ActiveClientEffects[ent] = nil

    end

    local function CountActiveEffects()
        local n = 0
        for _ in pairs(ActiveClientEffects) do n = n + 1 end
        return n
    end

    local function StartClientBurnEffect(ent, duration, initialProgress, isClientOnlyRagdoll)
        if not IsValid(ent) then return end
        if ActiveClientEffects[ent] then return end

        local maxEffects = 50
        local currentActive = CountActiveEffects()
        local degradeFactor = 1.0

        if maxEffects > 0 then
            if currentActive >= maxEffects then
                return
            end
            if currentActive >= math.floor(maxEffects * 0.85) then
                degradeFactor = 0.6
            end
        end

        duration = math.max(tonumber(duration) or 2.5, 0.1)
        initialProgress = math.Clamp(tonumber(initialProgress) or 0, 0, 0.99)
        local startCurTime = CurTime() - initialProgress * duration
        local emitter = ParticleEmitter(ent:GetPos(), false)
        if not emitter then return end

        emitter:SetNoDraw(true)
        table.insert(ActiveDepthEmitters, emitter)

        local isCharacter = ent:IsPlayer() or ent:IsNPC() or ent:GetClass() == "prop_ragdoll" or ent:GetClass() == "class C_ClientRagdoll" or ent:GetClass() == "class C_HL2MPRagdoll"

        local samplePool = nil
        local sampleMode = 1
        local contourMeshData = nil
        local contourPhysicsMeshData = nil
        local contourSampleMode = "local"

        if not isCharacter then
            contourMeshData = GetModelTriangles(ent:GetModel())
            if contourMeshData then
                contourSampleMode = ResolveMeshTransformMode(ent, contourMeshData)
                if contourSampleMode == "phys" then
                    contourPhysicsMeshData = GetPhysicsTriangles(ent)
                end
            end

            samplePool = BuildCollisionSurfacePool(ent, 96)
            if samplePool and #samplePool > 0 then
                sampleMode = 3
            elseif contourSampleMode == "phys" and contourPhysicsMeshData then
                sampleMode = "phys"
                samplePool = GetOrBuildSamplePool(ent, contourPhysicsMeshData, sampleMode, 128)
            elseif contourMeshData then
                if contourSampleMode == "phys" then
                    contourSampleMode = "local"
                end
                sampleMode = contourSampleMode
                samplePool = GetOrBuildSamplePool(ent, contourMeshData, sampleMode, 128)
            end
        end

        local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
        local sizeVec = maxs - mins
        local diag = sizeVec:Length()
        local sizeScale = math.Clamp(diag / 75, 0.14, 1.35)
        local area = 2 * (sizeVec.x * sizeVec.y + sizeVec.x * sizeVec.z + sizeVec.y * sizeVec.z)
        local areaScale = math.Clamp(area / 6500, 0.35, 3.8)
        local initialSkeletonPoints = isCharacter and GetCachedSkeletonPoints(ent) or nil
        local firePattern = {}
        local patternCount = isCharacter and math.random(6, 9) or math.Clamp(math.floor(areaScale * 2.2) + 2, 4, 11)

        for i = 1, patternCount do
            local anchorPos

            if initialSkeletonPoints and #initialSkeletonPoints > 0 then
                anchorPos = initialSkeletonPoints[math.random(1, #initialSkeletonPoints)]
            else
                anchorPos = SamplePointOnEntity(ent, samplePool, sampleMode, nil)
            end

            if anchorPos then
                firePattern[#firePattern + 1] = {
                    localPos = ent:WorldToLocal(anchorPos),
                    activation = math.Rand(0.02, 0.42),
                    radius = math.Rand(2.5, math.Clamp(sizeScale * 10, 5, 15))
                }
            end
        end

        local fireStyle = {
            anchorBias = math.Rand(0.52, 0.74),
            flameScale = math.Rand(0.84, 1.18),
            flameLife = math.Rand(0.88, 1.16),
            flameDensity = math.Rand(0.9, 1.02),
            greenShift = math.random(-18, 18),
            blueShift = math.random(-10, 12)
        }

        local fireAshChance = isCharacter and math.Rand(0.12, 0.17) or math.Rand(0.28, 0.36)
        local baseRate = math.Clamp(450 * areaScale * math.Rand(0.9, 1.1) * degradeFactor, 250, 1500)

        ent:EmitSound("ambient/fire/mtov_flame2.wav", math.Clamp(55 + sizeScale * 22, 55, 78), math.Clamp(145 - sizeScale * 30, 95, 145), math.Clamp(0.35 + sizeScale * 0.4, 0.35, 0.8))

        local originalColor = ent:GetColor()
        local originalRenderMode = ent:GetRenderMode()

        if isClientOnlyRagdoll then
            ent:SetRenderMode(RENDERMODE_TRANSCOLOR)
        end

        local dlightIndex = ent:EntIndex() > 0 and ent:EntIndex() or math.random(10000, 60000)

        local state = {
            emitter = emitter,
            transferred = false,
            spawnAccum = 0,
            startCurTime = startCurTime,
            duration = duration,
            isCharacter = isCharacter,
            isClientOnlyRagdoll = isClientOnlyRagdoll,
            originalColor = originalColor,
            originalRenderMode = originalRenderMode,
            samplePool = samplePool,
            sampleMode = sampleMode,
            contourMeshData = contourMeshData,
            contourPhysicsMeshData = contourPhysicsMeshData,
            contourSampleMode = contourSampleMode,
            nextContourSampleTime = 0,
            sizeScale = sizeScale,
            areaScale = areaScale,
            baseRate = baseRate,
            finalAshSamples = {},
            firePattern = firePattern,
            fireStyle = fireStyle,
            fireAshChance = fireAshChance,
            dlightIndex = dlightIndex,
            lastMins = mins,
            lastMaxs = maxs,
            lastPos = ent:GetPos(),
            lastCenter = ent:WorldSpaceCenter(),
            lastSkeleton = initialSkeletonPoints,
            lastUpdate = RealTime(),
            lastGroundSpawnTime = RealTime(),
            nextSmokeSpawn = 0,
            nextHotSpotSpawn = 0,
            nextHazeUpdate = 0,
            hazePoints = nil,
        }
        ActiveClientEffects[ent] = state

    end

    local function PrepEffect(ent, state, throttle, nowRT, plyEye)
        if state.transferred then
            EndEffect(ent, state)
            return nil
        end

        if not IsValid(ent) then
            SpawnFinalAshCloud(state.lastCenter or state.lastPos, state.sizeScale, state.isCharacter)
            SpawnFinalAshPile(state.finalAshSamples, state.lastCenter or state.lastPos, 24, state.isCharacter, nil, state.areaScale, state.sizeScale)
            EndEffect(ent, state)
            return nil
        end

        local dt = nowRT - state.lastUpdate
        state.lastUpdate = nowRT

        if dt < 0 then dt = 0 end
        if dt > 0.1 then dt = 0.1 end

        local elapsed = CurTime() - state.startCurTime
        if elapsed >= state.duration then
            SpawnFinalAshCloud(state.lastCenter or state.lastPos, state.sizeScale, state.isCharacter)
            SpawnFinalAshPile(state.finalAshSamples, state.lastCenter or state.lastPos, math.Clamp((state.lastMaxs - state.lastMins):Length2D() * 0.35, 6, 48), state.isCharacter, ent, state.areaScale, state.sizeScale)
            if state.isClientOnlyRagdoll and ent:EntIndex() <= 0 then
                SafeRemoveEntity(ent)
            end
            EndEffect(ent, state)
            return nil
        end

        local progress = elapsed / state.duration
        local lod = GetViewLOD(ent)
        if lod < 0.15 then lod = 0.15 end

        state.lastPos = ent:GetPos()
        state.lastCenter = ent:WorldSpaceCenter()
        state.lastMins, state.lastMaxs = ent:OBBMins(), ent:OBBMaxs()

        if state.isClientOnlyRagdoll then
            local charProg = math.Clamp(progress / 0.88, 0, 1)
            charProg = charProg * charProg * (3 - 2 * charProg)

            local baseColor = state.originalColor
            local charR = Lerp(charProg, baseColor.r, math.min(baseColor.r, 62))
            local charG = Lerp(charProg, baseColor.g, math.min(baseColor.g, 48))
            local charB = Lerp(charProg, baseColor.b, math.min(baseColor.b, 38))

            local fadeProg = math.Clamp((progress - 0.82) / 0.18, 0, 1)
            fadeProg = fadeProg * fadeProg * (3 - 2 * fadeProg)
            local alpha = Lerp(fadeProg, baseColor.a, 0)

            ent:SetColor(Color(charR, charG, charB, alpha))
        end

        local skeletonPoints = state.isCharacter and GetCachedSkeletonPoints(ent) or nil
        if skeletonPoints then state.lastSkeleton = skeletonPoints end

        if nowRT >= (state.nextContourSampleTime or 0) then
            local sampleLimit = state.isCharacter and 48 or 72
            local propDiagonal = (state.lastMaxs - state.lastMins):Length()
            local sampleSpacing = state.isCharacter
                and math.Clamp(state.sizeScale * 5.5, 3.5, 8)
                or math.Clamp(propDiagonal * 0.026, 0.55, 2.4)
            local sampleSpacingSqr = sampleSpacing * sampleSpacing
            local sampleBatch = state.isCharacter and 3 or 5

            for i = 1, sampleBatch do
                if #state.finalAshSamples >= sampleLimit then break end

                local samplePos = SampleAshContourPoint(
                    ent,
                    state.contourMeshData,
                    state.contourPhysicsMeshData,
                    state.contourSampleMode,
                    state.samplePool,
                    state.sampleMode,
                    skeletonPoints
                )

                if samplePos then
                    local localPos = ent:WorldToLocal(samplePos)
                    local unique = true

                    for _, existing in ipairs(state.finalAshSamples) do
                        if existing.localPos and existing.localPos:DistToSqr(localPos) < sampleSpacingSqr then
                            unique = false
                            break
                        end
                    end

                    if unique then
                        state.finalAshSamples[#state.finalAshSamples + 1] = {
                            worldPos = Vector(samplePos.x, samplePos.y, samplePos.z),
                            localPos = Vector(localPos.x, localPos.y, localPos.z)
                        }

                        local groundPos = TraceToGround(samplePos)
                        if groundPos then
                            SpawnAshResidueParticle(groundPos, state.sizeScale)
                            SpawnAshResidueParticle(groundPos + VectorRand() * 1.2, state.sizeScale)
                        end
                    end
                end
            end

            state.nextContourSampleTime = nowRT + 0.12
        end

        local fireIntensity = math.Clamp(1 - math.max(0, (progress - 0.3) / 0.7), 0, 1)

        local groundInterval = (state.isCharacter and 0.48 or 0.32) / math.max(0.4, throttle * 1.0)
        if nowRT - state.lastGroundSpawnTime >= groundInterval then
            state.lastGroundSpawnTime = nowRT

            if GroundSpawnFrame ~= FrameNumber() then
                GroundSpawnFrame = FrameNumber()
                GroundSpawnFrameCount = 0
            end

            local pileCount = math.random(1, 2)
            for gi = 1, pileCount do
                if GroundSpawnFrameCount >= 4 then break end
                local samplePos = SamplePointOnEntity(ent, state.samplePool, state.sampleMode, skeletonPoints)
                local groundPos = TraceToGround(samplePos)
                if groundPos then
                    SpawnVisualGroundAsh(groundPos, state.sizeScale)
                    if math.random() < (state.isCharacter and 0.24 or 0.3) then
                        SpawnGroundPileParticle(groundPos + VectorRand() * 2, false)
                    end
                    GroundSpawnFrameCount = GroundSpawnFrameCount + 1
                end
            end
        end

        local rate = state.baseRate * lod * throttle
        if rate < 50 then rate = 50 end

        state.spawnAccum = state.spawnAccum + dt * rate
        if state.spawnAccum > 40 then state.spawnAccum = 40 end

        local count = math.floor(state.spawnAccum)
        state.spawnAccum = state.spawnAccum - count

        if count <= 0 then return nil end

        local dist = (state.lastPos - plyEye):Length()
        local distW = 1 / (1 + dist * 0.005)
        local sizeW = 0.6 + math.min(1.2, state.sizeScale)
        local priority = lod * distW * sizeW

        return {
            ent = ent,
            state = state,
            lod = lod,
            requested = count,
            priority = priority,
            progress = progress,
            fireIntensity = fireIntensity,
            skeletonPoints = skeletonPoints,
            dist = dist
        }
    end

    local EffectSmokeFrame = -1
    local EffectSmokeFrameCount = 0
    local EffectHotSpotFrame = -1
    local EffectHotSpotFrameCount = 0

    local function SpawnEffectParticles(entry, granted, allowDlight)
        if granted <= 0 and not allowDlight then return end

        local ent = entry.ent
        local state = entry.state
        local progress = entry.progress
        local fireIntensity = entry.fireIntensity
        local skeletonPoints = entry.skeletonPoints

        if allowDlight and fireIntensity > 0.02 and entry.lod > 0.15 then
            local dlight = DynamicLight(state.dlightIndex)
            if dlight then
                local flicker = math.Rand(0.85, 1.15)
                local lightEnvelope = math.sin(math.Clamp(progress, 0, 1) * math.pi)
                local intensity = (0.3 + lightEnvelope * 0.7) * flicker * fireIntensity

                dlight.pos = ent:WorldSpaceCenter() + Vector(0, 0, 6 * state.sizeScale)
                dlight.r = 255
                dlight.g = math.random(105, 145)
                dlight.b = math.random(25, 45)
                dlight.brightness = math.Clamp((1.8 + state.sizeScale * 1.8) * intensity * entry.lod * CurrentThrottle, 0.25, 4.2)
                dlight.Decay = 1200
                dlight.Size = math.Clamp((170 + state.sizeScale * 210) * (0.7 + 0.3 * intensity), 130, 440)
                dlight.DieTime = CurTime() + 0.1
            end
        end

        if granted <= 0 then return end

        local fireStyle = state.fireStyle or {}
        local ashChance = state.fireAshChance or (state.isCharacter and 0.14 or 0.3)
        if CurrentThrottle < 0.5 then
            ashChance = ashChance * 0.6
        end

        local flameChance = 0.96 * fireIntensity * (fireStyle.flameDensity or 1)
        local emberChance = progress < 0.82 and fireIntensity > 0.1 and 0.23 or 0
        local smokeSpawned = false
        local hotSpotSpawned = false
        local frame = FrameNumber()

        if EffectSmokeFrame ~= frame then
            EffectSmokeFrame = frame
            EffectSmokeFrameCount = 0
        end

        if EffectHotSpotFrame ~= frame then
            EffectHotSpotFrame = frame
            EffectHotSpotFrameCount = 0
        end

        local activeAnchors = {}
        for i = 1, #(state.firePattern or {}) do
            local anchor = state.firePattern[i]
            if progress >= anchor.activation then
                activeAnchors[#activeAnchors + 1] = anchor
            end
        end

        for i = 1, granted do
            local spawnPos
            local surfaceNormal

            if #activeAnchors > 0 and math.random() < (fireStyle.anchorBias or 0.62) then
                local anchor = activeAnchors[math.random(1, #activeAnchors)]
                local anchorPos = ent:LocalToWorld(anchor.localPos)
                local normal = anchorPos - ent:WorldSpaceCenter()

                if normal:LengthSqr() < 0.001 then
                    normal = Vector(0, 0, 1)
                end

                normal:Normalize()
                local offset = VectorRand() * anchor.radius
                offset = offset - normal * offset:Dot(normal)
                spawnPos = anchorPos + normal * math.Rand(0.5, 2.5) + offset
                surfaceNormal = normal
            else
                spawnPos, surfaceNormal = SamplePointOnEntity(ent, state.samplePool, state.sampleMode, skeletonPoints)
            end

            local normalPush = surfaceNormal * math.Rand(12, 24)
            local surfaceFlow = Vector(0, 0, 1) - surfaceNormal * surfaceNormal.z
            if surfaceFlow:LengthSqr() < 0.01 then
                surfaceFlow = surfaceNormal:Cross(Vector(0, 1, 0))
            end
            if surfaceFlow:LengthSqr() > 0.01 then
                surfaceFlow:Normalize()
            end

            if math.random() < flameChance then
                local fMat = flameMats[math.random(1, #flameMats)]
                local flame = state.emitter:Add(fMat, spawnPos)
                if flame then
                    local fScale = math.Clamp(state.sizeScale * (0.55 + 0.65 * fireIntensity) * (fireStyle.flameScale or 1), 0.45, 1.8)
                    local vScale = math.Clamp(fScale, 0.2, 1.35)
                    flame:SetVelocity(surfaceFlow * math.Rand(8, 22) + Vector(0, 0, math.Rand(10, 24) * vScale) + normalPush)
                    flame:SetDieTime(math.Rand(0.22, 0.4) * math.Clamp(0.65 + fScale * 0.3, 0.65, 1.2) * (fireStyle.flameLife or 1))
                    flame:SetStartAlpha(math.Rand(195, 250) * fireIntensity)
                    flame:SetEndAlpha(0)
                    flame:SetStartSize(math.Rand(4.0, 7.5) * math.Clamp(fScale, 0.5, 1.5))
                    flame:SetEndSize(math.Rand(1.2, 3.0) * math.Clamp(fScale, 0.4, 1.3))
                    flame:SetRoll(math.Rand(0, 360))
                    flame:SetRollDelta(math.Rand(-3, 3))
                    flame:SetColor(
                        255,
                        math.Clamp(math.random(145, 225) + (fireStyle.greenShift or 0), 105, 245),
                        math.Clamp(math.random(55, 115) + (fireStyle.blueShift or 0), 20, 145)
                    )
                    flame:SetGravity(Vector(0, 0, 24 * vScale))
                    flame:SetAirResistance(48)
                end
            end

            if fireIntensity > 0.08 and math.random() < 0.13 * fireIntensity then
                local glow = state.emitter:Add(fireGlowMat, spawnPos + Vector(0, 0, 2))
                if glow then
                    glow:SetVelocity(Vector(math.Rand(-5, 5), math.Rand(-5, 5), math.Rand(10, 22)) + normalPush * 0.75)
                    glow:SetDieTime(math.Rand(0.24, 0.42))
                    glow:SetStartAlpha(math.Rand(95, 145) * fireIntensity)
                    glow:SetEndAlpha(0)
                    glow:SetStartSize(math.Rand(11, 17) * math.max(0.5, state.sizeScale))
                    glow:SetEndSize(math.Rand(22, 34) * math.max(0.5, state.sizeScale))
                    glow:SetRoll(math.Rand(0, 360))
                    glow:SetRollDelta(math.Rand(-1.5, 1.5))
                    glow:SetColor(255, math.random(75, 115), math.random(25, 55))
                    glow:SetGravity(Vector(0, 0, 12))
                    glow:SetAirResistance(65)
                end
            end

            if not smokeSpawned and EffectSmokeFrameCount < 3 and CurTime() >= (state.nextSmokeSpawn or 0) then
                smokeSpawned = true
                EffectSmokeFrameCount = EffectSmokeFrameCount + 1
                state.nextSmokeSpawn = CurTime() + math.Rand(0.085, 0.15)

                local smoke = state.emitter:Add(smokeMat, spawnPos + surfaceNormal * 3)
                if smoke then
                    local smokeScale = math.Clamp(state.sizeScale, 0.55, 1.5)
                    smoke:SetVelocity(surfaceNormal * math.Rand(8, 20) + Vector(math.Rand(-10, 10), math.Rand(-10, 10), math.Rand(22, 38)))
                    smoke:SetDieTime(math.Rand(1.5, 2.35))
                    smoke:SetStartAlpha(math.Rand(65, 105) * fireIntensity)
                    smoke:SetEndAlpha(0)
                    smoke:SetStartSize(math.Rand(9, 15) * smokeScale)
                    smoke:SetEndSize(math.Rand(28, 46) * smokeScale)
                    smoke:SetRoll(math.Rand(0, 360))
                    smoke:SetRollDelta(math.Rand(-1.5, 1.5))
                    local shade = math.random(78, 112)
                    smoke:SetColor(shade, shade, shade)
                    smoke:SetGravity(Vector(0, 0, 10))
                    smoke:SetAirResistance(24)
                end
            end

            if not hotSpotSpawned and EffectHotSpotFrameCount < 2 and CurTime() >= (state.nextHotSpotSpawn or 0) then
                hotSpotSpawned = true
                EffectHotSpotFrameCount = EffectHotSpotFrameCount + 1
                state.nextHotSpotSpawn = CurTime() + math.Rand(0.22, 0.38)

                local hotSpot = state.emitter:Add(emberMat, spawnPos + surfaceNormal * 1.5)
                if hotSpot then
                    hotSpot:SetVelocity(surfaceNormal * math.Rand(1, 4))
                    hotSpot:SetDieTime(math.Rand(0.45, 0.8))
                    hotSpot:SetStartAlpha(math.Rand(105, 165) * fireIntensity)
                    hotSpot:SetEndAlpha(0)
                    hotSpot:SetStartSize(math.Rand(4, 7) * math.max(0.45, state.sizeScale))
                    hotSpot:SetEndSize(math.Rand(2, 4))
                    hotSpot:SetColor(255, math.random(45, 85), math.random(8, 22))
                    hotSpot:SetGravity(Vector(0, 0, 2))
                    hotSpot:SetAirResistance(180)
                end
            end

            if math.random() < ashChance then
                local isFallingAsh = math.random() > (state.isCharacter and 0.75 or 0.65)
                if isFallingAsh then
                    SpawnFallingAsh(spawnPos, state.sizeScale)
                else
                    local ash = state.emitter:Add(ashMat, spawnPos)
                    if ash then
                        local aScale = math.Clamp(state.sizeScale, 0.3, 1.25)
                        ash:SetVelocity(Vector(math.Rand(-6, 6) * aScale, math.Rand(-6, 6) * aScale, math.Rand(8, 22) * aScale) + normalPush * 0.45)
                        ash:SetDieTime(math.Rand(0.6, 1.2))
                        ash:SetStartAlpha(math.Rand(150, 220) * math.max(0.3, fireIntensity))
                        ash:SetEndAlpha(0)
                        ash:SetStartSize(math.Rand(1.8, 3.2) * aScale)
                        ash:SetEndSize(math.Rand(0.7, 1.6) * aScale)
                        ash:SetRoll(math.Rand(0, 360))
                        ash:SetRollDelta(math.Rand(-2.5, 2.5))
                        ash:SetGravity(Vector(math.Rand(-5, 5), math.Rand(-5, 5), 10))
                        ash:SetAirResistance(45)
                        local shade = math.random(48, 88)
                        ash:SetColor(shade, shade, shade)
                    end
                end
            end

            if emberChance > 0 and math.random() < emberChance then
                local ember = state.emitter:Add(emberMat, spawnPos)
                if ember then
                    local eScale = math.Clamp(state.sizeScale, 0.25, 1.2)
                    ember:SetVelocity(Vector(math.Rand(-8, 8) * eScale, math.Rand(-8, 8) * eScale, math.Rand(10, 28) * eScale) + normalPush)
                    ember:SetDieTime(math.Rand(0.3, 0.7))
                    ember:SetStartAlpha(255 * fireIntensity)
                    ember:SetEndAlpha(0)
                    ember:SetStartSize(math.Rand(0.9, 2.0) * eScale)
                    ember:SetEndSize(0)
                    ember:SetColor(255, math.random(80, 150), 20)
                    ember:SetGravity(Vector(0, 0, 18))
                end
            end
        end
    end

    local function SortEntriesByPriority(entries)
        table.sort(entries, function(a, b) return a.priority > b.priority end)
    end

    hook.Add("Think", "AshPistol_GlobalEffectThink", function()
        local throttle = GetGlobalThrottle()
        CurrentThrottle = throttle
        ResetGlobalTickForFrame(throttle)

        local ply = LocalPlayer()
        local plyEye = IsValid(ply) and ply:EyePos() or vector_origin

        local nowRT = RealTime()

        local entries = {}
        local totalRequest = 0

        for ent, state in pairs(ActiveClientEffects) do
            local entry = PrepEffect(ent, state, throttle, nowRT, plyEye)
            if entry then
                entries[#entries + 1] = entry
                totalRequest = totalRequest + entry.requested
            end
        end

        if #entries == 0 then
            return
        end

        SortEntriesByPriority(entries)

        local dlightBudget = 6
        local dlightsGiven = 0
        for i = 1, #entries do
            if dlightsGiven < dlightBudget then
                entries[i].allowDlight = true
                dlightsGiven = dlightsGiven + 1
            else
                entries[i].allowDlight = false
            end
        end

        if totalRequest <= 0 then return end

        local frameBudget = math.floor(GlobalTick.remaining)

        if totalRequest <= frameBudget then
            for _, entry in ipairs(entries) do
                SpawnEffectParticles(entry, entry.requested, entry.allowDlight)
            end
            GlobalTick.remaining = GlobalTick.remaining - totalRequest
        else
            local totalPriority = 0
            for _, entry in ipairs(entries) do
                totalPriority = totalPriority + entry.priority
            end
            if totalPriority < 0.001 then totalPriority = 1 end

            local shares = {}
            local allocated = 0
            for i, entry in ipairs(entries) do
                local share = frameBudget * (entry.priority / totalPriority)
                local granted = math.min(entry.requested, math.floor(share))
                if granted < 0 then granted = 0 end
                shares[i] = granted
                allocated = allocated + granted
            end

            if allocated < frameBudget then
                for i, entry in ipairs(entries) do
                    if shares[i] < 1 and entry.requested >= 1 and allocated < frameBudget then
                        shares[i] = 1
                        allocated = allocated + 1
                    end
                end
            end

            for i, entry in ipairs(entries) do
                local granted = shares[i]
                if granted > 0 or entry.allowDlight then
                    SpawnEffectParticles(entry, granted, entry.allowDlight)
                end
            end

            GlobalTick.remaining = GlobalTick.remaining - allocated
        end
    end)

    timer.Create("AshPistol_GroundHashCleanup", 3, 0, function()
        CleanupGroundHash()
    end)

    local function KickGroundAsh(pos, velocity)
        local now = CurTime()
        local cx = math.floor(pos.x / GROUND_CELL_SIZE)
        local cy = math.floor(pos.y / GROUND_CELL_SIZE)
        local horizontalVelocity = Vector(velocity.x, velocity.y, 0)
        local speed = horizontalVelocity:Length()
        if speed < 1 then return 0 end

        local velDir = horizontalVelocity / speed
        local kicked = 0
        local radiusSqr = 88 * 88
        local maxKicked = math.Clamp(math.floor(speed / 20), 8, 30)

        for dx = -1, 1 do
            for dy = -1, 1 do
                local cell = GroundHash[(cx + dx) .. "_" .. (cy + dy)]
                if cell then
                    for i = 1, #cell do
                        local record = cell[i]
                        if record.deathTime > now and not record.sucking and now - record.lastKick > 0.3 then
                            local particle = record.particle
                            local particlePos
                            local ok = pcall(function()
                                particlePos = particle:GetPos()
                            end)

                            if ok and particlePos then
                                record.pos = particlePos
                                local away = Vector(particlePos.x - pos.x, particlePos.y - pos.y, 0)
                                if away:LengthSqr() <= radiusSqr then
                                    if away:LengthSqr() < 1 then
                                        away = VectorRand()
                                        away.z = 0
                                    end
                                    away:Normalize()

                                    local radialSpeed = math.Rand(42, 86)
                                    local forwardSpeed = math.Rand(8, 28)
                                    local movedPos = particlePos + away * math.Rand(2, 6) + Vector(0, 0, 2)

                                    local updated = pcall(function()
                                        particle:SetPos(movedPos)
                                        particle:SetVelocity(Vector(
                                            away.x * radialSpeed + velDir.x * forwardSpeed,
                                            away.y * radialSpeed + velDir.y * forwardSpeed,
                                            math.Rand(48, 92)
                                        ))
                                        particle:SetGravity(Vector(0, 0, -185))
                                        particle:SetAirResistance(7)
                                        particle:SetCollide(true)
                                        particle:SetBounce(math.Rand(0.04, 0.12))
                                    end)

                                    if updated then
                                        record.pos = movedPos
                                        record.lastKick = now
                                        kicked = kicked + 1
                                        if kicked >= maxKicked then return kicked end
                                    else
                                        record.deathTime = now
                                    end
                                end
                            else
                                record.deathTime = now
                            end
                        end
                    end
                end
            end
        end

        return kicked
    end

    local SuctionActiveRecords = {}
    local SuctionStartAccum = 0
    local SuctionNextScan = 0

    local function RestoreSuctionParticle(record)
        if not record then return end
        record.sucking = false
        record.lastKick = CurTime()

        local particle = record.particle
        if not particle then return end

        pcall(function()
            particle:SetVelocity(Vector(0, 0, 0))
            particle:SetGravity(Vector(0, 0, -0.5))
            particle:SetAirResistance(400)
            particle:SetCollide(true)
            particle:SetBounce(0.01)
        end)
    end

    local function ResetSuction()
        for i = #SuctionActiveRecords, 1, -1 do
            RestoreSuctionParticle(SuctionActiveRecords[i])
            SuctionActiveRecords[i] = nil
        end
        SuctionStartAccum = 0
        SuctionNextScan = 0
    end

    local function GetSuctionAmmoRoom(ply, weapon)
        if not IsValid(ply) or not IsValid(weapon) then return 0 end

        local maxClip = math.max(weapon.Primary.ClipSize or 0, 0)
        local clipRoom = math.max(maxClip - weapon:Clip1(), 0)
        local ammoType = weapon.Primary.Ammo or "Pistol"
        local ammoID = game.GetAmmoID(ammoType)
        local reserveMax = ammoID and game.GetAmmoMax(ammoID) or 9999
        local maxAmmoOverride = GetConVar("gmod_maxammo")
        if maxAmmoOverride and maxAmmoOverride:GetInt() > 0 then
            reserveMax = maxAmmoOverride:GetInt()
        end
        if reserveMax < 0 then reserveMax = 999999 end

        local reserveRoom = math.max(reserveMax - ply:GetAmmoCount(ammoType), 0)
        return clipRoom + reserveRoom
    end

    local function SuckGroundAsh(ply, muzzlePos, aimVec, dt, weapon)
        if not IsValid(ply) or not IsValid(weapon) then
            ResetSuction()
            return
        end

        local maxAmmo = math.max(weapon.Primary.ClipSize or 0, 0)
        local currentAmmo = math.max(weapon:Clip1(), 0)
        local ammoRoom = GetSuctionAmmoRoom(ply, weapon)
        if ammoRoom <= 0 then
            ResetSuction()
            return
        end

        local now = CurTime()
        local targetPos = muzzlePos - aimVec * 3
        local completed = 0
        local active = 0

        for i = #SuctionActiveRecords, 1, -1 do
            local record = SuctionActiveRecords[i]
            if not record or (not record.sucking and record.deathTime <= now) then
                table.remove(SuctionActiveRecords, i)
            else
                local particlePos
                local ok = pcall(function()
                    particlePos = record.particle:GetPos()
                end)

                if not ok or not particlePos then
                    record.deathTime = now
                    table.remove(SuctionActiveRecords, i)
                else
                    pcall(function()
                        record.particle:SetDieTime(0.9)
                    end)
                    record.deathTime = math.max(record.deathTime, now + 0.9)
                    local delta = targetPos - particlePos
                    local distance = delta:Length()
                    local blocked = false

                    if distance > 18 then
                        local visibilityTrace = util.TraceLine({
                            start = particlePos + Vector(0, 0, 1),
                            endpos = targetPos,
                            filter = {ply, weapon},
                            mask = MASK_SOLID
                        })
                        blocked = visibilityTrace.StartSolid or visibilityTrace.Hit
                    end

                    if blocked then
                        RestoreSuctionParticle(record)
                        table.remove(SuctionActiveRecords, i)
                    elseif distance <= 18 then
                        pcall(function()
                            record.particle:SetDieTime(0.01)
                        end)
                        record.deathTime = now
                        record.sucking = false
                        completed = completed + 1
                        table.remove(SuctionActiveRecords, i)
                    elseif now - record.suckStarted > 0.7 then
                        RestoreSuctionParticle(record)
                        table.remove(SuctionActiveRecords, i)
                    else
                        local direction = delta:GetNormalized()
                        local swirl = direction:Cross(Vector(0, 0, 1))
                        if swirl:LengthSqr() < 0.001 then
                            swirl = aimVec:Angle():Right()
                        end
                        swirl:Normalize()

                        local wave = math.sin(now * 16 + record.suckPhase)
                        local side = swirl * wave * math.min(8, distance * 0.035)
                        local step = math.Clamp(dt * 16, 0.06, 0.75)
                        local nextPos = particlePos + delta * step + side

                        pcall(function()
                            record.particle:SetPos(nextPos)
                            record.particle:SetVelocity(direction * math.Clamp(distance * 6.5, 240, 1150) + swirl * wave * 42)
                            record.particle:SetGravity(Vector(0, 0, 0))
                            record.particle:SetAirResistance(1)
                            record.particle:SetCollide(false)
                        end)

                        record.pos = nextPos
                        active = active + 1
                    end
                end
            end
        end

        if completed > 0 then
            local remaining = completed
            while remaining > 0 do
                local batch = math.min(remaining, 7)
                net.Start("AshPistol_SuckAsh")
                net.WriteUInt(batch, 4)
                net.SendToServer()
                remaining = remaining - batch
            end

            local em = GetPersistentAshEmitter()
            if em then
                for i = 1, math.min(completed * 2, 8) do
                    local spark = em:Add(emberMat, targetPos + VectorRand() * 3)
                    if spark then
                        local direction = (aimVec * -0.35 + VectorRand() * 0.8):GetNormalized()
                        spark:SetVelocity(direction * math.Rand(24, 70))
                        spark:SetDieTime(math.Rand(0.12, 0.25))
                        spark:SetStartAlpha(math.Rand(170, 240))
                        spark:SetEndAlpha(0)
                        spark:SetStartSize(math.Rand(0.8, 1.6))
                        spark:SetEndSize(0)
                        spark:SetColor(255, math.random(115, 185), math.random(45, 85))
                        spark:SetGravity(Vector(0, 0, -25))
                        spark:SetAirResistance(18)
                    end
                end
            end
        end

        local room = ammoRoom - completed - active
        if room <= 0 or active >= 20 then return end

        SuctionStartAccum = SuctionStartAccum + dt * 36
        if now < SuctionNextScan then return end
        SuctionNextScan = now + 0.05

        local startBudget = math.min(math.floor(SuctionStartAccum), 8)
        if startBudget <= 0 then return end
        SuctionStartAccum = SuctionStartAccum - startBudget

        local center = ply:GetPos() + Vector(0, 0, 42)
        local radiusSqr = 520 * 520
        local cx = math.floor(center.x / GROUND_CELL_SIZE)
        local cy = math.floor(center.y / GROUND_CELL_SIZE)
        local started = 0

        for dx = -6, 6 do
            for dy = -6, 6 do
                local cell = GroundHash[(cx + dx) .. "_" .. (cy + dy)]
                if cell then
                    for i = 1, #cell do
                        local record = cell[i]
                        if record.deathTime > now and not record.sucking and now - record.lastKick > 0.25 then
                            local particlePos
                            local ok = pcall(function()
                                particlePos = record.particle:GetPos()
                            end)

                            if ok and particlePos then
                                local offset = particlePos - center
                                local distanceSqr = offset:LengthSqr()
                                if distanceSqr <= radiusSqr then
                                    local forwardDot = 0
                                    if distanceSqr > 0.01 then
                                        forwardDot = aimVec:Dot(offset / math.sqrt(distanceSqr))
                                    end

                                    if forwardDot > -0.72 then
                                        local visibilityTrace = util.TraceLine({
                                            start = particlePos + Vector(0, 0, 1),
                                            endpos = targetPos,
                                            filter = {ply, weapon},
                                            mask = MASK_SOLID
                                        })

                                        if not visibilityTrace.StartSolid and not visibilityTrace.Hit then
                                            record.sucking = true
                                            record.suckStarted = now
                                            record.suckPhase = math.Rand(0, math.pi * 2)
                                            record.lastKick = now
                                            SuctionActiveRecords[#SuctionActiveRecords + 1] = record
                                            started = started + 1
                                            active = active + 1
                                            if started >= startBudget or active >= 20 then
                                                return
                                            end
                                        end
                                    end
                                end
                            else
                                record.deathTime = now
                            end
                        end
                    end
                end
            end
        end
    end

    local function SpawnFootstepAsh(pos, velocity, amount)
        local em = GetPersistentAshEmitter()
        if not em then return end

        local horizontal = Vector(velocity.x, velocity.y, 0)
        local speed = horizontal:Length()
        local direction = speed > 1 and horizontal / speed or Vector(0, 0, 0)
        local count = math.Clamp(math.floor(amount * 0.35) + 3, 4, 10)

        for i = 1, count do
            local ash = em:Add(ashMat, pos + VectorRand() * math.Rand(2, 9) + Vector(0, 0, 2))
            if ash then
                local sideways = VectorRand()
                sideways.z = 0
                if sideways:LengthSqr() > 0 then sideways:Normalize() end
                local drift = math.Rand(16, 42)
                ash:SetVelocity(Vector(
                    sideways.x * drift + direction.x * math.Rand(8, 24),
                    sideways.y * drift + direction.y * math.Rand(8, 24),
                    math.Rand(36, 68)
                ))
                ash:SetDieTime(math.Rand(0.55, 0.95))
                ash:SetStartAlpha(math.Rand(170, 225))
                ash:SetEndAlpha(0)
                ash:SetStartSize(math.Rand(2.2, 3.8))
                ash:SetEndSize(math.Rand(0.6, 1.2))
                ash:SetRoll(math.Rand(0, 360))
                ash:SetRollDelta(math.Rand(-3, 3))
                ash:SetGravity(Vector(0, 0, -135))
                ash:SetAirResistance(14)
                local shade = math.random(42, 82)
                ash:SetColor(shade, shade, shade)
            end
        end
    end

    net.Receive("AshPistol_FootstepKick", function()
        local pos = net.ReadVector()
        local velocity = net.ReadVector()
        local amount = KickGroundAsh(pos, velocity)
        if amount > 0 then
            SpawnFootstepAsh(pos, velocity, amount)
        end
    end)

    net.Receive("AshPistol_DissolveEffect", function()
        local ent = net.ReadEntity()
        local duration = net.ReadFloat()
        local initialProgress = net.ReadFloat()

        StartClientBurnEffect(ent, duration, initialProgress, false)
    end)

    net.Receive("AshPistol_TransferRagdoll", function()
        local oldEnt = net.ReadEntity()
        local ragdoll = net.ReadEntity()

        if IsValid(oldEnt) and ActiveClientEffects[oldEnt] then
            ActiveClientEffects[oldEnt].transferred = true
        end
    end)

    net.Receive("AshPistol_StopEffect", function()
        local ent = net.ReadEntity()
        local state = ActiveClientEffects[ent]
        if state then
            EndEffect(ent, state, "server_stop")
        end
    end)

    local ActiveAshCloudVisuals = {}

    local function SpawnAshCloudIgnition(pos, radius, id)
        local emitter = GetPersistentAshEmitter()
        if emitter then
            for i = 1, 26 do
                local direction = VectorRand():GetNormalized()
                local spark = emitter:Add(emberMat, pos + direction * math.Rand(3, radius * 0.18))
                if spark then
                    spark:SetVelocity(direction * math.Rand(100, 285) + Vector(0, 0, math.Rand(35, 125)))
                    spark:SetDieTime(math.Rand(0.28, 0.62))
                    spark:SetStartAlpha(math.Rand(190, 245))
                    spark:SetEndAlpha(0)
                    spark:SetStartSize(math.Rand(1.5, 3.2))
                    spark:SetEndSize(0)
                    spark:SetColor(255, math.random(82, 155), math.random(22, 48))
                    spark:SetGravity(Vector(0, 0, -95))
                    spark:SetAirResistance(12)
                end
            end

            for i = 1, 9 do
                local smoke = emitter:Add(smokeMat, pos + VectorRand() * radius * 0.12)
                if smoke then
                    smoke:SetVelocity(VectorRand() * math.Rand(22, 65) + Vector(0, 0, math.Rand(28, 65)))
                    smoke:SetDieTime(math.Rand(0.75, 1.25))
                    smoke:SetStartAlpha(math.Rand(105, 145))
                    smoke:SetEndAlpha(0)
                    smoke:SetStartSize(math.Rand(13, 21))
                    smoke:SetEndSize(math.Rand(38, 60))
                    smoke:SetColor(64, 61, 57)
                    smoke:SetGravity(Vector(0, 0, 12))
                    smoke:SetAirResistance(26)
                end
            end
        end

        local light = DynamicLight(42000 + (id or 0))
        if light then
            light.pos = pos
            light.r = 255
            light.g = 104
            light.b = 30
            light.brightness = 4.2
            light.Decay = 1850
            light.Size = radius * 2.1
            light.DieTime = CurTime() + 0.22
        end
    end

    net.Receive("AshPistol_AshCloud", function()
        local id = net.ReadUInt(16)
        local pos = net.ReadVector()
        local radius = net.ReadUInt(8)
        local duration = math.Clamp(net.ReadFloat(), 0.1, 12)
        ActiveAshCloudVisuals[id] = {
            pos = pos,
            radius = radius,
            expires = RealTime() + duration,
            nextParticle = 0
        }
    end)

    net.Receive("AshPistol_AshCloudIgnite", function()
        local id = net.ReadUInt(16)
        local pos = net.ReadVector()
        local radius = net.ReadUInt(8)
        ActiveAshCloudVisuals[id] = nil
        SpawnAshCloudIgnition(pos, radius, id)
    end)

    hook.Add("Think", "AshPistol_AshCloudVisualThink", function()
        local now = RealTime()
        local emitter = nil
        local spawned = 0

        for id, cloud in pairs(ActiveAshCloudVisuals) do
            if now >= cloud.expires then
                ActiveAshCloudVisuals[id] = nil
            elseif now >= cloud.nextParticle and spawned < 12 then
                cloud.nextParticle = now + 0.19
                emitter = emitter or GetPersistentAshEmitter()
                if emitter then
                    local angle = math.Rand(0, math.pi * 2)
                    local offset = Vector(math.cos(angle), math.sin(angle), 0) * math.Rand(0, cloud.radius * 0.62)
                    local smoke = emitter:Add(smokeMat, cloud.pos + offset + Vector(0, 0, math.Rand(1, 14)))
                    if smoke then
                        smoke:SetVelocity(VectorRand() * 8 + Vector(0, 0, math.Rand(9, 20)))
                        smoke:SetDieTime(math.Rand(1.05, 1.7))
                        smoke:SetStartAlpha(math.Rand(28, 48))
                        smoke:SetEndAlpha(0)
                        smoke:SetStartSize(math.Rand(10, 16))
                        smoke:SetEndSize(math.Rand(27, 43))
                        smoke:SetColor(72, 70, 66)
                        smoke:SetGravity(Vector(0, 0, 5))
                        smoke:SetAirResistance(32)
                    end
                    spawned = spawned + 1

                    if math.random() > 0.68 then
                        local ember = emitter:Add(emberMat, cloud.pos + offset)
                        if ember then
                            ember:SetVelocity(VectorRand() * 16 + Vector(0, 0, math.Rand(12, 28)))
                            ember:SetDieTime(math.Rand(0.2, 0.42))
                            ember:SetStartAlpha(math.Rand(110, 175))
                            ember:SetEndAlpha(0)
                            ember:SetStartSize(math.Rand(0.8, 1.4))
                            ember:SetEndSize(0)
                            ember:SetColor(255, math.random(80, 135), 28)
                            ember:SetGravity(Vector(0, 0, -18))
                        end
                    end
                end
            end
        end
    end)

    net.Receive("AshPistol_MaterialHit", function()
        local pos = net.ReadVector()
        local normal = net.ReadVector()
        local reaction = net.ReadUInt(4)
        local emitter = GetPersistentAshEmitter()
        if not emitter then return end

        if normal:LengthSqr() < 0.01 then
            normal = Vector(0, 0, 1)
        else
            normal:Normalize()
        end

        local count = reaction == 7 and 8 or reaction == 6 and 7 or reaction == 8 and 6 or reaction == 3 and 4 or 5
        for i = 1, count do
            local direction = (normal * math.Rand(0.25, 0.85) + VectorRand() * 0.9):GetNormalized()
            local material = reaction == 7 and ashMat or emberMat
            local particle = emitter:Add(material, pos + normal * 1.5)
            if particle then
                local speed = reaction == 6 and math.Rand(105, 220) or reaction == 8 and math.Rand(75, 155) or math.Rand(35, 105)
                particle:SetVelocity(direction * speed + Vector(0, 0, reaction == 7 and math.Rand(12, 42) or math.Rand(0, 25)))
                particle:SetDieTime(reaction == 6 and math.Rand(0.16, 0.32) or reaction == 8 and math.Rand(0.2, 0.38) or math.Rand(0.25, 0.48))
                particle:SetStartAlpha(reaction == 7 and math.Rand(80, 120) or math.Rand(175, 235))
                particle:SetEndAlpha(0)
                particle:SetStartSize(reaction == 7 and math.Rand(2, 4) or math.Rand(1.1, 2.1))
                particle:SetEndSize(reaction == 7 and math.Rand(5, 10) or 0)
                if reaction == 6 then
                    particle:SetColor(255, math.random(205, 245), math.random(135, 195))
                elseif reaction == 8 then
                    particle:SetColor(175, 220, 255)
                elseif reaction == 7 then
                    particle:SetColor(155, 148, 133)
                elseif reaction == 3 then
                    particle:SetColor(255, math.random(105, 155), 35)
                elseif reaction == 4 then
                    particle:SetColor(255, math.random(75, 125), 38)
                else
                    particle:SetColor(255, math.random(125, 190), math.random(50, 90))
                end
                particle:SetGravity(Vector(0, 0, reaction == 7 and -22 or -75))
                particle:SetAirResistance(reaction == 6 and 18 or 28)
            end
        end

        if reaction == 3 then
            for i = 1, 2 do
                local smoke = emitter:Add(smokeMat, pos + normal * 2)
                if smoke then
                    smoke:SetVelocity(normal * math.Rand(12, 28) + Vector(0, 0, math.Rand(12, 25)))
                    smoke:SetDieTime(math.Rand(0.65, 1.0))
                    smoke:SetStartAlpha(math.Rand(85, 125))
                    smoke:SetEndAlpha(0)
                    smoke:SetStartSize(math.Rand(7, 11))
                    smoke:SetEndSize(math.Rand(19, 30))
                    smoke:SetColor(48, 45, 42)
                    smoke:SetGravity(Vector(0, 0, 8))
                    smoke:SetAirResistance(25)
                end
            end
        elseif reaction == 4 then
            local smoke = emitter:Add(smokeMat, pos + normal * 2)
            if smoke then
                smoke:SetVelocity(normal * 12 + Vector(0, 0, 13))
                smoke:SetDieTime(0.75)
                smoke:SetStartAlpha(72)
                smoke:SetEndAlpha(0)
                smoke:SetStartSize(6)
                smoke:SetEndSize(22)
                smoke:SetColor(72, 55, 50)
                smoke:SetGravity(Vector(0, 0, 7))
                smoke:SetAirResistance(24)
            end
        end
    end)

    local StreamEmitter = nil
    local StreamAccum = 0
    local StreamAshAccum = 0
    local StreamSmokeAccum = 0
    local StreamLastUpdate = RealTime()
    local StreamFiringUntil = 0
    local StreamAimVector = nil
    local StreamServerRange = 280
    local StreamHazeData = nil
    local StreamImpactLast = 0
    local StreamNozzleContactLast = 0
    local CachedMuzzlePosition = nil
    local CachedMuzzleDirection = nil
    local CachedMuzzleViewModel = nil
    local CachedMuzzleAttachmentID = nil
    local CachedMuzzleTime = 0
    local CachedMuzzleFrame = -1
    local LastStreamWeapon = nil
    local SuctionWindData = nil
    local SuctionWindIntensity = 0
    local SuctionWindReach = 0

    function SWEP:DrawAshHeatIndicator(pos, direction)
        if not pos or not direction or direction:LengthSqr() < 0.01 then return end

        local intensity = math.Clamp((self:GetAshVisualHeat() - 12) / 88, 0, 1)
        if intensity <= 0.005 then return end

        local forward = direction:GetNormalized()
        local glowPos = pos - forward * 1.8
        local glowSize = 5 + intensity * 12
        local glowAlpha = math.floor(20 + intensity * 54)

        render.SetMaterial(fireGlowMat)
        render.DrawSprite(glowPos, glowSize * 2.2, glowSize * 2.2, Color(255, 54, 18, glowAlpha))

        render.SetMaterial(emberMat)
        render.DrawSprite(glowPos, glowSize, glowSize, Color(255, 106, 34, math.floor(glowAlpha * 0.72)))
        render.DrawSprite(glowPos, glowSize * 0.34, glowSize * 0.34, Color(255, 208, 126, math.floor(glowAlpha * 0.88)))
    end

    hook.Add("PostDrawTranslucentRenderables", "AshPistol_FirstPersonHeatIndicator", function(bDrawingDepth, bDrawingSkybox)
        if bDrawingDepth or bDrawingSkybox then return end

        local ply = LocalPlayer()
        if not IsValid(ply) or not ply:Alive() or ply:ShouldDrawLocalPlayer() then return end

        local weapon = ply:GetActiveWeapon()
        if not IsValid(weapon) or weapon:GetClass() ~= "weapon_ash_pistol" then return end
        if not CachedMuzzlePosition or not CachedMuzzleDirection
            or CachedMuzzleViewModel ~= ply:GetViewModel()
            or RealTime() - CachedMuzzleTime > 0.06 then return end

        weapon:DrawAshHeatIndicator(CachedMuzzlePosition, CachedMuzzleDirection)
    end)

    local function SpawnStreamImpactPuff(pos, normal)
        local now = RealTime()
        if now - StreamImpactLast < 0.075 then return end
        StreamImpactLast = now

        local em = GetPersistentAshEmitter()
        if not em then return end

        local smoke = em:Add(smokeMat, pos + normal * 2)
        if smoke then
            smoke:SetVelocity(normal * math.Rand(18, 34) + Vector(0, 0, math.Rand(5, 18)))
            smoke:SetDieTime(math.Rand(0.7, 1.15))
            smoke:SetStartAlpha(math.Rand(90, 135))
            smoke:SetEndAlpha(0)
            smoke:SetStartSize(math.Rand(5, 8))
            smoke:SetEndSize(math.Rand(18, 26))
            smoke:SetRoll(math.Rand(0, 360))
            smoke:SetRollDelta(math.Rand(-2, 2))
            local shade = math.random(82, 115)
            smoke:SetColor(shade, shade, shade)
            smoke:SetGravity(Vector(0, 0, 12))
            smoke:SetAirResistance(28)
        end

        for i = 1, 3 do
            local spark = em:Add(emberMat, pos + normal * math.Rand(1, 4))
            if spark then
                local direction = (normal + VectorRand() * 0.75):GetNormalized()
                spark:SetVelocity(direction * math.Rand(45, 105))
                spark:SetDieTime(math.Rand(0.18, 0.38))
                spark:SetStartAlpha(math.Rand(190, 255))
                spark:SetEndAlpha(0)
                spark:SetStartSize(math.Rand(1, 2))
                spark:SetEndSize(0)
                spark:SetColor(255, math.random(75, 145), math.random(15, 40))
                spark:SetGravity(Vector(0, 0, -55))
                spark:SetAirResistance(22)
            end
        end
    end

    net.Receive("AshPistol_FireStream", function()
        StreamAimVector = net.ReadVector()
        StreamServerRange = math.Clamp(net.ReadFloat(), 0, 280)
        local hit = net.ReadBool()
        if hit then
            local hitPos = net.ReadVector()
            local hitNormal = net.ReadVector()
            SpawnStreamImpactPuff(hitPos, hitNormal)
        end
        StreamFiringUntil = RealTime() + 0.2
    end)

    local function FindViewModelMuzzleAttachment(vm)
        local preferred = {
            "muzzle",
            "muzzle_flash",
            "muzzleflash",
            "muzzleflash1"
        }

        for _, attachmentName in ipairs(preferred) do
            local attachmentId = vm:LookupAttachment(attachmentName)
            if attachmentId and attachmentId > 0 then
                local attachment = vm:GetAttachment(attachmentId)
                if attachment and attachment.Pos then
                    return attachment, attachmentId
                end
            end
        end

        local attachments = vm:GetAttachments()
        if attachments then
            for _, info in pairs(attachments) do
                local name = string.lower(info.name or "")
                if string.find(name, "muzzle", 1, true) or string.find(name, "flash", 1, true) then
                    local attachmentId = info.id
                    if attachmentId and attachmentId > 0 then
                        local attachment = vm:GetAttachment(attachmentId)
                        if attachment and attachment.Pos then
                            return attachment, attachmentId
                        end
                    end
                end
            end
        end

        return nil
    end

    hook.Add("PreDrawViewModel", "AshPistol_HeatTintViewModel", function(vm, ply, weapon)
        if not IsValid(ply) or ply ~= LocalPlayer() or not IsValid(vm) then return end
        if not IsValid(weapon) or weapon:GetClass() ~= "weapon_ash_pistol" then return end

        local heat = weapon:GetAshVisualHeat()
        local amount = math.Clamp((heat - 5) / 95, 0, 1)
        amount = amount * amount * (3 - 2 * amount)
        local green = Lerp(amount, 1, 0.28)
        local blue = Lerp(amount, 1, 0.16)
        render.SetColorModulation(1, green, blue)
    end)

    hook.Add("PostDrawViewModel", "AshPistol_ResetHeatTint", function()
        render.SetColorModulation(1, 1, 1)
    end)

    hook.Add("PostDrawViewModel", "AshPistol_CacheWorldMuzzle", function(vm, ply, weapon)
        if not IsValid(ply) or ply ~= LocalPlayer() or not IsValid(vm) then return end
        if not IsValid(weapon) or weapon:GetClass() ~= "weapon_ash_pistol" then
            CachedMuzzleViewModel = nil
            CachedMuzzlePosition = nil
            CachedMuzzleDirection = nil
            CachedMuzzleAttachmentID = nil
            CachedMuzzleTime = 0
            CachedMuzzleFrame = -1
            return
        end

        local attachment, attachmentId = FindViewModelMuzzleAttachment(vm)
        if not attachment or not attachment.Pos then
            CachedMuzzlePosition = nil
            CachedMuzzleDirection = nil
            CachedMuzzleViewModel = nil
            CachedMuzzleAttachmentID = nil
            CachedMuzzleTime = 0
            CachedMuzzleFrame = -1
            return
        end

        local view = render.GetViewSetup()
        if not view then
            CachedMuzzlePosition = nil
            CachedMuzzleDirection = nil
            CachedMuzzleViewModel = nil
            CachedMuzzleTime = 0
            CachedMuzzleFrame = -1
            return
        end

        local viewOrigin = view.origin or ply:EyePos()
        local viewAngles = view.angles or ply:EyeAngles()
        local viewmodelFov = tonumber(view.fovviewmodel_unscaled or view.fovviewmodel) or 54
        local worldFov = tonumber(view.fov_unscaled or view.fov or ply:GetFOV()) or 90
        if viewmodelFov <= 0 then viewmodelFov = 54 end
        if worldFov <= 0 then worldFov = 90 end

        local viewmodelTangent = math.tan(math.rad(viewmodelFov) * 0.5)
        local worldTangent = math.tan(math.rad(worldFov) * 0.5)

        if viewmodelTangent <= 0 or worldTangent <= 0 then return end

        local offset = attachment.Pos - viewOrigin
        local forward = viewAngles:Forward()
        local right = viewAngles:Right()
        local up = viewAngles:Up()
        local ratio = viewmodelTangent / worldTangent

        CachedMuzzlePosition = viewOrigin
            + forward * offset:Dot(forward)
            + right * (offset:Dot(right) * ratio)
            + up * (offset:Dot(up) * ratio)

        local muzzleDirection = attachment.Ang and attachment.Ang:Forward() or forward
        if muzzleDirection:LengthSqr() > 0.001 then
            muzzleDirection:Normalize()
            CachedMuzzleDirection = muzzleDirection
        else
            CachedMuzzleDirection = forward
        end

        CachedMuzzleViewModel = vm
        CachedMuzzleAttachmentID = attachmentId
        CachedMuzzleTime = RealTime()
        CachedMuzzleFrame = FrameNumber()
    end)

    local function GetMuzzlePosition(ply)
        local eyePos = ply:EyePos()
        local vm = ply:GetViewModel()

        if IsValid(vm) and not ply:ShouldDrawLocalPlayer() then
            if CachedMuzzleViewModel == vm and CachedMuzzlePosition and RealTime() - CachedMuzzleTime <= 0.04 then
                return CachedMuzzlePosition
            end

            local pos, ang = vm:GetBonePosition(0)
            if pos and ang then
                local muzzlePos = pos + ang:Forward() * -6 + ang:Right() * 3.5 + ang:Up() * 20
                local distanceSqr = muzzlePos:DistToSqr(eyePos)
                if distanceSqr > 4 and distanceSqr < 10000 then
                    return muzzlePos
                end
            end
        end

        local handId = ply:LookupAttachment("anim_attachment_rh")
        if handId and handId > 0 then
            local hand = ply:GetAttachment(handId)
            if hand and hand.Pos and hand.Ang then
                return hand.Pos
                    + hand.Ang:Forward() * 28
                    + hand.Ang:Right() * 0.3
                    + hand.Ang:Up() * 4.5
            end
        end

        local aim = ply:EyeAngles()
        return eyePos + aim:Forward() * 26 + aim:Right() * 7 - aim:Up() * 5
    end

    local function GetNozzleLightPosition(ply, fallback)
        local vm = ply:GetViewModel()
        if IsValid(vm) and not ply:ShouldDrawLocalPlayer() then
            if CachedMuzzleViewModel == vm and CachedMuzzlePosition and RealTime() - CachedMuzzleTime <= 0.04 then
                return CachedMuzzlePosition
            end
            return nil
        end
        return fallback
    end

    local function GetClearMuzzlePosition(ply, weapon, muzzlePos, direction)
        direction = direction:GetNormalized()
        local filter = {ply, weapon}
        local radius = 2.4
        local mins = Vector(-radius, -radius, -radius)
        local maxs = Vector(radius, radius, radius)

        local function IsClearOrigin(candidate)
            local probe = util.TraceHull({
                start = candidate,
                endpos = candidate + direction * 0.1,
                mins = mins,
                maxs = maxs,
                filter = filter,
                mask = MASK_SOLID
            })

            return not probe.StartSolid and not probe.AllSolid
        end

        local eyePos = ply:EyePos()
        local eyeToMuzzle = muzzlePos - eyePos

        if eyeToMuzzle:LengthSqr() > 1 then
            local eyeRay = util.TraceHull({
                start = eyePos,
                endpos = muzzlePos,
                mins = Vector(-1, -1, -1),
                maxs = Vector(1, 1, 1),
                filter = filter,
                mask = MASK_SOLID
            })

            if eyeRay.Hit and not eyeRay.StartSolid and not eyeRay.AllSolid then
                local towardMuzzle = eyeToMuzzle:GetNormalized()
                for padding = 2, 22, 2 do
                    local candidate = eyeRay.HitPos - towardMuzzle * padding
                    if IsClearOrigin(candidate) then
                        return candidate
                    end
                end
            end
        end

        if IsClearOrigin(muzzlePos) then
            return muzzlePos
        end

        for offset = 2, 72, 2 do
            local candidate = muzzlePos - direction * offset
            if IsClearOrigin(candidate) then
                return candidate
            end
        end

        for offset = 0, 48, 2 do
            local candidate = eyePos - direction * offset
            if IsClearOrigin(candidate) then
                return candidate
            end
        end

        return eyePos
    end

    local function GetEffectPathPoint(path, distance)
        distance = math.Clamp(tonumber(distance) or 0, 0, math.max(path.length or 0, 0))
        return path.pos + path.direction * distance
    end

    local function GetEffectPathDirection(path, distance)
        return path.direction
    end

    local function BuildEffectPath(startPos, direction, maxLength, ply, weapon, effectRadius)
        direction = direction:GetNormalized()
        local radius = math.max(tonumber(effectRadius) or 1.5, 0.5)
        local mins = Vector(-radius, -radius, -radius)
        local maxs = Vector(radius, radius, radius)
        local filter = {ply, weapon}

        local pathData = {
            pos = startPos,
            direction = direction,
            length = maxLength,
            surfaceHit = false,
            hitPos = nil,
            hitNormal = nil,
            hitDistance = maxLength
        }

        if maxLength <= 0 then
            pathData.length = 0
            return pathData
        end

        local trace = util.TraceHull({
            start = startPos,
            endpos = startPos + direction * maxLength,
            mins = mins,
            maxs = maxs,
            filter = filter,
            mask = MASK_SOLID
        })

        if trace.StartSolid or trace.AllSolid then
            local recovered = false

            for offset = 2, 64, 2 do
                local candidate = startPos - direction * offset
                local probe = util.TraceHull({
                    start = candidate,
                    endpos = candidate + direction * 0.1,
                    mins = mins,
                    maxs = maxs,
                    filter = filter,
                    mask = MASK_SOLID
                })

                if not probe.StartSolid and not probe.AllSolid then
                    startPos = candidate
                    pathData.pos = candidate
                    trace = util.TraceHull({
                        start = candidate,
                        endpos = candidate + direction * maxLength,
                        mins = mins,
                        maxs = maxs,
                        filter = filter,
                        mask = MASK_SOLID
                    })
                    recovered = not trace.StartSolid and not trace.AllSolid
                    if recovered then break end
                end
            end

            if not recovered then
                pathData.length = 0
                return pathData
            end
        end

        if trace.Hit then
            local hitDistance = math.Clamp(startPos:Distance(trace.HitPos), 0, maxLength)
            local hitNormal = trace.HitNormal or -direction
            if hitNormal:LengthSqr() > 0.001 then
                hitNormal:Normalize()
            else
                hitNormal = -direction
            end

            pathData.surfaceHit = true
            pathData.hitPos = trace.HitPos
            pathData.hitNormal = hitNormal
            pathData.hitDistance = hitDistance
            pathData.length = math.Clamp(hitDistance - math.min(1.25, hitDistance * 0.12), 0, maxLength)
        end

        return pathData
    end

    local function StopNozzleHeatPCF(weapon, removeAll)
        if not IsValid(weapon) then return end

        local effect = weapon.AshNozzleHeatPCF
        if effect then
            pcall(function()
                if effect:IsValid() then
                    effect:StopEmission(false, removeAll and true or false, false)
                end
            end)
        end

        weapon.AshNozzleHeatPCF = nil
        weapon.AshNozzleHeatPCFViewModel = nil
        weapon.AshNozzleHeatPCFAttachment = nil
    end

    local function UpdateNozzleHeatPCF(weapon, viewModel, attachmentId, heatRatio)
        if not AshNozzleHeatPCFReady then
            StopNozzleHeatPCF(weapon, false)
            return
        end

        if heatRatio < 0.44 or not IsValid(viewModel) or not attachmentId or attachmentId <= 0 then
            StopNozzleHeatPCF(weapon, false)
            return
        end

        if heatRatio < 0.62 then return end

        local current = weapon.AshNozzleHeatPCF
        local valid = false
        if current then
            pcall(function()
                valid = current:IsValid()
            end)
        end

        if valid and weapon.AshNozzleHeatPCFViewModel == viewModel
            and weapon.AshNozzleHeatPCFAttachment == attachmentId then
            return
        end

        StopNozzleHeatPCF(weapon, true)

        local ok, effect = pcall(function()
            return CreateParticleSystem(viewModel, "ash_pistol_nozzle_heat", PATTACH_POINT_FOLLOW, attachmentId)
        end)

        if ok and effect then
            local attached = pcall(function()
                if effect:IsValid() then
                    effect:SetIsViewModelEffect(true)
                end
            end)

            if attached then
                weapon.AshNozzleHeatPCF = effect
                weapon.AshNozzleHeatPCFViewModel = viewModel
                weapon.AshNozzleHeatPCFAttachment = attachmentId
            end
        end
    end

    local function StopSuctionWindPCF(weapon, removeAll)
        if not IsValid(weapon) then return end

        local effect = weapon.AshSuctionWindPCF
        if effect then
            pcall(function()
                if effect:IsValid() then
                    effect:StopEmission(false, removeAll and true or false, false)
                end
            end)
        end

        weapon.AshSuctionWindPCF = nil
        weapon.AshSuctionWindPCFViewModel = nil
        weapon.AshSuctionWindPCFAttachment = nil
    end

    local function UpdateSuctionWindPCF(weapon, viewModel, attachmentId, data)
        if not AshSuctionWindPCFReady or not data or data.intensity < 0.12
            or data.length < 8 or not data.pos or not data.direction
            or not IsValid(viewModel) or not attachmentId or attachmentId <= 0 then
            StopSuctionWindPCF(weapon, false)
            return
        end

        local direction = data.direction:GetNormalized()
        local endPosition = data.pos + direction * math.Clamp(data.length, 8, 105)
        local flowForward = -direction
        local flowAngle = flowForward:Angle()
        local current = weapon.AshSuctionWindPCF
        local valid = false

        if current then
            pcall(function()
                valid = current:IsValid()
            end)
        end

        if not valid or weapon.AshSuctionWindPCFViewModel ~= viewModel
            or weapon.AshSuctionWindPCFAttachment ~= attachmentId then
            StopSuctionWindPCF(weapon, true)

            local ok, effect = pcall(function()
                return CreateParticleSystem(viewModel, "ash_pistol_suction_wind", PATTACH_POINT_FOLLOW, attachmentId)
            end)

            if not ok or not effect then return end

            local attached = pcall(function()
                if effect:IsValid() then
                    effect:SetIsViewModelEffect(true)
                end
            end)

            if not attached then
                pcall(function()
                    effect:StopEmission(false, true, false)
                end)
                return
            end

            weapon.AshSuctionWindPCF = effect
            weapon.AshSuctionWindPCFViewModel = viewModel
            weapon.AshSuctionWindPCFAttachment = attachmentId
            current = effect
        end

        pcall(function()
            if current:IsValid() then
                current:SetControlPoint(1, endPosition)
                current:SetControlPointOrientation(1, flowForward, flowAngle:Right(), flowAngle:Up())
                current:SetSortOrigin(data.pos)
            end
        end)
    end

    local function SpawnNozzleHeatParticles(pos, direction, ply, heatRatio)
        local emitter = GetPersistentAshEmitter()
        if not emitter then return end

        local forward = direction:GetNormalized()
        local orientation = forward:Angle()
        local right = orientation:Right()
        local up = orientation:Up()
        local count = heatRatio > 0.78 and 2 or 1

        for i = 1, count do
            local spawnPos = pos - forward * math.Rand(1, 3)
                + right * math.Rand(-0.8, 0.8)
                + up * math.Rand(-0.8, 0.8)
            local material = math.random() > 0.38 and emberMat or fireGlowMat
            local particle = emitter:Add(material, spawnPos)
            if particle then
                particle:SetVelocity(
                    up * math.Rand(8, 19)
                    - forward * math.Rand(1, 6)
                    + VectorRand() * math.Rand(0.4, 1.8)
                    + ply:GetVelocity() * 0.035
                )
                particle:SetDieTime(math.Rand(0.28, 0.52))
                particle:SetStartAlpha(math.Rand(165, 225))
                particle:SetEndAlpha(0)
                particle:SetStartSize(math.Rand(1.35, 2.5) * (0.7 + heatRatio * 0.45))
                particle:SetEndSize(math.Rand(0.1, 0.45))
                particle:SetRoll(math.Rand(0, 360))
                particle:SetRollDelta(math.Rand(-1.1, 1.1))
                particle:SetColor(255, math.random(92, 154), math.random(24, 58))
                particle:SetGravity(Vector(0, 0, 3))
                particle:SetAirResistance(12)
            end
        end
    end

    local function SpawnReloadSteam(emitter, position, direction, ply, count)
        if not emitter then return end

        for i = 1, count do
            local steam = emitter:Add(smokeMat, position + direction * -math.Rand(1, 4) + VectorRand() * 2)
            if steam then
                steam:SetVelocity(
                    direction * -math.Rand(8, 18)
                    + Vector(0, 0, math.Rand(10, 19))
                    + ply:GetVelocity() * 0.06
                    + VectorRand() * 4
                )
                steam:SetDieTime(math.Rand(0.65, 1.0))
                steam:SetStartAlpha(math.Rand(55, 85))
                steam:SetEndAlpha(0)
                steam:SetStartSize(math.Rand(3, 5))
                steam:SetEndSize(math.Rand(17, 26))
                steam:SetRoll(math.Rand(0, 360))
                steam:SetRollDelta(math.Rand(-1.5, 1.5))
                steam:SetColor(174, 166, 151)
                steam:SetGravity(Vector(0, 0, -4))
                steam:SetAirResistance(24)
            end
        end
    end

    hook.Add("Think", "AshPistol_FlamethrowerStream", function()
        local ply = LocalPlayer()
        if not IsValid(ply) or not ply:Alive() then
            if IsValid(LastStreamWeapon) then
                LastStreamWeapon:StopFlameSound()
                LastStreamWeapon:StopSuctionSound()
                StopNozzleHeatPCF(LastStreamWeapon, true)
                StopSuctionWindPCF(LastStreamWeapon, true)
            end
            LastStreamWeapon = nil
            StreamFiringUntil = 0
            StreamAimVector = nil
            StreamServerRange = 280
            StreamHazeData = nil
            SuctionWindData = nil
            SuctionWindIntensity = 0
            SuctionWindReach = 0
            StreamAccum = 0
            StreamAshAccum = 0
            StreamSmokeAccum = 0
            CachedMuzzlePosition = nil
            CachedMuzzleDirection = nil
            CachedMuzzleViewModel = nil
            CachedMuzzleTime = 0
            CachedMuzzleFrame = -1
            ResetSuction()
            if StreamEmitter then
                StreamEmitter:Finish()
                StreamEmitter = nil
            end
            StreamLastUpdate = RealTime()
            return
        end

        local wep = ply:GetActiveWeapon()
        if not IsValid(wep) or wep:GetClass() ~= "weapon_ash_pistol" then
            if IsValid(LastStreamWeapon) then
                LastStreamWeapon:StopFlameSound()
                LastStreamWeapon:StopSuctionSound()
                StopNozzleHeatPCF(LastStreamWeapon, true)
            end
            LastStreamWeapon = nil
            StreamFiringUntil = 0
            StreamAimVector = nil
            StreamServerRange = 280
            StreamHazeData = nil
            SuctionWindData = nil
            SuctionWindIntensity = 0
            SuctionWindReach = 0
            StreamAccum = 0
            StreamAshAccum = 0
            StreamSmokeAccum = 0
            CachedMuzzlePosition = nil
            CachedMuzzleDirection = nil
            CachedMuzzleViewModel = nil
            CachedMuzzleTime = 0
            CachedMuzzleFrame = -1
            ResetSuction()
            if StreamEmitter then
                StreamEmitter:Finish()
                StreamEmitter = nil
            end
            StreamLastUpdate = RealTime()
            return
        end

        if LastStreamWeapon ~= wep then
            if IsValid(LastStreamWeapon) then
                LastStreamWeapon:StopFlameSound()
                LastStreamWeapon:StopSuctionSound()
                StopNozzleHeatPCF(LastStreamWeapon, true)
            end
            LastStreamWeapon = wep
        end

        local nowRT = RealTime()
        local dt = nowRT - StreamLastUpdate
        StreamLastUpdate = nowRT
        if dt < 0 then dt = 0 end
        if dt > 0.1 then dt = 0.1 end

        local inputMode = wep:UpdateAshInputMode()
        local isReloading = wep.AshReloadingUntil and CurTime() < wep.AshReloadingUntil or false
        local isFiring = not isReloading and StreamFiringUntil > nowRT and inputMode == "fire"
        local isSuctionHeld = not isReloading and ply:KeyDown(IN_ATTACK2) and inputMode == "suction"
        local isSucking = isSuctionHeld and GetSuctionAmmoRoom(ply, wep) > 0

        local aimVec = (isFiring and StreamAimVector) or ply:GetAimVector()
        local rawMuzzlePos = GetMuzzlePosition(ply)
        local muzzlePos = GetClearMuzzlePosition(ply, wep, rawMuzzlePos, aimVec)
        local nozzleLightPos = GetNozzleLightPosition(ply, rawMuzzlePos)
        local reloadProgress = isReloading
            and math.Clamp((CurTime() - (wep.AshReloadStartedAt or CurTime())) / math.max(wep.AshReloadDuration or 4.15, 0.1), 0, 1)
            or 0
        local reloadFill = isReloading
            and AshReloadEase((reloadProgress - 0.34) / 0.12) * (1 - AshReloadEase((reloadProgress - 0.68) / 0.1))
            or 0

        if isReloading then
            local reloadEmitter = wep.AshReloadEmitter
            if not reloadEmitter then
                reloadEmitter = ParticleEmitter(muzzlePos, false)
                wep.AshReloadEmitter = reloadEmitter
            end

            if reloadEmitter then
                reloadEmitter:SetPos(muzzlePos)

                if reloadProgress >= 0.18 and (wep.AshReloadSoundStage or 0) < 1 then
                    wep:EmitSound("buttons/lever7.wav", 55, 96, 0.42)
                    wep.AshReloadSoundStage = 1
                end

                if reloadProgress >= 0.39 and (wep.AshReloadSoundStage or 0) < 2 then
                    wep:EmitSound("ambient/machines/steamrelease1.wav", 54, 105, 0.32)
                    wep.AshReloadSoundStage = 2
                end

                if reloadProgress >= 0.72 and (wep.AshReloadSoundStage or 0) < 3 then
                    wep:EmitSound("buttons/lever8.wav", 55, 108, 0.42)
                    wep.AshReloadSoundStage = 3
                end

                if reloadProgress >= 0.23 and not wep.AshReloadVented then
                    SpawnReloadSteam(reloadEmitter, muzzlePos, aimVec, ply, 4)
                    wep.AshReloadVented = true
                end

                if reloadFill > 0.05 and nowRT >= (wep.AshReloadNextParticle or 0) then
                    wep.AshReloadNextParticle = nowRT + 0.026
                    local startPos = muzzlePos + VectorRand() * math.Rand(7, 14) + aimVec * math.Rand(-2, 4)
                    local inward = muzzlePos - startPos
                    if inward:LengthSqr() < 0.001 then inward = -aimVec end
                    inward:Normalize()

                    local tangent = aimVec:Cross(inward)
                    if tangent:LengthSqr() > 0.001 then
                        tangent:Normalize()
                    else
                        tangent = Vector(0, 0, 1)
                    end

                    local mote = reloadEmitter:Add(emberMat, startPos)
                    if mote then
                        mote:SetVelocity(
                            inward * math.Rand(26, 42)
                            + tangent * math.Rand(-10, 10)
                            + Vector(0, 0, math.Rand(-2, 5))
                            + ply:GetVelocity() * 0.08
                        )
                        mote:SetDieTime(math.Rand(0.28, 0.46))
                        mote:SetStartAlpha(math.Rand(170, 225))
                        mote:SetEndAlpha(0)
                        mote:SetStartSize(math.Rand(1.7, 2.5))
                        mote:SetEndSize(0.1)
                        mote:SetRoll(math.Rand(0, 360))
                        mote:SetRollDelta(math.Rand(-3, 3))
                        mote:SetColor(255, math.random(125, 175), math.random(42, 72))
                        mote:SetGravity(Vector(0, 0, 0))
                        mote:SetAirResistance(16)
                    end
                end

                if reloadProgress >= 0.74 and not wep.AshReloadSealed then
                    SpawnReloadSteam(reloadEmitter, muzzlePos, aimVec, ply, 5)
                    wep.AshReloadSealed = true
                end
            end
        elseif wep.AshReloadEmitter then
            wep.AshReloadEmitter:Finish()
            wep.AshReloadEmitter = nil
            wep.AshReloadSoundStage = nil
        end

        local nozzleHeat = wep:GetAshVisualHeat()
        local heatRatio = math.Clamp((nozzleHeat - 30) / 70, 0, 1)
        heatRatio = heatRatio * heatRatio * (3 - 2 * heatRatio)

        local viewModel = ply:GetViewModel()
        local nozzleAttachmentId = CachedMuzzleViewModel == viewModel and CachedMuzzleAttachmentID or nil
        UpdateNozzleHeatPCF(wep, viewModel, nozzleAttachmentId, heatRatio)

        if heatRatio > 0.16 and nowRT >= (wep.AshHeatParticleNext or 0) then
            wep.AshHeatParticleNext = nowRT + Lerp(heatRatio, 0.24, 0.075)
            SpawnNozzleHeatParticles(muzzlePos, aimVec, ply, heatRatio)
        end

        local reloadGlow = reloadFill * (0.32 + math.sin(nowRT * 9) * 0.12)
        local lightTarget = math.max(isFiring and 1 or isSuctionHeld and 0.78 or heatRatio * 0.22, reloadGlow)
        local lightCurrent = wep.AshNozzleLight or 0
        local lightSpeed = lightTarget > lightCurrent and 22 or 12
        wep.AshNozzleLight = Lerp(1 - math.exp(-dt * lightSpeed), lightCurrent, lightTarget)

        if nozzleLightPos and wep.AshNozzleLight > 0.015 then
            local nozzleLight = DynamicLight(ply:EntIndex() + 4096)
            if nozzleLight then
                nozzleLight.pos = nozzleLightPos
                nozzleLight.r = isSuctionHeld and 180 or 255
                nozzleLight.g = isSuctionHeld and 222 or (isFiring and 126 or reloadFill > 0.01 and 164 or 82)
                nozzleLight.b = isSuctionHeld and 255 or (isFiring and 42 or reloadFill > 0.01 and 54 or 24)
                nozzleLight.brightness = wep.AshNozzleLight * (isFiring and 2.25 or isSuctionHeld and 1.55 or reloadFill > 0.01 and 1.1 or 0.55)
                nozzleLight.Decay = 1250
                nozzleLight.Size = (isFiring and 190 or isSuctionHeld and 165 or reloadFill > 0.01 and 112 or 56 + heatRatio * 48) * math.max(wep.AshNozzleLight, 0.2)
                nozzleLight.DieTime = CurTime() + 0.075
            end
        end

        if heatRatio > 0.04 and nowRT >= (wep.AshSteamNext or 0) then
            wep.AshSteamNext = nowRT + Lerp(heatRatio, 0.36, 0.14)
            local steamEmitter = GetPersistentAshEmitter()
            if steamEmitter then
                local steam = steamEmitter:Add(smokeMat, muzzlePos - aimVec * math.Rand(2, 7) + VectorRand() * 1.5)
                if steam then
                    steam:SetVelocity(
                        aimVec * -math.Rand(5, 15)
                        + Vector(0, 0, math.Rand(15, 26))
                        + ply:GetVelocity() * 0.06
                        + VectorRand() * 3
                    )
                    steam:SetDieTime(math.Rand(1.05, 1.5))
                    steam:SetStartAlpha(math.Rand(32, 48) * heatRatio)
                    steam:SetEndAlpha(0)
                    steam:SetStartSize(math.Rand(6, 9) + heatRatio * 4)
                    steam:SetEndSize(math.Rand(24, 36) + heatRatio * 9)
                    local soot = math.floor(heatRatio * 24)
                    steam:SetColor(166 - soot, 168 - soot, 169 - soot)
                    steam:SetGravity(Vector(0, 0, 10))
                    steam:SetAirResistance(25)
                end
            end
        end

        local firePath = isFiring and BuildEffectPath(muzzlePos, aimVec, math.min(StreamServerRange, 210), ply, wep, 1.6) or nil
        local fireLength = firePath and firePath.length or 0
        local suctionPath = isSucking and BuildEffectPath(muzzlePos, aimVec, 105, ply, wep, 2.0) or nil
        local suctionLength = suctionPath and suctionPath.length or 0

        local windTarget = isSucking and (suctionLength > 0.05 or (suctionPath and suctionPath.surfaceHit)) and 1 or 0
        local windRate = windTarget > SuctionWindIntensity and 4.8 or 2.4
        SuctionWindIntensity = math.Approach(SuctionWindIntensity, windTarget, dt * windRate)

        if windTarget > 0 then
            SuctionWindReach = math.min(SuctionWindReach, suctionLength)
            SuctionWindReach = math.Approach(SuctionWindReach, suctionLength, dt * 150)
        end

        local windLength = math.Clamp(SuctionWindReach, 0, 105)
        local windPath = suctionPath or SuctionWindData
        if windTarget > 0 or SuctionWindIntensity > 0.01 then
            local visibleLength = windTarget > 0
                and math.min(windLength, windPath and windPath.length or windLength)
                or math.min(windPath and windPath.length or windLength, 105)

            SuctionWindData = {
                pos = muzzlePos,
                direction = aimVec,
                length = visibleLength,
                surfaceHit = windTarget > 0 and windPath and windPath.surfaceHit or false,
                hitPos = windTarget > 0 and windPath and windPath.hitPos or nil,
                hitNormal = windTarget > 0 and windPath and windPath.hitNormal or nil,
                hitDistance = windTarget > 0 and windPath and windPath.hitDistance or nil,
                intensity = SuctionWindIntensity,
                untilTime = nowRT + 0.16
            }
        else
            SuctionWindData = nil
            SuctionWindReach = 0
        end

        UpdateSuctionWindPCF(wep, viewModel, nozzleAttachmentId, SuctionWindData)

        if not isFiring and not isSuctionHeld then
            StreamAimVector = nil
            StreamHazeData = nil
            StreamAshAccum = 0
            StreamSmokeAccum = 0
            wep:StopFlameSound()
            wep:StopSuctionSound()
            ResetSuction()
            if StreamEmitter then
                StreamEmitter:Finish()
                StreamEmitter = nil
            end
            return
        end

        if isSucking then
            if suctionLength > 0.05 then
                SuckGroundAsh(ply, muzzlePos, aimVec, dt, wep)
            end
            wep:StartSuctionSound()
        else
            wep:StopSuctionSound()
            ResetSuction()
        end

        if not isFiring then
            StreamAimVector = nil
            StreamHazeData = nil
            StreamAshAccum = 0
            StreamSmokeAccum = 0
            wep:StopFlameSound()
            if StreamEmitter then
                StreamEmitter:Finish()
                StreamEmitter = nil
            end
            return
        end

        local throttle = GetGlobalThrottle()

        if firePath and firePath.surfaceHit and firePath.hitPos and firePath.hitDistance <= 55 then
            SpawnStreamImpactPuff(firePath.hitPos, firePath.hitNormal)
            local impactLight = DynamicLight(ply:EntIndex() + 2064)
            if impactLight then
                impactLight.pos = firePath.hitPos + firePath.hitNormal * 2
                impactLight.r = 255
                impactLight.g = 116
                impactLight.b = 34
                impactLight.brightness = 0.9 * throttle
                impactLight.Decay = 1750
                impactLight.Size = 120
                impactLight.DieTime = CurTime() + 0.08
            end
        end

        if fireLength <= 0.05 then
            if firePath and firePath.surfaceHit then
                wep:StartFlameSound()

                if not StreamEmitter then
                    StreamEmitter = ParticleEmitter(muzzlePos, false)
                else
                    StreamEmitter:SetPos(muzzlePos)
                end

                if nowRT - StreamNozzleContactLast >= 0.045 then
                    StreamNozzleContactLast = nowRT
                    local contactFlame = StreamEmitter:Add(flameMats[math.random(1, #flameMats)], muzzlePos + aimVec * 0.25)
                    if contactFlame then
                        contactFlame:SetVelocity(aimVec * 34 + ply:GetVelocity() * 0.2 + VectorRand() * 5)
                        contactFlame:SetDieTime(0.065)
                        contactFlame:SetStartAlpha(225)
                        contactFlame:SetEndAlpha(0)
                        contactFlame:SetStartSize(2.8)
                        contactFlame:SetEndSize(0)
                        contactFlame:SetRoll(math.Rand(0, 360))
                        contactFlame:SetRollDelta(math.Rand(-4, 4))
                        contactFlame:SetColor(255, math.random(145, 205), math.random(55, 105))
                        contactFlame:SetGravity(Vector(0, 0, 18))
                        contactFlame:SetAirResistance(75)
                        contactFlame:SetCollide(true)
                    end
                end
            else
                StreamHazeData = nil
                wep:StopFlameSound()
                if StreamEmitter then
                    StreamEmitter:Finish()
                    StreamEmitter = nil
                end
            end
            return
        end

        wep:StartFlameSound()
        StreamHazeData = {
            pos = muzzlePos,
            direction = aimVec,
            length = fireLength,
            surfaceHit = firePath and firePath.surfaceHit or false,
            hitPos = firePath and firePath.hitPos,
            hitNormal = firePath and firePath.hitNormal,
            hitDistance = firePath and firePath.hitDistance,
            untilTime = RealTime() + 0.08
        }

        if not StreamEmitter then
            StreamEmitter = ParticleEmitter(muzzlePos, false)
        else
            StreamEmitter:SetPos(muzzlePos)
        end

        if fireLength < 18 then
            local shortFlame = StreamEmitter:Add(flameMats[math.random(1, #flameMats)], GetEffectPathPoint(firePath, 0))
            if shortFlame then
                local shortSpeed = math.Clamp(40 + fireLength * 5, 40, 85)
                shortFlame:SetVelocity(aimVec * shortSpeed + ply:GetVelocity() * 0.2)
                shortFlame:SetDieTime(math.Clamp(math.max(fireLength, 2) / (shortSpeed * 2), 0.035, 0.1))
                shortFlame:SetStartAlpha(225)
                shortFlame:SetEndAlpha(0)
                shortFlame:SetStartSize(math.Clamp(1.8 + fireLength * 0.08, 1.8, 3.2))
                shortFlame:SetEndSize(0)
                shortFlame:SetRoll(math.Rand(0, 360))
                shortFlame:SetRollDelta(math.Rand(-5, 5))
                shortFlame:SetColor(255, math.random(145, 205), math.random(55, 105))
                shortFlame:SetGravity(Vector(0, 0, 24))
                shortFlame:SetAirResistance(75)
                shortFlame:SetCollide(true)
                shortFlame:SetBounce(0.03)
            end
        end

        local hitPos = GetEffectPathPoint(firePath, fireLength)
        for _, rag in ipairs(ents.FindByClass("class C_ClientRagdoll")) do
            if IsValid(rag) and not ActiveClientEffects[rag] then
                local ragPos = rag:WorldSpaceCenter()
                local distToRay = util.DistanceToLine(muzzlePos, hitPos, ragPos)
                if distToRay < 55 then
                    local visibilityTrace = util.TraceLine({
                        start = muzzlePos,
                        endpos = ragPos,
                        filter = {ply, wep, rag},
                        mask = MASK_SHOT
                    })

                    if not visibilityTrace.StartSolid and not visibilityTrace.Hit then
                        rag.ClientBurnHeat = (rag.ClientBurnHeat or 0) + FrameTime() * 4
                        if rag.ClientBurnHeat >= 1.0 then
                            StartClientBurnEffect(rag, 3.4, 0, true)
                        end
                    end
                end
            end
        end

        StreamAccum = StreamAccum + dt * 78 * throttle
        if StreamAccum > 12 then StreamAccum = 12 end

        local pCount = math.floor(StreamAccum)
        StreamAccum = StreamAccum - pCount

        StreamAshAccum = StreamAshAccum + dt * 10 * throttle
        local ashCount = math.floor(StreamAshAccum)
        StreamAshAccum = StreamAshAccum - ashCount

        StreamSmokeAccum = StreamSmokeAccum + dt * 3.5 * throttle
        local smokeCount = math.floor(StreamSmokeAccum)
        StreamSmokeAccum = StreamSmokeAccum - smokeCount

        local maxParticleDistance = math.max(fireLength - 3, 0)

        for i = 1, ashCount do
            if maxParticleDistance > 8 then
                local ashDistance = math.min(math.Rand(22, 105), maxParticleDistance)
                local ashDirection = GetEffectPathDirection(firePath, ashDistance)
                local direction = (ashDirection + VectorRand() * 0.18):GetNormalized()
                local ashPos = GetEffectPathPoint(firePath, ashDistance) + VectorRand() * 2
                local ash = StreamEmitter:Add(ashMat, ashPos)
                if ash then
                    local ashSpeed = math.Rand(82, 135)
                    ash:SetVelocity(direction * ashSpeed + ply:GetVelocity() * 0.12 + Vector(math.Rand(-8, 8), math.Rand(-8, 8), math.Rand(-12, 6)))
                    ash:SetDieTime(math.min(math.Rand(0.95, 1.6), math.max(maxParticleDistance - ashDistance, 4) / ashSpeed))
                    ash:SetStartAlpha(math.Rand(125, 180))
                    ash:SetEndAlpha(0)
                    ash:SetStartSize(math.Rand(1.2, 2.1))
                    ash:SetEndSize(math.Rand(0.5, 1.15))
                    ash:SetRoll(math.Rand(0, 360))
                    ash:SetRollDelta(math.Rand(-3, 3))
                    local shade = math.random(62, 112)
                    ash:SetColor(shade, shade, shade)
                    ash:SetGravity(Vector(0, 0, -48))
                    ash:SetAirResistance(20)
                    ash:SetCollide(true)
                    ash:SetBounce(0.04)
                end
            end
        end

        for i = 1, smokeCount do
            local smokeMaxDistance = math.min(190, maxParticleDistance)
            if smokeMaxDistance > 8 then
                local smokeMinDistance = math.min(55, smokeMaxDistance * 0.4)
                local smokeDistance = math.Rand(smokeMinDistance, smokeMaxDistance)
                local smokeDirection = GetEffectPathDirection(firePath, smokeDistance)
                local smoke = StreamEmitter:Add(smokeMat, GetEffectPathPoint(firePath, smokeDistance) + VectorRand() * 2)
                if smoke then
                    local smokeSpeed = math.Rand(12, 35)
                    smoke:SetVelocity(smokeDirection * smokeSpeed + Vector(0, 0, math.Rand(8, 22)) + ply:GetVelocity() * 0.1)
                    smoke:SetDieTime(math.min(math.Rand(1.4, 2.25), math.max(smokeMaxDistance - smokeDistance, 4) / smokeSpeed))
                    smoke:SetStartAlpha(math.Rand(65, 105))
                    smoke:SetEndAlpha(0)
                    smoke:SetStartSize(math.Rand(5, 9))
                    smoke:SetEndSize(math.Rand(21, 35))
                    smoke:SetRoll(math.Rand(0, 360))
                    smoke:SetRollDelta(math.Rand(-1.5, 1.5))
                    local shade = math.random(82, 118)
                    smoke:SetColor(shade, shade, shade)
                    smoke:SetGravity(Vector(0, 0, 8))
                    smoke:SetAirResistance(24)
                    smoke:SetCollide(true)
                    smoke:SetBounce(0.02)
                end
            end
        end

        if maxParticleDistance > 3 then
            for i = 1, pCount do
                local fMat = flameMats[math.random(1, #flameMats)]
                local flameDistance = 0
                local flameDirection = GetEffectPathDirection(firePath, flameDistance)
                local particle = StreamEmitter:Add(fMat, GetEffectPathPoint(firePath, flameDistance) + VectorRand() * 1.5)
                if particle then
                    local spread = VectorRand() * 0.045
                    local direction = (flameDirection + spread):GetNormalized()
                    local speed = math.Rand(380, 490)
                    local remainingDistance = math.max(maxParticleDistance - flameDistance, 3)
                    local life = math.min(math.Rand(0.26, 0.36), remainingDistance / speed)

                    if life > 0.025 then
                        particle:SetVelocity(direction * speed + ply:GetVelocity() * 0.75)
                        particle:SetDieTime(life)
                        particle:SetStartAlpha(205)
                        particle:SetEndAlpha(0)
                        particle:SetStartSize(math.Rand(2.4, 4.2))
                        particle:SetEndSize(math.Rand(11, 18))
                        particle:SetRoll(math.Rand(0, 360))
                        particle:SetRollDelta(math.Rand(-5, 5))
                        particle:SetColor(255, math.random(130, 200), math.random(40, 90))
                        particle:SetGravity(Vector(0, 0, 35))
                        particle:SetAirResistance(95)
                        particle:SetCollide(true)
                        particle:SetBounce(0.1)
                    else
                        particle:SetDieTime(0.01)
                    end
                end

                if math.random() > 0.72 then
                    local emberDistance = math.min(math.Rand(8, 28), maxParticleDistance)
                    local emberPathDirection = GetEffectPathDirection(firePath, emberDistance)
                    local ember = StreamEmitter:Add(emberMat, GetEffectPathPoint(firePath, emberDistance))
                    if ember then
                        local emberDirection = (emberPathDirection + VectorRand() * 0.08):GetNormalized()
                        local emberSpeed = math.Rand(420, 550)
                        ember:SetVelocity(emberDirection * emberSpeed)
                        ember:SetDieTime(math.min(math.Rand(0.24, 0.42), math.max(maxParticleDistance - emberDistance, 2) / emberSpeed))
                        ember:SetStartAlpha(230)
                        ember:SetEndAlpha(0)
                        ember:SetStartSize(math.Rand(1.1, 1.8))
                        ember:SetEndSize(0)
                        ember:SetColor(255, math.random(100, 170), 30)
                        ember:SetGravity(Vector(0, 0, -40))
                        ember:SetCollide(true)
                    end
                end
            end
        end

    end)

    hook.Add("PostDrawTranslucentRenderables", "AshPistol_SuctionParticleGlow", function(bDrawingDepth, bDrawingSkybox)
        if bDrawingDepth or bDrawingSkybox or #SuctionActiveRecords == 0 then return end

        render.SetMaterial(emberMat)
        local now = RealTime()

        for i = 1, #SuctionActiveRecords do
            local record = SuctionActiveRecords[i]
            if record and record.sucking and record.particle then
                local particlePos
                local ok = pcall(function()
                    particlePos = record.particle:GetPos()
                end)

                if ok and particlePos then
                    local fade = math.Clamp(1 - (now - (record.suckStarted or now)) / 0.7, 0.35, 1)
                    render.DrawSprite(particlePos, 12, 12, Color(255, 174, 82, math.floor(105 * fade)))
                    render.DrawSprite(particlePos, 4.5, 4.5, Color(255, 235, 190, math.floor(215 * fade)))
                end
            end
        end
    end)

    hook.Add("PostDrawTranslucentRenderables", "AshPistol_SuctionWind", function(bDrawingDepth, bDrawingSkybox)
        if bDrawingDepth or bDrawingSkybox or not SuctionWindData then return end

        local now = RealTime()
        local data = SuctionWindData
        if data.untilTime <= now then
            SuctionWindData = nil
            return
        end

        local pos = data.pos
        local direction = data.direction
        if not pos or not direction or direction:LengthSqr() < 0.1 then return end

        local length = math.Clamp(data.length or 0, 0, 105)
        local hasSurfaceContact = data.surfaceHit and data.hitPos and data.hitNormal

        local angle = direction:Angle()
        local right = angle:Right()
        local up = angle:Up()
        local intensity = math.Clamp(data.intensity or 0, 0, 1)
        local fade = math.Clamp((data.untilTime - now) / 0.16, 0, 1) * intensity
        if fade <= 0.005 then return end
        local scroll = (now * -2.4) % 1000

        local function DrawSurfaceContact()
            if not hasSurfaceContact then return end

            local normal = data.hitNormal:GetNormalized()
            local slide = direction - normal * direction:Dot(normal)

            if slide:LengthSqr() < 0.01 then
                slide = right - normal * right:Dot(normal)
            end
            if slide:LengthSqr() < 0.01 then
                slide = Vector(0, 0, 1) - normal * normal.z
            end
            if slide:LengthSqr() < 0.01 then return end
            slide:Normalize()

            local side = normal:Cross(slide)
            if side:LengthSqr() < 0.01 then return end
            side:Normalize()

            render.SetMaterial(suctionWindMat)

            for strand = 1, 4 do
                local phase = now * 2.5 + strand * math.pi * 0.5
                local sign = strand % 2 == 0 and -1 or 1
                render.StartBeam(6)

                for step = 0, 5 do
                    local t = step / 5
                    local along = (t - 0.5) * (26 + strand * 3)
                    local wave = math.sin(t * 4.2 + phase) * (2.5 + strand * 0.45)
                    local point = data.hitPos + normal * 1.8 + slide * (along + math.sin(phase) * 3)
                        + side * (wave + sign * strand * 1.7)
                    local width = 0.2 + math.sin(t * math.pi) * (1.1 + strand * 0.22)
                    local alpha = math.floor((24 + math.sin(t * math.pi) * 62) * fade)
                    render.AddBeam(point, width, scroll + t * 1.4 + strand * 0.2, Color(210, 229, 241, alpha))
                end

                render.EndBeam()
            end
        end

        if length <= 0.05 then
            DrawSurfaceContact()
            return
        end

        render.SetMaterial(suctionWindMat)

        local primarySpan = 92
        local primaryReach = math.min(length, primarySpan)
        local primaryProgress = primaryReach / primarySpan

        for strand = 1, 5 do
            local phase = now * 2.6 + strand * math.pi * 0.4
            render.StartBeam(9)

            for step = 0, 8 do
                local t = step / 8 * primaryProgress
                local distance = t * primarySpan
                local angleOffset = phase + t * 5.8
                local pulse = 0.84 + math.sin(now * 5.2 + t * 8 + strand) * 0.16
                local radius = (0.8 + t * 11.5) * pulse
                local radial = right * math.cos(angleOffset) + up * math.sin(angleOffset)
                local turbulence = right * math.sin(now * 3.1 + t * 11 + strand * 2) * (t * 2.2)
                    + up * math.cos(now * 2.7 + t * 9 + strand) * (t * 1.8)
                local point = GetEffectPathPoint(data, distance) + radial * radius + turbulence
                local shape = math.sin(t * math.pi)
                local width = (0.55 + shape * 4.2) * (1 - t * 0.55)
                local alpha = math.floor((22 + shape * 58) * fade)
                render.AddBeam(point, width, scroll + t * 2.1 + strand * 0.13, Color(205, 224, 238, alpha))
            end

            render.EndBeam()
        end

        local secondarySpan = 82
        local secondaryReach = math.min(length, secondarySpan)
        local secondaryProgress = secondaryReach / secondarySpan

        for strand = 1, 3 do
            local phase = now * -2.1 + strand * math.pi * 0.67
            render.StartBeam(7)

            for step = 0, 6 do
                local t = step / 6 * secondaryProgress
                local distance = t * secondarySpan
                local angleOffset = phase + t * 4.9
                local radius = 0.9 + t * 9.5
                local radial = right * math.cos(angleOffset) + up * math.sin(angleOffset)
                local point = GetEffectPathPoint(data, distance) + radial * radius
                local shape = math.sin(t * math.pi)
                local width = (0.35 + shape * 2.1) * (1 - t * 0.6)
                local alpha = math.floor((14 + shape * 38) * fade)
                render.AddBeam(point, width, scroll + t * 1.7 + strand * 0.29, Color(235, 242, 248, alpha))
            end

            render.EndBeam()
        end

        for i = 1, 9 do
            local phase = (now * 0.78 + i * 0.137) % 1
            local t = 1 - phase
            local distance = t * math.min(length, 88)
            local shapeT = distance / 88
            local angleOffset = now * 3.1 + i * 2.399 + shapeT * 4.2
            local radius = 1 + shapeT * 10
            local radial = right * math.cos(angleOffset) + up * math.sin(angleOffset)
            local point = GetEffectPathPoint(data, distance) + radial * radius
            local startDistance = math.max(0, distance - 4)
            local endDistance = math.min(length, distance + 2)
            local inner = GetEffectPathPoint(data, startDistance) + radial * (radius - 1.2)
            local outer = GetEffectPathPoint(data, endDistance) + radial * (radius + 1.2)
            local alpha = math.floor((62 + 68 * (1 - t)) * fade)

            render.StartBeam(3)
                render.AddBeam(inner, 0.2, scroll + i, Color(215, 232, 242, 0))
                render.AddBeam(point, 2.1, scroll + i + 0.5, Color(225, 238, 246, alpha))
                render.AddBeam(outer, 0.2, scroll + i + 1, Color(215, 232, 242, 0))
            render.EndBeam()
        end

        render.SetMaterial(smokeMat)

        for i = 1, 8 do
            local phase = (now * 0.24 + i * 0.125) % 1
            local t = 1 - phase
            local distance = t * math.min(length, 78)
            local shapeT = distance / 78
            local angleOffset = now * 2.2 + i * 2.399
            local radius = 1 + shapeT * 9
            local radial = right * math.cos(angleOffset) + up * math.sin(angleOffset)
            local puffPos = GetEffectPathPoint(data, distance) + radial * radius
            local size = 3 + shapeT * 7
            local alpha = math.floor((10 + shapeT * 24) * fade)
            render.DrawSprite(puffPos, size, size, Color(190, 208, 220, alpha))
        end

        DrawSurfaceContact()
    end)

    hook.Add("PostDrawTranslucentRenderables", "AshPistol_HeatHaze", function(bDrawingDepth, bDrawingSkybox)
        if bDrawingDepth or bDrawingSkybox or heatWaveMat:IsError() then return end

        local now = RealTime()
        local hasStream = StreamHazeData and StreamHazeData.untilTime > now
        local ply = LocalPlayer()
        local activeCount = 0

        for ent, state in pairs(ActiveClientEffects) do
            if IsValid(ent) and state.emitter and state.emitter:IsValid() then
                activeCount = activeCount + 1
                if activeCount >= 12 then break end
            end
        end

        if activeCount == 0 and not hasStream then return end

        render.UpdateRefractTexture()
        render.SetMaterial(heatWaveMat)

        local scroll = (now * -13) % 1000
        local drawn = 0

        for ent, state in pairs(ActiveClientEffects) do
            if drawn >= 16 then break end
            if not IsValid(ent) then continue end

            if not state.hazePoints or now >= (state.nextHazeUpdate or 0) then
                state.hazePoints = {}
                state.nextHazeUpdate = now + 0.1

                for i = 1, 3 do
                    local point, normal = SamplePointOnEntity(ent, state.samplePool, state.sampleMode, nil)
                    if point and normal then
                        state.hazePoints[#state.hazePoints + 1] = {
                            pos = point,
                            normal = normal
                        }
                    end
                end
            end

            for _, haze in ipairs(state.hazePoints or {}) do
                if drawn >= 16 then break end
                local normal = haze.normal
                local tangent = Vector(0, 0, 1) - normal * normal.z
                if tangent:LengthSqr() < 0.01 then
                    tangent = normal:Cross(Vector(0, 1, 0))
                end
                if tangent:LengthSqr() > 0.01 then tangent:Normalize() end

                local base = haze.pos + normal * 5
                local waveWidth = math.Rand(15, 22)
                local waveLength = math.Rand(58, 76)

                render.StartBeam(3)
                    render.AddBeam(base, 3, scroll, Color(255, 255, 255, 0))
                    render.AddBeam(base + normal * (waveLength * 0.48) + tangent * 5, waveWidth, scroll + 1, Color(255, 255, 255, 118))
                    render.AddBeam(base + normal * waveLength + tangent * 9, 2, scroll + 2, Color(255, 255, 255, 0))
                render.EndBeam()

                render.StartBeam(3)
                    render.AddBeam(base + tangent * 8, 2, scroll + 2, Color(255, 255, 255, 0))
                    render.AddBeam(base + normal * (waveLength * 0.38) - tangent * 7, waveWidth * 0.72, scroll + 3, Color(255, 255, 255, 72))
                    render.AddBeam(base + normal * (waveLength * 0.82) - tangent * 10, 2, scroll + 4, Color(255, 255, 255, 0))
                render.EndBeam()

                drawn = drawn + 1
            end
        end

        if hasStream and (StreamHazeData.length or 0) > 0.5 then
            local direction = StreamHazeData.direction
            local right = direction:Angle():Right()
            local up = direction:Angle():Up()
            local waveLength = math.min(150, StreamHazeData.length)

            render.StartBeam(3)
                render.AddBeam(GetEffectPathPoint(StreamHazeData, math.min(5, waveLength)), 2, scroll, Color(255, 255, 255, 0))
                render.AddBeam(GetEffectPathPoint(StreamHazeData, waveLength * 0.42) + right * 3, math.min(11, waveLength * 0.13), scroll + 1, Color(255, 255, 255, 72))
                render.AddBeam(GetEffectPathPoint(StreamHazeData, waveLength) + right * 5, 2, scroll + 2, Color(255, 255, 255, 0))
            render.EndBeam()

            render.StartBeam(3)
                render.AddBeam(GetEffectPathPoint(StreamHazeData, math.min(8, waveLength)) + up * 3, 2, scroll + 2, Color(255, 255, 255, 0))
                render.AddBeam(GetEffectPathPoint(StreamHazeData, waveLength * 0.36) - right * 3 + up * 3, math.min(7, waveLength * 0.1), scroll + 3, Color(255, 255, 255, 46))
                render.AddBeam(GetEffectPathPoint(StreamHazeData, waveLength * 0.82) - right * 5, 2, scroll + 4, Color(255, 255, 255, 0))
            render.EndBeam()
        end

    end)

end