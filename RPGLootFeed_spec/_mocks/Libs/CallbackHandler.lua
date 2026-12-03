--- Stand-in for CallbackHandler-1.0 (minor 8), which is a packager external and
--- so absent from the source tree. Mirrors the documented behavior the specs rely
--- on: one handler per (event, owner), deferred registration during a dispatch,
--- dispatch through securecallfunction, and registry.OnUsed / registry.OnUnused
--- on an event's first registration and last unregistration. The registry's
--- storage is private here, so code under test cannot depend on it.
local CallbackHandler = {}

function CallbackHandler.New(_, target)
	local events, queued = {}, {}
	local depth = 0
	local registry = {}

	local function add(eventName, owner, fn)
		events[eventName] = events[eventName] or {}
		local first = not next(events[eventName])
		events[eventName][owner] = fn
		if first and registry.OnUsed then
			registry.OnUsed(registry, target, eventName)
		end
	end

	local function remove(eventName, owner)
		if queued[eventName] then
			queued[eventName][owner] = nil
		end
		local handlers = events[eventName]
		if handlers and handlers[owner] then
			handlers[owner] = nil
			if not next(handlers) and registry.OnUnused then
				registry.OnUnused(registry, target, eventName)
			end
		end
	end

	function registry:Fire(eventName, ...)
		if not events[eventName] or not next(events[eventName]) then
			return
		end
		depth = depth + 1
		for _, handler in pairs(events[eventName]) do
			securecallfunction(handler, eventName, ...)
		end
		depth = depth - 1
		if depth == 0 then
			local pending = queued
			queued = {}
			for event, handlers in pairs(pending) do
				for owner, fn in pairs(handlers) do
					add(event, owner, fn)
				end
			end
		end
	end

	target.RegisterCallback = function(owner, eventName, fn)
		assert(type(fn) == "function", "RegisterCallback: function expected")
		if depth > 0 and not (events[eventName] and events[eventName][owner]) then
			queued[eventName] = queued[eventName] or {}
			queued[eventName][owner] = fn
		else
			add(eventName, owner, fn)
		end
	end

	target.UnregisterCallback = function(owner, eventName)
		remove(eventName, owner)
	end

	target.UnregisterAllCallbacks = function(owner)
		for eventName in pairs(queued) do
			queued[eventName][owner] = nil
		end
		for eventName in pairs(events) do
			remove(eventName, owner)
		end
	end

	return registry
end

return CallbackHandler
