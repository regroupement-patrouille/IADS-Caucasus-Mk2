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
SamRuns.watchedShooters = SamRuns.watchedShooters or {} -- unit name -> { harmsLeft =, egress = { group =, points =, alt =, speed = } }
SamRuns.shownMapViews = SamRuns.shownMapViews or {} -- network code -> true when a run showed its map view (clear hides only those)

SamRuns.LogPrefix = "SAM RUNS: "
SamRuns.AntiRadiationWeapons = 32768 -- Mission Editor weaponTable
SamRuns.EmissionTimeout = 900 -- sim seconds a run waits for its target radar to emit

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
  -- the search radar: the DCS AI F/A-18C never fires a HARM at the 40B6M tracking radar, even emitting (DCS 2.9, 2026-11-28)
  targetType = "S-300PS 64H6E sr",
  network = "MAP",
  harms = 4, -- once all are fired, the jet turns back to where it came from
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
-- Shot log: every weapon a run's aircraft fires, in dcs.log; once it has fired all its HARMs, it turns back.
-- One handler for every run, registered once.
-------------------------------------------------------------------------------------------------------------------------------------------------------------
function SamRuns.isHarm(weapon)
  local desc = weapon:getDesc()
  return desc ~= nil and desc.guidance == Weapon.GuidanceType.RADAR_PASSIVE
end

--- Gives the shooter its egress route; called from the event handler, on the main state.
function SamRuns.turnBack(shooter, egress)
  local group = Group.getByName(egress.group)
  if not group or not group:isExist() then
    return
  end
  Aircraft.flyRoute(group, egress.points, egress.alt, egress.speed)
  SamRuns.log(string.format("t=%.1f %s: all HARMs fired, turning back", timer.getTime(), shooter))
end

function SamRuns.onShotEvent(_, event)
  if event.id ~= world.event.S_EVENT_SHOT or not event.initiator or not event.weapon then
    return
  end
  local ok, shooter = pcall(event.initiator.getName, event.initiator)
  local watch = ok and SamRuns.watchedShooters[shooter]
  if not watch then
    return
  end
  local target = event.weapon:getTarget()
  SamRuns.log(string.format("t=%.1f %s fired %s at %s", timer.getTime(), shooter, event.weapon:getTypeName(), target and target:getName() or "no target"))
  if watch.harmsLeft and SamRuns.isHarm(event.weapon) then
    watch.harmsLeft = watch.harmsLeft - 1
    if watch.harmsLeft <= 0 then
      watch.harmsLeft = nil
      SamRuns.turnBack(shooter, watch.egress)
    end
  end
end

--- Run from Hotload.callOnMain: registers the handler on the first call only. `watch`: { harmsLeft =, egress = } or {} to log only.
function SamRuns.watchShots(unitName, watch)
  SamRuns.watchedShooters[unitName] = watch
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
--- Shows (show true) the network's map view without its coverage lines, or hides (show false) a map view a run showed, its coverage
--- lines back on for the F10 "IADS ..." menus. Returns what to say about it.
function SamRuns.toggleMapView(code, show)
  local skynetIads = SamRuns.skynetIads(code)
  if not skynetIads then
    return "no " .. code .. " network: no map view"
  end
  if not show and not SamRuns.shownMapViews[code] then
    return code .. " map view not shown by a run: left as it is"
  end

  -- showMapView arms Skynet's timer, hiding removes it: on the main state, not the run's coroutine
  local ok, err = Hotload.callOnMain(function()
    local coverage = SkynetIADSMapView.layers.coverage
    if show then
      -- a view already shown (from the F10 "IADS ..." menus) is left as it is, and clear leaves it too
      if not skynetIads:isMapViewShown() then
        skynetIads:getMapViewSettings():setLayer(coverage, false)
        skynetIads:showMapView(true)
        SamRuns.shownMapViews[code] = true
      end
    else
      skynetIads:showMapView(false)
      skynetIads:getMapViewSettings():setLayer(coverage, true)
      SamRuns.shownMapViews[code] = nil
    end
  end)
  if not ok then
    return code .. " map view failed: " .. tostring(err)
  elseif not show then
    return code .. " map view hidden"
  elseif SamRuns.shownMapViews[code] then
    return code .. " map view shown, no coverage lines"
  end
  return code .. " map view already shown: left as it is"
end

--- Gives the jet its HARM attack once the target radar emits, and returns what to say about it. Waits: the run stays active until then.
--- The DCS AI picks its anti-radiation target when the attack task starts: given while the radar is dark, the task never fires,
--- even once the radar emits (DCS 2.9, 2026-11-28). So the jet flies its route with no attack task until the radar is on.
function SamRuns.attackWhenEmitting(group, radar)
  local emitting = Hotload.waitFor(function()
    return not group:isExist() or not radar:isExist() or radar:getRadar()
  end, SamRuns.EmissionTimeout)
  if not group:isExist() then
    return "the jet is gone before " .. radar:getName() .. " emitted"
  elseif not radar:isExist() then
    return radar:getName() .. " is gone"
  elseif not emitting then
    return radar:getName() .. " never emitted"
  end
  group:getController():pushTask(Aircraft.attackUnitTask(radar, SamRuns.AntiRadiationWeapons, "All"))
  local jetPoint = Aircraft.mapPointOf(group:getUnit(1))
  return string.format("%s emitting: HARM attack given %.0f km out", radar:getName(), Aircraft.distance(jetPoint, Aircraft.mapPointOf(radar)) / 1000)
end

--- One F/A-18C fires its 4 HARMs at the SA-10 Gudauta's search radar, then flies back to its start point. Visible, so that the
--- network sees it and wakes the SA-10 (a dark radar gives a HARM nothing to fire at); it does not react to threats.
--- The run ends once the attack is given (see attackWhenEmitting).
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
    task = "SEAD", -- under "Nothing", the AI never fires its HARMs (DCS 2.9, 2026-11-28)
    tasks = {}, -- the attack comes once the radar emits
    ignoreThreats = true,
  })
  SamRuns.spawned[run.jet] = true
  local jetName = group:getUnit(1):getName()

  local watch = { harmsLeft = run.harms, egress = { group = run.jet, points = { run.from }, alt = run.alt, speed = run.speed } }
  local ok, err = Hotload.callOnMain(function()
    SamRuns.watchShots(jetName, watch)
  end)
  if not ok then
    Hotload.log("shot log failed: %s", tostring(err))
  end
  local mapView = SamRuns.toggleMapView(run.network, true)

  Hotload.log("%s: %s spawned %.0f km from %s (%s); %s", run.title, run.jet, Aircraft.distance(run.from, radarPoint) / 1000,
    radar:getName(), run.targetType, mapView)
  local attack = SamRuns.attackWhenEmitting(group, radar)
  Hotload.log("%s", attack)
  return run.title .. ": " .. attack .. "; " .. mapView
end

--- Removes every aircraft the runs spawned, the shot log, and the map views the runs showed.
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

  local codes = {}
  for code in pairs(SamRuns.shownMapViews) do
    table.insert(codes, code)
  end
  for _, code in ipairs(codes) do
    Hotload.log("%s", SamRuns.toggleMapView(code, false))
  end

  return #removed == 0 and "SAM runs: nothing to remove" or ("SAM runs: removed " .. table.concat(removed, ", "))
end

return SamRuns
