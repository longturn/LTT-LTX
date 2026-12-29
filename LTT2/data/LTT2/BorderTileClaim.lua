border_tile_claim_enabled_default = false
border_fortress_radius_sq_default = 5
border_city_base_radius_sq_default = 15
border_city_size_radius_sq_default = 1
border_restrictinfra_wait_time_default = 0
border_only_claim_infra_default = false
border_claim_lakes_default = false
border_claim_water_default = true
border_workers_claim_tiles_default = false

local List = require("List")

local BorderTileClaim = {}
local BTC = BorderTileClaim

function BTC:enabled()
  return border_tile_claim_enabled or border_tile_claim_enabled_default
end

function BTC:fortress_radius_sq()
  return border_fortress_radius_sq or border_fortress_radius_sq_default
end

function BTC:city_base_radius_sq()
  return border_city_base_radius_sq or border_city_base_radius_sq_default
end

function BTC:city_size_radius_sq()
  return border_city_size_radius_sq or border_city_size_radius_sq_default
end

function BTC:restrictinfra_wait_time()
  return border_restrictinfra_wait_time or
      border_restrictinfra_wait_time_default
end

function BTC:only_claim_infra()
  return border_only_claim_infra or border_only_claim_infra_default
end

function BTC:claim_lakes()
  return border_claim_lakes or border_claim_lakes_default
end

function BTC:claim_water()
  return border_claim_water or border_claim_water_default
end

function BTC:workers_claim_tiles()
  return border_workers_claim_tiles or border_workers_claim_tiles_default
end

function BTC:tile_tag(tile)
  return string.format("#%d (%d, %d)", tile.id, tile.nat_x, tile.nat_y)
end

function BTC:player_tag(player)
  return string.format("%s [id:%d, %s]",
                       player.name, player.id, player.nation:rule_name())
end

function BTC:logging_enabled(category)
  return _G[string.format("border_logging_%s", category)] or false
end

function BTC:logging_set(category, enabled)
  _G[string.format("border_logging_%s", category)] = enabled or nil
end

function BTC:log(category, message, ...)
  if not BTC:logging_enabled(category) then return end
  log.normal("[%s] %s", category, string.format(message, ...))
end

function BTC:city_radius_sq(city)
  return BTC:city_base_radius_sq() + BTC:city_size_radius_sq() * city.size
end

function BTC:city_radius_iterate(city)
  return city.tile:circle_iterate(BTC:city_radius_sq(city))
end

function BTC:fortress_radius_iterate(tile)
  return tile:circle_iterate(BTC:fortress_radius_sq())
end

function BTC:get_map_info()
  local map = BTC.map_info
  if not BTC.map_info then
    map = {
      tile_count = 0,
      width = 0,
      height = 0,
      max_x = 0,
      max_y = 0
    }
    for tile in find.tiles_iterate() do
      map.tile_count = math.max(map.tile_count, tile.id)
      map.max_x = math.max(map.max_x, tile.nat_x)
      map.max_y = math.max(map.max_y, tile.nat_y)
    end
    map.width = map.max_x + 1
    map.height = map.max_y + 1
    BTC.map_info = map
  end
  return map
end

function BTC:unit_can_claim_tiles(unit)
  if BTC:workers_claim_tiles() then
    if unit.utype:has_flag("Settlers") then return true end
  end
  if unit.unit_class:has_flag("DoesntOccupyTile") then return false end
  if unit.utype:has_flag("NonMil") then return false end
  return true
end

function BTC:tile_owner(tile)
  if tile:city() then return tile:city().owner end
  for unit in tile:units_iterate() do
    if BTC:unit_can_claim_tiles(unit) then
      return unit.owner
    end
  end
  return tile.owner
end

function BTC:max_city_id()
  local max = 0
  for player in find.players_iterate() do
    for city in player:cities_iterate() do
      max = math.max(max, city.id)
    end
  end
  return max
end

function BTC:cities_iterate()
  local cities = { n = 0 }
  for player in find.players_iterate() do
    for city in player:cities_iterate() do
      cities[city.id] = city
      if cities.n < city.id then cities.n = city.id end
    end
  end
  local index = -1
  local city
  return function()
    city = nil
    while city == nil and index <= cities.n do
      index = index + 1
      city = cities[index]
    end
    return city
  end
