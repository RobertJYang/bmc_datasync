# bmc_datasync

当前组件主要负责不同的BMC设备实体之间的数据同步功能。

当前组件支持的不同的BMC设备实体之间数据同步通信的方式有：

- 基于 **TCP-IP** 的设备内部以太网络通信同步
- 基于 **CAN-FD** 的设备内部总线通信同步

# 1 基于 TCP-IP 方式同步

## 1.1 通信机制介绍

通过配置本节点的IP和其他节点IP，在本端创建基于dophi的tcp服务端，接收其他节点发送的数据，同时创建tcp客户端，用于向其他节点同步数据

## 1.2 配置示例

```json

        "DataSync_1": {
            "CommunicationType": 1,  -- TCP同步
            "DataSyncRole": 1,  -- 当前节点时发送者
            "Enabled": true,  -- 开启了TCP同步
            "Identifier": 1  -- 本机标识
        },
        "PropertySync_1": {
            "SyncMode": 1,  -- 当前节点时周期性同步
            "SyncInterval": 3,  -- 每3秒同步一次
            "TTL": 20,  -- 20秒不更新数据即老化
            "SyncObjectName": "#/Component_BMC",  -- 需要同步的对象
			-- 同步的接口与属性
            "SyncObjectItems": [
                {
                    "Interface": "bmc.kepler.Systems.Component",
                    "Properties": [
                        "Health",
                        "Presence"
                    ]
                }
            ],
            "ServiceName": "bmc.kepler.frudata"  -- 目标同步对象所在的服务
        },
		-- 目标同步对象
        "Component_BMC": {
            "FruId": 255,
            "Name": "BMC",
            "Type": 26
        },
		-- 本节点的IP信息
        "ServiceSyncConfig_1": {
            "Address": "1.1.1.1",
            "Port": 51000
        },
		-- 其他节点的IP信息
        "DestinationSyncConfig_1": {
            "Address": "1.1.1.2",
            "Port": 51001
        }
```

# 2 基于 CAN-FD 方式同步
## 2.1 CAN-FD 总线介绍
在不同的设备之间有一条 CAN-FD 总线，每个BMC设备相当于挂接在这个总线上的设备，可以从总线获取或者向总线发布数据。如下图：

```mermaid
flowchart TD
    %% define style of flowchart
    classDef busNode fill:#999, stroke:#333, stroke-width:4px
    classDef deviceNode fill:#999, stroke:#333, stroke-width:2px

    %% define nodes
    Bus[CAN-FD]:::busNode
    Device1[device A]:::deviceNode
    Device2[device B]:::deviceNode
    Device3[device C]:::deviceNode

    %% define connections and flows between devices and bus
    Bus -- 订阅消息 --> Device1
    Device1 -- 发布消息 --> Bus

    Bus -- 订阅消息 --> Device2
    Device2 -- 发布消息 --> Bus

    Bus -- 订阅消息 --> Device3
    Device3 -- 发布消息 --> Bus
```

## 2.2 CAN-FD 总线应用框架

### 2.2.1 CAN-FD 总线应用框架处理流程总览

```mermaid
flowchart LR
    A@{shape: stadium, label: "service start"}
    B@{shape: win-pane, label: "canbus definitions"}
    Comment@{shape: braces, label: "NOTE：当前 dispatcher 主要作用于对象的分发处理，后续住部分存在瓶颈，需要使用队列进行分流优化处理"}
    style Comment color:red
    subgraph MAIN
        direction TB
        direction TB
        A --> collection
        collection --> |channels supported|instanceA & instanceB
        instanceA --> |listen canbus|dispatcher
        instanceB --> |listen canbus|dispatcher
        A --> |register message handlers|dispatcher
        dispatcher --> |command heartbeat|heartbeat
        dispatcher --> |command 1|handler1
        dispatcher --> |command 2|handler2
        dispatcher --> |command ...|handler...
    end
    subgraph DEF
        direction TB
        B
    end
    subgraph ACTOR
        direction TB
        ActorA
        ActorB
    end
    DEF --> |definitions flow|MAIN
    ACTOR --> |get remote property|MAIN
    ACTOR --> |call remote method |MAIN
    Comment
```

### 2.2.2 CAN-FD 总线应用框架代码结构

当前 CAN-FD 总线总体上使用场景受限，因此当前基于 CAN-FD 总线的消息收发应用框架实现在 bmc_datasync/canbus 中。具体的应用框架代码说明如下：

