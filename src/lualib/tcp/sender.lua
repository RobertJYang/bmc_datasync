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
local consts = require 'constants'
local skynet = require 'skynet'
local client_ok, cnc_client_instance = pcall(require, 'mc.cnc.client')
local data_sync_instance = require 'objects.data_sync'
local vos = require 'utils.vos'

local module = class{}

function module:ctor()
    self.mdb_obj_list = {}
    self.cnc_client_list = {}
    self.service_addr_list = {}
    self.identifier = nil
end

-- 用于统计发送失败次数
local send_count = {
    total = {},
    failed = {}
}

local function add_send_count(is_success, address)
    send_count.total[address] = send_count.total[address] and send_count.total[address] + 1 or 1
    if is_success then
        send_count.failed[address] = 0  -- 中途有同步成功则数据清0
        return
    end
    if not send_count.failed[address] then
        send_count.failed[address] = 1
        return
    end
    send_count.failed[address] = send_count.failed[address] + 1
    if send_count.failed[address] > 10 then  -- 每连续失败10次输出一次日志
        log:warn('too many synchronization failures to [%s]', address)
        send_count.failed[address] = 0
    end
end

function module:destroy_cnc_client(object_name)
    if self.cnc_client_list[object_name] then
        self.cnc_client_list[object_name]:destroy()
        self.cnc_client_list[object_name] = nil
    end
end

-- 根据使能状态更新所有客户端
function module:update_cnc_client()
    local data_sync_object = data_sync_instance:get_instance()
    local enable = data_sync_object.tcp_enabled and data_sync_object.sync_role == consts.DATASYNC_ROLE_SENDER
    -- 只有既开启TCP同步使能又时发送者才需要创建客户端
    if enable then
        if next(self.cnc_client_list) then
            return
        end
        for object_name, _ in pairs(self.service_addr_list) do
            self:create_cnc_client(object_name)
        end
        return
    end
    --  如果本来就没有客户端就可以不用禁用
    if not next(self.cnc_client_list) then
        return
    end

    for _, client in pairs(self.cnc_client_list) do
        client:destroy()
    end
    self.cnc_client_list = {}
end

function module:init_sig(tcp_enabled_sig, identifier)
    -- 注册回调
    tcp_enabled_sig:on(function()
        self:update_cnc_client()
    end)

    self.identifier = identifier
end

function module:register(mdb_object)
    local object_name = mdb_object.name
    if self.mdb_obj_list[object_name] then
        log:error('destination config duplicate register [%s]', object_name)
        return
    end

    self.mdb_obj_list[object_name] = mdb_object
    local data_sync_object = data_sync_instance:get_instance()
    -- 创建对于IP地址的监听，发生变更后需要重新建立服务端
    mdb_object.property_changed:on(function(name, value, sender)
        if name ~= 'Address' and name ~= 'Port' then
            return
        end
        self.service_addr_list[object_name] = string.format('tcp://peer:ipv4:%s:%s:1', mdb_object.Address, mdb_object.Port)
        log:notice('destination config address [%s] change to [%s]', object_name, self.service_addr_list[object_name])
        -- 地址变更时检测是否需要创建客户端，否则更新地址即可
        if data_sync_object.tcp_enabled and data_sync_object.sync_role == consts.DATASYNC_ROLE_SENDER then
            self:destroy_cnc_client(object_name)
            self:create_cnc_client(object_name)
        end
    end)

    self.service_addr_list[object_name] = string.format('tcp://peer:ipv4:%s:%s:1', mdb_object.Address, mdb_object.Port)
    log:notice('init destination config [%s] address [%s]', object_name, self.service_addr_list[object_name])
    -- TCP同步禁用或者当前节点是接收者时不创建客户端
    if not data_sync_object.tcp_enabled or data_sync_object.sync_role ~= consts.DATASYNC_ROLE_SENDER then
        return
    end
    -- 避免阻塞时调用
    skynet.fork_once(function ()
        self:create_cnc_client(object_name)
    end)
end

function module:create_cnc_client(object_name)
    if not client_ok then
        log:error('require service failed, err %s', cnc_client_instance)
        return
    end
    local ok, err
    local try_count = 0  --  统计重试次数（默认0）
    while not ok and try_count ~= 60 do  -- 重试60次（10分钟）
        ok, err = pcall(function()
            self.cnc_client_list[object_name] = cnc_client_instance.new(self.service_addr_list[object_name])
        end)
        if ok then
            break
        end
        if try_count % 10 == 0 then  -- 取10的余数，等于0打印日志，即每重试10次打印一次
            log:error('create cnc client failed, %s', err)
        end
        try_count = try_count + 1
        skynet.sleep(1000)  -- 间隔10秒重试，服务刚启动时可能失败（1000表征10秒）
    end
    if ok then
        log:notice('create cnc client success, try_count: [%s]', try_count)
    end
end

function module:send_sync_property(datas)
    if not next(self.cnc_client_list) then
        log:info('send datas failed, not exist client')
        return
    end
    for name, client in pairs(self.cnc_client_list) do
        datas['Identifier'] = self.identifier
        local ok, err = pcall(function()
            client:call_remote_class_method('bmc.kepler.bmc_datasync',
                '', '', 'UpdateProperty', '', '', datas)
        end)
        if not ok then
            log:info('send sync data to [%s] failed, [%s]', self.service_addr_list[name], err)
        end
        add_send_count(ok, self.service_addr_list[name])
    end
end

-- 属性同步当前未分帧传输，所以此函数远端无操作
-- 如果涉及分帧，需要停止数据接收
function module:reboot_process()
    if not next(self.cnc_client_list) then
        log:info('no need reboot process, not exist client')
        return
    end
    local process_time, reboot_res = nil, {timeout = 0, failed = 0}
    for name, client in pairs(self.cnc_client_list) do
        process_time = vos.vos_tick_get()
        local ok, err = pcall(function()
            client:call_remote_class_method('bmc.kepler.bmc_datasync',
                '', '', 'RebootProcess', '', '', {Identifier = self.identifier})
        end)
        add_send_count(ok, self.service_addr_list[name])
        if not ok then
            log:error('reboot process to [%s] failed, [%s]', self.service_addr_list[name], err)
            reboot_res.failed = reboot_res.failed + 1
        elseif vos.vos_tick_get() - process_time > 10 then  -- 单个节点耗时基线10秒
            log:warn('reboot process [%s] timeout', self.service_addr_list[name])
            reboot_res.timeout = reboot_res.timeout + 1
        end
    end
    return string.format('timeout count: %s, failed count %s', reboot_res.timeout, reboot_res.failed)
end

return singleton(module)