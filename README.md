# 随缘旅行 · Suiyuan Travel

> 不做攻略，交给缘分 —— 随机推荐身边的景点、露营地、床车地，用实拍图和真实打卡评价帮你决定「今天去哪儿」。

一个 iOS / Android 双端的随机旅行推荐 App，配套 Node.js 后端。

---

## 它解决什么问题

旅行类 App 大多在「让你做更多选择」：榜单、攻略、筛选器。随缘旅行反其道而行 —— 只给你**一个**随机选项，不满意再抽。选不出的时候，反而更容易出发。

核心机制围绕「**去了才有资格评价**」建立，用来对抗刷分和水军：

- **GPS 打卡后才能评分** —— 服务端用 200 m 围栏 + 精度/时效/速度校验，伪造定位会被拒；
- **拉踩隐藏不实评价** —— 被踩到阈值且压过赞数的评价自动折叠，正文不再下发；
- **高分优先推荐** —— 评分越高权重越大，但按距离归一化，避免「只推远的」；
- **车位实时反馈** —— 露营地/床车地显示收费与剩余车位，由到访用户上报。

## 功能一览

| 模块 | 说明 |
| --- | --- |
| 随缘抽签 | 按半径（1 / 2 / 5 / 10 km / 不限）随机推荐景点、露营地、房车地；不出结果时说明原因并建议下一档半径 |
| 地图浏览 | 高德底图 + 高德 POI 实时检索，显示真实点位、评分与车位 |
| 点位详情 | 实拍图、收费、开放时间、地址、评分分布、评价列表、导航跳转 |
| GPS 打卡 | 围栏校验通过后解锁评分入口，打卡记录计入个人页 |
| 评价体系 | 五星 + 图文，支持赞/踩；折叠评价不泄露正文 |
| 账号体系 | 手机号或自定义账号名注册登录，游客可一键升级且不丢收藏/打卡 |
| 车位上报 | 到访后可更新剩余车位与收费，二次读取走缓存 |
| 网络自检 | 连不上服务器时读本机 IP、判断网段、探测 `/api/health`，可在 App 内改后端地址 |

## 技术栈

**客户端**：Flutter 3.x / Dart 3.x、Provider 状态管理、高德地图与定位 SDK、geolocator、shared_preferences、cached_network_image

**后端**：Node.js + Express、MySQL 8、Redis 7（缓存 / 限流 / 防重放）、JWT、Node 内置 `crypto.scrypt` 密码哈希

**部署**：阿里云 ECS + systemd（不使用容器，适配小内存机器）

## 目录结构

```
.
├── suiyuan_app/                 Flutter 客户端 + 后端
│   ├── lib/
│   │   ├── screens/             抽签 / 地图 / 列表 / 详情 / 登录 / 个人 / 网络自检
│   │   ├── services/            auth、backend_api、poi、recommendation、checkin、review、parking
│   │   ├── state/app_state.dart 全局状态
│   │   ├── models/              Spot、Review、FilterOptions、AuthUser
│   │   ├── config/              amap_keys、backend_config、app_theme
│   │   └── utils/               coord_transform（WGS84↔GCJ02）、account_rules、net_check
│   ├── ios/  android/           原生工程（已引入高德 SDK 包）
│   ├── third_party/             高德 Flutter 插件的本地 path 依赖
│   ├── .amap.env.example        高德 Key 模板（复制为 .amap.env，已忽略）
│   ├── test/                    55 项单元 / Widget 测试
│   ├── server/                  Node 后端
│   │   ├── src/                 index、accounts、auth、password、cache、db、geo、schema.sql、seed.sql
│   │   ├── scripts/             init-db、migrate-accounts、smoke-test（50 项）
│   │   └── deploy/              阿里云一键部署脚本与运维说明
│   └── install_device.sh        编译 + 签名 + 安装到 iPhone
└── suiyuan-travel/              早期 HTML 原型
```

## 快速开始

### 1. 客户端

```bash
cd suiyuan_app
flutter pub get

# 1) 配置高德 Key（本机文件，不会进 Git）
cp .amap.env.example .amap.env
# 编辑 .amap.env，填入 iOS / Android / Web 服务三个平台的 Key

# 2) 模拟器（后端跑在本机）
set -a; source .amap.env; set +a
flutter run \
  --dart-define=SUIYUAN_API_BASE=http://127.0.0.1:8080 \
  --dart-define=AMAP_IOS_KEY="$AMAP_IOS_KEY" \
  --dart-define=AMAP_ANDROID_KEY="$AMAP_ANDROID_KEY" \
  --dart-define=AMAP_WEB_KEY="$AMAP_WEB_KEY"
```

默认后端地址是线上服务 `http://121.40.180.53:8080`，改本机调试时用上面的 `--dart-define`，或直接在 App 的「网络自检」页改（会持久化，不必重新编译）。

> 真机安装直接用 `./install_device.sh`，脚本会自动读取 `.amap.env`、生成 iOS 的
> `ios/Flutter/Local.xcconfig` 并注入全部 Key。`.amap.env` 和 `Local.xcconfig`
> 均已在 `.gitignore` 中。

