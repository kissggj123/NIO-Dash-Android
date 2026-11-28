# YumikoToysRR for NIO · 安卓版

把你的蔚来爱车装进手机桌面：实时电量、续航、胎压、定位、充电进度……一个看板全搞定。

Flutter 重写自 [NIO-Dash-iOS](https://github.com/kissggj123/NIO-Dash-iOS)（SwiftUI 原版），支持 **Android** 和 **Windows**。

---

## 📥 下载安装

**方式一：GitHub Release（推荐）**

打开 [Releases 页面](https://github.com/kissggj123/NIO-Dash-Android/releases)，下载最新的 `app-release.apk` 安装即可。

**方式二：Actions 构建产物**

1. 打开 [Actions 页面](https://github.com/kissggj123/NIO-Dash-Android/actions)
2. 点进最近一次成功的构建
3. 在页面底部 Artifacts 下载 `nio-dash-android`

> 安装时系统可能提示「未知来源应用」，允许即可。本 App 不申请任何多余权限，只需要网络访问。

---

## 🚀 五分钟上手

本 App 不需要蔚来官方账号密码登录，只需要一次「抓包」拿到凭证，之后就能一直用。

### 第 1 步：抓一次包

1. 安卓手机安装抓包工具 [Reqable](https://reqable.com)（免费够用）或 HttpCanary，按提示安装并信任证书
2. 开启抓包，打开蔚来 App 的「爱车页」，随便停留几秒让它加载数据
3. 在抓包记录里找一条发往 `nio.com` 的请求（URL 里带 `vehicle_id`、`sign`、`timestamp` 的那种）
4. 复制这条请求的**完整 URL**，以及请求头里的 **`Authorization: Bearer eyJ...`** 那一串

### 第 2 步：一键填充

打开本 App → 右上角设置 → 点「剪贴板智能填充」。

App 会自动识别你复制的内容，把 Token、Vehicle ID、Device ID 等字段填好。回到首页就能看到车况了。

### 第 3 步（强烈推荐）：开启动态签名模式

从抓包样本里再找一下 `sign_secret`（密钥，一串字符），填到设置页「动态签名」区。

填好之后 **Token 永不过期，不用再抓包**——每次请求都会自动算签名。

---

## 📡 凭证直推（进阶，可选）

嫌每次复制粘贴麻烦？可以在电脑或抓包工具上配置脚本，让凭证**自动推送到手机**：

1. 打开本 App 设置页 → 「局域网凭证直推」→ 打开开关
2. App 会显示一个推送地址（形如 `http://192.168.x.x:8997`），手机和电脑需在同一 Wi-Fi
3. 把抓包脚本的目标地址改成这个地址即可

**与 iOS 版直推协议完全兼容** —— iOS 版用的 Shadowrocket / mitmproxy 直推脚本不用改一行代码，把推送地址换成安卓手机的 IP 就能同时喂两端。

> 小提示：推送时请让本 App 保持在前台或最近任务里（安卓会挂起后台应用的端口监听）。重复推送会被自动去重忽略，不用怕脚本反复发。

---

## 🧩 看板里有什么

- **概览** — 电量、续航（CLTC 与实估）、充电状态、门窗闭合
- **车辆详情** — 行车/泊车状态、固件版本、定位、车机在线
- **模式与外设** — 守卫/宠物/露营模式、冰箱、座椅加热、12V 电瓶健康
- **能量与能耗** — 充电功率/电压/限充、充满预估、能耗评分
- **轮胎与位置** — 四轮胎压胎温、停车定位（已做坐标系纠偏，地图显示位置准确）
- **趋势与轨迹** — 每日里程柱状图、行驶轨迹统计、历史数据本地保存
- **维保与记录** — 签到连击、耗材寿命、换电/服务订单统计
- **同步诊断** — 请求日志实时滚动，凭证出问题时一眼定位原因

车况自动轮询：行驶/充电中约 1 分钟刷新一次，平时 2 分钟，省电又及时。

---

## ❓ 常见问题

**看板提示「Token 已失效」？**
打开蔚来 App 爱车页下拉刷新一下（让 App 重新拿到新 Token），抓包工具会抓到新凭证，重新智能填充或直推即可。开了直推的话脚本会自动帮你更新。

**提示「签名/时间戳校验被拒」？**
说明抓包 URL 里的 `sign` 过期了，但 Token 还有效。去设置页把 `sign_secret` 填进「动态签名」区，一劳永逸。

**提示「请求被风控拦截 / 网关拦截」？**
请求太频繁触发了蔚来的风控。App 会自动退避 15 分钟再试，不用管它，等一会儿就好。

**iOS 版（原版）的备份 JSON 能导入吗？**
能。备份结构完全兼容，iOS 版导出的备份在本 App「导入恢复」里直接粘贴即可。

**换手机怎么迁移？**
设置页 → 导出备份（JSON 复制到剪贴板/备忘录）→ 新手机装好 App → 导入恢复。

---

## 🎨 个性化

10 套主题任选：草莓奶昔、香芋啵啵、薄荷奶绿、草莓夜曲、焦糖布丁……还有充能启动动画（电池环 0→100% + 粒子星尘）。每张卡片右上角的 `{ }` 按钮可以看底层数据，喜欢研究的朋友别错过。

---

## 🔧 给开发者

**本地构建**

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

**云端构建**：推送代码后 GitHub Actions 自动测试并产出 APK；打 tag 自动发 Release。仓库 Secrets 里可配置 `NIO_SIGN_SECRET` 自动注入。

**项目结构**

```
lib/
├── core/
│   ├── models/          # RVS 数据模型（宽容解析 int/double/string 混合）
│   ├── services/        # 双引擎拉取 / 签名 / 融合 / 快照落盘 / 智能填充 / 直推服务器
│   └── theme/           # 10 套主题令牌 + 语义色画笔
├── views/
│   ├── dashboard/       # 8 分类看板卡片
│   ├── config/          # 凭证配置 / 直推开关 / 主题选择
│   └── boot/            # 启动动画
└── main.dart
```

## 🗺️ Roadmap

- [x] 局域网凭证直推（兼容 iOS 版 Shadowrocket 直推协议）
- [ ] 系统分享入口（Reqable 抓包请求 → 分享 → 本 App 一键填充）
- [ ] Android 桌面小组件（电量 / 续航 / 充电状态）
- [ ] 车控指令（闪灯鸣笛 / 空调 / 车锁，需 mTLS 逆向）

## 🙏 致谢

- [NIO-Dash-iOS](https://github.com/kissggj123/NIO-Dash-iOS) — SwiftUI 原版
- [eviltransform](https://github.com/googollee/eviltransform) — GCJ-02 坐标纠偏算法
- [ha-nio](https://github.com/genelee26/ha-nio) — RVS 请求链路参考

## ⚠️ 免责声明

本项目仅供学习研究，请勿用于非法用途。使用本项目产生的一切后果由使用者自行承担。
