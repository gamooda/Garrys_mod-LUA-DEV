AddCSLuaFile()

SWEP.Base = "weapon_base"
SWEP.PrintName = "Ashen Dissolver"
SWEP.Author = "OpenAI"
SWEP.Instructions = "Hold Left Click to spray flames and reduce targets to ashes."
SWEP.Category = "Others"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.Primary.ClipSize = 150
SWEP.Primary.DefaultClip = 150
SWEP.Primary.Automatic = true
SWEP.Primary.Ammo = "Pistol"
SWEP.Primary.Delay = 0.06

SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"

SWEP.ViewModel = "models/weapons/v_pistol.mdl"
SWEP.WorldModel = "models/weapons/w_pistol.mdl"
SWEP.UseHands = true
SWEP.DrawAmmo = true
SWEP.DrawCrosshair = true

SWEP.Slot = 1
SWEP.SlotPos = 1
SWEP.HoldType = "pistol"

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
    if ent:IsPlayer() or ent:IsNPC() or ent:GetClass() == "prop_ragdoll" or ent:GetClass() == "class C_ClientRagdoll" or ent:GetClass() == "class C_HL2MPRagdoll" then
        return 3.4
    end

    local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
    local size = maxs - mins
    local area = 2 * (size.x * size.y + size.x * size.z + size.y * size.z)
    local scale = math.Clamp(area / 6000, 0.35, 2.5)
    return math.Clamp(1.1 + scale * 1.6, 1.1, 5.5)
end

