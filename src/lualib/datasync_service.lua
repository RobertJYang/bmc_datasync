-- Copyright (c) 2025 Huawei Technologies Co., Ltd.
-- openUBMC is licensed under Mulan PSL v2.
-- You can use this software according to the terms and conditions of the Mulan PSL v2.
-- You may obtain a copy of Mulan PSL v2 at:
--         http://license.coscl.org.cn/MulanPSL2
-- THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
-- EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
-- MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
-- See the Mulan PSL v2 for more details.

local skynet = require 'skynet'
local class = require 'mc.class'
local log = require 'mc.logging'
local base_service = require 'bmc_datasync.service'
local canbus_mgmt = require 'canbus'

local datasync_service = class(base_service)

local function check_debug_enabled()
    -- The initialize will return while the debug service fails to load
    local ok, msg = pcall(require, 'bmc_datasync.debug.service')
    if not ok then
        log:notice('debug service fails to load, error: %s', msg)
        return false
    end
    local debug_service = msg
    if not debug_service then
        log:notice('debug service is invalid')
        return false
    end

    -- The initialize will return while the debug library fails to load
    ok, msg = pcall(require, 'bmc_datasync.lualib.canbus_test')
    if not ok then
        log:notice('canbus testing library fails to load, error: %s', msg)
        return false
    end
    local handler = msg
    if not handler then
        log:notice('debug handler is invalid')
        return false
    end

    return true, debug_service, handler
end

function datasync_service:init_debug_handler()
    local ok, debug_base_service, debug_handler = check_debug_enabled()
    if not ok then
        return
    end

    -- implement the methods for debug library
    local debug_service = class(debug_base_service)
    function debug_service:implement_methods()
        self:ImplRemoteAccessCANSendTestBoardcast(function (obj, ctx, channel)
            return debug_handler.get_instance():send_test_boardcast(channel)
        end)
        self:ImplRemoteAccessCANPrintMetrics(function (obj, ctx, channel)
            return debug_handler.get_instance():print_metrics(channel)
        end)
    end

    -- create debug service instance
    local service_instance = debug_service.new(self.bus)
    service_instance:CreateRemoteAccess()
    service_instance:implement_methods()
end

function datasync_service:ctor()
    log:notice('bmc_datasync app is created.')
    -- do nothing
end

function datasync_service:init()
    self.super.init(self)

    -- initialize canbus management instance and debug hanlder
    canbus_mgmt:get_instance():recv()
    self:init_debug_handler()
    log:notice('bmc_datasync app is initialized.')
end

return datasync_service