end

function BTC:calculate_claims()
  local claims = {}
  local max_city_id = BTC:max_city_id()
  for city in BTC:cities_iterate() do
    for tile in BTC:city_radius_iterate(city) do
      local claim = claims[tile]
      local sq_distance = tile:sq_distance(city.tile)
      if not claim or sq_distance < claim.sq_distance then
        claims[tile] = { claimer = city.tile, sq_distance = sq_distance }
      end
    end
    BTC:log("calculate_claims", "Calculating claims for city #%d of %d",
            city.id, max_city_id)
    server.script_execution_progress(city.id, max_city_id)
  end
  local tile_count = BTC:get_map_info().tile_count
  for fort in find.tiles_iterate() do
    if fort:has_extra("Fortress") then
      for tile in BTC:fortress_radius_iterate() do
        local claim = claims[tile]
        local sq_distance = tile:sq_distance(fort)
        if not claim or sq_distance < claim.sq_distance then
          claims[tile] = { claimer = fort, sq_distance = sq_distance }
        end
      end
      BTC:log("calculate_claims", "Calculating claims for for #%d of %d",
              fort.id, tile_count)
      server.script_execution_progress(fort.id, tile_count)
    end
  end
  return claims
end

function BTC:tile_claimable(tile)
  if tile:city() then return false end
  if tile:has_extra("Claimed") then return false end
  if BTC:tile_owner(tile) ~= nil then return true end
  if BTC:only_claim_infra() then
    if tile:has_extra("Road") then return true end
    if tile:has_extra("Railroad") then return true end
    if tile:has_extra("Maglev") then return true end
    if tile:has_extra("Irrigation") then return true end
    if tile:has_extra("Mine") then return true end
    if tile:has_extra("Fortress") then return true end
    if tile:has_extra("Pre-Fortress") then return true end
    if tile:has_extra("Airbase") then return true end
    if BTC:claim_water() then
      if tile.terrain == find.terrain("Lake") then
        if BTC:claim_lakes() and tile:has_extra("Buoy") then return true end
      else
        if tile:has_extra("Buoy") then return true end
        if tile:has_extra("Oil Platform") then return true end
      end
    end
    return false
  else
    if not BTC:claim_lakes() or not BTC:claim_water() then
      if tile.terrain == find.terrain("Lake") then return false end
    end
    if not BTC:claim_water() then
      if tile.terrain == find.terrain("Ocean") then return false end
      if tile.terrain == find.terrain("Deep Ocean") then return false end
    end
    if tile.terrain == find.terrain("Inaccessible") then return false end
    return true
  end
end

function BTC:border_update()
  local claims = BTC:calculate_claims()
  local tile_count = BTC:get_map_info().tile_count
  for tile in find.tiles_iterate() do
    if claims[tile] and BTC:tile_claimable(tile) then
      local owner = BTC:tile_owner(tile) or
          BTC:tile_owner(claims[tile].claimer)
      tile:create_owned_extra("Claimed", owner)
      BTC:log("border_update", "Tile %s claimed by %s",
              BTC:tile_tag(tile), BTC:player_tag(owner))
    elseif tile:has_extra("Claimed") and not claims[tile] then
      tile:remove_extra("Claimed")
      BTC:log("border_update", "Tile %s becomes unclaimed",
              BTC:tile_tag(tile))
    end
    server.script_execution_progress(tile.id, tile_count)
  end
end

function BTC:last_action_time_key(tile)
  return string.format("btc_last_action_time_%d", tile.id)
end

function BTC:tile_last_action_time(tile)
  return _G[BTC:last_action_time_key(tile)] or 0
end

function BTC:last_action_turn_key(tile)
  return string.format("btc_last_action_turn_%d", tile.id)
end

function BTC:tile_last_action_turn(tile)
  return _G[BTC:last_action_turn_key(tile)] or -1
end

function BTC:update_last_action(tile)
  _G[BTC:last_action_time_key(tile)] = os.time()
  _G[BTC:last_action_turn_key(tile)] = game.current_turn()
  BTC:log("update_last_action", "Last tile action for %s was at %d on T%d",
          BTC:tile_tag(tile), os.time(), game.current_turn())
end

