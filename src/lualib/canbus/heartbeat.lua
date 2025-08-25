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
local bs = require 'mc.bitstring'
local log = require 'mc.logging'
local vos = 'utils.vos'
local definition = require 'canbus.definition'
local canbus_collection = require 'canbus.collection'
local canbus_dispatcher = require 'canbus.dispatcher'

local heartbeat = {}

heartbeat.payload_pattern = bs.new([[<<cmd, reserved, identifier, channel, magic:32/little>>]])

heartbeat.collections = {}

function heartbeat.register()
    local canbus_enabled = canbus_collection.get_instance().canbus_enabled
    if not canbus_enabled then
        log:notice('canbus is disabled and cannot register heartbeat')
        return
    end

    -- register callbacks to dispatcher
    canbus_dispatcher.get_instance():register_cmd_handler(definition.can_cmds.HEARTBEAT_RECV, heartbeat.recv)

    -- start heartbeat sending task
    skynet.fork_once(function ()
        while true do
            heartbeat.send()
            skynet.sleep(definition.heartbeat_interval.SEND // 10)
        end
    end)

    -- start heartbeat monitor task
    skynet.fork_once(function ()
        while true do
            heartbeat.monitor()
            skynet.sleep(definition.heartbeat_interval.MONITOR // 10)
        end
    end)
end

function heartbeat.send()
    -- heartbeat will be transmitted on each channels using boardcast.
    local collections = canbus_collection.get_instance().collections
    for k, v in pairs(collections) do
        local payload = heartbeat.payload_pattern:pack({
            cmd = definition.can_cmds.DEBUG_BOARDCAST_SEND,
            reserved = 0,
            identifier = v.identifier,
            channel = k,
            magic = v.magic
        })
        if not payload then
            log:warn('canbus [%s] heartbeat payload generate failed.', k)
            goto continue
        end

        canbus_collection.get_instance():send(payload, k, definition.dest.BOARDCAST)
        ::continue::
    end
end

function heartbeat.recv(collections, data)
    -- validate heartbeat message is valid or not
    local channel, msg = data.channel, data.msg
    local can_id = definition.can_id_pattern:unpack(msg:sub(1, 4))
    local payload = heartbeat.payload_pattern:unpack(msg:sub(5))
    if not can_id or not payload then
        log:error('channel [%s] heartbeat message format is invalid', channel)
        return
    end

    if can_id.frame_id ~= 1 or payload.cmd ~= definition.can_cmds.HEARTBEAT_SEND then
        log:notice('channel [%s] heartbeat frame [%s] is invalid and ignore it', channel, can_id.frame_id)
        return
    end

    -- ignore the self heartbeat
    if can_id.src_id == collections.identifier then
        log:info('channel [%s] heartbeat is self', channel)
        return
    end

    -- record the heartbeat of remote BMCs
    heartbeat.collections[can_id.src_id] = {tick = vos.vos_tick_get(), times = 0}
end

function heartbeat.monitor()
    local cur_tick = vos.vos_tick_get()
    for k, v in pairs(heartbeat.collections) do
        if not v.tick then
            v.tick = vos.vos_tick_get()
            goto continue
        end
        if not v.times then
            v.times = 0
        end
        if cur_tick - v.tick > definition.heartbeat_interval.MONITOR then
            v.times = v.time + 1
            log:notice('BMC [%s] heartbeat is timeout for [%d] times')
        end
        if not v.is_running and v.times >= definition.heartbeat_threshold.RUNNING then
            log:running(log.RLOG_INFO, 'BMC [%s] heartbeat is lost')
            v.is_running = true
        end
        ::continue::
    end
end

return heartbeat