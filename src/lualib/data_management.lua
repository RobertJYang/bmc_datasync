-- Copyright (c) 2025 Huawei Technologies Co., Ltd.
-- openUBMC is licensed under Mulan PSL v2.
-- You can use this software according to the terms and conditions of the Mulan PSL v2.
-- You may obtain a copy of Mulan PSL v2 at:
--         http://license.coscl.org.cn/MulanPSL2
-- THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
-- EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
-- MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
-- See the Mulan PSL v2 for more details.
-- Description:
--   This class is responsible for canbus collection, specified functions are following:
--   1. Management for all canbus instances
--   2. Functional interfaces of canbus collection, such as batch sending, or statistics

local log = require 'mc.logging'
local class = require 'mc.class'
local singleton = require 'mc.singleton'
local definition = require 'canbus.definition'
local object_mgmt = require 'objects.manager'
local canbus_dispatcher = require 'canbus.dispatcher'
local canbus_collection = require 'canbus.collection'
local consts = require 'constants'
local skynet = require 'skynet'
local vos = require 'utils.vos'
local json = require 'cjson'

local data_mgmt = class()

function data_mgmt:ctor()
    self.collections = {}
    self.ttl_check_list = {}
    self.emit_signal_cb = nil
end

local function check_property_ttl(collection, current_time, ttl)
    if not collection then
        return
    end

    for _, data in pairs(collection) do
        for _, props in pairs(data) do
            for _, item in pairs(props) do
                if (current_time - item.update_tick) > ttl then
                    item.expired = true
                else
                    item.expired = false
                end
            end
        end
    end
end

local function start_check_ttl_task(collections, ttl_check_list)
    local current_time
    skynet.fork_once(function()
        while true do
            skynet.sleep(consts.SKYNET_ONE_SECOND)
            current_time = vos.vos_tick_get()
            for src_name, ttl in pairs(ttl_check_list) do
                check_property_ttl(collections[src_name], current_time, ttl)
            end
        end
    end)
end

function data_mgmt:register()
    canbus_dispatcher.get_instance():register_cmd_handler(definition.can_cmds.PROPERTY_SYNC_SEND, function(...)
        self:recv(...)
    end)
    start_check_ttl_task(self.collections, self.ttl_check_list)
end

-- 更新本地数据
local function update_datas(collection, update_name, data, src_id, emit_signal_cb)
    local cur_tick = vos.vos_tick_get()
    for interface, props in pairs(data) do
        if not collection[interface] then
            collection[interface] = {}
        end
        for prop, value in pairs(props) do
            if not collection[interface][prop] then
                collection[interface][prop] = {expired = false, value = value}
            else
                collection[interface][prop].value = value
            end
            collection[interface][prop].update_tick = cur_tick
        end
        -- 不关注属性是否变化，只要有同步新数据就发送信号
        if emit_signal_cb then
            emit_signal_cb(src_id, update_name, interface)
        end
    end
end

function data_mgmt:recv(can_id, channel, msgs)
    local src_id = can_id.src_id
    if src_id == canbus_collection:get_instance().identifier then
        return
    end
    local payload = definition.property_payload_pattern:unpack(table.concat(msgs))
    -- 先格式化数据
    local ok, res = pcall(json.decode, msgs)
    if not ok then
        log:error('format sync property failed, %s', payload.datas)
        return
    end

    local src_name = res.SrcName
    local update_name = res.UpdateName
    local data = res.Data

    -- 匹配property_sync对象
    local sync_object = object_mgmt.get_instance().property_sync_list[src_name]
    if not sync_object then
        log:error('find sync object [%s] failed', src_name)
        return
    end

    if not self.collections[update_name] then
        self.collections[update_name] = {}
    end

    if not self.collections[update_name][src_id] then
        self.collections[update_name][src_id] = {}
        if sync_object.ttl ~= 0 then  -- 0表示不做限制
            self.ttl_check_list[update_name] = sync_object.ttl * 1000  -- 单位1000(ms)
        end
    end

    update_datas(self.collections[update_name][src_id], update_name, data, src_id, self.emit_signal_cb)
end

local function format_sync_properties(collection, interface, res, src_id)
    if not collection[interface] then
        return
    end

    for prop, item in pairs(collection[interface]) do
        table.insert(res, {
            Identifier = src_id,
            PropertyDetails = {
                {
                    PropertyName = prop,
                    PropertyItems = {
                        PropertyValue = type(item.value) == 'table' and json.encode(item.value) or tostring(item.value),
                        Expired = tostring(item.expired)
                    }
                }
            }
        })
    end
end

function data_mgmt:get_sync_property(identifier, interface, object_name)
    local res = {}
    if not self.collections[object_name] then
        return res
    end

    for src_id, collection in pairs(self.collections[object_name]) do
        if identifier == 255 or identifier == src_id then -- 255表征获取所有
            format_sync_properties(collection, interface, res, src_id)
        end
    end
    return res
end

return singleton(data_mgmt)