function BTC:tile_is_waiting(tile)
  if BTC:restrictinfra_wait_time() <= 0 then return false end
  if BTC:tile_last_action_turn(tile) ~= game.current_turn() - 1 then
    return false
  end
  local elapsed = os.time() - BTC:tile_last_action_time(tile)
  return elapsed < BTC:restrictinfra_wait_time()
end

function BTC:tile_unblock_time(tile)
  if not BTC:tile_is_waiting(tile) then return nil end
  return BTC:tile_last_action_time(tile) + BTC:restrictinfra_wait_time()
end

function BTC:claim_key(tile)
  return string.format("btc_claim_%d", tile.id)
end

function BTC:snapshot_border_ownership()
  for tile in find.tiles_iterate() do
    _G[BTC:claim_key(tile)] = tile.owner and tile.owner.id or nil
  end
end

function BTC:tile_claim_owner(tile)
  local owner_id = _G[BTC:claim_key(tile)]
  if not owner_id then return nil end
  return find.player(owner_id)
end

function BTC:tile_remove_claim(tile)
  tile:remove_extra("Claimed")
  _G[BTC:claim_key(tile)] = nil
  BTC:update_last_action(tile)
end

function BTC:can_unblock_extra(tile, extra_name)
  if not tile:has_extra(extra_name) then return false end
  for unit in tile:units_iterate() do
    if unit.activity_name == "Pillage" and
        unit.activity_target_name == extra_name then
      return false
    end
  end
  return true
end

function BTC:block_maglev(tile)
  tile:create_extra("Maglev (Disabled)")
  BTC:block_railroad(tile)
  tile:remove_extra("Maglev")
  BTC:log("restrictinfra", "Blocking maglev on tile %s", BTC:tile_tag(tile))
end

function BTC:block_railroad(tile)
  tile:create_extra("Railroad (Blocked)")
  BTC:block_road(tile)
  tile:remove_extra("Railroad")
  BTC:log("restrictinfra", "Blocking railroad on tile %s", BTC:tile_tag(tile))
end

function BTC:block_road(tile)
  tile:create_extra("Road (Blocked)")
  tile:remove_extra("Road")
  BTC:log("restrictinfra", "Blocking road on tile %s", BTC:tile_tag(tile))
end

function BTC:block_river(tile)
  tile:create_extra("River (Blocked)")
  tile:remove_extra("River")
  BTC:log("restrictinfra", "Blocking river on tile %s", BTC:tile_tag(tile))
end

function BTC:unblock_maglev(tile)
  tile:create_extra("Maglev")
  BTC:unblock_railroad(tile)
  tile:remove_extra("Maglev (Disabled)")
  BTC:log("restrictinfra", "Unblocking maglev on tile %s", BTC:tile_tag(tile))
end

function BTC:unblock_railroad(tile)
  tile:create_extra("Railroad")
  BTC:unblock_road(tile)
  tile:remove_extra("Railroad (Blocked)")
  BTC:log("restrictinfra", "Unblocking railroad on tile %s", BTC:tile_tag(tile))
end

function BTC:unblock_road(tile)
  tile:create_extra("Road")
  tile:remove_extra("Road (Blocked)")
  BTC:log("restrictinfra", "Unblocking road on tile %s", BTC:tile_tag(tile))
end

function BTC:unblock_river(tile)
  tile:create_extra("River")
  tile:remove_extra("River (Blocked)")
  BTC:log("restrictinfra", "Unblocking river on tile %s", BTC:tile_tag(tile))
end

function BTC:tile_block_extras(tile)
  if tile:has_extra("Maglev") then
    BTC:block_maglev(tile)
  elseif tile:has_extra("Railroad") then
    BTC:block_railroad(tile)
  elseif tile:has_extra("Road") then
    BTC:block_road(tile)
  end
  if tile:has_extra("River") then
    BTC:block_river(tile)
  end
end

function BTC:tile_unblock(tile)
  if BTC:can_unblock_extra(tile, "Maglev (Disabled)") then
    BTC:unblock_maglev(tile)
  elseif BTC:can_unblock_extra(tile, "Railroad (Blocked)") then
    BTC:unblock_railroad(tile)
  elseif BTC:can_unblock_extra(tile, "Road (Blocked)") then
    BTC:unblock_road(tile)
  end
  if tile:has_extra("River (Blocked)") then
    BTC:unblock_river(tile)
  end
