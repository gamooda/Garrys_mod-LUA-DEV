AddCSLuaFile()

SWEP.Base = "weapon_base"
SWEP.PrintName = "Ashen Dissolver"
SWEP.Author = "OpenAI"
SWEP.Instructions = "LMB: spray flames. RMB (debug): spawn and ignite test wooden props."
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

    local function GiveBurnAmmoToAttacker(attacker, weapon, amount)
        if not IsValid(attacker) or not IsValid(weapon) then return end
        if not attacker.GiveAmmo then return end

        local primary = weapon.Primary
        local ammoType = (primary and primary.Ammo) or "Pistol"
        local hardClipMax = 255
        local curClip = weapon:Clip1()
        local remaining = amount

        if curClip < hardClipMax then
            local toClip = math.min(hardClipMax - curClip, remaining)
            weapon:SetClip1(curClip + toClip)
            remaining = remaining - toClip
        end

        if remaining > 0 then
            attacker:GiveAmmo(remaining, ammoType, true)
        end
    end

    local function ShouldRewardBurn(target)
        if not IsValid(target) then return false end
        if target:IsPlayer() then return false end
        if target:IsNPC() then return true end

        local cls = target:GetClass()
        if cls == "prop_physics" or cls == "prop_physics_multiplayer" or cls == "prop_dynamic" then
            return true
        end

        return false
    end

    local function StartAshDissolve(target, attacker, weapon, initialProgress)
        if not IsValid(target) then return end
        if IsValid(attacker) and target == attacker then return end
        if target.IsAshDissolving then return end
        if not IsTargetFlammable(target) then return end

        if ShouldRewardBurn(target) and IsValid(attacker) and IsValid(weapon) then
            GiveBurnAmmoToAttacker(attacker, weapon, 50)
        end

        target.IsAshDissolving = true
        local duration = ComputeBurnDuration(target)
        local startOffset = (initialProgress or 0) * duration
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
            ZeroRagdollVelocity(ragdoll)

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

    SWEP.StartAshDissolveServer = StartAshDissolve
    SWEP.ZeroRagdollVelocity = ZeroRagdollVelocity
    SWEP.GiveBurnAmmoToAttacker = GiveBurnAmmoToAttacker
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
    if not SERVER then return end
    if CurTime() < (self.NextDebugSpawn or 0) then return end
    self.NextDebugSpawn = CurTime() + 0.35

    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    local shootPos = owner:GetShootPos()
    local aimVec = owner:GetAimVector()

    local tr = util.TraceLine({
        start = shootPos,
        endpos = shootPos + aimVec * 400,
        filter = owner,
        mask = MASK_SOLID_BRUSHONLY
    })

    local basePos = tr.Hit and (tr.HitPos + Vector(0, 0, 30)) or (shootPos + aimVec * 200)

    local models = {
        "models/props_junk/wood_crate001a.mdl",
        "models/props_junk/wood_crate001a.mdl",
        "models/props_junk/wood_crate001a.mdl",
        "models/props_junk/wood_crate002a.mdl"
    }

    for i = 1, 4 do
        local p = ents.Create("prop_physics")
        if not IsValid(p) then continue end

        p:SetModel(models[math.random(1, #models)])
        p:SetPos(basePos + Vector(math.Rand(-120, 120), math.Rand(-120, 120), math.Rand(0, 30)))
        p:SetAngles(Angle(0, math.Rand(0, 360), 0))
        p:Spawn()
        p:Activate()

        p.LastAshAttacker = owner
        p.LastAshWeapon = self
        p.AshBurnHeat = 999

        if self.StartAshDissolveServer then
            self.StartAshDissolveServer(p, owner, self, 0)
        end
    end

    owner:PrintMessage(HUD_PRINTCONSOLE, "[AshDebug] Spawned 4 wooden props and ignited.")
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

    local cv_debug = CreateClientConVar("ash_debug_hud", "1", false, false)
    local cv_minfps = CreateClientConVar("ash_min_fps", "25", true, false)
    local cv_lod_off = CreateClientConVar("ash_lod_off", "0", true, false)
    local cv_verbose = CreateClientConVar("ash_verbose", "0", false, false)
    local cv_rate_scale = CreateClientConVar("ash_rate_scale", "1.0", true, false)
    local cv_ground_density = CreateClientConVar("ash_ground_density", "1.0", true, false)
    local cv_persistent_life = CreateClientConVar("ash_persistent_life", "1.0", true, false)
    local cv_max_effects = CreateClientConVar("ash_max_effects", "50", true, false)
    local cv_dlight_budget = CreateClientConVar("ash_dlight_budget", "6", true, false)
    local cv_persistent_cap = CreateClientConVar("ash_persistent_cap", "6000", true, false)
    local cv_footstep = CreateClientConVar("ash_footstep_dust", "1", true, false)

    local Stats = {
        particlesTotal = 0,
        effectsStarted = 0,
        effectsEnded = 0,
        effectsRejected = 0,
        effectsDegraded = 0,
        poolBuilds = 0,
        poolReused = 0,
        boneBuilds = 0,
        boneReused = 0,
        meshFail = 0,
        lastLog = 0,
        lastParticleCount = 0,
        lastParticleTime = RealTime(),
        currentRate = 0,
        currentThrottle = 1.0,
        currentActive = 0,
        ashSpawned = 0,
        flameSpawned = 0,
        emberSpawned = 0,
        groundPileSpawned = 0,
        fallingAshSpawned = 0,
        persistentParticles = 0,
        priorityDropped = 0,
        dlightsActive = 0,
        persistentCapHits = 0,
        footstepDust = 0,
        groundCells = 0
    }

    local ThrottleEMA = {
        value = 1.0,
        lastUpdate = RealTime()
    }

    local GroundHash = {}
    local GROUND_CELL_SIZE = 100

    local function GetCellKey(pos)
        local cx = math.floor(pos.x / GROUND_CELL_SIZE)
        local cy = math.floor(pos.y / GROUND_CELL_SIZE)
        return cx .. "_" .. cy
    end

    local function RegisterGroundParticle(pos, deathTime)
        local key = GetCellKey(pos)
        local cell = GroundHash[key]
        if not cell then
            cell = {}
            GroundHash[key] = cell
        end
        cell[#cell + 1] = deathTime
    end

    local function GetNearbyGroundCount(pos)
        local now = CurTime()
        local cx = math.floor(pos.x / GROUND_CELL_SIZE)
        local cy = math.floor(pos.y / GROUND_CELL_SIZE)
        local total = 0

        for dx = -1, 1 do
            for dy = -1, 1 do
                local cell = GroundHash[(cx + dx) .. "_" .. (cy + dy)]
                if cell then
                    for i = 1, #cell do
                        if cell[i] > now then
                            total = total + 1
                        end
                    end
                end
            end
        end

        return total
    end

    local function CleanupGroundHash()
        local now = CurTime()
        local activeCount = 0

        for key, cell in pairs(GroundHash) do
            local newList = {}
            for i = 1, #cell do
                if cell[i] > now then
                    newList[#newList + 1] = cell[i]
                end
            end
            if #newList == 0 then
                GroundHash[key] = nil
            else
                GroundHash[key] = newList
                activeCount = activeCount + 1
            end
        end

        Stats.groundCells = activeCount
    end

    concommand.Add("ash_debug_reset", function()
        Stats.particlesTotal = 0
        Stats.effectsStarted = 0
        Stats.effectsEnded = 0
        Stats.effectsRejected = 0
        Stats.effectsDegraded = 0
        Stats.poolBuilds = 0
        Stats.poolReused = 0
        Stats.boneBuilds = 0
        Stats.boneReused = 0
        Stats.meshFail = 0
        Stats.ashSpawned = 0
        Stats.flameSpawned = 0
        Stats.emberSpawned = 0
        Stats.groundPileSpawned = 0
        Stats.fallingAshSpawned = 0
        Stats.priorityDropped = 0
        Stats.persistentCapHits = 0
        Stats.footstepDust = 0
        Stats.lastParticleCount = 0
        Stats.lastParticleTime = RealTime()
        GroundHash = {}
        print("[AshDebug] Stats reset.")
    end)

    local function GetInstantThrottle()
        local fps = 1 / math.max(FrameTime(), 0.001)
        local minFps = cv_minfps:GetInt()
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

    local ActiveDepthEmitters = {}
    local PersistentAshEmitter = nil

    local function GetPersistentAshEmitter()
        if not PersistentAshEmitter or not PersistentAshEmitter:IsValid() then
            PersistentAshEmitter = ParticleEmitter(vector_origin, false)
            PersistentAshEmitter:SetNoDraw(true)
            table.insert(ActiveDepthEmitters, PersistentAshEmitter)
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

    local function GetOrBuildSamplePool(ent, meshData, mode, count)
        local modelPath = ent:GetModel()
        local key = modelPath .. "|" .. mode .. "|" .. count

        if SamplePoolCache[key] then
            Stats.poolReused = Stats.poolReused + 1
            return SamplePoolCache[key]
        end

        Stats.poolBuilds = Stats.poolBuilds + 1

        local pool = {}
        for i = 1, count do
            table.insert(pool, SampleLocalMeshPoint(meshData))
        end
        SamplePoolCache[key] = pool
        return pool
    end

    local function LocalToWorldByMode(ent, localPos, mode)
        if mode == 2 then
            local mat = ent:GetBoneMatrix(0)
            if mat then
                return mat * localPos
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
            Stats.boneBuilds = Stats.boneBuilds + 1
            RefreshSkeletonCache(ent)
            ent.AshCacheTime = now
        else
            Stats.boneReused = Stats.boneReused + 1
        end
        return ent.AshSamplePoints
    end

    local function GetPhysicsFallbackPoint(ent)
        if not IsValid(ent) then return vector_origin end

        local phys = ent:GetPhysicsObject()
        if IsValid(phys) then
            local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
            local radius = math.max((maxs - mins):Length() * 0.35, 8)
            return phys:GetPos() + VectorRand() * radius
        end

        return ent:WorldSpaceCenter() + VectorRand() * 15
    end

    local function SamplePointOnEntity(ent, samplePool, sampleMode, skeletonPoints)
        if skeletonPoints and #skeletonPoints > 0 then
            return skeletonPoints[math.random(1, #skeletonPoints)] + VectorRand() * 2.5
        end

        if samplePool and #samplePool > 0 then
            local p = samplePool[math.random(1, #samplePool)]
            return LocalToWorldByMode(ent, p, sampleMode)
        end

        return GetPhysicsFallbackPoint(ent)
    end

    local ActiveClientEffects = {}

    local function GetViewLOD(ent)
        if cv_lod_off:GetBool() then return 1.0 end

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
        local cap = cv_persistent_cap:GetInt()
        if cap > 0 and GetEmitterCount() >= cap then
            Stats.persistentCapHits = Stats.persistentCapHits + 1
            return
        end

        local em = GetPersistentAshEmitter()
        if not em then return end

        local ash = em:Add(ashMat, pos)
        if not ash then return end

        Stats.particlesTotal = Stats.particlesTotal + 1
        Stats.ashSpawned = Stats.ashSpawned + 1
        Stats.fallingAshSpawned = Stats.fallingAshSpawned + 1

        local lifeMult = cv_persistent_life:GetFloat()
        local dieTime = math.Rand(3.0, 4.5) * math.max(0.5, lifeMult * 0.8)

        ash:SetVelocity(Vector(math.Rand(-6, 6), math.Rand(-6, 6), math.Rand(-18, -6)))
        ash:SetDieTime(dieTime)
        ash:SetStartAlpha(math.Rand(200, 245))
        ash:SetEndAlpha(0)
        ash:SetStartSize(math.Rand(1.6, 3.2) * scale)
        ash:SetEndSize(math.Rand(1.4, 2.6) * scale)
        ash:SetRoll(math.Rand(0, 360))
        ash:SetRollDelta(math.Rand(-2, 2))
        ash:SetGravity(Vector(0, 0, -120))
        ash:SetAirResistance(15)
        ash:SetCollide(true)
        ash:SetBounce(0.01)
        local shade = math.random(22, 60)
        ash:SetColor(shade, shade, shade)

        RegisterGroundParticle(pos, CurTime() + dieTime)
    end

    local function SpawnGroundPileParticle(pos, isFinal)
        local cap = cv_persistent_cap:GetInt()
        if cap > 0 and GetEmitterCount() >= cap then
            Stats.persistentCapHits = Stats.persistentCapHits + 1
            return
        end

        local em = GetPersistentAshEmitter()
        if not em then return end

        local ash = em:Add(ashMat, pos)
        if not ash then return end

        Stats.particlesTotal = Stats.particlesTotal + 1
        Stats.ashSpawned = Stats.ashSpawned + 1
        Stats.groundPileSpawned = Stats.groundPileSpawned + 1

        local lifeMult = cv_persistent_life:GetFloat()
        local dieMin, dieMax
        if isFinal then
            dieMin, dieMax = 14.0 * lifeMult, 22.0 * lifeMult
        else
            dieMin, dieMax = 8.0 * lifeMult, 14.0 * lifeMult
        end
        local dieTime = math.Rand(dieMin, dieMax)

        ash:SetVelocity(Vector(math.Rand(-0.8, 0.8), math.Rand(-0.8, 0.8), math.Rand(-0.3, 0.4)))
        ash:SetDieTime(dieTime)
        ash:SetStartAlpha(math.Rand(210, 250))
        ash:SetEndAlpha(0)
        ash:SetStartSize(math.Rand(2.0, 4.5))
        ash:SetEndSize(math.Rand(1.8, 3.8))
        ash:SetRoll(math.Rand(0, 360))
        ash:SetRollDelta(0)
        local shade = math.random(20, 55)
        ash:SetColor(shade, shade, shade)
        ash:SetGravity(Vector(0, 0, -0.5))
        ash:SetAirResistance(400)

        RegisterGroundParticle(pos, CurTime() + dieTime)
    end

    local function TraceToGround(fromPos)
        local tr = util.TraceLine({
            start = fromPos + Vector(0, 0, 10),
            endpos = fromPos - Vector(0, 0, 300),
            mask = MASK_SOLID_BRUSHONLY
        })
        if not tr.Hit then return nil end
        return tr.HitPos + Vector(0, 0, 0.7) + VectorRand() * 4
    end

    local function SpawnFinalAshPile(points, fallbackPos, spread)
        if points and #points > 0 then
            for idx = 1, math.min(#points, 40) do
                local pt = points[idx]
                local pilePos = TraceToGround(pt) or pt
                SpawnGroundPileParticle(pilePos, true)
                if math.random() > 0.5 then
                    SpawnGroundPileParticle(pilePos + VectorRand() * 3, true)
                end
            end
        else
            local groundTrace = util.TraceLine({
                start = fallbackPos + Vector(0, 0, 20),
                endpos = fallbackPos - Vector(0, 0, 200),
                mask = MASK_SOLID_BRUSHONLY
            })

            local pilePos = groundTrace.Hit and (groundTrace.HitPos + Vector(0, 0, 1)) or fallbackPos
            local pileCount = math.Clamp(math.floor(spread * 1.5), 20, 60)

            for i = 1, pileCount do
                local offset = Vector(math.Rand(-spread, spread), math.Rand(-spread, spread), 0)
                SpawnGroundPileParticle(pilePos + offset, true)
            end
        end
    end

    local function EndEffect(ent, state, reason)
        if not state then return end
        if state.emitter then state.emitter:Finish() end
        ActiveClientEffects[ent] = nil
        Stats.effectsEnded = Stats.effectsEnded + 1

        local lifetime = CurTime() - state.startCurTime
        local avgRate = state.totalSpawned / math.max(0.01, lifetime)

        if cv_verbose:GetBool() or reason ~= "duration_done" then
            print(string.format("[AshDebug] END %s | reason=%s | life=%.2fs | spawned=%d | ground=%d | avg=%.0f/s",
                state.label, reason, lifetime, state.totalSpawned, state.groundSpawned, avgRate))
        end
    end

    local function CountActiveEffects()
        local n = 0
        for _ in pairs(ActiveClientEffects) do n = n + 1 end
        return n
    end

    local function StartClientBurnEffect(ent, duration, initialProgress, isClientOnlyRagdoll)
        if not IsValid(ent) then return end
        if ActiveClientEffects[ent] then return end

        local maxEffects = cv_max_effects:GetInt()
        local currentActive = CountActiveEffects()
        local degradeFactor = 1.0

        if maxEffects > 0 then
            if currentActive >= maxEffects then
                Stats.effectsRejected = Stats.effectsRejected + 1
                return
            end
            if currentActive >= math.floor(maxEffects * 0.85) then
                degradeFactor = 0.6
                Stats.effectsDegraded = Stats.effectsDegraded + 1
            end
        end

        local startCurTime = CurTime() - (initialProgress or 0) * duration
        local emitter = ParticleEmitter(ent:GetPos(), false)
        if not emitter then return end

        emitter:SetNoDraw(true)
        table.insert(ActiveDepthEmitters, emitter)

        local isCharacter = ent:IsPlayer() or ent:IsNPC() or ent:GetClass() == "prop_ragdoll" or ent:GetClass() == "class C_ClientRagdoll" or ent:GetClass() == "class C_HL2MPRagdoll"
        local meshData = not isCharacter and GetModelTriangles(ent:GetModel()) or nil

        if not isCharacter and not meshData then
            Stats.meshFail = Stats.meshFail + 1
        end

        local samplePool = nil
        local sampleMode = 1

        if meshData then
            sampleMode = ResolveMeshTransformMode(ent, meshData)
            samplePool = GetOrBuildSamplePool(ent, meshData, sampleMode, 128)
        end

        local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
        local sizeVec = maxs - mins
        local diag = sizeVec:Length()
        local sizeScale = math.Clamp(diag / 75, 0.14, 1.35)
        local area = 2 * (sizeVec.x * sizeVec.y + sizeVec.x * sizeVec.z + sizeVec.y * sizeVec.z)
        local areaScale = math.Clamp(area / 6500, 0.35, 3.8)
        local baseRate = math.Clamp(450 * areaScale * cv_rate_scale:GetFloat() * degradeFactor, 250, 1500)

        ent:EmitSound("ambient/fire/mtov_flame2.wav", math.Clamp(55 + sizeScale * 22, 55, 78), math.Clamp(145 - sizeScale * 30, 95, 145), math.Clamp(0.35 + sizeScale * 0.4, 0.35, 0.8))

        if isClientOnlyRagdoll then
            ent:SetRenderMode(RENDERMODE_TRANSCOLOR)
        end

        local dlightIndex = ent:EntIndex() > 0 and ent:EntIndex() or math.random(10000, 60000)

        local state = {
            emitter = emitter,
            transferred = false,
            spawnAccum = 0,
            startCurTime = CurTime(),
            duration = duration,
            isCharacter = isCharacter,
            isClientOnlyRagdoll = isClientOnlyRagdoll,
            samplePool = samplePool,
            sampleMode = sampleMode,
            sizeScale = sizeScale,
            areaScale = areaScale,
            baseRate = baseRate,
            dlightIndex = dlightIndex,
            totalSpawned = 0,
            groundSpawned = 0,
            lastMins = mins,
            lastMaxs = maxs,
            lastPos = ent:GetPos(),
            lastSkeleton = nil,
            lastUpdate = RealTime(),
            lastGroundSpawnTime = RealTime(),
            degraded = degradeFactor < 1.0,
            label = string.format("%s[%d]", ent:GetClass(), ent:EntIndex())
        }
        ActiveClientEffects[ent] = state
        Stats.effectsStarted = Stats.effectsStarted + 1

        if cv_verbose:GetBool() then
            print(string.format("[AshDebug] START %s | model=%s | mesh=%s | pool=%d | areaScale=%.2f | baseRate=%d | dur=%.2f | degraded=%s",
                state.label,
                ent:GetModel() or "?",
                meshData and "OK" or "NONE",
                samplePool and #samplePool or 0,
                areaScale,
                math.floor(baseRate),
                duration,
                tostring(state.degraded)
            ))
        end
    end

    local function PrepEffect(ent, state, throttle, nowRT, plyEye)
        if not IsValid(ent) then
            EndEffect(ent, state, "entity_removed")
            return nil
        end

        if state.transferred then
            EndEffect(ent, state, "transferred_to_ragdoll")
            return nil
        end

        local dt = nowRT - state.lastUpdate
        state.lastUpdate = nowRT

        if dt < 0 then dt = 0 end
        if dt > 0.1 then dt = 0.1 end

        local elapsed = CurTime() - state.startCurTime
        if elapsed >= state.duration then
            local ashPoints = state.lastSkeleton
            SpawnFinalAshPile(ashPoints, state.lastPos, math.Clamp((state.lastMaxs - state.lastMins):Length2D() * 0.35, 6, 48))
            if state.isClientOnlyRagdoll and ent:EntIndex() <= 0 then
                SafeRemoveEntity(ent)
            end
            EndEffect(ent, state, "duration_done")
            return nil
        end

        local progress = elapsed / state.duration
        local lod = GetViewLOD(ent)
        if lod < 0.15 then lod = 0.15 end

        state.lastPos = ent:GetPos()
        state.lastMins, state.lastMaxs = ent:OBBMins(), ent:OBBMaxs()

        if state.isClientOnlyRagdoll then
            local charProg = math.Clamp(progress / 0.4, 0, 1)
            local cVal = Lerp(charProg, 255, 16)
            local fadeProg = math.Clamp((progress - 0.35) / 0.65, 0, 1)
            local aVal = Lerp(fadeProg * fadeProg, 255, 0)
            ent:SetColor(Color(cVal, cVal * 0.9, cVal * 0.85, aVal))
        end

        local skeletonPoints = state.isCharacter and GetCachedSkeletonPoints(ent) or nil
        if skeletonPoints then state.lastSkeleton = skeletonPoints end

        local fireIntensity = math.Clamp(1 - math.max(0, (progress - 0.3) / 0.7), 0, 1)

        local groundInterval = 0.25 / math.max(0.4, throttle * cv_ground_density:GetFloat())
        if nowRT - state.lastGroundSpawnTime >= groundInterval then
            state.lastGroundSpawnTime = nowRT

            local pileCount = math.floor(2 + math.random() * 3)
            for gi = 1, pileCount do
                local samplePos = SamplePointOnEntity(ent, state.samplePool, state.sampleMode, skeletonPoints)
                local groundPos = TraceToGround(samplePos)
                if groundPos then
                    SpawnGroundPileParticle(groundPos, false)
                    state.groundSpawned = state.groundSpawned + 1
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
                dlight.brightness = math.Clamp((1.3 + state.sizeScale * 1.4) * intensity * entry.lod * Stats.currentThrottle, 0.2, 3.4)
                dlight.Decay = 1000
                dlight.Size = math.Clamp((140 + state.sizeScale * 190) * (0.65 + 0.35 * intensity), 110, 400)
                dlight.DieTime = CurTime() + 0.1
            end
        end

        if granted <= 0 then return end

        local ashChance = 0.45
        if Stats.currentThrottle < 0.5 then
            ashChance = ashChance * 0.5
        end

        local flameChance = 0.88 * fireIntensity
        local emberChance = progress < 0.72 and fireIntensity > 0.1 and 0.15 or 0

        for i = 1, granted do
            local spawnPos = SamplePointOnEntity(ent, state.samplePool, state.sampleMode, skeletonPoints)

            if math.random() < flameChance then
                local fMat = flameMats[math.random(1, #flameMats)]
                local flame = state.emitter:Add(fMat, spawnPos)
                if flame then
                    Stats.particlesTotal = Stats.particlesTotal + 1
                    Stats.flameSpawned = Stats.flameSpawned + 1
                    state.totalSpawned = state.totalSpawned + 1
                    local fScale = state.sizeScale * (0.4 + 0.6 * fireIntensity)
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

            if math.random() < ashChance then
                local isFallingAsh = math.random() > 0.4
                if isFallingAsh then
                    SpawnFallingAsh(spawnPos, state.sizeScale)
                else
                    local ash = state.emitter:Add(ashMat, spawnPos)
                    if ash then
                        Stats.particlesTotal = Stats.particlesTotal + 1
                        Stats.ashSpawned = Stats.ashSpawned + 1
                        state.totalSpawned = state.totalSpawned + 1
                        local aScale = math.Clamp(state.sizeScale, 0.3, 1.25)
                        ash:SetVelocity(Vector(math.Rand(-6, 6) * aScale, math.Rand(-6, 6) * aScale, math.Rand(8, 22) * aScale))
                        ash:SetDieTime(math.Rand(0.6, 1.2))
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
            end

            if emberChance > 0 and math.random() < emberChance then
                local ember = state.emitter:Add(emberMat, spawnPos)
                if ember then
                    Stats.particlesTotal = Stats.particlesTotal + 1
                    Stats.emberSpawned = Stats.emberSpawned + 1
                    state.totalSpawned = state.totalSpawned + 1
                    local eScale = math.Clamp(state.sizeScale, 0.25, 1.2)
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
    end

    local function SortEntriesByPriority(entries)
        table.sort(entries, function(a, b) return a.priority > b.priority end)
    end

    hook.Add("Think", "AshPistol_GlobalEffectThink", function()
        local throttle = GetGlobalThrottle()
        Stats.currentThrottle = throttle
        ResetGlobalTickForFrame(throttle)

        local ply = LocalPlayer()
        local plyEye = IsValid(ply) and ply:EyePos() or vector_origin

        local nowRT = RealTime()

        Stats.currentActive = CountActiveEffects()
        Stats.persistentParticles = GetEmitterCount()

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
            Stats.dlightsActive = 0
            return
        end

        SortEntriesByPriority(entries)

        local dlightBudget = cv_dlight_budget:GetInt()
        local dlightsGiven = 0
        for i = 1, #entries do
            if dlightsGiven < dlightBudget then
                entries[i].allowDlight = true
                dlightsGiven = dlightsGiven + 1
            else
                entries[i].allowDlight = false
            end
        end
        Stats.dlightsActive = dlightsGiven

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
                local denied = entry.requested - granted
                if denied > 0 then
                    Stats.priorityDropped = Stats.priorityDropped + denied
                end
            end

            GlobalTick.remaining = GlobalTick.remaining - allocated
        end
    end)

    timer.Create("AshPistol_GroundHashCleanup", 3, 0, function()
        CleanupGroundHash()
    end)

    hook.Add("PlayerFootstep", "AshPistol_FootstepDust", function(ply, pos, foot, sound, volume, filter)
        if not cv_footstep:GetBool() then return end
        if not IsValid(ply) or not ply:Alive() then return end
        if ply ~= LocalPlayer() then return end

        local vel = ply:GetVelocity()
        local speed = vel:Length()
        if speed < 30 then return end

        local nearby = GetNearbyGroundCount(pos)
        if nearby < 2 then return end

        local em = GetPersistentAshEmitter()
        if not em then return end

        local velDir = vel * (1 / math.max(speed, 1))
        local dustCount = math.Clamp(math.floor(speed / 80), 1, 5)

        for i = 1, dustCount do
            local ash = em:Add(ashMat, pos + Vector(math.Rand(-6, 6), math.Rand(-6, 6), 2))
            if ash then
                Stats.particlesTotal = Stats.particlesTotal + 1
                Stats.ashSpawned = Stats.ashSpawned + 1
                Stats.footstepDust = Stats.footstepDust + 1

                local sideVel = Vector(math.Rand(-25, 25), math.Rand(-25, 25), math.Rand(12, 28))
                ash:SetVelocity(sideVel + velDir * math.Rand(8, 25))
                ash:SetDieTime(math.Rand(0.5, 1.1))
                ash:SetStartAlpha(math.Rand(160, 220))
                ash:SetEndAlpha(0)
                ash:SetStartSize(math.Rand(1.6, 2.6))
                ash:SetEndSize(math.Rand(0.6, 1.2))
                ash:SetRoll(math.Rand(0, 360))
                ash:SetRollDelta(math.Rand(-3, 3))
                ash:SetGravity(Vector(0, 0, -90))
                ash:SetAirResistance(35)
                local shade = math.random(28, 62)
                ash:SetColor(shade, shade, shade)
            end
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

    local StreamEmitter = nil
    local StreamAccum = 0
    local StreamLastUpdate = RealTime()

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

        local throttle = GetGlobalThrottle()

        local nowRT = RealTime()
        local dt = nowRT - StreamLastUpdate
        StreamLastUpdate = nowRT
        if dt < 0 then dt = 0 end
        if dt > 0.1 then dt = 0.1 end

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
            dlight.brightness = math.Rand(1.8, 2.6) * throttle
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

        StreamAccum = StreamAccum + dt * 140 * throttle
        if StreamAccum > 20 then StreamAccum = 20 end

        local pCount = math.floor(StreamAccum)
        StreamAccum = StreamAccum - pCount

        for i = 1, pCount do
            local fMat = flameMats[math.random(1, #flameMats)]
            local p = StreamEmitter:Add(fMat, muzzlePos + VectorRand() * 1.5)
            if p then
                Stats.particlesTotal = Stats.particlesTotal + 1
                Stats.flameSpawned = Stats.flameSpawned + 1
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
                    Stats.particlesTotal = Stats.particlesTotal + 1
                    Stats.emberSpawned = Stats.emberSpawned + 1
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

    hook.Add("HUDPaint", "AshPistol_DebugHUD", function()
        if not cv_debug:GetBool() then return end

        local ply = LocalPlayer()
        if not IsValid(ply) then return end

        local wep = ply:GetActiveWeapon()
        if not IsValid(wep) or wep:GetClass() ~= "weapon_ash_pistol" then return end

        local fps = math.floor(1 / math.max(FrameTime(), 0.001))
        local fpsColor = fps >= 50 and Color(120, 255, 120) or (fps >= 30 and Color(255, 220, 100) or Color(255, 90, 90))
        local throttleColor = Stats.currentThrottle >= 0.85 and Color(120, 255, 120) or (Stats.currentThrottle >= 0.5 and Color(255, 220, 100) or Color(255, 90, 90))
        local maxEffects = cv_max_effects:GetInt()
        local overload = maxEffects > 0 and Stats.currentActive >= math.floor(maxEffects * 0.75)
        local dlightBudget = cv_dlight_budget:GetInt()

        local lines = {
            { "=== Ashen Dissolver Debug HUD ===", Color(255, 200, 100) },
            { string.format("FPS: %d | Active: %d/%d | Dlights: %d/%d", fps, Stats.currentActive, maxEffects, Stats.dlightsActive, dlightBudget), fpsColor },
            { string.format("Throttle: %.2f  (min_fps=%d)", Stats.currentThrottle, cv_minfps:GetInt()), throttleColor },
            { string.format("Particle rate: %d/s | Persistent: %d", Stats.currentRate, Stats.persistentParticles), color_white },
            { string.format("Ground cells: %d | Footstep dust: %d", Stats.groundCells, Stats.footstepDust), Color(180, 255, 180) },
            { string.format("Prio dropped: %d | Rejected: %d | Degraded: %d", Stats.priorityDropped, Stats.effectsRejected, Stats.effectsDegraded), Color(255, 180, 180) },
            { string.format("Cap hits: %d", Stats.persistentCapHits), Color(255, 180, 180) },
            { string.format("Total: %d  (F=%d A=%d E=%d G=%d PA=%d)", Stats.particlesTotal, Stats.flameSpawned, Stats.ashSpawned, Stats.emberSpawned, Stats.groundPileSpawned, Stats.fallingAshSpawned), color_white },
            { string.format("Effects: started=%d ended=%d", Stats.effectsStarted, Stats.effectsEnded), Color(200, 220, 255) },
            { string.format("Pool: b=%d r=%d | Bone: b=%d r=%d | MeshFail=%d", Stats.poolBuilds, Stats.poolReused, Stats.boneBuilds, Stats.boneReused, Stats.meshFail), Color(180, 220, 255) },
            { string.format("LOD off=%s | rate=%.2f | ground=%.2f | life=%.2f | footstep=%s", cv_lod_off:GetBool() and "ON" or "OFF", cv_rate_scale:GetFloat(), cv_ground_density:GetFloat(), cv_persistent_life:GetFloat(), cv_footstep:GetBool() and "ON" or "OFF"), Color(200, 200, 200) },
            { "LMB: fire | RMB: spawn props | ash_debug_reset", Color(200, 200, 200) },
        }

        local x, y = 20, 20
        for _, line in ipairs(lines) do
            draw.SimpleText(line[1], "DermaDefaultBold", x, y, line[2], TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            y = y + 18
        end

        if overload then
            draw.SimpleText(string.format("WARNING: Many active effects (%d/%d) - FPS may drop", Stats.currentActive, maxEffects),
                "DermaDefaultBold", 20, y + 4, Color(255, 140, 80), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        end
    end)

    hook.Add("Think", "AshPistol_LogStats", function()
        if not cv_debug:GetBool() then return end
        local now = RealTime()
        local dt = now - Stats.lastParticleTime
        if dt >= 1.0 then
            Stats.currentRate = math.floor((Stats.particlesTotal - Stats.lastParticleCount) / dt)
            Stats.lastParticleCount = Stats.particlesTotal
            Stats.lastParticleTime = now
        end

        if now - Stats.lastLog > 2.0 then
            Stats.lastLog = now
            print(string.format("[AshDebug] FPS=%d Active=%d Throttle=%.2f Rate=%d/s Persistent=%d Dlights=%d Cells=%d Steps=%d PrioDrop=%d Rejected=%d Degraded=%d CapHit=%d Total=%d (F=%d A=%d E=%d G=%d PA=%d) Started=%d Ended=%d PoolB=%d PoolR=%d BoneB=%d BoneR=%d MeshFail=%d",
                math.floor(1 / math.max(FrameTime(), 0.001)),
                Stats.currentActive,
                Stats.currentThrottle,
                Stats.currentRate,
                Stats.persistentParticles,
                Stats.dlightsActive,
                Stats.groundCells,
                Stats.footstepDust,
                Stats.priorityDropped,
                Stats.effectsRejected,
                Stats.effectsDegraded,
                Stats.persistentCapHits,
                Stats.particlesTotal,
                Stats.flameSpawned,
                Stats.ashSpawned,
                Stats.emberSpawned,
                Stats.groundPileSpawned,
                Stats.fallingAshSpawned,
                Stats.effectsStarted,
                Stats.effectsEnded,
                Stats.poolBuilds,
                Stats.poolReused,
                Stats.boneBuilds,
                Stats.boneReused,
                Stats.meshFail
            ))
        end
    end)
end
