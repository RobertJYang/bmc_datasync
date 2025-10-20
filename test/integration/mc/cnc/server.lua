local module = {}

module.__index = module

module.callback = function()
end

function module.new(...)
    return {}
end

function module.on_call_remote_class_method(cb)
    module.callback = cb
end

return module
