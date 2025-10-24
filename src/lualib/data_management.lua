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
local receiver_instance = require 'tcp.receiver'
local data_sync_instance = require 'objects.data_sync'
local consts = require 'constants'
local skynet = require 'skynet'
local vos = require 'utils.vos'
local json = require 'cjson'
local utils = require 'mc.utils'
local file_checker = require 'utils.file'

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
    if data_sync_instance:get_instance().communication_type == consts.COMMUNICATION_TYPE_CAN then
        canbus_dispatcher.get_instance():register_cmd_handler(definition.can_cmds.PROPERTY_SYNC_REQ, function(...)
            self:can_recv(...)
        end)
    else
        receiver_instance.get_instance():register_callback(function(...)
            self:tcp_recv(...)
        end)
    end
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

function data_mgmt:process_recv_data(src_id, msgs)
    local datas
    if type(datas) == 'table' then
        -- 先格式化数据
        local ok, res = pcall(json.decode, msgs)
        if not ok then
            log:error('format sync property failed, %s', res)
            return
        end
        datas = res
    else
        datas = msgs
    end
    local src_name = datas.SrcName
    local update_name = datas.UpdateName
    local data = datas.Data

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

function data_mgmt:can_recv(can_id, channel, msgs)
    local src_id = can_id.src_id
    if src_id == canbus_collection:get_instance().identifier then
        return
    end
    local payload = definition.sync_property_payload_pattern:unpack(table.concat(msgs))

    self:process_recv_data(src_id, payload.datas)
end

function data_mgmt:tcp_recv(msgs)
    self:process_recv_data(msgs['Identifier'], msgs)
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

function data_mgmt:get_sync_property(identifier, object_name, interface)
    local res = {}
    if not self.collections[object_name] then
        log:error('sync property [%s][%s][%s] not exist', identifier, object_name, interface)
        return res
    end

    for src_id, collection in pairs(self.collections[object_name]) do
        if identifier == 255 or identifier == src_id then -- 255表征获取所有
            format_sync_properties(collection, interface, res, src_id)
        end
    end
    return res
end

local function format_dump_properties(collection, content, src_id, object_name, format)
    local items = {}

    for interface, props in pairs(collection) do
        for prop, item in pairs(props) do
            table.insert(items, string.format(format[1], object_name))
            table.insert(items, string.format(format[2], src_id))
            table.insert(items, string.format(format[3], interface))
            table.insert(items, string.format(format[4], prop))
            table.insert(items, string.format(format[5], type(item.value) == 'table' and
                json.encode(item.value) or tostring(item.value)))
            table.insert(items, string.format(format[6], tostring(item.expired)))
            table.insert(content, table.concat(items, '|'))
            items = {}
        end
    end
end

function data_mgmt:dump_sync_datas(content)
    table.insert(content, 'SyncDatas:\n')

    local items = {}
    local format = {'%-25s', '%-10s', '%-30s', '%-10s', '%-10s', '%-10s'}
    local title = {'SyncObjectName', 'CanId', 'Interface', 'Property', 'Value', 'Expired'}
    for i =  1, #format do
        table.insert(items, string.format(format[i], title[i]))
    end
    table.insert(content, table.concat(items, '|'))

    for object_name, src_collections in pairs(self.collections) do  
        for src_id, collection in pairs(src_collections) do
            format_dump_properties(collection, content, src_id, object_name, format)
        end
    end
end

-- 格式化列表的key为字符串
local function format_props(props)
    local res = {}
    for prop, _ in pairs(props) do
        table.insert(res, prop)
    end
    return table.concat(res, ',')
end

function data_mgmt:dump(path)
    -- dump content into file
    local fd = file_checker.open_s(path .. '/data_sync_info.txt', 'w')
    if not fd then
        log:error('dump property sync info failed, because file open failed')
        return
    end

    local content = {}
    table.insert(content, 'SyncObjectInfo:')
    local items, format, title
    for name, obj in pairs(object_mgmt.get_instance().property_sync_list) do
        -- makeup the title
        items = {}
        format = {'%-25s', '%-25s', '%-10s', '%-10s', '%-10s'}
        title = {'SyncObjectName', 'PropertySyncName', 'SyncMode', 'SyncTotalCount', 'SyncFailedCount'}
        for i =  1, #format do
            table.insert(items, string.format(format[i], title[i]))
        end
        table.insert(content, table.concat(items, '|'))

        -- makeup the content
        items = {}
        table.insert(items, string.format(format[1], name))
        table.insert(items, string.format(format[2], obj.sync_object_name or 'null'))
        table.insert(items, string.format(format[3], obj.sync_mode))
        table.insert(items, string.format(format[4], obj.sync_total_count))
        table.insert(items, string.format(format[5], obj.sync_failed_count))
        table.insert(content, table.concat(items, '|'))

        -- makeup the title
        items = {}
        format = {'%-10s', '%-40s'}
        title = {'SyncInterface', 'SyncProperty'}
        for i =  1, #format do
            table.insert(items, string.format(format[i], title[i]))
        end
        table.insert(content, table.concat(items, '|'))

        -- makeup the content
        for interface, props in pairs(obj.intf_to_prop) do
            items = {}
            table.insert(items, string.format(format[1], interface))
            table.insert(items, string.format(format[2], format_props(props)))
            table.insert(content, table.concat(items, '|'))
        end
        table.insert(content, '')
    end

    self:dump_sync_datas(content)

    utils.safe_close_file(fd, fd.write, fd, table.concat(content, '\n'))
    utils.chmod(path, utils.S_IRUSR | utils.S_IWUSR | utils.S_IRGRP)
end

return singleton(data_mgmt)