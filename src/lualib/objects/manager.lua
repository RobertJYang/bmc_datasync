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
local consts = require 'constants'
local singleton = require 'mc.singleton'
local property_sync_instance = require 'objects.property_sync'
local data_sync_instance = require 'objects.data_sync'
local utils = require 'mc.utils'
local file_checker = require 'utils.file'

local mgmt = class{}

function mgmt:ctor(bus)
    self.bus = bus
    self.property_sync_list = {}
    self.data_sync_object = nil
end

local cache_property_sync_list = {}

local function check_property_sync_valid(obj, name)
    local value = obj.SyncMode
    if value ~= consts.SYNC_MODE_REALTIME and value ~= consts.SYNC_MODE_PERIOD then
        return false, 'SyncMode: ' .. value
    end
    -- 同步服务名/对象名/接口/属性为空时无意义
    if obj.ServiceName == '' then
        return false, 'ServiceName'
    end
    if obj.SyncObjectName == '' then
        return false, 'SyncObjectName'
    end

    local items_invalid = false
    local items = obj.SyncObjectItems
    if not items[1] then
        items_invalid = true
    else
        local interface, props = table.unpack(items[1])
        if not interface or interface == '' or type(interface) ~= 'string' then
            items_invalid = true
        elseif not props or type(props) ~= 'table' or #props == 0 then
            items_invalid = true
        end
    end
    if items_invalid then
        return false, 'SyncObjectItems'
    end

    return true
end

function mgmt:register_property_sync(mdb_obj)
    local name = mdb_obj.name
    local ok, err_msg = check_property_sync_valid(mdb_obj)
    if not ok then
        log:error('register [%s] failed, invalid prop: [%s]', name, err_msg)
        return
    end
    local object = property_sync_instance.new(mdb_obj)
    object.name = name
    self.property_sync_list[object.name] = object
    if self.data_sync_object then
        object:initialize(self.bus)
    else
        table.insert(cache_property_sync_list, object)
    end
end

function mgmt:register_datasync(mdb_obj)
    local value = mdb_obj.CommunicationType
    -- 如果通信类型配置错误，不开启同步
    if value ~= consts.COMMUNICATION_TYPE_CAN and value ~= consts.COMMUNICATION_TYPE_TCP then
        log:error('init data sync [%s] failed, invalid CommunicationType: [%s]', mdb_obj.name, value)
        return
    end
    self.data_sync_object = data_sync_instance:get_instance(mdb_obj)
    -- 开始同步
    for _, obj in pairs(cache_property_sync_list) do
        obj:initialize(self.bus)
    end
end

local function format_dump_props(props)
    local res = {}
    for prop, _ in pairs(props) do
        table.insert(res, prop)
    end
    return table.concat(res, ',')
end

function mgmt:dump_sync(path)
    -- dump content into file
    local fd = file_checker.open_s(path .. '/data_sync_info.txt', 'w')
    if not fd then
        log:error('dump property sync info failed, because file open failed')
        return
    end

    local content = {}
    table.insert(content, 'SyncObjectInfo:')
    local items, format, title
    for name, obj in pairs(self.property_sync_list) do
        -- makeup the title
        items = {}
        format = {'%-15s', '%-15s', '%-10s', '%-10s', '%-10s'}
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
            table.insert(items, string.format(format[2], format_dump_props(props)))
            table.insert(content, table.concat(items, '|'))
        end
        table.insert(content, '')
    end

    utils.safe_close_file(fd, fd.write, fd, table.concat(content, '\n'))
    utils.chmod(path, utils.S_IRUSR | utils.S_IWUSR | utils.S_IRGRP)
end

return singleton(mgmt)