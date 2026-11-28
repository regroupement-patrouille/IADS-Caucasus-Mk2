-------------------------------------------------------------------------------------------------------------------------------------------------------------
-- SAM runs: the runs this mission offers, flown by AI, to watch in game how Skynet's sites behave. No verdict: a run that does not
-- go as expected is analysed by hand (dcs.log: "SAM RUNS:" lines, and Skynet's own).
--
--   F10 > Hotload > SAM runs, or from the mission folder:
--   python dcs-hotload/bin/hotload.py run -e "return Hotload.load('sam-runs').sa10GudautaHarm()"
--   python dcs-hotload/bin/hotload.py run -e "return Hotload.load('sam-runs').clear()"
--
-- Needs the mission's MissionIads (src/scripts/mission-iads.lua) for the map view; the runs spawn without it.
-------------------------------------------------------------------------------------------------------------------------------------------------------------
local Aircraft = Hotload.load("aircraft")

-- State that must survive a reload: what the runs spawned, and the shot handler registered with DCS
SamRuns = SamRuns or {}
SamRuns.spawned = SamRuns.spawned or {} -- group name -> true
SamRuns.watchedShooters = SamRuns.watchedShooters or {} -- unit name -> true

SamRuns.LogPrefix = "SAM RUNS: "
SamRuns.AntiRadiationWeapons = 32768 -- Mission Editor weaponTable

-- F/A-18C as the wingmen of the slot "SA10 Gudauta - BA - 88C": 4 AGM-88C, 2 AIM-9, 2 AIM-120C
SamRuns.HornetHarmPayload = {
  fuel = 4900,
  chaff = 60,
  flare = 60,
  gun = 100,
  ammo_type = 5,
  pylons = {
    [1] = { CLSID = "{5CE2FF2A-645A-4197-B48D-8720AC69394F}" }, -- AIM-9
    [2] = { CLSID = "{B06DD79A-F21E-4EB9-BD9D-AB3844618C93}" }, -- AGM-88C, LAU-118
    [3] = { CLSID = "{B06DD79A-F21E-4EB9-BD9D-AB3844618C93}" },
    [4] = { CLSID = "{40EF17B7-F508-45de-8566-6FFECC0C1AB8}" }, -- AIM-120C
    [6] = { CLSID = "{40EF17B7-F508-45de-8566-6FFECC0C1AB8}" },
    [7] = { CLSID = "{B06DD79A-F21E-4EB9-BD9D-AB3844618C93}" },
    [8] = { CLSID = "{B06DD79A-F21E-4EB9-BD9D-AB3844618C93}" },
    [9] = { CLSID = "{5CE2FF2A-645A-4197-B48D-8720AC69394F}" },
  },
}

-- The SA-10 Gudauta under HARM attack, from the start of the slot "SA10 Gudauta - BA - 88C"
SamRuns.Sa10GudautaHarm = {
  title = "SA10 Gudauta - HARM",
  jet = "SAM run - SA10 Gudauta - HARM",
  site = "MAP-SAM SA-10 Gudauta",
  targetType = "S-300PS 40B6M tr",
  network = "MAP",
  from = { x = -256542.57, y = 410506.31 },
  alt = 9144,
  speed = 244.6,
}

-------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Tools
-------------------------------------------------------------------------------------------------------------------------------------------------------------
--- For DCS callbacks, where Hotload.log does not work
function SamRuns.log(message)
  env.info(SamRuns.LogPrefix .. message)
end

--- The first living unit of `typeName` in the group `groupName`, else nil.
function SamRuns.findUnitOfType(groupName, typeName)
  local group = Group.getByName(groupName)
  if not group or not group:isExist() then
    return nil
  end
  for _, unit in ipairs(group:getUnits() or {}) do
    if unit:isExist() and unit:getTypeName() == typeName then
      return unit
    end
  end
  return nil
end

--- The Skynet IADS that mission-iads.lua built for the network `code` ("MAP", "TBS"), else nil.
function SamRuns.skynetIads(code)
  for _, managedIads in ipairs((MissionIads and MissionIads.ManagedIads) or {}) do
    if managedIads.code == code then
      return managedIads.skynetIads
    end
  end
  return nil
end

-------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Shot log: every weapon a run's aircraft fires, in dcs.log. One handler for every run, registered once.
-------------------------------------------------------------------------------------------------------------------------------------------------------------
function SamRuns.onShotEvent(_, event)
  if event.id ~= world.event.S_EVENT_SHOT or not event.initiator or not event.weapon then
    return
  end
  local ok, shooter = pcall(event.initiator.getName, event.initiator)
  if not ok or not SamRuns.watchedShooters[shooter] then
    return
  end
  local target = event.weapon:getTarget()
  SamRuns.log(string.format("t=%.1f %s fired %s at %s", timer.getTime(), shooter, event.weapon:getTypeName(), target and target:getName() or "no target"))
end

--- Run from Hotload.callOnMain: registers the handler on the first call only.
function SamRuns.watchShots(unitName)
  SamRuns.watchedShooters[unitName] = true
  if not SamRuns.shotHandler then
    SamRuns.shotHandler = { onEvent = SamRuns.onShotEvent }
    world.addEventHandler(SamRuns.shotHandler)
  end
end

function SamRuns.stopWatchingShots()
  if SamRuns.shotHandler then
    world.removeEventHandler(SamRuns.shotHandler)
    SamRuns.shotHandler = nil
  end
  SamRuns.watchedShooters = {}
end

-------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Runs
-------------------------------------------------------------------------------------------------------------------------------------------------------------
--- Shows the network's map view; returns what to say about it.
function SamRuns.showMapView(code)
  local skynetIads = SamRuns.skynetIads(code)
  if not skynetIads then
    return "no " .. code .. " network: no map view"
  end
  -- showMapView arms Skynet's timer: on the main state, not the run's coroutine
  local ok, err = Hotload.callOnMain(function()
    skynetIads:showMapView(true)
  end)
  return ok and (code .. " map view shown") or ("map view failed: " .. tostring(err))
end

--- One invisible F/A-18C fires its 4 HARMs at the SA-10 Gudauta's tracking radar.
function SamRuns.sa10GudautaHarm()
  local run = SamRuns.Sa10GudautaHarm
  local radar = SamRuns.findUnitOfType(run.site, run.targetType)
  if not radar then
    return run.title .. ": no living " .. run.targetType .. " in " .. run.site .. ", nothing spawned"
  end
  local radarPoint = Aircraft.mapPointOf(radar)

  local group = Aircraft.spawn({
    name = run.jet,
    type = "FA-18C_hornet",
    country = country.id.USA,
    from = run.from,
    to = radarPoint,
    alt = run.alt,
    speed = run.speed,
    payload = SamRuns.HornetHarmPayload,
    tasks = { Aircraft.attackUnitTask(radar, SamRuns.AntiRadiationWeapons, "All") },
    invisible = true,
    ignoreThreats = true,
  })
  SamRuns.spawned[run.jet] = true
  local jetName = group:getUnit(1):getName()

  local ok, err = Hotload.callOnMain(function()
    SamRuns.watchShots(jetName)
  end)
  if not ok then
    Hotload.log("shot log failed: %s", tostring(err))
  end
  local mapView = SamRuns.showMapView(run.network)

  local summary = string.format("%s: %s spawned %.0f km from %s (%s); %s", run.title, run.jet, Aircraft.distance(run.from, radarPoint) / 1000,
    radar:getName(), run.targetType, mapView)
  Hotload.log("%s", summary)
  return summary
end

--- Removes every aircraft the runs spawned, and the shot log. The map view stays (F10 "IADS Map" hides it).
function SamRuns.clear()
  local removed = {}
  for name in pairs(SamRuns.spawned) do
    if Aircraft.destroy(name) then
      table.insert(removed, name)
    end
  end
  SamRuns.spawned = {}
  local ok, err = Hotload.callOnMain(SamRuns.stopWatchingShots)
  if not ok then
    Hotload.log("removing the shot log failed: %s", tostring(err))
  end
  table.sort(removed)
  return #removed == 0 and "SAM runs: nothing to remove" or ("SAM runs: removed " .. table.concat(removed, ", "))
end

return SamRuns
