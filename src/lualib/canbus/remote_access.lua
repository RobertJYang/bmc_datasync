-- Copyright (c) 2025 Huawei Technologies Co., Ltd.
-- openUBMC is licensed under Mulan PSL v2.
-- You can use this software according to the terms and conditions of the Mulan PSL v2.
-- You may obtain a copy of Mulan PSL v2 at:
--         http://license.coscl.org.cn/MulanPSL2
-- THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
-- EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
-- MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
-- See the Mulan PSL v2 for more details.

local utils = require 'mc.utils'
local definition = require 'canbus.definition'
local canbus_collection = require 'canbus.collection'
local canbus_dispatcher = require 'canbus.dispatcher'
local log = require 'mc.logging'
local skynet = require 'skynet'

local remote_access = {}

function remote_access.register(bus)
    local canbus_co = canbus_collection.get_instance()
    local canbus_enabled = canbus_co.canbus_enabled
    if not canbus_enabled then
        log:notice('canbus is disabled and cannot register remote call')
        return
    end

    -- register callbacks to dispatcher
    canbus_dispatcher.get_instance():register_cmd_handler(definition.can_cmds.REMOTE_GET_PROPERTY_RECV,
        remote_access.prop_recv)
    canbus_dispatcher.get_instance():register_cmd_handler(definition.can_cmds.REMOTE_CALL_RECV, remote_access.call_recv)

    -- initialize the remote call dbus handler
    remote_access.bus = bus
end

local function validate_message(msgs)
    if not msgs or type(msgs) ~= 'table' or not next(msgs) then
        log:error('remote call message format is invalid')
        return false
    end

    -- parse and combine all frames into a completed call message
    local ok, msg = pcall(table.concat, msgs, '')
    if not ok or not msg or #msg == 0 then
        log:error('remote call message have invalid frames')
        return false
    end

    return true, msg:sub(2)
end

function remote_access.prop_recv(can_id, channel, msgs)
    local ok, msg = validate_message(msgs)
    if not ok then
        return false
    end

    -- message will be split by semicolon (;)
    local items = utils.split(msg, ';')
    local args, head, tail = {}
    for _, v in ipairs(items) do
        for _, key in ipairs(definition.remote_access_keys) do
            head, tail = v:find(key)
            if head and tail then
                args[key] = v:sub(tail + 1)
            end
        end
    end

    -- properties will be split again by comma (,)
    local properties = args[definition.remote_access_keys.PROPERTIES]
    if properties then
        args[definition.remote_access_keys.PROPERTIES] = utils.split(properties, ',')
    end

    -- get properties according to arguments (calling sdbus interface with no context)
    local sdbus_args = {
        _,
        args[definition.remote_access_keys.SERVICE],
        args[definition.remote_access_keys.PATH],
        _,
        _,
        _,
        args[definition.remote_access_keys.INTERFACE]
    }
    ok, items = pcall(remote_access.bus.call_shm_get_properties, remote_access.bus, table.unpack(sdbus_args))
    if not ok then
        log:error('get properties [service: %s] error: %s', args[definition.remote_access_keys.SERVICE], items)
        return false
    end

    -- package the message and send to source [double channel send]
    properties = {}
    for _, v in pairs(args[definition.remote_access_keys.PROPERTIES]) do
        if items[v] then
            table.insert(properties, v .. ':' .. items[v]:value())
        else
            log:notice('property [%s] cannot be obtained', v)
        end
    end
    canbus_collection.get_instance():send(table.concat({
        string.char(definition.can_cmds.REMOTE_GET_PROPERTY_RSP), -- 1st byte of 1st frame is cmd
        table.concat(properties, ',')
    }, ''), channel, can_id.src_id)
end

