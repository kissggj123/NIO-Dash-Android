# YumikoToysRR for NIO · 安卓版

Flutter 重写的蔚来（NIO）车况看板 Android / Windows 应用，移植自 [NIO-Dash-iOS](https://github.com/kissggj123/NIO-Dash-iOS)（SwiftUI 版）。

## 功能特性

### 车况看板（8 大分类）
- **概览**：电池 SOC / 续航（CLTC 与实估双口径）、充电状态、车门部件状态
- **车辆详情**：行驶泊车状态、车机固件版本、定位、车机在线状态
- **模式与外设**：守卫 / 宠物 / 露营 / 离车不下电 / 遥控泊车、12V 电瓶健康、车载冰箱、座椅加热、车灯
- **能量与能耗**：充电功率 / 电流 / 电压 / 限充 / 充满预估、能耗评分（达成率 + 实测电耗）
- **轮胎与位置**：四轮胎压胎温宫格、停车定位（GCJ-02→WGS-84 纠偏，eviltransform 算法经权威向量验证）
- **趋势与轨迹**：每日里程柱状图、按天行驶轨迹统计、历史快照落盘（上限 2000 条）
- **维保与记录**：每日签到连击、维保耗材寿命追踪、换电 / 服务订单统计与常用站点排行
- **同步诊断**：全部请求日志实时滚动，凭证问题一眼定位

### 数据引擎
- **双引擎协同**：Widget 动态签名接口（实时 SOC / 充电 / 行车 / 车锁 / 定位 / 温度）+ RVS 全量遥测接口（胎压 / FOTA / 12V / 车窗 / 灯光 / 冰箱 / 离车模式）
- **智能融合**：两路数据 + 离线缓存自动合并，指纹对比判重，"已更新 / 无数据更新"提示
- **自适应轮询**：默认间隔可调（60–600s），行驶 / 充电中自动加速到 1 分钟，403 自动退避 15 分钟防风控
- **失效分类**：签名过期 / Token 失效 / 网关拦截 / 风控分别给出处置提示
- **深度缓存**：胎压、FOTA、12V 等低频遥测块落盘离线缓存，断网也能看

### 凭证链路（安卓端最佳实践）
- **智能填充**：粘贴抓包 JSON / 完整 URL / cURL / 纯 Bearer Token，自动解析清洗回填（安卓推荐 [Reqable](https://reqable.com) / HttpCanary 抓取蔚来 App 请求）
- **动态签名模式**：Vehicle ID + Device ID + sign_secret 三件套，每次请求动态计算 MD5 时间戳签名，**永不过期免重抓**；iOS 抓包（app_id=10002）自动伪装成 Android 身份（10001）重签
- **备份迁移**：一键导出 / 导入备份 JSON，与 iOS 版结构兼容，换机无缝迁移

### 个性化
- **10 套主题**：奶甜（草莓奶昔 / 香芋啵啵 / 云朵软糖 / 蜜桃乌龙）、清新（薄荷奶绿 / 柠檬汽水）、星夜（草莓夜曲 / 芋泥星球 / 星云棉花糖 / 焦糖布丁）
- **充能启动动画**：电池环 0→100% + 粒子星尘，主题联动
- **卡片 JSON 检视**：每张卡片右上角 `{ }` 按钮查看底层原始数据

## 构建

### 本地构建
```bash
flutter pub get
flutter test                      # 单元测试（签名 / 坐标纠偏 / 胎压 / JSON 解析）
flutter build apk --release       # 安卓
flutter build windows --release   # Windows
```

可选注入内置签名密钥（对应 iOS 版 `NIO_Secrets.plist` 的 `sign_secret`）：
```bash
flutter build apk --release --dart-define=NIO_SIGN_SECRET=<你的密钥>
```

### GitHub Actions 云端构建（推荐，无需本地 SDK）
推送代码后 Actions 自动执行测试并产出 APK artifact；打 tag 时自动发布 Release。
可选：仓库 Settings → Secrets → 添加 `NIO_SIGN_SECRET`，构建时自动注入。

## 凭证获取指南

1. 安卓端安装抓包工具（Reqable / HttpCanary），安装并信任 CA 证书
2. 抓取蔚来 App「爱车页」任一请求，复制完整 URL（含 `sign` / `timestamp` / `vehicle_id`）与 `Authorization: Bearer` 头
3. 打开本 App 设置页 → 剪贴板智能填充 → 自动识别回填
4. （可选）从抓包样本中提取 `sign_secret`（Android 端 app_id=10001 配对的密钥）填入动态签名区，此后无需再抓包

> 蔚来登录协议暂无公开直登实现，抓包是当前唯一可靠的凭证来源；动态签名模式可让一次抓包长期使用。

## 项目结构

```
lib/
├── core/
│   ├── models/          # RVS 数据模型（宽容解析 int/double/string 混合）
│   ├── services/        # 双引擎拉取 / 签名 / 融合 / 快照落盘 / 智能填充
│   └── theme/           # 10 套主题令牌 + 语义色画笔
├── views/
│   ├── dashboard/       # 8 分类看板卡片
│   ├── config/          # 凭证配置 / 主题选择
│   └── boot/            # 启动动画
└── main.dart
```

模块化设计，单文件 < 128KB。

## Roadmap

- [ ] 局域网凭证直推（监听 8997 端口，兼容 iOS 版 Shadowrocket 直推协议 / PC sniff.sh）
- [ ] 系统分享入口（Reqable 抓包请求 → 分享 → 本 App 一键填充）
- [ ] Android 桌面小组件（电量 / 续航 / 充电状态）
- [ ] 车控指令（闪灯鸣笛 / 空调 / 车锁，需 mTLS 逆向）

## 致谢

- [NIO-Dash-iOS](https://github.com/kissggj123/NIO-Dash-iOS) — SwiftUI 原版
- [eviltransform](https://github.com/googollee/eviltransform) — GCJ-02 坐标纠偏算法
- [ha-nio](https://github.com/genelee26/ha-nio) — RVS 请求链路参考

## 免责声明

本项目仅供学习研究，请勿用于非法用途。使用本项目产生的一切后果由使用者自行承担。
