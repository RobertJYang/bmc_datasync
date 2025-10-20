local mdb = require 'mc.mdb'
local log = require 'mc.logging'
local ctx = require 'mc.context'

require 'bmc_datasync.json_types.DataSync'

local local_path = '/bmc/kepler/Managers/1/DataSync'
local local_intf = 'bmc.kepler.Managers.DataSync'


local interface_cases = {}
interface_cases.__index = interface_cases

function interface_cases.test_tcp_property_sync(bus)
    log:notice('------- test tcp property sync start -------')
    local client = mdb.get_object(bus, local_path, local_intf)
    local res = client:GetProperties_PACKED(ctx.new(), 1, "Component_BMC_00", "bmc.kepler.Systems.Component"):unpack()
    assert(#res == 2, 'actual: ' .. #res)  -- 查询到2个属性
    log:notice('------- test tcp property sync end -------')
end

function interface_cases.test_entry(bus)
    log:notice('------- test entry start -------')
    interface_cases.test_tcp_property_sync(bus)
    log:notice('------- test entry end -------')
end

return interface_cases

