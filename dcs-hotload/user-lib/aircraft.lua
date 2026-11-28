-------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Aircraft builder for hotload runs: spawns one AI aircraft on a route, with its tasks and options.
--
--   local Aircraft = Hotload.load("aircraft")
--   local group = Aircraft.spawn({ name = "...", type = "FA-18C_hornet", country = country.id.USA, from = { x =, y = }, to = { x =, y = },
--                                  alt = 9144, speed = 245, payload = { ... }, tasks = { Aircraft.attackUnitTask(unit, 32768, "All") },
--                                  invisible = true })
--
-- Points are mission coordinates: x north, y east. Headings are radians, 0 north, clockwise.
-- Written from Skynet's in-sim test helper (test/insim/dcs-hotload/user-lib/insim-world.lua, spawnAircraft), without its test context.
-------------------------------------------------------------------------------------------------------------------------------------------------------------
local Aircraft = {}

Aircraft.DefaultSkill = "Excellent"
Aircraft.DefaultCallsign = { [1] = 1, [2] = 1, [3] = 1, name = "Enfield11" }
Aircraft.ViaDistance = 2000 -- metres from the start to the waypoint that carries the tasks

-- What each flag of a spec does to the aircraft's controller
Aircraft.Flags = {
  invisible = function(controller)
    controller:setCommand({ id = "SetInvisible", params = { value = true } })
  end,
  immortal = function(controller)
    controller:setCommand({ id = "SetImmortal", params = { value = true } })
  end,
  ignoreThreats = function(controller)
    controller:setOption(AI.Option.Air.id.REACTION_ON_THREAT, AI.Option.Air.val.REACTION_ON_THREAT.NO_REACTION)
  end,
}

-------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Geometry
-------------------------------------------------------------------------------------------------------------------------------------------------------------
function Aircraft.headingTo(from, to)
  local heading = math.atan2(to.y - from.y, to.x - from.x)
  if heading < 0 then
    heading = heading + 2 * math.pi
  end
  return heading
end

function Aircraft.pointAlong(from, heading, metres)
  return { x = from.x + metres * math.cos(heading), y = from.y + metres * math.sin(heading) }
end

function Aircraft.distance(from, to)
  return math.sqrt((to.x - from.x) ^ 2 + (to.y - from.y) ^ 2)
end

--- A DCS object's position as a map point { x, y }.
function Aircraft.mapPointOf(object)
  local p = object:getPoint()
  return { x = p.x, y = p.z }
end

-------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Tasks
-------------------------------------------------------------------------------------------------------------------------------------------------------------
--- Attack one unit. `weaponType` is a Mission Editor weaponTable number (MissionEditor/modules/me_action_db.lua):
--- 32768 anti-radiation missiles, 14 guided bombs, 240 iron bombs, 1835008 standard air-to-surface missiles.
--- `expend`: "One", "Two", "Four", "Quarter", "Half", "All".
function Aircraft.attackUnitTask(unit, weaponType, expend)
  return {
    id = "AttackUnit",
    number = 1,
    enabled = true,
    auto = false,
    params = {
      unitId = unit:getID(),
      weaponType = weaponType,
      expend = expend or "All",
      attackQtyLimit = false,
      attackQty = 1,
      groupAttack = false,
      altitudeEnabled = false,
      directionEnabled = false,
      direction = 0,
    },
  }
end

-------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Spawning
-------------------------------------------------------------------------------------------------------------------------------------------------------------
function Aircraft.waypoint(point, spec, tasks)
  return {
    x = point.x,
    y = point.y,
    alt = spec.alt,
    alt_type = spec.altType or "BARO",
    type = "Turning Point",
    action = "Turning Point",
    speed = spec.speed,
    speed_locked = true,
    ETA = 0,
    ETA_locked = false,
    formation_template = "",
    task = { id = "ComboTask", params = { tasks = tasks or {} } },
  }
end

--- Spawns one aircraft in the air at `spec.from`, flying through `spec.via` to `spec.to`, and returns its group.
--- spec: name (group, and unit), type, country, from, to, via (default: ViaDistance ahead of `from`), heading (default: towards `via`),
---       alt (m), altType ("BARO"), speed (m/s), payload, skill, callsign, tasks (put on `via`: DCS ignores a task on an air-started
---       group's first waypoint), roe (an AI.Option.Air.val.ROE value), and the Flags (invisible, immortal, ignoreThreats).
--- A group already spawned under the same name is replaced.
function Aircraft.spawn(spec)
  assert(spec.name and spec.type and spec.country and spec.from and spec.to and spec.alt and spec.speed and spec.payload,
    "Aircraft.spawn: name, type, country, from, to, alt, speed and payload are required")
  local via = spec.via or Aircraft.pointAlong(spec.from, Aircraft.headingTo(spec.from, spec.to), Aircraft.ViaDistance)
  local heading = spec.heading or Aircraft.headingTo(spec.from, via)

  local groupData = {
    name = spec.name,
    task = spec.task or "Nothing",
    taskSelected = true,
    hidden = false,
    uncontrolled = false,
    start_time = 0,
    route = { points = { Aircraft.waypoint(spec.from, spec, {}), Aircraft.waypoint(via, spec, spec.tasks), Aircraft.waypoint(spec.to, spec, {}) } },
    units = {
      {
        name = spec.name,
        type = spec.type,
        skill = spec.skill or Aircraft.DefaultSkill,
        x = spec.from.x,
        y = spec.from.y,
        alt = spec.alt,
        alt_type = spec.altType or "BARO",
        speed = spec.speed,
        heading = heading,
        psi = -heading,
        payload = spec.payload,
        callsign = spec.callsign or Aircraft.DefaultCallsign,
      },
    },
  }

  local group = coalition.addGroup(spec.country, Group.Category.AIRPLANE, groupData)
  if group == nil then
    error("Aircraft.spawn: " .. spec.name .. " did not spawn", 2)
  end

  local controller = group:getController()
  if spec.roe then
    controller:setOption(AI.Option.Air.id.ROE, spec.roe)
  end
  for flag, apply in pairs(Aircraft.Flags) do
    if spec[flag] then
      apply(controller)
    end
  end
  return group
end

--- Replaces the group's route (and the tasks on it) with one through `points` ({ x, y } each), at `alt` and `speed`.
function Aircraft.flyRoute(group, points, alt, speed)
  local route = {}
  for i, point in ipairs(points) do
    route[i] = Aircraft.waypoint(point, { alt = alt, speed = speed }, {})
  end
  group:getController():setTask({ id = "Mission", params = { route = { points = route } } })
end

--- Destroys the group named `name`; true when there was one.
function Aircraft.destroy(name)
  local group = Group.getByName(name)
  if group and group:isExist() then
    group:destroy()
    return true
  end
  return false
end

return Aircraft