end

function BTC:clear_blockages()
  for tile in find.tiles_iterate() do
    if not BTC:tile_is_waiting(tile) then
      BTC:tile_unblock(tile)
    end
  end
end

function BTC:players_can_share_tiles(player1, player2)
  local function get_owned_tile(player)
    for unit in player:units_iterate() do
      return unit.tile
    end
    for city in player:cities_iterate() do
      return city.tile
    end
  end
  local tile = get_owned_tile(player1)
  if tile then
    return not tile:is_enemy(player2)
  end
  tile = get_owned_tile(player2)
  if tile then
    return not tile:is_enemy(player1)
  end
  return false
end

function BTC:unit_tile_capture_check(unit)
  if not unit.tile:has_extra("Claimed") then return end
  if not BTC:unit_can_claim_tiles(unit) then return end
  local original_owner = BTC:tile_claim_owner(unit.tile)
  if not original_owner then return end
  if original_owner == unit.owner then return end
  if BTC:players_can_share_tiles(original_owner, unit.owner) then return end
  BTC:tile_block_extras(unit.tile)
  BTC:tile_remove_claim(unit.tile)
end

function BTC:restrictinfra_queue_reset()
  BTC.restrictinfra_queue = nil
  BTC:restrictinfra_queue_get()
end

function BTC:restrictinfra_queue_get()
  if BTC:restrictinfra_wait_time() <= 0 then return nil end
  if not BTC.restrictinfra_queue then
    local queue = {}
    for tile in find.tiles_iterate() do
      local time = BTC:tile_unblock_time(tile)
      if time then
        table.insert(queue, { tile = tile, time = time })
      end
    end
    table.sort(queue, function(a, b) return a.time < b.time end)
    BTC.restrictinfra_queue = List:new(queue)
  end
  return BTC.restrictinfra_queue
end

function BTC:restrictinfra_wait_check()
  local queue = BTC:restrictinfra_queue_get()
  if queue:is_empty() then return end
  repeat
    local entry = queue:head()
    if entry == nil then return end
    if entry.time < os.time() then return end
    BTC:tile_unblock(entry.tile)
    queue:pop_first()
  until queue:is_empty() or entry.time < os.time()
end

function BTC:signal(event_name, callback_name)
  if signal.defined(event_name, callback_name) then
    signal.remove(event_name, callback_name)
  end
  signal.connect(event_name, callback_name)
  BTC.signals = BTC.signals or {}
  BTC.signals[event_name] = callback_name
end

function BTC:disable()
  for event_name, callback_name in pairs(BTC.signals or {}) do
    if signal.defined(event_name, callback_name) then
      signal.remove(event_name, callback_name)
    end
  end
end

function btc_turn_begin_callback()
  if not BTC:enabled() then return end
  BTC:border_update()
  BTC:snapshot_border_ownership()
  BTC:restrictinfra_queue_reset()
  BTC:clear_blockages()
end

BTC:signal("turn_begin", "btc_turn_begin_callback")

function btc_unit_moved_callback(unit, from, to)
  if not BTC:enabled() then return end
  BTC:unit_tile_capture_check(unit)
end

BTC:signal("unit_moved", "btc_unit_moved_callback")

function btc_pulse_callback()
  if not BTC:enabled() then return end
  if BTC:restrictinfra_wait_time() <= 0 then return end
  BTC:restrictinfra_wait_check()
end

BTC:signal("pulse", "btc_pulse_callback")

function btc_action_started_unit_tile_callback(action, actor, tile)
  if action ~= find.action("User Action 1") then return end -- Unclaim
  if actor.owner ~= tile.owner then
    notify.event(actor.owner, tile, E.UNIT_ILLEGAL_ACTION,
                 "You cannot unclaim a tile you do not own.")
    return
  end
  if not tile:has_extra("Claimed") then
    notify.event(actor.owner, tile, E.UNIT_ILLEGAL_ACTION,
                 "You cannot unclaim a tile that is not claimed.")
    return
  end
  BTC:tile_remove_claim(tile)
end

BTC:signal("action_started_unit_tile", "btc_action_started_unit_tile_callback")

return BorderTileClaim
