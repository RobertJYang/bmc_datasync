# bmc_datasync

当前组件主要负责不同的BMC设备实体之间的数据同步功能。

当前组件支持的不同的BMC设备实体之间数据同步通信的方式有：

- 基于 **TCP-IP** 的设备内部以太网络通信同步
- 基于 **CAN-FD** 的设备内部总线通信同步

# 1 基于 TCP-IP 方式同步

## 1.1 通信机制介绍

节点通信基于dophi创建客户端和服务端，实现2个节点间的通信。

对于需要发送数据的节点需要配置对端节点的IP信息，用于创建客户端发送本届点的数据。

对应的需要接收数据的节点则需要通过本节点的IP信息创建服务端。

## 1.2 配置示例

```json
        "DataSync_1": {
            "CommunicationType": 1  -- TCP同步
        },
        "TCPMgmt_1": {
            "Enabled": true,  -- 开启TCP同步
            "Identifier": 1,  -- 本机标识
            "Address": "76.76.16.1",  -- 本机地址
            "Port": 51000,  -- 本机端口
            "SyncRole": 1  -- 同步角色为发送者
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
		-- 目标同步对象（举例）
        "Component_BMC": {
            "FruId": 255,
            "Name": "BMC",
            "Type": 26
        },
		-- 其他节点的IP信息
        "ServiceDestination_1": {
            "Address": "76.76.16.2",
            "Port": 51000,
            "DestinationFilter": 0  -- 本地址用于属性同步和文件同步
        },
        "ServiceDestination_2": {
            "Address": "76.76.16.3",
            "Port": 51001,
            "DestinationFilter": 1  -- 本地址仅用于属性同步
        },
        "FileSync_1": {
            "SyncFileList": [  -- 同步的文件列表
                "/dev/shm/a.txt"
            ],
            "SyncMode": 1,  -- 周期性同步
            "SyncInterval": 5,  -- 同步周期5s
            "SyncType": 0 -- 当前的文件可以直接覆盖远端节点
        }
```

## 1.3 属性同步机制

```mermaid
graph TD;
    发送者节点A --创建--> 客户端
    发送者节点A --周期性--> 序列化目标文件
    发送者节点A --监听--> 获取由内容变更的文件名
    获取由内容变更的文件名 --> 序列化目标文件
    序列化目标文件 --调用接口--> 客户端
    客户端 -->  发送数据
    发送数据 --> 服务端B
    接收者节点B --创建--> 服务端B
    服务端B --广播--> 信号
    业务APP --订阅--> 信号
    信号 --通知--> 业务APP
    业务APP --调用接口查询同步数据--> 服务端B
```

## 1.4 文件同步机制

```mermaid
graph TD;
    发送者节点A --创建--> 客户端
    发送者节点A --周期性/监听方式--> 收集属性
    收集属性 --调用接口--> 客户端
    客户端 -->  发送数据
    发送数据 --> 服务端B
    接收者节点B --创建--> 服务端B
    服务端B --自动覆盖--> 替换目标文件
    服务端B --回调通知--> 信号
    业务APP --订阅--> 信号
    信号 --通知--> 业务APP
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

## 3.3 TCPMgmt

|属性名|属性类型|取值说明|
|---|---|---|
|Enabled|Boolean|当前TCP同步功能更的使能状态。true：使能；false：禁用|
|DataSyncRole|U8|数据同步角色，仅用于TCP通信 0：接收者，仅接受其他节点的数据 1：发送者，允许向其他节点同步，同时接受其他节点的数据|
|Identifier|U8|BMC节点标识，用于标识在TCP协议传输时的消息来源和目的标识，需要保持唯一|
|Address|String|当前BMC节点的通信地址|
|Port|U16|当前BMC节点的通信端口|

## 3.4 PropertySync

|属性名|属性类型|取值说明|
|---|---|---|
|SyncMode|U8|属性同步的模式 0：实时同步 1：周期性同步|
|SyncInterval|U8|同步间隔，仅周期性同步时使用，单位：秒，取值范围：5~60|
|TTL|U32|当前同步的数据老化时限，超过后同步的数据会被清楚，单位：秒，0：表示不限制|
|SyncObjectName|String|目标同步对象名，需要直接引用|
|SyncObjectItems|目标同步对象信息，表征需要同步那些数据|

## 3.5 SyncDestination

|属性名|属性类型|取值说明|
|---|---|---|
|Address|String|目标节点的地址|
|Port|U16|目标节点的端口|
|DestinationFilter|U8|目标节点地址的用途 0：同步文件和属性 1： 仅同步属性 2：仅同步文件|

## 3.6 FileSync

|属性名|属性类型|取值说明|
|---|---|---|
|SyncFileList|String[]|需要同步的文件列表<br>由于传输不会对文件的内容进行加密等操作，所以传输的文件内容本身应当考虑安全性，例如按需进行加密|
|SyncMode|U8|属性同步的模式 0：实时同步 1：周期性同步|
|SyncInterval|U8|同步间隔，仅周期性同步时使用，单位：秒，取值范围：5~60|
|SyncType|U8|文件同步的类型 0：自动覆盖，即同步完成后直接覆盖原文件 1：回调通知模式，即同步后通过广播信号的方式告知文件已同步<br>同步后直接覆盖的模式应当用于低风险文件，避免如账户信息等关键文件被替换导致异常，或者使用回调通知模式，由业务组件保证文件操作的安全性|