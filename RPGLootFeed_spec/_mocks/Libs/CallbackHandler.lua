--- Stand-in for CallbackHandler-1.0 (minor 8), which is a packager external and
--- so absent from the source tree. Mirrors the parts the specs rely on: one
--- handler per (event, owner), the events/insertQueue registry fields, deferred
--- registration during a dispatch, and dispatch through securecallfunction.
local function autoTable()
	return setmetatable({}, {
		__index = function(t, k)
			t[k] = {}
			return t[k]
		end,
	})
end

local CallbackHandler = {}

function CallbackHandler.New(_, target)
	local events = autoTable()
	local registry = { recurse = 0, events = events }

	function registry:Fire(eventName, ...)
		if not rawget(events, eventName) or not next(events[eventName]) then
			return
		end
		local oldRecurse = self.recurse
		self.recurse = oldRecurse + 1
		for _, handler in pairs(events[eventName]) do
			securecallfunction(handler, eventName, ...)
		end
		self.recurse = oldRecurse
		if self.insertQueue and oldRecurse == 0 then
			for event, handlers in pairs(self.insertQueue) do
				for owner, handler in pairs(handlers) do
					events[event][owner] = handler
				end
			end
			self.insertQueue = nil
		end
	end

	target.RegisterCallback = function(owner, eventName, fn)
		assert(type(fn) == "function", "RegisterCallback: function expected")
		if rawget(events, eventName) and events[eventName][owner] or registry.recurse < 1 then
			events[eventName][owner] = fn
		else
			registry.insertQueue = registry.insertQueue or autoTable()
			registry.insertQueue[eventName][owner] = fn
		end
	end

	target.UnregisterCallback = function(owner, eventName)
		if rawget(events, eventName) then
			events[eventName][owner] = nil
		end
		if registry.insertQueue and rawget(registry.insertQueue, eventName) then
			registry.insertQueue[eventName][owner] = nil
		end
	end

	target.UnregisterAllCallbacks = function(owner)
		for _, handlers in pairs(events) do
			handlers[owner] = nil
		end
		for _, handlers in pairs(registry.insertQueue or {}) do
			handlers[owner] = nil
		end
	end

	return registry
end

return CallbackHandler