if SERVER then
    util.AddNetworkString("AshPistol_DissolveEffect")
    util.AddNetworkString("AshPistol_TransferRagdoll")
    util.AddNetworkString("AshPistol_StopEffect")

    local ActiveBurnTimers = {}

    local function StartAshDissolve(target, attacker, weapon, initialProgress)
        if not IsValid(target) then return end
        if IsValid(attacker) and target == attacker then return end
        if target.IsAshDissolving then return end
        if not IsTargetFlammable(target) then return end

        target.IsAshDissolving = true
        local duration = ComputeBurnDuration(target)
        local startOffset = (initialProgress or 0) * duration
        local startTime = CurTime() - startOffset

        if target:IsNPC() and target.SetShouldServerRagdoll then
            target:SetShouldServerRagdoll(true)
        end

        target:SetRenderMode(RENDERMODE_TRANSCOLOR)
        if target:IsPlayer() or target:IsNPC() then
            target:Ignite(math.max(0.2, duration - startOffset), 0)
        end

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
            weapon = weapon
        }

        local collisionDisabled = false

        timer.Create(timerName, 0.03, 0, function()
            if not IsValid(target) then
                timer.Remove(timerName)
                return
            end

            local elapsed = CurTime() - startTime
            local progress = math.Clamp(elapsed / duration, 0, 1)

            local charProgress = math.Clamp(progress / 0.4, 0, 1)
            local charColor = Lerp(charProgress, 255, 16)

            local fadeProgress = math.Clamp((progress - 0.35) / 0.65, 0, 1)
            local smoothFade = fadeProgress * fadeProgress
            local alpha = Lerp(smoothFade, 255, 0)

            target:SetColor(Color(charColor, charColor * 0.9, charColor * 0.85, alpha))

            if progress >= 0.82 and not collisionDisabled then
                collisionDisabled = true
                if not target:IsPlayer() then
                    target:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
                    target:CollisionRulesChanged()
                end
            end

            if progress >= 0.35 then
                if target:IsPlayer() and target:Alive() then
                    target:Kill()
                elseif target:IsNPC() and target:Health() > 0 then
                    target:SetHealth(0)
                    target:TakeDamage(9999, IsValid(attacker) and attacker or target, IsValid(weapon) and weapon or target)
                end
            end

            if progress >= 1 then
                timer.Remove(timerName)
                ActiveBurnTimers[target] = nil
                if IsValid(target) then
                    if target:IsPlayer() then
                        target:SetColor(Color(255, 255, 255, 255))
                        target:SetRenderMode(RENDERMODE_NORMAL)
                        target.IsAshDissolving = false
                    else
                        target:Remove()
                    end
                end
            end
        end)
    end

    hook.Add("CreateEntityRagdoll", "AshPistol_TransferToRagdoll", function(ownerEnt, ragdoll)
        if not IsValid(ownerEnt) or not IsValid(ragdoll) then return end

        local burnData = ActiveBurnTimers[ownerEnt]
        local heat = ownerEnt.AshBurnHeat or 0

        if burnData or heat > 0 then
            local progress = 0
            if burnData then
                timer.Remove(burnData.timerName)
                ActiveBurnTimers[ownerEnt] = nil
                progress = math.Clamp((CurTime() - burnData.startTime) / burnData.duration, 0, 0.75)
            end

            net.Start("AshPistol_TransferRagdoll")
            net.WriteEntity(ownerEnt)
            net.WriteEntity(ragdoll)
            net.Broadcast()

            local attacker = (burnData and burnData.attacker) or ownerEnt.LastAshAttacker
            local weapon = (burnData and burnData.weapon) or ownerEnt.LastAshWeapon

            timer.Simple(0, function()
                if IsValid(ragdoll) then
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

    SWEP.StartAshDissolveServer = StartAshDissolve
end

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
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
    if not self:CanPrimaryAttack() then return end

    self:SetNextPrimaryFire(CurTime() + self.Primary.Delay)
    self:TakePrimaryAmmo(1)

    if CLIENT then
        self:StartFlameSound()
    end

    if SERVER then
        local owner = self:GetOwner()
        if not IsValid(owner) then return end

        local shootPos = owner:GetShootPos()
        local aimVec = owner:GetAimVector()
        local maxRange = 280

        local tr = util.TraceLine({
            start = shootPos,
            endpos = shootPos + aimVec * maxRange,
            filter = owner,
            mask = MASK_SHOT
        })

        local hitPos = tr.HitPos
        local targets = ents.FindInSphere(hitPos, 55)

        if IsValid(tr.Entity) and tr.Entity ~= owner then
            table.insert(targets, tr.Entity)
        end

        local processed = {}
        for _, ent in ipairs(targets) do
            if IsValid(ent) and ent ~= owner and not processed[ent] then
                processed[ent] = true

                if IsTargetFlammable(ent) and not ent.IsAshDissolving then
                    ent.AshBurnHeat = (ent.AshBurnHeat or 0) + 1
                    ent.LastAshAttacker = owner
                    ent.LastAshWeapon = self

                    if ent:IsNPC() and ent.SetShouldServerRagdoll then
                        ent:SetShouldServerRagdoll(true)
                    end

                    if ent:IsNPC() or ent:IsPlayer() then
                        local dmg = DamageInfo()
                        dmg:SetDamage(4)
                        dmg:SetAttacker(owner)
                        dmg:SetInflictor(self)
                        dmg:SetDamageType(DMG_BURN)
                        ent:TakeDamageInfo(dmg)
                    end

                    local requiredHeat = 2
                    if ent:GetClass() == "prop_physics" then
                        local area = (ent:OBBMaxs() - ent:OBBMins()):Length()
                        requiredHeat = math.Clamp(math.floor(area / 35), 2, 6)
                    end

                    if ent.AshBurnHeat >= requiredHeat and self.StartAshDissolveServer then
                        self.StartAshDissolveServer(ent, owner, self, 0)
                    end
                end
            end
        end
    end
end

function SWEP:SecondaryAttack()
end

function SWEP:Reload()
    if self:Clip1() < self.Primary.ClipSize and self:Ammo1() > 0 then
        if CLIENT then
            self:StopFlameSound()
        end
        self:DefaultReload(ACT_VM_RELOAD)
        self:EmitSound(self.Sounds.Reload)
    end
end

function SWEP:Holster()
    if CLIENT then
        self:StopFlameSound()
    end
    return true
end

function SWEP:OnRemove()
    if CLIENT then
        self:StopFlameSound()
    end
end

if CLIENT then
    local ashMat = Material("particle/smokesprites_0001")
    local emberMat = Material("sprites/light_glow02_add")
    local flameMats = {}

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

    local ActiveDepthEmitters = {}
    local GroundAshEmitter = nil

    local function GetGroundAshEmitter(pos)
        if not GroundAshEmitter then
            GroundAshEmitter = ParticleEmitter(pos, false)
        else
            GroundAshEmitter:SetPos(pos)
        end
        return GroundAshEmitter
    end

    hook.Add("PostDrawTranslucentRenderables", "AshPistol_RenderOverModel", function(bDrawingDepth, bDrawingSkybox)
        if bDrawingSkybox then return end
        if #ActiveDepthEmitters == 0 then return end

        render.DepthRange(0.0, 0.9985)
        for i = #ActiveDepthEmitters, 1, -1 do
            local em = ActiveDepthEmitters[i]
            if em and em:IsValid() then
                em:Draw()
            else
                table.remove(ActiveDepthEmitters, i)
            end
        end
        render.DepthRange(0.0, 1.0)
    end)

    local MeshCache = {}

    local function GetModelTriangles(modelPath)
        if not modelPath or modelPath == "" then return nil end
        if MeshCache[modelPath] ~= nil then
            return MeshCache[modelPath] or nil
        end

        local meshes = util.GetModelMeshes(modelPath)
        if not meshes or #meshes == 0 then
            MeshCache[modelPath] = false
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
            MeshCache[modelPath] = false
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
        if not IsValid(ent) then return 1 end
        if ent.AshTransformMode then return ent.AshTransformMode end

        local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
        local pad = Vector(4, 4, 4)
        local bMin, bMax = mins - pad, maxs + pad

        local mat = ent:GetBoneMatrix(0)
        local tris = meshData.triangles
        local step = math.max(1, math.floor(#tris / 25))

        local hitsLocal = 0
        local hitsBone = 0
        local samples = 0

        for i = 1, #tris, step do
            local center = (tris[i].v1 + tris[i].v2 + tris[i].v3) / 3
            samples = samples + 1

            if center:WithinAABox(bMin, bMax) then
                hitsLocal = hitsLocal + 1
            end

            if mat then
                local wPos = mat * center
                local lPos = ent:WorldToLocal(wPos)
                if lPos:WithinAABox(bMin, bMax) then
                    hitsBone = hitsBone + 1
                end
            end
        end

        if samples > 0 and hitsBone > hitsLocal then
            ent.AshTransformMode = 2
        else
            ent.AshTransformMode = 1
        end

        return ent.AshTransformMode
    end

    local function SamplePointOnMesh(ent, meshData)
        if not IsValid(ent) then return nil end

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

        local localPos = tri.v1 * a + tri.v2 * b + tri.v3 * c
        local mode = ResolveMeshTransformMode(ent, meshData)

        if mode == 2 then
            local mat = ent:GetBoneMatrix(0)
            if mat then
                return mat * localPos
            end
        end

        return ent:LocalToWorld(localPos)
    end

    local function GetSkeletonSegments(ent)
        if not IsValid(ent) then return nil end
        ent:SetupBones()

        local boneCount = ent:GetBoneCount()
        if not boneCount or boneCount <= 1 then return nil end

        local entOrigin = ent:GetPos()
        local segments = {}

        for b = 0, boneCount - 1 do
            local name = ent:GetBoneName(b)
            if name and name ~= "__INVALIDBONE__" then
                local mat = ent:GetBoneMatrix(b)
                if mat then
                    local pos = mat:GetTranslation()
                    if pos and pos ~= vector_origin and pos:DistToSqr(entOrigin) > 0.01 then
                        local parent = ent:GetBoneParent(b)
                        local parentPos = nil
                        if parent and parent >= 0 then
                            local pMat = ent:GetBoneMatrix(parent)
                            if pMat then
                                local pPos = pMat:GetTranslation()
                                if pPos and pPos ~= vector_origin and pPos:DistToSqr(entOrigin) > 0.01 and pPos:DistToSqr(pos) < 3600 then
                                    parentPos = pPos
                                end
                            end
                        end
                        table.insert(segments, {
                            pos = pos,
                            parentPos = parentPos
                        })
                    end
                end
            end
        end

        if #segments == 0 then return nil end
        return segments
    end

    local function SamplePointOnSkeleton(segments)
        local seg = segments[math.random(1, #segments)]
        if seg.parentPos then
            local t = math.random()
            return LerpVector(t, seg.pos, seg.parentPos) + VectorRand() * 2.2
        end
        return seg.pos + VectorRand() * 2.8
    end

    local function SamplePointOnEntity(ent, meshData, skeletonSegments)
        if not IsValid(ent) then return vector_origin end

        if skeletonSegments then
            return SamplePointOnSkeleton(skeletonSegments)
        end

        if meshData then
            local pt = SamplePointOnMesh(ent, meshData)
            if pt then return pt end
        end

        local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
        local localRand = Vector(
            math.Rand(mins.x, maxs.x),
            math.Rand(mins.y, maxs.y),
            math.Rand(mins.z, maxs.z)
        )
        return ent:LocalToWorld(localRand)
    end

    local ActiveClientEffects = {}

    local function SpawnAshPileAt(points, fallbackPos, spread)
        local groundEmitter = GetGroundAshEmitter(fallbackPos)
        if not groundEmitter then return end

        if points and #points > 0 then
            for idx = 1, math.min(#points, 65) do
                local pt = points[idx]
                local gTrace = util.TraceLine({
                    start = pt + Vector(0, 0, 12),
                    endpos = pt - Vector(0, 0, 120),
                    mask = MASK_SOLID_BRUSHONLY
                })
                local pilePos = gTrace.Hit and (gTrace.HitPos + Vector(0, 0, 0.8)) or pt
                for j = 1, 2 do
                    local offset = Vector(math.Rand(-4, 4), math.Rand(-4, 4), math.Rand(0, 1.5))
                    local groundAsh = groundEmitter:Add(ashMat, pilePos + offset)
                    if groundAsh then
                        groundAsh:SetVelocity(Vector(math.Rand(-4, 4), math.Rand(-4, 4), math.Rand(-1, 2)))
                        groundAsh:SetDieTime(math.Rand(11.0, 17.0))
                        groundAsh:SetStartAlpha(math.Rand(220, 255))
                        groundAsh:SetEndAlpha(0)
                        groundAsh:SetStartSize(math.Rand(2.2, 4.5))
                        groundAsh:SetEndSize(math.Rand(1.8, 3.8))
                        groundAsh:SetRoll(math.Rand(0, 360))
                        groundAsh:SetRollDelta(0)
                        local shade = math.random(18, 48)
                        groundAsh:SetColor(shade, shade, shade)
                        groundAsh:SetGravity(Vector(0, 0, -25))
                        groundAsh:SetCollide(true)
                        groundAsh:SetBounce(0.01)
                        groundAsh:SetAirResistance(140)
                    end
                end
            end
        else
            local groundTrace = util.TraceLine({
                start = fallbackPos + Vector(0, 0, 20),
                endpos = fallbackPos - Vector(0, 0, 150),
                mask = MASK_SOLID_BRUSHONLY
            })

            local pilePos = groundTrace.Hit and (groundTrace.HitPos + Vector(0, 0, 1)) or fallbackPos
            local pileCount = math.Clamp(math.floor(spread * 2.2), 25, 110)

            for i = 1, pileCount do
                local offset = Vector(math.Rand(-spread, spread), math.Rand(-spread, spread), math.Rand(0, 3))
                local groundAsh = groundEmitter:Add(ashMat, pilePos + offset)
                if groundAsh then
                    groundAsh:SetVelocity(Vector(math.Rand(-6, 6), math.Rand(-6, 6), math.Rand(-1, 3)))
                    groundAsh:SetDieTime(math.Rand(11.0, 17.0))
                    groundAsh:SetStartAlpha(math.Rand(210, 255))
                    groundAsh:SetEndAlpha(0)
                    groundAsh:SetStartSize(math.Rand(2.0, 4.8))
                    groundAsh:SetEndSize(math.Rand(1.6, 3.8))
                    groundAsh:SetRoll(math.Rand(0, 360))
                    groundAsh:SetRollDelta(0)
                    local shade = math.random(20, 52)
                    groundAsh:SetColor(shade, shade, shade)
                    groundAsh:SetGravity(Vector(0, 0, -25))
                    groundAsh:SetCollide(true)
                    groundAsh:SetBounce(0.02)
                    groundAsh:SetAirResistance(120)
                end
            end
        end
    end

    local function StartClientBurnEffect(ent, duration, initialProgress, isClientOnlyRagdoll)
        if not IsValid(ent) then return end
        if ActiveClientEffects[ent] then return end

        local startTime = CurTime() - (initialProgress or 0) * duration
        local emitter = ParticleEmitter(ent:GetPos(), false)
        if not emitter then return end

        emitter:SetNoDraw(true)
        table.insert(ActiveDepthEmitters, emitter)

        local isCharacter = ent:IsPlayer() or ent:IsNPC() or ent:GetClass() == "prop_ragdoll" or ent:GetClass() == "class C_ClientRagdoll" or ent:GetClass() == "class C_HL2MPRagdoll"
        local meshData = not isCharacter and GetModelTriangles(ent:GetModel()) or nil

        local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
        local sizeVec = maxs - mins
        local diag = sizeVec:Length()
        local sizeScale = math.Clamp(diag / 75, 0.14, 1.35)
        local area = 2 * (sizeVec.x * sizeVec.y + sizeVec.x * sizeVec.z + sizeVec.y * sizeVec.z)
        local areaScale = math.Clamp(area / 6500, 0.35, 3.8)

        ent:EmitSound("ambient/fire/mtov_flame2.wav", math.Clamp(55 + sizeScale * 22, 55, 78), math.Clamp(145 - sizeScale * 30, 95, 145), math.Clamp(0.35 + sizeScale * 0.4, 0.35, 0.8))

        if isClientOnlyRagdoll then
            ent:SetRenderMode(RENDERMODE_TRANSCOLOR)
        end

        local hookName = "AshDissolve_Client_" .. tostring(ent) .. "_" .. math.random(1, 999999)
        local dlightIndex = ent:EntIndex() > 0 and ent:EntIndex() or math.random(10000, 60000)

        local state = {
            hookName = hookName,
            emitter = emitter,
            transferred = false
        }
        ActiveClientEffects[ent] = state

        local lastPos = ent:GetPos()
        local lastMins, lastMaxs = mins, maxs
        local lastSkeleton = nil
        local spawnAccum = 0

        hook.Add("Think", hookName, function()
            local elapsed = CurTime() - startTime
            local valid = IsValid(ent)

            if state.transferred then
                if emitter then emitter:Finish() end
                ActiveClientEffects[ent] = nil
                hook.Remove("Think", hookName)
                return
            end

            if not valid or elapsed >= duration then
                if valid then
                    lastPos = ent:GetPos()
                    local curSkel = GetSkeletonSegments(ent)
                    if curSkel then lastSkeleton = curSkel end
                    if isClientOnlyRagdoll and ent:EntIndex() <= 0 then
                        SafeRemoveEntity(ent)
                    end
                end

                local spread = math.Clamp((lastMaxs - lastMins):Length2D() * 0.35, 6, 48)
                local ashPoints = nil
                if lastSkeleton and #lastSkeleton > 0 then
                    ashPoints = {}
                    for _, seg in ipairs(lastSkeleton) do
                        table.insert(ashPoints, seg.pos)
                        if seg.parentPos then
                            table.insert(ashPoints, LerpVector(0.5, seg.pos, seg.parentPos))
                        end
                    end
                end

                SpawnAshPileAt(ashPoints, lastPos, spread)

                if emitter then emitter:Finish() end
                ActiveClientEffects[ent] = nil
                hook.Remove("Think", hookName)
                return
            end

            lastPos = ent:GetPos()
            lastMins, lastMaxs = ent:OBBMins(), ent:OBBMaxs()

            local progress = elapsed / duration

            if isClientOnlyRagdoll then
                local charProg = math.Clamp(progress / 0.4, 0, 1)
                local cVal = Lerp(charProg, 255, 16)
                local fadeProg = math.Clamp((progress - 0.35) / 0.65, 0, 1)
                local aVal = Lerp(fadeProg * fadeProg, 255, 0)
                ent:SetColor(Color(cVal, cVal * 0.9, cVal * 0.85, aVal))
            end

            local skeletonSegments = isCharacter and GetSkeletonSegments(ent) or nil
            if skeletonSegments then
                lastSkeleton = skeletonSegments
            end

            local fireIntensity = math.Clamp(1 - math.max(0, (progress - 0.5) / 0.5), 0, 1)

            local dlight = DynamicLight(dlightIndex)
            if dlight and fireIntensity > 0.02 then
                local flicker = math.Rand(0.85, 1.15)
                local lightEnvelope = math.sin(math.Clamp(progress, 0, 1) * math.pi)
                local intensity = (0.3 + lightEnvelope * 0.7) * flicker * fireIntensity

                dlight.pos = ent:WorldSpaceCenter() + Vector(0, 0, 6 * sizeScale)
                dlight.r = 255
                dlight.g = math.random(105, 145)
                dlight.b = math.random(25, 45)
                dlight.brightness = math.Clamp((1.3 + sizeScale * 1.4) * intensity, 0.3, 3.4)
                dlight.Decay = 1000
                dlight.Size = math.Clamp((140 + sizeScale * 190) * (0.65 + 0.35 * intensity), 110, 400)
                dlight.DieTime = CurTime() + 0.1
            end

            local targetRate = math.Clamp(220 * areaScale, 120, 950)
            spawnAccum = spawnAccum + math.min(FrameTime(), 0.05) * targetRate
            local count = math.floor(spawnAccum)
            spawnAccum = spawnAccum - count

            local groundEmitter = GetGroundAshEmitter(lastPos)

            for i = 1, count do
                local spawnPos = SamplePointOnEntity(ent, meshData, skeletonSegments)

                if fireIntensity > 0.05 and math.random() < (0.88 * fireIntensity) then
                    local fMat = flameMats[math.random(1, #flameMats)]
                    local flame = emitter:Add(fMat, spawnPos)
                    if flame then
                        local fScale = sizeScale * (0.4 + 0.6 * fireIntensity)
                        local vScale = math.Clamp(fScale, 0.15, 1.2)
                        flame:SetVelocity(Vector(math.Rand(-3, 3) * vScale, math.Rand(-3, 3) * vScale, math.Rand(6, 20) * vScale))
                        flame:SetDieTime(math.Rand(0.14, 0.32) * math.Clamp(0.6 + fScale * 0.4, 0.5, 1.15))
                        flame:SetStartAlpha(math.Rand(150, 225) * fireIntensity)
                        flame:SetEndAlpha(0)
                        flame:SetStartSize(math.Rand(2.2, 4.8) * math.Clamp(fScale, 0.16, 1.25))
                        flame:SetEndSize(math.Rand(0.5, 1.5) * math.Clamp(fScale, 0.12, 1.0))
                        flame:SetRoll(math.Rand(0, 360))
                        flame:SetRollDelta(math.Rand(-3, 3))
                        flame:SetColor(255, math.random(120, 210), math.random(40, 100))
                        flame:SetGravity(Vector(0, 0, 18 * vScale))
                        flame:SetAirResistance(55)
                    end
                end

                local isFallingAsh = math.random() > 0.42
                if isFallingAsh and groundEmitter then
                    local ash = groundEmitter:Add(ashMat, spawnPos)
                    if ash then
                        local aScale = math.Clamp(sizeScale, 0.3, 1.25)
                        ash:SetVelocity(Vector(math.Rand(-4, 4), math.Rand(-4, 4), math.Rand(-10, 2)))
                        ash:SetDieTime(math.Rand(7.0, 13.0))
                        ash:SetStartAlpha(math.Rand(200, 250))
                        ash:SetEndAlpha(0)
                        ash:SetStartSize(math.Rand(1.4, 2.8) * aScale)
                        ash:SetEndSize(math.Rand(1.1, 2.2) * aScale)
                        ash:SetRoll(math.Rand(0, 360))
                        ash:SetRollDelta(math.Rand(-1, 1))
                        ash:SetGravity(Vector(math.Rand(-2, 2), math.Rand(-2, 2), -45))
                        ash:SetCollide(true)
                        ash:SetBounce(0.02)
                        ash:SetAirResistance(35)
                        local shade = math.random(22, 60)
                        ash:SetColor(shade, shade, shade)
                    end
                else
                    local ash = emitter:Add(ashMat, spawnPos)
                    if ash then
                        local aScale = math.Clamp(sizeScale, 0.3, 1.25)
                        ash:SetVelocity(Vector(math.Rand(-6, 6) * aScale, math.Rand(-6, 6) * aScale, math.Rand(8, 22) * aScale))
                        ash:SetDieTime(math.Rand(0.8, 1.8))
                        ash:SetStartAlpha(math.Rand(150, 220) * math.max(0.3, fireIntensity))
                        ash:SetEndAlpha(0)
                        ash:SetStartSize(math.Rand(1.2, 2.5) * aScale)
                        ash:SetEndSize(math.Rand(0.4, 1.2) * aScale)
                        ash:SetRoll(math.Rand(0, 360))
                        ash:SetRollDelta(math.Rand(-2.5, 2.5))
                        ash:SetGravity(Vector(math.Rand(-5, 5), math.Rand(-5, 5), 10))
                        ash:SetAirResistance(45)
                        local shade = math.random(22, 60)
                        ash:SetColor(shade, shade, shade)
                    end
                end

                if progress < 0.72 and fireIntensity > 0.1 and math.random() > 0.78 then
                    local ember = emitter:Add(emberMat, spawnPos)
                    if ember then
                        local eScale = math.Clamp(sizeScale, 0.25, 1.2)
                        ember:SetVelocity(Vector(math.Rand(-8, 8) * eScale, math.Rand(-8, 8) * eScale, math.Rand(10, 28) * eScale))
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
        end)
    end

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

    local StreamEmitter = nil
    local StreamAccum = 0

    local function GetMuzzlePosition(ply)
        local vm = ply:GetViewModel()
        if IsValid(vm) and not ply:ShouldDrawLocalPlayer() then
            local att = vm:GetAttachment(1)
            if att and att.Pos then
                local dist = att.Pos:DistToSqr(ply:EyePos())
                if dist > 4 and dist < 2500 then
                    return att.Pos
                end
            end
        end

        local eyePos = ply:EyePos()
        local ang = ply:EyeAngles()
        return eyePos + ang:Forward() * 26 + ang:Right() * 7 - ang:Up() * 5
    end

    hook.Add("Think", "AshPistol_FlamethrowerStream", function()
        local ply = LocalPlayer()
        if not IsValid(ply) or not ply:Alive() then return end

        local wep = ply:GetActiveWeapon()
        if not IsValid(wep) or wep:GetClass() ~= "weapon_ash_pistol" then
            if StreamEmitter then
                StreamEmitter:Finish()
                StreamEmitter = nil
            end
            return
        end

        local isFiring = ply:KeyDown(IN_ATTACK) and wep:Clip1() > 0

        if not isFiring then
            wep:StopFlameSound()
            if StreamEmitter then
                StreamEmitter:Finish()
                StreamEmitter = nil
            end
            return
        end

        wep:StartFlameSound()

        local muzzlePos = GetMuzzlePosition(ply)
        local aimVec = ply:GetAimVector()

        if not StreamEmitter then
            StreamEmitter = ParticleEmitter(muzzlePos, false)
        else
            StreamEmitter:SetPos(muzzlePos)
        end

        local dlight = DynamicLight(ply:EntIndex() + 2048)
        if dlight then
            dlight.pos = muzzlePos + aimVec * 45
            dlight.r = 255
            dlight.g = math.random(120, 160)
            dlight.b = 40
            dlight.brightness = math.Rand(1.8, 2.6)
            dlight.Decay = 1200
            dlight.Size = math.Rand(180, 240)
            dlight.DieTime = CurTime() + 0.08
        end

        local hitPos = muzzlePos + aimVec * 260
        for _, rag in ipairs(ents.FindByClass("class C_ClientRagdoll")) do
            if IsValid(rag) and not ActiveClientEffects[rag] then
                local distToRay = util.DistanceToLine(muzzlePos, hitPos, rag:WorldSpaceCenter())
                if distToRay < 55 then
                    rag.ClientBurnHeat = (rag.ClientBurnHeat or 0) + FrameTime() * 4
                    if rag.ClientBurnHeat >= 1.0 then
                        StartClientBurnEffect(rag, 3.4, 0, true)
                    end
                end
            end
        end

        StreamAccum = StreamAccum + math.min(FrameTime(), 0.05) * 140
        local pCount = math.floor(StreamAccum)
        StreamAccum = StreamAccum - pCount

        for i = 1, pCount do
            local fMat = flameMats[math.random(1, #flameMats)]
            local p = StreamEmitter:Add(fMat, muzzlePos + VectorRand() * 1.5)
            if p then
                local spread = VectorRand() * 0.08
                local dir = (aimVec + spread):GetNormalized()
                p:SetVelocity(dir * math.Rand(520, 680) + ply:GetVelocity())
                p:SetDieTime(math.Rand(0.28, 0.42))
                p:SetStartAlpha(220)
                p:SetEndAlpha(0)
                p:SetStartSize(math.Rand(3.5, 6.5))
                p:SetEndSize(math.Rand(18, 28))
                p:SetRoll(math.Rand(0, 360))
                p:SetRollDelta(math.Rand(-5, 5))
                p:SetColor(255, math.random(130, 200), math.random(40, 90))
                p:SetGravity(Vector(0, 0, 35))
                p:SetAirResistance(95)
                p:SetCollide(true)
                p:SetBounce(0.1)
            end

            if math.random() > 0.65 then
                local ember = StreamEmitter:Add(emberMat, muzzlePos)
                if ember then
                    local dir = (aimVec + VectorRand() * 0.12):GetNormalized()
                    ember:SetVelocity(dir * math.Rand(580, 760))
                    ember:SetDieTime(math.Rand(0.3, 0.55))
                    ember:SetStartAlpha(255)
                    ember:SetEndAlpha(0)
                    ember:SetStartSize(math.Rand(1.5, 2.5))
                    ember:SetEndSize(0)
                    ember:SetColor(255, math.random(100, 170), 30)
                    ember:SetGravity(Vector(0, 0, -40))
                    ember:SetCollide(true)
                end
            end
        end
    end)
end
