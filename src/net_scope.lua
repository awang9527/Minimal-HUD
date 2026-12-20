local Scope = {}

local function valid(peer)
    if peer == nil or type(peer) == 'boolean' then return false end
    local text = tostring(peer)
    return text ~= '' and not text:match('^0+$') and not text:match('^0[xX]0+$')
end

function Scope.update(state, session, peer, owner)
    if not session or not valid(peer) then peer = nil end
    if state.session == session and state.peer == peer and state.owner == owner then return false end
    state.session, state.peer, state.owner = session, peer, owner
    state.hosting = peer ~= nil and peer == owner
    state.revision = (state.revision or 0) + 1
    return true
end

function Scope.allows(state, session, peer)
    return session == state.session and state.peer ~= nil and peer ~= nil
        and (peer == state.peer or state.hosting == true)
end

return Scope