function remote_access.call_recv(can_id, channel, msgs)
    local ok, msg = validate_message(msgs)
    if not ok then
        return false
    end

    -- message will be split by semicolon (;)
    local items = utils.split(msg, ';')
    local args, head, tail = {}
    for _, v in ipairs(items) do
        for _, key in ipairs(definition.remote_access_keys) do
            head, tail = v:find(key)
            if head and tail then
                args[key] = v:sub(tail + 1)
            end
        end
    end

    -- properties will be split again by comma (,)
    local arguments = args[definition.remote_access_keys.ARGUMENTS]
    if arguments then
        args[definition.remote_access_keys.ARGUMENTS] = utils.split(arguments, ',')
    end

    -- remote call according to arguments (calling sdbus interface with no context)
    local sdbus_args = {
        definition.remote_access_threshold.CALL,
        args[definition.remote_access_keys.SERVICE],
        args[definition.remote_access_keys.PATH],
        args[definition.remote_access_keys.INTERFACE],
        args[definition.remote_access_keys.METHOD],
        args[definition.remote_access_keys.SIGNATURE],
        args[definition.remote_access_keys.ARGUMENTS]
    }
    ok, items = pcall(remote_access.bus.timeout_call, remote_access.bus, table.unpack(sdbus_args))
    if not ok then
        log:error('remote call [service: %s] invoke error: %s', args[definition.remote_access_keys.SERVICE], items)
        return false
    end

    -- package the message and send to source [double channel send]
    local json = require 'cjson'
    ok, items = pcall(json.encode, items:value())
    if not ok then
        log:error('remote call [service: %s] packet error: %s', args[definition.remote_access_keys.SERVICE], items)
        return false
    end
    canbus_collection.get_instance():send(table.concat({
        string.char(definition.can_cmds.REMOTE_CALL_RSP), -- 1st byte of 1st frame is cmd
        items
    }, ''), channel, can_id.src_id)
end

-- remote get properties using synchronized and blocked way
function remote_access.get_prop(channel, destination, service, path, interface, properties, signature)
    -- validate the arguments
    if not channel or not canbus_collection.get_instance().collections[channel] then
        return definition.remote_access_errors.INVALID_CHANNEL
    end
    if not (destination and (destination <= 0 or destination > definition.dest.BOARDCAST)) then
        return definition.remote_access_errors.INVALID_DESTINATION
    end

    -- check current remote call is available
    if remote_access.is_busy then
        return definition.remote_access_errors.IS_BUSY
    end

    -- makeup the canbus message payload
    -- arguments using semicolon(;)
    -- properties will be combined using comma(,)
    remote_access.is_busy = true
    canbus_collection.get_instance():send(table.concat({
        string.char(definition.can_cmds.REMOTE_GET_PROPERTY_REQ), -- 1st byte of 1st frame is cmd
        definition.remote_access_keys.SERVICE .. service,
        definition.remote_access_keys.PATH .. path,
        definition.remote_access_keys.INTERFACE .. interface,
        definition.remote_access_keys.PROPERTIES .. table.concat(properties, ','),
        definition.remote_access_keys.SIGNATURE .. signature
    }, ';'), channel, destination)

    -- wait response with timeout
    for i = 1, definition.remote_access_threshold.GET_PROPERTY // definition.remote_access_threshold.STEP do
        if next(remote_access.response) then
            local response = remote_access.response
            remote_access.response = {}
            remote_access.is_busy = false
            return definition.remote_access_errors.OK, response
        end

        skynet.sleep(definition.remote_access_threshold.STEP // 10) -- step change to skynet sleep ticks
    end
    log:error('remote get properties is timeout [threshold: %sms]', definition.remote_access_threshold.GET_PROPERTY)
    return definition.remote_access_errors.TIMEOUT
end

-- remote call method using synchronized and blocked way
-- NOTE: need sequence if the asynchronous situation occurs
function remote_access.call(channel, destination, service, path, interface, method, signature)
    -- validate the arguments
    if not channel or not canbus_collection.get_instance().collections[channel] then
        return definition.remote_access_errors.INVALID_CHANNEL
    end
    if not (destination and (destination <= 0 or destination > definition.dest.BOARDCAST)) then
        return definition.remote_access_errors.INVALID_DESTINATION
    end

    -- check current remote call is available
    if remote_access.is_busy then
        return definition.remote_access_errors.IS_BUSY
    end

    -- makeup the canbus message payload with all arguments using semicolon(;)
    remote_access.is_busy = true
    canbus_collection.get_instance():send(table.concat({
        string.char(definition.can_cmds.remote_access_SEND), -- 1st byte of 1st frame is cmd
        definition.remote_access_keys.SERVICE .. service,
        definition.remote_access_keys.PATH .. path,
        definition.remote_access_keys.INTERFACE .. interface,
        definition.remote_access_keys.METHOD .. method,
        definition.remote_access_keys.SIGNATURE .. signature
    }, ';'), channel, destination)

    -- wait response with timeout
    for i = 1, definition.remote_access_threshold.CALL // definition.remote_access_threshold.STEP do
        if next(remote_access.response) then
            local response = remote_access.response
            remote_access.response = {}
            remote_access.is_busy = false
            return definition.remote_access_errors.OK, response
        end

        skynet.sleep(definition.remote_access_threshold.STEP // 10) -- step change to skynet sleep ticks
    end
    log:error('remote call is timeout [threshold: %sms]', definition.remote_access_threshold.CALL)
    return definition.remote_access_errors.TIMEOUT
end

return remote_access