**高德 Key**：需要在 [高德开放平台](https://lbs.amap.com/) 分别申请 **iOS**、**Android**、**Web 服务**三个平台的 Key。三者权限互不相通：

- iOS Key 绑定 Bundle ID `com.suiyuan.travel`
- Android Key 绑定包名 `com.suiyuan.travel` 与签名 SHA1
- Web 服务 Key 用于逆地理编码与周边 POI 检索

仓库中只保留 `YOUR_...` 占位符，真实 Key 不写入任何受版本控制的文件。

### 2. 后端

```bash
cd suiyuan_app/server
cp .env.example .env      # 填入 MySQL / Redis 连接信息与 JWT_SECRET
npm install
npm run init-db           # 建表 + 导入示例数据
npm run migrate           # 账号体系迁移（幂等，可重复执行）
npm start                 # 默认 8080
```

一键部署到服务器、日常运维与回滚见 [`suiyuan_app/server/deploy/README.md`](suiyuan_app/server/deploy/README.md)。

## 环境变量

| 变量 | 说明 |
| --- | --- |
| `DB_HOST` / `DB_PORT` / `DB_USER` / `DB_PASSWORD` / `DB_NAME` | MySQL 连接 |
| `REDIS_HOST` / `REDIS_PORT` / `REDIS_PASSWORD` / `REDIS_KEY_PREFIX` | Redis 连接（共享实例必须设前缀） |
| `PORT` | 服务端口，默认 8080 |
| `JWT_SECRET` | 会话签名密钥，**必须换成强随机值**，泄露等于任何人可伪造登录态 |
| `FENCE_METERS` | 打卡围栏半径，默认 200，需与客户端常量一致 |
| `MAX_ACCURACY_METERS` / `MAX_LOCATION_AGE_SECONDS` / `MAX_SPEED_KMH` | 反作弊阈值 |
| `HIDE_DISLIKES` / `HIDE_RATIO` | 评价自动折叠条件：踩数 ≥ 阈值 且 踩 ≥ 赞 × 比例 |

`.env` 已被 `.gitignore` 排除。仓库里的 `deploy/env.production` 只有占位符，部署脚本会优先使用本机 `server/.env`。

## API 一览

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| GET | `/api/health` | 健康检查（含 MySQL / Redis 连通性） |
| GET | `/api/spots/nearby` | 周边点位，支持半径与类型筛选 |
| GET | `/api/spots/:id` | 点位详情 |
| GET | `/api/spots/:id/reviews` | 评价列表（折叠项不含正文） |
| GET | `/api/parking/:spotId` | 车位与收费 |
| PUT | `/api/parking/:spotId` | 上报车位（需打卡） |
| POST | `/api/checkins` | GPS 打卡（围栏 + 反作弊校验） |
| POST | `/api/reviews` | 写评价（需先打卡） |
| POST | `/api/reviews/:id/vote` | 赞 / 踩，触发自动折叠或恢复 |
| POST | `/api/auth/register` | 注册（手机号或账号名；带游客 token 则原地升级） |
| POST | `/api/auth/login` | 登录（账号名或手机号） |
| POST | `/api/auth/logout` | 登出（jti 拉黑，其它设备不受影响） |
| POST | `/api/auth/password` | 修改密码 |
| GET | `/api/auth/me` | 当前账号信息与统计 |
| PUT | `/api/auth/profile` | 修改昵称等资料 |
| GET | `/api/auth/available` | 注册前查账号可用性 |
| GET/POST/DELETE | `/api/me/favorites...` | 收藏增删查 |
| POST | `/api/auth/device` | 游客身份（设备号） |

登录限流：同账号 10 次 / 10 分钟，同 IP 40 次 / 10 分钟；注册 20 次 / 小时 / IP。

## 测试

```bash
# 客户端：55 项
cd suiyuan_app && flutter test

# 后端：50 项端到端（需服务已启动）
cd suiyuan_app/server && npm start &
API_BASE=http://127.0.0.1:8080 node scripts/smoke-test.js
```

冒烟测试会先清理 Redis 里的限流计数，避免反复运行时被 429 挡住。

> 若 `flutter test` 报 `Unable to connect to flutter_tester process: Invalid WebSocket upgrade request`，
> 是 shell 里的 `HTTP_PROXY` 劫持了本地 WebSocket，用
> `env -u HTTP_PROXY -u HTTPS_PROXY -u http_proxy -u https_proxy NO_PROXY=127.0.0.1,localhost flutter test` 绕过。

## 几个值得说明的设计决定

**坐标系必须纠偏。** iOS CoreLocation 返回 WGS84，高德 POI 是 GCJ-02，两者在国内差 300–800 m。直接混用会让 200 m 打卡围栏大面积误判，所以 `coord_transform.dart` 在进出服务端前统一换算。数据库里的种子坐标本身已是 GCJ-02。

**定位不依赖高德 SDK。** 早期版本走高德定位插件，Key 权限不对时 SDK 静默不回调，界面永远转圈且无错误可查。改为系统定位（Geolocator）为主通道，把「权限被拒 / 定位关闭 / 超时」拆成可读的具体提示。

**登出用 jti 拉黑而非换密钥。** 换 `JWT_SECRET` 会让所有设备一起掉线；把 token 的 `jti` 写入 Redis 黑名单，可以只失效当前设备。

**密码用 Node 内置 scrypt，不引 bcrypt。** 避免原生编译依赖，存储格式 `scrypt$N$r$p$salt$hash`，比对用 `timingSafeEqual`。

## 已知限制

- 短信验证码未接入，手机号注册目前不校验真实归属（`phone_verified` 字段已预留）
- 线上仍是 HTTP 明文 + IP 直连，正式发布前需加域名与 HTTPS
- 高德 Key 为开发用，有日调用配额，上线需换正式配额
- 收藏、评价举报等社区功能仍在完善

## 许可

本项目基于 [MIT License](LICENSE) 开源，可自由商用、修改与分发，需保留版权与许可声明。
