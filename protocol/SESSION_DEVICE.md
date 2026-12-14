# 会话设备参数（桥协议 v2 兼容扩展）

`sessionContext.custom` 和 `bootstrap.custom` 平铺包含以下字段，不新增顶层 `environment`：

- `os`：字符串，仅 `iOS` 或 `Android`（区分大小写）。
- `isPad`：JSON 布尔值 `true` / `false`，表示是否平板；不能传字符串。

字段属于 SDK 冻结的适配环境，覆盖同名业务 custom，参与会话缓存身份。改变配置后须创建新会话。旧 H5 可忽略新增字段；H5 如兼容旧 SDK，应处理字段缺失。商品价格、资格与交易行为不受影响。交付清单 schema 不变。

```json
{"custom":{"os":"iOS","isPad":true}}
```

配置查询接口同样发送 `conditions.os` 和 `conditions.isPad`；POST 保留布尔类型，GET 查询参数编码为 `true` / `false`。

## 页面 URL 参数

查询响应中每个点位的 `h5Url` 可以附带业务参数。例如服务端返回 `https://example.com/offer/index.html?yearly79=trial14&campaign=spring`，宿主传入 `{"isNormal":true}`。支持此功能的 SDK 会在 `sessionContext.custom` 和 `bootstrap.custom` 中同时提供以下业务字段，原有环境字段照常注入。

```json
{"yearly79":"trial14","campaign":"spring","isNormal":true}
```

- H5 在请求商品前读取 `custom`。URL 值始终为字符串，按 UTF-8 解码一次，`+` 表示空格，字面加号写作 `%2B`。空键忽略，缺值保留为空串，重复键取最后一个值。宿主传入的同名业务字段优先，保留原有 JSON 类型。
- URL 不得携带凭据、个人信息、价格、披露、交易权限或页面文案。SDK 忽略环境、点位、商品和桥接保留键，以及 `isNormal`、`isPurchased` 和资格字段。URL 不授予优惠资格，试用时长仍取商店报价。
- 原始查询串最多 16 KiB，过滤后最多 16 个键，键和值分别最多 64 和 256 个 UTF-8 字节。合并后的业务 custom 须在 16 KiB 内。非法编码、超限查询或片段标识（`#`）会使该点位地址无效，不清除该点位已有快照。
- 参数按点位随配置快照保存。相同基础地址共用下载和离线资源，不共享不同的会话参数。仅参数改变也会更新快照，沿用启动冻结规则，已有点位通常在下次冷启动采用新参数。没有新参数时不继承上一版的 URL 值。
- 仅页面入口 `h5Url` 和 `WebPaywallPackageLoader.load` 支持此拆分。配置请求地址、包清单和资源 URL 的规则不变。旧 SDK 会拒绝带查询参数的包地址，服务端应按客户端版本灰度，旧版继续下发无参数地址。
