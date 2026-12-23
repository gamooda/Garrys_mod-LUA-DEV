local report = {
    title = "Garry's Mod Garland Dedicated Server Test",
    tests = {},
    passed = 0,
    failed = 0
}

file.CreateDir("garland_ci")
file.Write("garland_ci/script-loaded.txt", os.date("!%Y-%m-%dT%H:%M:%SZ"))
print("[GARLAND_CI] SCRIPT_LOADED")

local function record(name, passed, details)
    report.tests[#report.tests + 1] = {
        name = name,
        passed = passed and true or false,
        details = tostring(details or "")
    }

    if passed then
        report.passed = report.passed + 1
    else
        report.failed = report.failed + 1
    end

    print("[GARLAND_CI] " .. name .. "=" .. (passed and "PASS" or "FAIL") .. " " .. tostring(details or ""))
end

local function countRopeParts(controller)
    local count = 0
    local valid = 0
    local classes = {}

    for _, part in ipairs(controller.RopeParts or {}) do
        if IsValid(part) then
            valid = valid + 1
            count = count + 1
            local class = part:GetClass()
            classes[class] = (classes[class] or 0) + 1
        end
    end

    return count, valid, classes
end

local function createController(origin, owner)
    local controller = ents.Create("sent_festive_garland")
    if not IsValid(controller) then return end

    controller:Spawn()
    controller:Activate()

    if not controller:StartThrow(origin, Vector(1, 0, 0), vector_origin, owner) then
        controller:Remove()
        return
    end

    return controller
end

local function finishReport()
    report.engine = VERSIONSTR or "Garry's Mod Dedicated Server"
    report.map = game.GetMap()
    report.timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ")
    report.result = report.failed == 0 and "PASS" or "FAIL"

    file.CreateDir("garland_ci")
    file.Write("garland_ci/results.json", util.TableToJSON(report, true))

    print("[GARLAND_CI] SUMMARY passed=" .. report.passed .. " failed=" .. report.failed)
    print("[GARLAND_CI] RESULT=" .. report.result)

    timer.Simple(2, function()
        game.ConsoleCommand("quit\n")
    end)
end

local function executeGarlandTests()
    if report.started then return end
    report.started = true
    file.Write("garland_ci/test-started.txt", os.date("!%Y-%m-%dT%H:%M:%SZ"))
    print("[GARLAND_CI] TEST_STARTED")

    local entityDefinition = scripted_ents.GetStored("sent_festive_garland")
    record("addon_entity_registered", entityDefinition ~= nil, entityDefinition and "sent_festive_garland is registered" or "entity registration missing")

    if not entityDefinition then
        finishReport()
        return
    end

    local props = {}

    for index = 1, 5 do
        local prop = ents.Create("prop_physics")

        if IsValid(prop) then
            prop:SetModel("models/props_c17/oildrum001.mdl")
            prop:SetPos(Vector(260 + (index - 1) * 180, 0, 48))
            prop:Spawn()
            prop:Activate()

            local physics = prop:GetPhysicsObject()
            if IsValid(physics) then
                physics:EnableMotion(false)
            end

            props[#props + 1] = prop
        end
    end

    record("five_physics_props_created", #props == 5, "created=" .. #props)

    local wrappedControllers = 0
    local totalRopeParts = 0
    local totalValidRopeParts = 0

    for index, prop in ipairs(props) do
        local origin = prop:GetPos() + Vector(-180, -110, 110)
        local controller = createController(origin, prop)

        if IsValid(controller) then
            local minimum = prop:OBBMins()
            local maximum = prop:OBBMaxs()
            local hitLocal = Vector(maximum.x, 0, (minimum.z + maximum.z) * 0.5)
            local hitPosition = prop:LocalToWorld(hitLocal)

            controller:FinalizeThrow(hitPosition, prop, 0)

            local parts, valid, classes = countRopeParts(controller)
            totalRopeParts = totalRopeParts + parts
            totalValidRopeParts = totalValidRopeParts + valid

            if controller:GetWrapped() then
                wrappedControllers = wrappedControllers + 1
            end

            record(
                "prop_" .. index .. "_wrapped",
                controller:GetWrapped() and parts >= 13 and valid == parts,
                "wrapped=" .. tostring(controller:GetWrapped()) .. " rope_parts=" .. parts .. " valid=" .. valid .. " classes=" .. util.TableToJSON(classes or {})
            )
        else
            record("prop_" .. index .. "_wrapped", false, "controller creation failed")
        end
    end

    record("five_garlands_created", wrappedControllers == 5, "wrapped=" .. wrappedControllers)
    record("native_rope_entities_valid", totalRopeParts >= 65 and totalValidRopeParts == totalRopeParts, "parts=" .. totalRopeParts .. " valid=" .. totalValidRopeParts)

    local worldOrigin = Vector(-320, 0, 120)
    local worldController = createController(worldOrigin, props[1] or game.GetWorld())

    if IsValid(worldController) then
        worldController:FinalizeThrow(worldOrigin + Vector(180, 0, -30), game.GetWorld(), 0)
        local parts, valid, classes = countRopeParts(worldController)
        record("world_anchor_created", parts >= 1 and valid == parts, "rope_parts=" .. parts .. " valid=" .. valid .. " classes=" .. util.TableToJSON(classes or {}))
    else
        record("world_anchor_created", false, "controller creation failed")
    end

    report.props = #props
    report.wrapped_garlands = wrappedControllers
    report.native_rope_parts = totalRopeParts
    report.native_rope_parts_valid = totalValidRopeParts
    report.wrap_segments = 12
    report.test_geometry = {
        model = "models/props_c17/oildrum001.mdl",
        start_offset = {-180, -110, 110},
        hit_local = "positive X side, center height",
        wrap_segments = 12
    }

    finishReport()
end

hook.Add("InitPostEntity", "GarlandCIInitPostEntity", function()
    print("[GARLAND_CI] INIT_POST_ENTITY")
    timer.Simple(2, executeGarlandTests)
end)

timer.Simple(25, executeGarlandTests)
