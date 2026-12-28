-- Emerald 3D, relay: who won, and what happens when somebody leaves a battle. room.fight = the seats that are still busy with it. GPL-3.0.
return function(Relay, on)
  function Relay:othersFight(room, but)
    for _, m in ipairs(room.members) do if m ~= but and m.s and room.fight and room.fight[m.seat] then return true end end
    return false
  end

  -- Looks at a message that was passed on. Generation 3 says itself when a battle starts, also a second one in the same room.
  function Relay:watch(room, m, inner)
    if room.intent ~= "battle" then return end
    if inner.type == "forfeit" then
      self:report(room, m, "forfeit")
    elseif inner.type == "game3_battle_outcome" then
      if room.fight then room.fight[m.seat] = nil end
    elseif inner.type == "game3_battle_setup" then
      room.setups[m.seat] = true
      for seat = 0, room.seats - 1 do if not room.setups[seat] then return end end
      room.setups, room.fight, room.reports, room.settled, room.reportAt = {}, {}, {}, false, nil
      for seat = 0, room.seats - 1 do room.fight[seat] = true end
    end
  end

  -- result: "win", "lose", "draw" or "forfeit". In a battle of four, seats 0 and 2 play against 1 and 3.
  function Relay:report(room, m, result)
    if room.intent ~= "battle" or room.stage ~= "battling" then return end
    if room.fight then room.fight[m.seat] = nil end
    if room.settled or room.reports[m.seat] then return end
    local side = m.seat % 2
    room.reports[m.seat] = result
    if result == "forfeit" then return self:settle(room, "forfeit", 1 - side) end
    local winner = result == "win" and side or result == "lose" and 1 - side or nil
    local first = room.first
    if not room.reportAt then
      room.reportAt, room.first = self.now(), { side = side, winner = winner }
    elseif first.side ~= side then
      self:settle(room, winner == first.winner and "agreed" or "disputed", first.winner)
    end
  end

  function Relay:settle(room, how, side)
    if room.settled then return end
    room.settled, room.reportAt = true, nil
    local msg = { type = "room_result", room = room.id, match = room.match, how = how, winnerSide = side, winners = {} }
    for _, m in ipairs(room.members) do
      if side and m.seat % 2 == side then
        msg.winners[#msg.winners + 1] = m.id
        msg.winner, msg.winnerId = msg.winner or m.name, msg.winnerId or m.id
      end
    end
    for _, m in ipairs(room.members) do
      if m.s and m.s.conn then self:tell(m.s, msg) elseif m.s then m.s.result = msg end
    end
    if room.engine == 3 then return end                        -- the same seed stays: they may sit down again for another battle
    room.stage, room.seed, room.fight = "waiting", nil, nil
    for _, m in ipairs(room.members) do m.ready = false end
    self:castRoom(room)
  end

  function Relay:tickReport(room, now)
    if room.reportAt and now - room.reportAt > self.limit.REPORT then self:settle(room, "reported", room.first.winner) end
  end

  -- He leaves while the other one still plays: that one wins. The inner message is what his battle screen waits for.
  function Relay:walkOut(room, m, how)
    room.fight[m.seat] = nil
    self:relayInner(room, { type = "forfeit", seat = m.seat, reason = "left" })
    self:settle(room, how, 1 - m.seat % 2)
  end

  function on.room_report(self, s, msg)
    local room = s.room
    if not room or msg.match and msg.match ~= room.match then return end
    if room.xg then return self:xgDone(room, s.member) end
    if msg.result == "win" or msg.result == "lose" or msg.result == "draw" then self:report(room, s.member, msg.result) end
  end

  function on.forfeit(self, s, msg)
    local room = s.room
    if not room or room.xg or msg.match and msg.match ~= room.match then return end
    self:report(room, s.member, "forfeit")
  end
end