```shell
mds
  |-- model.json  ############### 实现整体的 CAN-FD 功能的使能，以及通用配置模型定义
  |-- debug
    |-- model.json  ############# 实现整体的 CAN-FD 调测功能的配置模型定义
src
  |-- lualib
    |-- canbus
      |-- definition.lua  ####### 实现 CANBUS 的全局常量定义
      |-- collection.lua  ####### 实现 CANBUS 总线集合类处理，采用单例模式提供对外的总线初始化，批量发送，统计信息等功能接口
      |-- instance.lua  ######### 实现单个 CANBUS 的总线类处理，提供对外的单个总线实例的初始化，发送，接收等功能接口
      |-- receiver.lua  ######### 实现 CANBUS 消息异步接收类处理
      |-- dispatcher.lua  ####### 实现 CANBUS 消息的分发和监控处理
      |-- heartbeat.lua  ######## 实现 CANBUS 的心跳报文处理
      |-- remote_access.lua  #### 实现基于 CANBUS 的远程访问，包括远程属性访问和远程方法调用
    |-- debug
      |-- handler.lua  ########## 实现基于 CAN-FD 总线的调测命令
  |-- service
    |-- main.lua  ############### bmc_datasync 组件的服务启用入口
```

### 2.2.3 CAN-FD 配置示例


```json
        "CANMgmt_1": {
            "Identifier": 1,  -- CAN标识
            "Channels": [1, 2],  -- 通道号
            "Enabled": true  -- CAN使能
        },
        "DataSync_1": {
            "CommunicationType": 0,  -- CAN同步
        },
        "PropertySync_1": {
            "SyncMode": 1,  -- 当前节点时周期性同步
            "SyncInterval": 3,  -- 每3秒同步一次
            "TTL": 20,  -- 20秒不更新数据即老化
            "SyncObjectName": "#/Component_BMC",  -- 需要同步的对象
			-- 同步的接口与属性
            "SyncObjectItems": [
                {
                    "Interface": "bmc.kepler.Systems.Component",
                    "Properties": [
                        "Health",
                        "Presence"
                    ]
                }
            ],
            "ServiceName": "bmc.kepler.frudata"  -- 目标同步对象所在的服务
        },
		-- 目标同步对象
        "Component_BMC": {
            "FruId": 255,
            "Name": "BMC",
            "Type": 26
        }
```

# 3 配置详解

## 3.1 CANMgmt

|属性名|属性类型|取值说明|
|---|---|---|
|Identifier|U8|CAN设备标识，用于标识在CAN协议传输时的消息来源和目的标识，在CAN设备管理域内唯一|
|Channels|U8[]|CAN设备管理的可用总线集合，数组中每个元素都表征一个可用的CAN设备总线通道，如：0就表示CAN0通道可用|
|Identifier|Boolean|CAN设备管理的使能标识，表征当前环境是否要使能CAN。true：使能；false：禁用|1|

## 3.2 DataSync

|属性名|属性类型|取值说明|
|---|---|---|
|CommunicationType|U8|数据同步的通信类型 0: CAN-FD 1: TCP|
|Enabled|Boolean|当前TCP同步功能更的使能状态。true：使能；false：禁用|
|DataSyncRole|U8|数据同步角色，仅用于TCP通信 0：接收者，仅接受其他节点的数据 1：发送者，允许向其他节点同步，同时接受其他节点的数据|
|Identifier|U8|BMC节点标识，用于标识在TCP协议传输时的消息来源和目的标识，需要保持唯一|

## 3.3 PropertySync

|属性名|属性类型|取值说明|
|---|---|---|
|SyncMode|U8|属性同步的模式 0：实时同步 1：周期性同步|
|SyncInterval|U8|同步间隔，仅周期性同步时使用，单位：秒，取值范围：5~60|
|TTL|U32|当前同步的数据老化时限，超过后同步的数据会被清楚，单位：秒，0：表示不限制|
|SyncObjectName|String|目标同步对象名，需要直接引用|
|SyncObjectItems|目标同步对象信息，表征需要同步那些数据|

## 3.4 ServiceSyncConfig

|属性名|属性类型|取值说明|
|---|---|---|
|Address|String|BMC节点之间通信的地址|
|Port|U16|BMC节点之间通信的端口|

## 3.5 DestinationSyncConfig

|属性名|属性类型|取值说明|
|---|---|---|
|Address|String|BMC节点之间通信的地址|
|Port|U16|BMC节点之间通信的端口|