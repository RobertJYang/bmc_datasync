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
local singleton = require 'mc.singleton'
local log = require 'mc.logging'
local skynet = require 'skynet'
local service_ok, cnc_server_instance = pcall(require, 'mc.cnc.server')
local data_sync_instance = require 'objects.data_sync'

local module = class{}

function module:ctor()
    self.name = nil
    self.service_addr = nil
    self.mdb_obj = nil
    -- 默认为空函数避免报错
    self.sync_callback = function(...)
    end
    self.cnc_service = nil
end

-- 根据TCP同步使能状态更新所有客户端
function module:update_cnc_service(name, value)
    -- 服务端不响应角色变化
    if name ~= 'Enabled' then
        return
    end
    if value then
        self:create_cnc_client()
    elseif self.cnc_service then
        self.cnc_service:destroy()
        self.cnc_service = nil
    end
end

function module:register(mdb_object, tcp_enabled_sig)
    -- 注册回调
    tcp_enabled_sig:on(function(name, value)
        self:update_cnc_service(name, value)
    end)

    if self.mdb_obj then
        log:error('service config duplicate register [%s]', mdb_object.name)
        return
    end
    self.mdb_obj = mdb_object
    -- 创建对于IP地址的监听，发生变更后需要重新建立服务端
    mdb_object.property_changed:on(function(name, value, sender)
        if name ~= 'Address' and name ~= 'Port' then
            return
        end
        self.service_addr = string.format('tcp://ipv4:%s:%s:1', mdb_object.Address, mdb_object.Port)
        log:notice('service config address [%s] change to [%s]', mdb_object.name, self.service_addr)
        if data_sync_instance:get_instance().tcp_enabled and self.cnc_service then
            self.cnc_service:destroy()
            self.cnc_service = nil
        end
        self:create_cnc_service()
    end)
    self.service_addr = string.format('tcp://ipv4:%s:%s:1', mdb_object.Address, mdb_object.Port)
    log:notice('init service config [%s] address [%s]', mdb_object.name, self.service_addr)
    if data_sync_instance:get_instance().tcp_enabled then
        self:create_cnc_service()
    end
end

function module:register_callback(cb)
    self.sync_callback = cb
end

function module:create_cnc_service()
    if not service_ok then
        log:error('require setvice failed, err %s', cnc_server_instance)
        return
    end
    local ok, err
    local try_count = 0  --  统计重试次数（默认0）
    while not ok and try_count ~= 60 do  -- 重试60次（10分钟）
        ok, err = pcall(function()
            self.cnc_service = cnc_server_instance.new(self.service_addr)
        end)
        if ok then
            break
        end
        if try_count % 10 == 0 then  -- 取10的余数，等于0打印日志，即每重试10次打印一次
            log:error('create cnc server failed, %s', err)
        end
        try_count = try_count + 1
        skynet.sleep(1000)  -- 间隔10秒重试，服务刚启动时可能失败（1000表征10秒）
    end
    if not ok then
        return
    end
    log:notice('create cnc server success, try_count: [%s]', try_count)
    -- 注册回调函数
    cnc_server_instance.on_call_remote_class_method(function(service_name, path, interface, method, signalure, ctx, datas)
        -- 校验数据是否合法
        if method == 'UpdateProperty' then
            -- 更新数据
            self.sync_callback(datas)
        end
    end)
end

return singleton(module)