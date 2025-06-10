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
local bs = require 'mc.bitstring'
local singleton = require 'mc.singleton'
local vos = require 'utils.vos'
local worker = require 'worker.core'
local hello = require 'canbus.hello'
local common = require 'canbus.common'

local canbus_packages = {
    hello = {
        send = {cmd = 0x5A, handler = hello.send},
        recv = {cmd = 0xA5, handler = hello.recv}
    }
}

local canbus_channel = {
    CHANNEL_0 = 0,
    CHANNEL_1 = 1
}

local canbus_msg_handler = {}

local function init_cans()
    local cans = {
        [canbus_channel.CHANNEL_0] = {},
        [canbus_channel.CHANNEL_1] = {}
    }
    local ok, msg = pcall(function ()
        local canbus_driver = require 'libsoc_adapter.canbus'
        for k, v in pairs(cans) do
            -- NOTE: current identifier is temporarily fixed at 1
            v.channel = k
            v.identifier = 1
            v.magic = string.unpack('I4', vos.get_random_array(4))
            v.send_count = 0
            v.send_failed = 0
            v.recv_count = 0
            v.driver = canbus_driver.new(k)
            v.driver:init()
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
    self.canbus_enabled, self.canbuses = init_cans()
end

function canbus:get_metrics(channel)
    local all = channel == 0xFF
    local metrics = {}
    for k, v in pairs(self.canbuses) do
        if not all and k ~= channel then
            goto continue
        end
        table.insert(metrics, {
            channel = k,
            recv_count = v.recv_count,
            send_count = v.send_count,
            send_failed = v.send_failed
        })
        ::continue::
    end
    return metrics
end

function canbus:send(msg_type, msg_chan, msg)
    if not self.canbus_enabled then
        log:warn('canbus function is not enabled.')
        return false
    end

    local package = canbus_packages[msg_type]
    local channel = self.canbuses[msg_chan]
    if not (package and channel) then
        log:error('send message type [%s] or channel [%s] is invalid', msg_type, msg_chan)
        return false
    end

    -- construct can-fd boardcast frame
    local can_id = common.canfd_id_pattern:pack({
        frame_id = 0,
        trans_id = channel.identifier,
        dest_id = 0,
        src_id = channel.channel,
        eff_flag = 0,
        rtr_flag = 0,
        extend = 1
    })
    if not can_id then
        log:error('send message type [%s] can id is generated failed.', msg_type)
        return false
    end

    -- send message via driver
    channel.driver:lock()
    local ok = package.send.handler(channel, can_id, msg)
    channel.send_count = channel.send_count + 1
    channel.driver:unlock()
    if not ok then
        channel.send_failed = channel.send_failed + 1
        return false
    end

    return true
end

function canbus:recv()
    if not self.canbus_enabled then
        log:warn('canbus function is not enabled.')
        return false
    end

    -- 注册一个基于CANBUS的消息类型，专门处理收到的CANBUS消息
    skynet.register_protocol({
        name = 'CAN-FD',
        id = common.canfd_options.RECV_PROTOCOL_ID,
        pack = skynet.pack,
        unpack = skynet.unpack
    })
    skynet.dispatch('CAN-FD', function (_, _, cmd, ...)
        local ok, ret
        local handler = canbus_msg_handler[cmd]
        if not handler then
            log:error('can-fd message [cmd: %s] has no handler to process', cmd)
            skynet.ret(skynet.pack(ret))
        end
        ok, ret = pcall(handler, self, ...)
        if not ok then
            log:error('can-fd message [cmd: %s] process failed, error: %s', cmd, ret)
        end
        skynet.ret(skynet.pack(ret))
    end)

    -- 所有的 CANBUS 通道均启动一个工作任务，用于监听收到的消息
    for k, v in pairs(self.canbuses) do
        v.recv_worker = worker.new(1)
        v.recv_worker:start_module('canbus.recv_worker')
        v.recv_worker:send(k)
    end
    return true
end

function canbus:reset(msg_chan)
    local channel = self.canbuses[msg_chan]
    if channel then
        channel.driver:unlock()
        channel.driver:reset()
    end
end

function canbus:close()
    for _, v in pairs(self.canbuses) do
        v.recv_worker:stop()
        v.driver:unlock()
        v.driver:free()
    end
end

return singleton(canbus)