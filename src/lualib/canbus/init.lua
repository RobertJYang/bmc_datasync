-- Copyright (c) 2025 Huawei Technologies Co., Ltd.
-- openUBMC is licensed under Mulan PSL v2.
-- You can use this software according to the terms and conditions of the Mulan PSL v2.
-- You may obtain a copy of Mulan PSL v2 at:
--         http://license.coscl.org.cn/MulanPSL2
-- THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
-- EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
-- MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
-- See the Mulan PSL v2 for more details.

local class = require 'mc.class'
local log = require 'mc.logging'
local client = require 'bmc_datasync.client'

local canbus_cmds = {
    send = {
        hello = 0x5A
    },
    recv = {
        hello = 0xA5
    }
}

local canbus_channel = {
    CHANNEL_0 = 0,
    CHANNEL_1 = 1
}

local function init_cans()
    local cans = {
        [canbus_channel.CHANNEL_0] = {},
        [canbus_channel.CHANNEL_1] = {}
    }
    -- CANBUS 的唯一标识先拿到对应的BMC的HostName-UUID
    local ok, msg = pcall(function ()
        local assmbly = client:GetAssemblyObjects()
        for _, v in pairs(cans) do
            v.identifer = assmbly.HostName .. ':' .. assmbly.UUID
        end
    end)
    if not ok then
        log:error('canbus initialize failed, erorr: %s', msg)
        return false
    end
    return true, cans
end

local canbus = class()
function canbus:ctor()
    self.cmds = canbus_cmds
    self.cans_enabled, self.cans = init_cans()
end

return canbus