-- Rejects anyone whose verified steam: identifier is not listed.
-- steam: identifiers only exist when the server validated the client's Steam ticket
-- with steam_webApiKey, so they can't be spoofed by a client.
-- UNTESTED. Get your real IDs from the server console / txAdmin player list after a first join.
local allowed = {
  ['steam:REPLACE_WITH_YOUR_ID'] = true,
  ['steam:REPLACE_WITH_FRIEND_ID'] = true,
}

AddEventHandler('playerConnecting', function(name, setKickReason, deferrals)
  local src = source
  deferrals.defer()
  Wait(0)
  local ids = GetPlayerIdentifiers(src)
  for _, id in ipairs(ids) do
    if allowed[id] then
      deferrals.done()
      return
    end
  end
  print(('[steam-allowlist] rejected %s: %s'):format(name, table.concat(ids, ', ')))
  deferrals.done('This server is private.')
end)
