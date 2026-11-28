// 蔚来车辆工具库（自 iOS 版 NIOVehicleLib.swift 移植）
// MD5 签名 / 坐标纠偏 / 胎压提取 / 能耗评分 / 标签格式化

import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart' as crypto;

import '../models/nio_extra_models.dart';
import '../models/nio_models.dart';

class NioVehicleLib {
  static const widgetBaseURL = 'https://app.nio.com/app/api/icar/v2/widget/info';

  /// Android 客户端签名密钥（app_id=10001 配对）。真实密钥不进 git——
  /// 构建时注入 dart-define（--dart-define=NIO_SIGN_SECRET=xxx），
  /// 未注入则返回空串，需在设置页手动填入（与 iOS 版策略一致）。
  static const String builtinSignSecret = String.fromEnvironment('NIO_SIGN_SECRET');

  /// Android 客户端 app_id（与 builtinSignSecret 配对）
  static const androidAppID = '10001';
  /// iOS 客户端 app_id（独立 secret；抓包到 10002 时需转换为 Android 身份）
  static const iOSAppID = '10002';

  static const commandBaseURL = 'https://tsp.nio.com/api/1/vehicle/command/';
  static const verifyPinURL = 'https://tsp.nio.com/api/1/poseidon/verify_pin';

  // MARK: - MD5 签名计算

  static String md5(String text) => md5Hash(text);

  static String md5Hash(String text) =>
      crypto.md5.convert(utf8.encode(text)).toString();

  static String sortedQuery(Map<String, String> params) {
    final keys = params.keys.toList()..sort();
    return keys.map((k) => '$k=${params[k] ?? ''}').join('&');
  }

  static String computeWidgetSign(
    Map<String, String> params,
    String secret, {
    String algo = 'md5_append',
  }) {
    final base = sortedQuery(params);
    switch (algo) {
      case 'md5_prepend':
        return md5Hash(secret + base);
      case 'md5_append_key':
        return md5Hash('$base&key=$secret');
      case 'md5_append':
      default:
        return md5Hash(base + secret);
    }
  }

  /// 蔚来 Android 客户端真实签名算法（HttpUtils.d + CryptoUtils.z 逆向）：
  /// sign = md5_hex( METHOD + path + "?" + sorted("k=v"&...) + appSecret + Authorization完整头值 )
  /// 空值参数与 sig/sign 前缀参数不参与；Authorization 为请求实际发送的完整头值。
  static String computeAndroidSign({
    required String method,
    required String path,
    required Map<String, String> params,
    required String secret,
    String? authorization,
  }) {
    final canonical = params.entries
        .where((e) => e.value.isNotEmpty)
        .where((e) => !e.key.toLowerCase().startsWith('sig'))
        .map((e) => '${e.key}=${e.value}')
        .toList()
      ..sort();
    final auth = authorization ?? '';
    return md5Hash('$method$path?${canonical.join('&')}$secret$auth');
  }

  // MARK: - 动态 Widget URL 构建

  static ({String url, String timestamp, String sign})? buildWidgetURL({
    required String vehicleId,
    required String deviceId,
    String? secret,
    String algo = 'md5_append',
    String? fixedSign,
    String? fixedTimestamp,
    String appVer = '6.5.3',
    String region = 'cn',
    String lang = 'zh-CN',
    String appId = '10002',
    String functions = 'rvs_run_frequent_appointment,rvs_set_defender_mode,rvs_rpa_out,rvs_exe_findme',
    String size = 'medium',
    String? authorization,
  }) {
    if (vehicleId.isEmpty || deviceId.isEmpty) return null;

    final params = <String, String>{
      'region': region,
      'app_id': appId,
      'lang': lang,
      'vehicle_id': vehicleId,
      'app_ver': appVer,
      'device_id': deviceId,
      'widget_functions': functions,
      'widget_size': size,
    };

    final currentTs = (fixedTimestamp?.isNotEmpty ?? false)
        ? fixedTimestamp!
        : (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
    params['timestamp'] = currentTs;

    String signValue;
    if (secret != null && secret.isNotEmpty) {
      if (algo == 'md5_full') {
        signValue = computeAndroidSign(
          method: 'GET',
          path: '/app/api/icar/v2/widget/info',
          params: params,
          secret: secret,
          authorization: authorization,
        );
      } else {
        signValue = computeWidgetSign(params, secret, algo: algo);
      }
    } else if (fixedSign != null && fixedSign.isNotEmpty) {
      signValue = fixedSign;
    } else {
      return null;
    }
    params['sign'] = signValue;

    final keys = params.keys.toList()..sort();
    final query = keys.map((k) => '$k=${Uri.encodeQueryComponent(params[k]!)}').join('&');
    return (url: '$widgetBaseURL?$query', timestamp: currentTs, sign: signValue);
  }

  /// 从 URL 字符串中提取指定 Query 参数（纯文本匹配，避免重新编解码破坏签名）
  static String? extractQueryParam(String urlString, String key) {
    final qStart = urlString.indexOf('?');
    if (qStart < 0) return null;
    final query = urlString.substring(qStart + 1);
    for (final pair in query.split('&')) {
      final idx = pair.indexOf('=');
      if (idx > 0 && pair.substring(0, idx) == key) {
        return pair.substring(idx + 1);
      }
    }
    return null;
  }

  // MARK: - RVS 重签（对抓包 URL 动态重签名，同一套密钥体系）

  /// RVS 重签自校验档位缓存：host+path → (secret, 算法名, 原始顺序, auth 参与)
  static final Map<String, (String, bool, bool)> _rvsSignProfiles = {};

  static String? autoResignRvsURL(String urlString, String secret, String algo,
      {String? authorization}) {
    final sec = secret.trim();
    final qStart = urlString.indexOf('?');
    if (sec.isEmpty || qStart < 0) return null;

    final base = urlString.substring(0, qStart);
    final query = urlString.substring(qStart + 1);

    final pairs = <(String, String)>[];
    String? capturedSign;
    for (final pair in query.split('&')) {
      final idx = pair.indexOf('=');
      final key = idx > 0 ? pair.substring(0, idx) : pair;
      final value = idx > 0 ? pair.substring(idx + 1) : '';
      if (key == 'sign') {
        capturedSign = value;
      } else {
        pairs.add((key, value));
      }
    }
    final originSign = capturedSign?.toLowerCase();
    if (originSign == null || originSign.isEmpty || pairs.isEmpty) return null;

    // iOS 抓包（app_id=10002）自动伪装成 Android：切换 app_id=10001 并强制 md5_full 重签
    final isIOSCapture = pairs.any((p) => p.$1 == 'app_id' && p.$2 == iOSAppID);
    if (isIOSCapture) {
      for (var i = 0; i < pairs.length; i++) {
        if (pairs[i].$1 == 'app_id') {
          pairs[i] = ('app_id', androidAppID);
        }
      }
    }
    final forceAndroidResign = isIOSCapture;

    String canonicalSorted(List<(String, String)> list) {
      final parts = list.map((p) => '${p.$1}=${p.$2}').toList()..sort();
      return parts.join('&');
    }

    String canonicalRaw(List<(String, String)> list) =>
        list.map((p) => '${p.$1}=${p.$2}').join('&');

    const method = 'GET';
    final path = base.replaceFirst(RegExp(r'^https?://[^/]+'), '');
    final authValue = (authorization?.isNotEmpty ?? false) ? authorization! : '';

    String compute(String canonical, String algoName, {required bool withAuth}) {
      switch (algoName) {
        case 'md5_prepend':
          return md5Hash(sec + canonical);
        case 'md5_append_key':
          return md5Hash('$canonical&key=$sec');
        case 'md5_full':
          return md5Hash('$method$path?$canonical$sec${withAuth ? authValue : ''}');
        default:
          return md5Hash(canonical + sec);
      }
    }

    String? verifiedName;
    var verifiedRaw = false;
    var verifiedAuth = false;
    final profileKey = forceAndroidResign ? '$base#ios' : base;
    final cached = _rvsSignProfiles[profileKey];
    if (cached != null && cached.$1 == sec) {
      verifiedName = cached.$1;
      verifiedRaw = cached.$2;
      verifiedAuth = cached.$3;
    } else {
      _rvsSignProfiles.remove(profileKey);
      if (forceAndroidResign) {
        verifiedName = 'md5_full';
        verifiedRaw = false;
        verifiedAuth = authValue.isNotEmpty;
      } else {
        final candidates = [algo, 'md5_append', 'md5_prepend', 'md5_append_key', 'md5_full'];
        final seen = <String>{};
        outer:
        for (final a in candidates) {
          final name = a.trim();
          if (name.isEmpty || !seen.add(name)) continue;
          for (final withAuth in [true, false]) {
            if (compute(canonicalSorted(pairs), name, withAuth: withAuth) == originSign) {
              verifiedName = name;
              verifiedRaw = false;
              verifiedAuth = withAuth;
              break outer;
            }
            if (compute(canonicalRaw(pairs), name, withAuth: withAuth) == originSign) {
              verifiedName = name;
              verifiedRaw = true;
              verifiedAuth = withAuth;
              break outer;
            }
          }
        }
      }
      if (verifiedName != null) {
        _rvsSignProfiles[profileKey] = (verifiedName, verifiedRaw, verifiedAuth);
      }
    }
    if (verifiedName == null) return null;

    // 官方 App 6.9.0 主页 field 集不含 exterior，追加 field=exterior 保证车速块存在（幂等）
    if (base.contains('/status') && !pairs.any((p) => p.$1 == 'field' && p.$2 == 'exterior')) {
      pairs.add(('field', 'exterior'));
    }

    // 换新 timestamp 重算 sign；其余参数保持逐字节不变
    final nowMs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final originalTs = pairs.firstWhere((p) => p.$1 == 'timestamp', orElse: () => ('timestamp', '')).$2;
    final now = originalTs.length >= 13
        ? (DateTime.now().millisecondsSinceEpoch).toString()
        : nowMs.toString();
    final fresh = <(String, String)>[];
    var tsReplaced = false;
    for (final p in pairs) {
      if (p.$1 == 'timestamp') {
        fresh.add(('timestamp', now));
        tsReplaced = true;
      } else {
        fresh.add(p);
      }
    }
    if (!tsReplaced) fresh.add(('timestamp', now));

    final canonical = verifiedRaw ? canonicalRaw(fresh) : canonicalSorted(fresh);
    final newSign = compute(canonical, verifiedName, withAuth: verifiedAuth);
    final newQuery = '${fresh.map((p) => '${p.$1}=${p.$2}').join('&')}&sign=$newSign';
    return '$base?$newQuery';
  }

  /// 仅刷新 URL 中的 timestamp 参数为当前时间，其余参数与既有 sign 逐字节保留。
  /// 用于「服务端只校验时间戳新鲜度、不校验 sign 与 timestamp 绑定」的接口自愈重试。
  static String? refreshTimestampParam(String urlString) {
    if (!urlString.contains('timestamp=')) return null;
    final isMillisecond = RegExp(r'timestamp=1[3-9]\d{11}').hasMatch(urlString);
    final now = isMillisecond
        ? DateTime.now().millisecondsSinceEpoch.toString()
        : (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
    final replaced = urlString.replaceAllMapped(
      RegExp(r'timestamp=\d+'),
      (m) => 'timestamp=$now',
    );
    return replaced == urlString ? null : replaced;
  }

  // MARK: - GPS 校验与坐标纠偏

  static bool isValidGPS(double lat, double lng) {
    if (lat.isNaN || lng.isNaN || lat.isInfinite || lng.isInfinite) return false;
    return !(lat.abs() < 0.01 && lng.abs() < 0.01);
  }

  /// GCJ-02 火星坐标转 WGS-84（移植自 ha-nio）
  static (double lat, double lng) gcj02ToWgs84(double lat, double lng) {
    const pi = math.pi;
    const a = 6378245.0;
    const ee = 0.00669342162296594323;

    double transformLat(double x, double y) {
      var ret = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * math.sqrt(x.abs());
      ret += (20.0 * math.sin(6.0 * x * pi) + 20.0 * math.sin(2.0 * x * pi)) * 2.0 / 3.0;
      ret += (20.0 * math.sin(y * pi) + 40.0 * math.sin(y / 3.0 * pi)) * 2.0 / 3.0;
      ret += (160.0 * math.sin(y / 12.0 * pi) + 320.0 * math.sin(y * pi / 30.0)) * 2.0 / 3.0;
      return ret;
    }

    double transformLng(double x, double y) {
      var ret = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * math.sqrt(x.abs());
      ret += (20.0 * math.sin(6.0 * x * pi) + 20.0 * math.sin(2.0 * x * pi)) * 2.0 / 3.0;
      ret += (20.0 * math.sin(x * pi) + 40.0 * math.sin(x / 3.0 * pi)) * 2.0 / 3.0;
      ret += (150.0 * math.sin(x / 12.0 * pi) + 300.0 * math.sin(x / 30.0 * pi)) * 2.0 / 3.0;
      return ret;
    }

    var dLat = transformLat(lng - 105.0, lat - 35.0);
    var dLng = transformLng(lng - 105.0, lat - 35.0);
    final radLat = lat / 180.0 * pi;
    var magic = math.sin(radLat);
    magic = 1.0 - ee * magic * magic;
    final sqrtMagic = math.sqrt(magic);
    dLat = (dLat * 180.0) / ((a * (1.0 - ee)) / (magic * sqrtMagic) * pi);
    dLng = (dLng * 180.0) / (a / sqrtMagic * math.cos(radLat) * pi);
    return (lat - dLat, lng - dLng);
  }

  // MARK: - 路径测距与按天轨迹计算

  static double segmentMeters(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371000.0;
    double toRad(double d) => d * math.pi / 180.0;
    final dLat = toRad(lat2 - lat1);
    final dLng = toRad(lng2 - lng1);
    final h = math.sin(dLat / 2.0) * math.sin(dLat / 2.0) +
        math.cos(toRad(lat1)) * math.cos(toRad(lat2)) * math.sin(dLng / 2.0) * math.sin(dLng / 2.0);
    return 2.0 * r * math.asin(math.min(1.0, math.sqrt(h)));
  }

  static List<NioDailyPath> buildDailyPaths(List<NioVehicleSnapshot> history) {
    final validPoints = history.where((s) => s.isValidGps && s.ts > 0).toList();
    if (validPoints.isEmpty) return [];

    final byDay = <String, List<NioVehicleSnapshot>>{};
    for (final snap in validPoints) {
      final date = DateTime.fromMillisecondsSinceEpoch(snap.ts);
      final key = _dayKey(date);
      byDay.putIfAbsent(key, () => []).add(snap);
    }

    final results = <NioDailyPath>[];
    for (final entry in byDay.entries) {
      final points = entry.value..sort((a, b) => a.ts.compareTo(b.ts));
      var distance = 0.0;
      if (points.length > 1) {
        for (var i = 0; i < points.length - 1; i++) {
          final m = segmentMeters(points[i].lat, points[i].lng, points[i + 1].lat, points[i + 1].lng);
          if (m > 10.0) distance += m;
        }
      }
      final firstDate = DateTime.fromMillisecondsSinceEpoch(points.first.ts);
      results.add(NioDailyPath(
        day: entry.key,
        label: _dayLabel(firstDate),
        points: points,
        distanceKm: distance / 1000.0,
        startTime: points.first.ts,
        endTime: points.last.ts,
      ));
    }
    results.sort((a, b) => b.day.compareTo(a.day));
    return results;
  }

  static List<NioDailyDelta> computeDailyMileageDeltas(List<NioVehicleSnapshot> history) {
    final byDay = <String, List<NioVehicleSnapshot>>{};
    for (final snap in history) {
      if (snap.mileage > 0 && snap.ts > 0) {
        final date = DateTime.fromMillisecondsSinceEpoch(snap.ts);
        byDay.putIfAbsent(_dayKey(date), () => []).add(snap);
      }
    }
    final results = <NioDailyDelta>[];
    for (final entry in byDay.entries) {
      final sorted = entry.value..sort((a, b) => a.ts.compareTo(b.ts));
      final diff = (sorted.last.mileage - sorted.first.mileage).clamp(0.0, double.infinity);
      final date = DateTime.fromMillisecondsSinceEpoch(sorted.first.ts);
      results.add(NioDailyDelta(
        day: entry.key,
        label: '${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}',
        delta: diff,
      ));
    }
    results.sort((a, b) => a.day.compareTo(b.day));
    return results;
  }

  static String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  static String _dayLabel(DateTime d) {
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '$mm月$dd日 ${_weekdays[d.weekday - 1]}';
  }

  // MARK: - 标签与格式化函数

  static String vehicleStateLabel(int state) => switch (state) {
        0 => '未知',
        1 => '行驶中',
        2 => '已驻车',
        3 => '充电中',
        4 => '换电中',
        _ => '状态$state',
      };

  static bool isRealCharging(NioSocStatus? socStatus, Map<String, dynamic>? offcarStatus) {
    final chargeState = socStatus?.chargeState ?? 0;
    final powerW = socStatus?.chargingPower ?? 0;
    if (!(chargeState == 1 || (chargeState == 0 && powerW > 0))) return false;
    if (offcarStatus != null) {
      if (modeActive(offcarStatus['camping_mode_status'] ?? offcarStatus['camping_mode'])) {
        return false;
      }
      if (modeActive(offcarStatus['power_hold_mode_status'] ?? offcarStatus['power_hold_mode']) &&
          (socStatus?.chargerType ?? 0) == 0) {
        return false;
      }
    }
    if (socStatus?.v2lStatus == 1) return false;
    return true;
  }

  static String smartChargeStateDescription(NioSocStatus? socStatus, Map<String, dynamic>? offcarStatus) {
    if (offcarStatus != null) {
      if (modeActive(offcarStatus['camping_mode_status'] ?? offcarStatus['camping_mode'])) {
        return '露营模式 ⛺️';
      }
      if (modeActive(offcarStatus['power_hold_mode_status'] ?? offcarStatus['power_hold_mode']) &&
          (socStatus?.chargerType ?? 0) == 0) {
        return '离车不下电 🔋';
      }
    }
    if (socStatus?.v2lStatus == 1) return '对外放电 ⚡️';
    return chargeStateLabel(socStatus?.chargeState ?? 0)
        .replaceFirst('未充电', '未充电')
        .replaceFirst('充电中', '充电中 ⚡️')
        .replaceFirst('充电完成', '充电完成 🌸')
        .replaceFirst('充电故障', '充电故障 ⚠️');
  }

  static String chargeStateLabel(int state) => switch (state) {
        0 => '未充电',
        1 => '充电中',
        2 => '充电完成',
        3 => '充电故障',
        _ => '状态$state',
      };

  static bool modeActive(dynamic value, {int activeValue = 1}) {
    final v = NioJsonValue(value);
    final i = v.intValue;
    if (i != null) return i >= activeValue;
    final b = v.boolValue;
    if (b != null) return b;
    return false;
  }

  static String chargerTypeLabel(int type) => switch (type) {
        1 => '交流慢充',
        2 => '直流快充',
        3 => '换电中',
        4 => '超充桩',
        _ => type > 0 ? '充电类型$type' : '未接入',
      };

  static String windowPosLabel(int val) => switch (val) {
        1 => '全关',
        2 => '微开',
        3 => '半开',
        4 => '全开',
        _ => val == 0 ? '全关' : '$val%',
      };

  static String vehlModeLabel(int val) => switch (val) {
        1 => '舒适',
        2 => '节能',
        3 => '运动',
        4 => '运动+',
        5 => '个性化',
        6 => '雪地',
        7 => '沙地',
        8 => '湿地',
        _ => '标准舒适',
      };

  static String doorLabel(int closed) => closed == 1 ? '关闭' : '开启';

  static String heatLevelLabel(int sts) {
    if (sts <= 0) return '关闭';
    if (sts == 1) return '低';
    if (sts == 2) return '中';
    return '高';
  }

  static String formatVehicleId(String? id) {
    if (id == null || id.isEmpty) return '—';
    if (id.length <= 9) return id;
    return '${id.substring(0, 4)}…${id.substring(id.length - 5)}';
  }

  static int? fullChargeRangeKm(double remainingRange, double soc) {
    if (soc <= 0 || !soc.isFinite || !remainingRange.isFinite) return null;
    return (remainingRange / soc * 100).round();
  }

  /// 将 CLTC 工况续航估算为实际可用续航（实测换算系数约 0.795）
  static int cltcToEstimatedRange(double cltcKm, [double factor = 0.795]) =>
      (cltcKm * factor).round();

  /// 充电锁定上限（限充 SOC）：target_soc_percentage 优先，其次 lock_soc
  static double? chargeLimitSoc(NioSocStatus? soc) {
    final t = soc?.targetSocPercentage;
    if (t != null && t > 1 && t <= 100) return t;
    final l = soc?.lockSoc;
    if (l != null && l > 1 && l <= 100) return l;
    return null;
  }

  /// 获取最佳可用续航：优先实估，无实估则用 CLTC 推算
  static (int km, bool isEstimated)? bestRange(double? cltcKm, double? actualKm) {
    if (actualKm != null && actualKm > 0) return (actualKm.round(), false);
    if (cltcKm != null && cltcKm > 0) return (cltcToEstimatedRange(cltcKm), true);
    return null;
  }

  static String batteryPackLabel(int fullRangeKm) {
    // 基于 remaining_range 倒推的满电 CLTC 续航 → 电池包档位
    if (fullRangeKm < 500) return '（数据估算中）';
    if (fullRangeKm < 600) return '（75度电池）';
    if (fullRangeKm < 850) return '（100度电池）';
    return '（150度电池）';
  }

  static String mapsUrl(double lat, double lng) =>
      'https://uri.amap.com/marker?position=$lng,$lat&name=车辆位置';

  static String fmtTime(int ms) {
    if (ms <= 0) return '—';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')} '
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  static String fmtClock(int ms) {
    if (ms <= 0) return '—';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  static String fmtDay(int ms) {
    if (ms <= 0) return '—';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  }

  static String? chargeRemainingTimeText(int? estimateEndTimeMs) {
    if (estimateEndTimeMs == null || estimateEndTimeMs <= 0) return null;
    final end = DateTime.fromMillisecondsSinceEpoch(estimateEndTimeMs);
    final diff = end.difference(DateTime.now()).inMilliseconds / 1000.0;
    if (diff <= 0) return '即将充满 ✨';
    final totalMinutes = (diff / 60.0).ceil();
    if (totalMinutes < 60) return '预计还需 $totalMinutes 分钟';
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    return mins > 0 ? '预计还需 $hours小时$mins分' : '预计还需 $hours小时';
  }

  // MARK: - 快照提取

  static NioVehicleSnapshot snapshotFromResponse(NioVehicleResponse resp) {
    final status = extractVehicleStatus(resp);
    if (status == null) throw const NioMissingStatus();
    final lat = status.positionStatus?.latitude ?? 0;
    final lng = status.positionStatus?.longitude ?? 0;
    final posTs = status.positionStatus?.sampleTime ?? 0;
    final socTs = status.socStatus?.sampleTime ?? 0;
    final hasPos = isValidGPS(lat, lng);
    final ts = (hasPos && posTs > 0)
        ? posTs
        : (socTs > 0 ? socTs : DateTime.now().millisecondsSinceEpoch);
    return NioVehicleSnapshot(
      ts: ts,
      soc: status.socStatus?.soc ?? 0,
      range: status.socStatus?.remainingRange ?? 0,
      actualRange: status.socStatus?.remainingActualRange ?? 0,
      mileage: status.exteriorStatus?.mileage ?? 0,
      lat: lat,
      lng: lng,
      insideTemp: status.hvacStatus?.temperature ?? 0,
      outsideTemp: status.hvacStatus?.outsideTemperature ?? 0,
    );
  }

  static NioVehicleStatus? extractVehicleStatus(NioVehicleResponse resp) {
    final status = resp.data?.status;
    if (status == null) return null;
    if (hasMinimalStatus(status)) return status;
    return null;
  }

  static bool hasMinimalStatus(NioVehicleStatus s) =>
      s.socStatus != null || s.exteriorStatus != null || s.positionStatus != null;

  // MARK: - 车况"显著内容"指纹

  static String statusFingerprint(NioVehicleStatus? s) {
    if (s == null) return '';
    final parts = <String>[];

    final soc = s.socStatus;
    parts.add(
        '${soc?.soc?.toStringAsFixed(1) ?? '-1.0'}/${soc?.remainingRange?.toStringAsFixed(0) ?? '-1'}/${soc?.remainingActualRange?.toStringAsFixed(0) ?? '-1'}/c${soc?.chargeState ?? 'c-'}/p${soc?.chargingPower?.toStringAsFixed(1) ?? '-1.0'}/v${soc?.v2lStatus ?? '-1'}/t${soc?.targetSocPercentage?.toStringAsFixed(0) ?? '-1'}');

    final doors = s.doorStatus ?? {};
    parts.add('${NioJsonValue(doors['vehicle_lock_status'] ?? doors['lock_status'] ?? doors['lock']).intValue ?? -1}');
    for (final key in [
      'door_ajar_front_left_status', 'door_ajar_front_right_status',
      'door_ajar_rear_left_status', 'door_ajar_rear_right_status',
    ]) {
      parts.add('${NioJsonValue(doors[key]).intValue ?? -1}');
    }

    final win = s.windowStatus ?? {};
    for (final key in [
      'win_posn_fl', 'win_posn_fr', 'win_posn_rl', 'win_posn_rr', 'sun_roof_posn',
      'win_front_left_posn', 'win_front_right_posn', 'win_rear_left_posn', 'win_rear_right_posn',
    ]) {
      parts.add('${NioJsonValue(win[key]).intValue ?? -1}');
    }

    final ext = s.exteriorStatus;
    parts.add('${ext?.vehicleState ?? -1}/${ext?.mileage?.toStringAsFixed(0) ?? '-1'}/${ext?.speed?.toStringAsFixed(0) ?? '-1'}');

    final pos = s.positionStatus;
    parts.add('${pos?.latitude?.toStringAsFixed(3) ?? '-1.000'}/${pos?.longitude?.toStringAsFixed(3) ?? '-1.000'}');

    parts.add('${s.hvacStatus?.temperature?.toStringAsFixed(1) ?? '-99.0'}/${s.hvacStatus?.outsideTemperature?.toStringAsFixed(1) ?? '-99.0'}');

    final tyre = extractTyreInfo(s);
    parts.add('${tyre.fl.press?.toStringAsFixed(1) ?? '-1.0'}/${tyre.fr.press?.toStringAsFixed(1) ?? '-1.0'}/${tyre.rl.press?.toStringAsFixed(1) ?? '-1.0'}/${tyre.rr.press?.toStringAsFixed(1) ?? '-1.0'}');

    parts.add(s.fotaStatus?.currentVersion ?? '-');

    final off = s.offcarModeStatus ?? {};
    parts.add([
      modeActive(off['defender_mode_status'] ?? off['defender_mode']),
      modeActive(off['pet_mode_status'] ?? off['pet_mode']),
      modeActive(off['camping_mode_status'] ?? off['camping_mode'] ?? off['camp_mode_status']),
      modeActive(off['power_hold_mode_status'] ?? off['power_hold_mode'] ?? off['offcar_power_hold']),
    ].map((v) => v ? '1' : '0').join());

    final lv = s.lvBattStatus ?? {};
    parts.add('${NioJsonValue(lv['lv_batt_soc']).intValue ?? -1}/${NioJsonValue(lv['lv_batt_volt']).doubleValue?.toStringAsFixed(1) ?? '-1.0'}');

    final frdg = s.frdgStatus ?? {};
    parts.add('${NioJsonValue(frdg['frdg_pwr_sts']).intValue ?? -1}/${(NioJsonValue(frdg['frdg_cur_t']).doubleValue ?? NioJsonValue(frdg['frdg_tar_t']).doubleValue ?? -99).toStringAsFixed(1)}');

    return parts.join('|');
  }

  // MARK: - 守卫模式与车门部件动态解析

  static (bool isActive, int warnCount) defenderModeActive(Map<String, dynamic>? offcar) {
    if (offcar == null) return (false, 0);
    final warnCount = NioJsonValue(offcar['defender_mode_warn_count']).intValue ?? 0;
    final mode = NioJsonValue(offcar['defender_mode']).intValue;
    if (mode != null) return (mode >= 2, warnCount);
    final status = NioJsonValue(offcar['defender_mode_status']).intValue;
    if (status != null) return (status >= 2, warnCount);
    final b = NioJsonValue(offcar['defender_mode']).boolValue ??
        NioJsonValue(offcar['defender_mode_status']).boolValue;
    if (b != null) return (b, warnCount);
    return (false, warnCount);
  }

  // MARK: - 胎压提取

  static TyreStatusInfo extractTyreInfo(NioVehicleStatus? status) {
    if (status != null) {
      final direct = _extractTyreFromBlock(status.tyreStatus);
      if (direct.hasData) return direct;
      final fromMaint = _extractTyreFromBlock(status.maintainStatus?.toJson());
      if (fromMaint.hasData) return fromMaint;
    }
    // 默认标准胎压预览（防止空展示）
    return const TyreStatusInfo(
      fl: TyreWheelInfo(press: 2.5, temp: 25),
      fr: TyreWheelInfo(press: 2.5, temp: 25),
      rl: TyreWheelInfo(press: 2.5, temp: 25),
      rr: TyreWheelInfo(press: 2.5, temp: 25),
    );
  }

  static TyreStatusInfo _extractTyreFromBlock(Map<String, dynamic>? block) {
    if (block == null || block.isEmpty) return const TyreStatusInfo();

    double? findDouble(List<String> keys) {
      for (final k in keys) {
        final v = NioJsonValue(block[k]).doubleValue;
        if (v != null && v > 0) {
          if (v > 50.0) return v / 100.0;
          if (v > 10.0) return v / 10.0;
          return v;
        }
      }
      // 模糊键名匹配（忽略大小写与下划线）
      final normalizedBlock = {
        for (final e in block.entries)
          e.key.toLowerCase().replaceAll('_', ''): NioJsonValue(e.value).doubleValue,
      };
      for (final k in keys) {
        final v = normalizedBlock[k.toLowerCase().replaceAll('_', '')];
        if (v != null && v > 0) {
          if (v > 50.0) return v / 100.0;
          if (v > 10.0) return v / 10.0;
          return v;
        }
      }
      return null;
    }

    int? findInt(List<String> keys) {
      for (final k in keys) {
        final v = NioJsonValue(block[k]).intValue;
        if (v != null) return v;
      }
      final normalizedBlock = {
        for (final e in block.entries)
          e.key.toLowerCase().replaceAll('_', ''): NioJsonValue(e.value).intValue,
      };
      for (final k in keys) {
        final v = normalizedBlock[k.toLowerCase().replaceAll('_', '')];
        if (v != null) return v;
      }
      return null;
    }

    return TyreStatusInfo(
      fl: TyreWheelInfo(
        press: findDouble([
          'front_left_wheel_press_bar', 'front_left_wheel_press', 'front_left_tire_pressure',
          'front_left_tire_press', 'fl_pressure_bar', 'fl_pressure', 'fl_tyre_press',
          'fl_tire_press', 'fl_wheel_press', 'fl_press', 'press_fl', 'pressure_fl',
          'realtime_tyre_press_frnt_le', 'realtime_tire_press_frnt_le', 'realtime_tyre_press_fl',
          'tyre_press_fl', 'tire_press_fl', 'tyre_pressure_front_left', 'tire_pressure_front_left',
          'front_left_press', 'fl_tpms_press', 'tpms_fl_press', 'tpms_front_left_press',
          'tyre_press_front_left',
        ]),
        temp: findInt([
          'front_left_wheel_temp', 'front_left_tire_temperature', 'front_left_tire_temp',
          'front_left_temp', 'fl_temp', 'temp_fl', 'fl_tyre_temp', 'fl_tire_temp',
          'fl_wheel_temp', 'realtime_tyre_temp_frnt_le', 'realtime_tire_temp_frnt_le',
          'realtime_tyre_temp_fl', 'tyre_temp_fl', 'tire_temp_fl',
          'tyre_temperature_front_left', 'tire_temperature_front_left',
          'fl_tpms_temp', 'tpms_fl_temp',
        ]),
      ),
      fr: TyreWheelInfo(
        press: findDouble([
          'front_right_wheel_press_bar', 'front_right_wheel_press', 'front_right_tire_pressure',
          'front_right_tire_press', 'fr_pressure_bar', 'fr_pressure', 'fr_tyre_press',
          'fr_tire_press', 'fr_wheel_press', 'fr_press', 'press_fr', 'pressure_fr',
          'realtime_tyre_press_frnt_ri', 'realtime_tire_press_frnt_ri', 'realtime_tyre_press_fr',
          'tyre_press_fr', 'tire_press_fr', 'tyre_pressure_front_right', 'tire_pressure_front_right',
          'front_right_press', 'fr_tpms_press', 'tpms_fr_press', 'tpms_front_right_press',
          'tyre_press_front_right',
        ]),
        temp: findInt([
          'front_right_wheel_temp', 'front_right_tire_temperature', 'front_right_tire_temp',
          'front_right_temp', 'fr_temp', 'temp_fr', 'fr_tyre_temp', 'fr_tire_temp',
          'fr_wheel_temp', 'realtime_tyre_temp_frnt_ri', 'realtime_tire_temp_frnt_ri',
          'realtime_tyre_temp_fr', 'tyre_temp_fr', 'tire_temp_fr',
          'tyre_temperature_front_right', 'tire_temperature_front_right',
          'fr_tpms_temp', 'tpms_fr_temp',
        ]),
      ),
      rl: TyreWheelInfo(
        press: findDouble([
          'rear_left_wheel_press_bar', 'rear_left_wheel_press', 'rear_left_tire_pressure',
          'rear_left_tire_press', 'rl_pressure_bar', 'rl_pressure', 'rl_tyre_press',
          'rl_tire_press', 'rl_wheel_press', 'rl_press', 'press_rl', 'pressure_rl',
          'realtime_tyre_press_re_le', 'realtime_tire_press_re_le', 'realtime_tyre_press_rl',
          'tyre_press_rl', 'tire_press_rl', 'tyre_pressure_rear_left', 'tire_pressure_rear_left',
          'rear_left_press', 'rl_tpms_press', 'tpms_rl_press', 'tpms_rear_left_press',
          'tyre_press_rear_left',
        ]),
        temp: findInt([
          'rear_left_wheel_temp', 'rear_left_tire_temperature', 'rear_left_tire_temp',
          'rear_left_temp', 'rl_temp', 'temp_rl', 'rl_tyre_temp', 'rl_tire_temp',
          'rl_wheel_temp', 'realtime_tyre_temp_re_le', 'realtime_tire_temp_re_le',
          'realtime_tyre_temp_rl', 'tyre_temp_rl', 'tire_temp_rl',
          'tyre_temperature_rear_left', 'tire_temperature_rear_left',
          'rl_tpms_temp', 'tpms_rl_temp',
        ]),
      ),
      rr: TyreWheelInfo(
        press: findDouble([
          'rear_right_wheel_press_bar', 'rear_right_wheel_press', 'rear_right_tire_pressure',
          'rear_right_tire_press', 'rr_pressure_bar', 'rr_pressure', 'rr_tyre_press',
          'rr_tire_press', 'rr_wheel_press', 'rr_press', 'press_rr', 'pressure_rr',
          'realtime_tyre_press_re_ri', 'realtime_tire_press_re_ri', 'realtime_tyre_press_rr',
          'tyre_press_rr', 'tire_press_rr', 'tyre_pressure_rear_right', 'tire_pressure_rear_right',
          'rear_right_press', 'rr_tpms_press', 'tpms_rr_press', 'tpms_rear_right_press',
          'tyre_press_rear_right',
        ]),
        temp: findInt([
          'rear_right_wheel_temp', 'rear_right_tire_temperature', 'rear_right_tire_temp',
          'rear_right_temp', 'rr_temp', 'temp_rr', 'rr_tyre_temp', 'rr_tire_temp',
          'rr_wheel_temp', 'realtime_tyre_temp_re_ri', 'realtime_tire_temp_re_ri',
          'realtime_tyre_temp_rr', 'tyre_temp_rr', 'tire_temp_rr',
          'tyre_temperature_rear_right', 'tire_temperature_rear_right',
          'rr_tpms_temp', 'tpms_rr_temp',
        ]),
      ),
    );
  }

  // MARK: - FOTA 版本解析

  static FotaDisplayInfo parseFotaInfo(String? version) {
    final raw = version?.trim() ?? '';
    if (raw.isEmpty) {
      return const FotaDisplayInfo(osName: '', shortVer: '', fullDisplay: '待抓取', rawVersion: '');
    }

    var verNum = '';
    if (raw.contains('*')) {
      for (final part in raw.split('*').reversed) {
        final m = RegExp(r'\d+(\.\d+)+').firstMatch(part);
        if (m != null) {
          verNum = m.group(0)!;
          break;
        }
      }
    }
    if (verNum.isEmpty) {
      final m = RegExp(r'\d+(\.\d+)+').firstMatch(raw);
      if (m != null) verNum = m.group(0)!;
    }
    if (verNum.isEmpty) {
      final m = RegExp(r'(?:v|ver|version|V)?\s*(\d{1,2})\b').firstMatch(raw);
      if (m != null) verNum = m.group(0)!;
    }
    if (verNum.isEmpty) verNum = raw;

    return FotaDisplayInfo(osName: '', shortVer: verNum, fullDisplay: verNum, rawVersion: raw);
  }

  // MARK: - 车门与部件动态解析

  static List<ParsedDoorItem> parseAvailableDoors(
    Map<String, dynamic>? doorStatus,
    Map<String, dynamic>? windowStatus, {
    bool isCharging = false,
  }) {
    final doors = doorStatus ?? {};
    final items = <ParsedDoorItem>[];

    int? doorVal(List<String> keys) {
      for (final k in keys) {
        final v = NioJsonValue(doors[k]).intValue;
        if (v != null) return v;
      }
      return null;
    }

    final fl = doorVal(['door_ajar_front_left_status', 'front_left_door_ajar_status', 'door_ajr_sts_fl', 'door_fl']) ?? 1;
    items.add(ParsedDoorItem(
      id: 'door_fl', title: '左前门', isClosed: fl == 1,
      closedLabel: '关好 🐾', openLabel: '未关好 ⚠️',
    ));

    final hood = doorVal(['engine_hood_ajar_status', 'engine_hood_sts', 'hood']) ?? 1;
    items.add(ParsedDoorItem(
      id: 'hood', title: '前机盖', isClosed: hood == 1,
      closedLabel: '关好 🔒', openLabel: '未关好 ⚠️',
    ));

    final fr = doorVal(['door_ajar_front_right_status', 'front_right_door_ajar_status', 'door_ajr_sts_fr', 'door_fr']) ?? 1;
    items.add(ParsedDoorItem(
      id: 'door_fr', title: '右前门', isClosed: fr == 1,
      closedLabel: '关好 🐾', openLabel: '未关好 ⚠️',
    ));

    final rl = doorVal(['door_ajar_rear_left_status', 'rear_left_door_ajar_status', 'door_ajr_sts_rl', 'door_rl']) ?? 1;
    items.add(ParsedDoorItem(
      id: 'door_rl', title: '左后门', isClosed: rl == 1,
      closedLabel: '关好 🐾', openLabel: '未关好 ⚠️',
    ));

    final trunk = doorVal(['tailgate_ajar_status', 'tailgate_sts', 'trunk']) ?? 1;
    items.add(ParsedDoorItem(
      id: 'trunk', title: '后备箱', isClosed: trunk == 1,
      closedLabel: '关好 🔒', openLabel: '未关好 ⚠️',
    ));

    final rr = doorVal(['door_ajar_rear_right_status', 'rear_right_door_ajar_status', 'door_ajr_sts_rr', 'door_rr']) ?? 1;
    items.add(ParsedDoorItem(
      id: 'door_rr', title: '右后门', isClosed: rr == 1,
      closedLabel: '关好 🐾', openLabel: '未关好 ⚠️',
    ));

    final chrg = doorVal(['second_charge_port_ajar_status', 'second_charge_port_cap', 'charge_port_status', 'charge_port']);
    if (chrg != null) {
      final portNormal = chrg == 1 || isCharging;
      items.add(ParsedDoorItem(
        id: 'charge_port', title: '充电口盖', isClosed: portNormal,
        closedLabel: isCharging && chrg != 1 ? '充电中 🔌' : '闭好 🐾',
        openLabel: '开启 ⚠️',
      ));
    }

    final lock = doorVal(['vehicle_lock_status', 'lock_status', 'lock']) ?? 1;
    items.add(ParsedDoorItem(
      id: 'vehicle_lock', title: '整车车锁', isClosed: lock == 1,
      closedLabel: '雪豹守护 🐆', openLabel: '未上锁 🔓',
    ));

    final win = windowStatus ?? {};
    int? winVal(String k1, String k2) =>
        NioJsonValue(win[k1]).intValue ?? NioJsonValue(win[k2]).intValue ?? 0;
    final winFL = winVal('win_front_left_posn', 'win_posn_fl');
    final winFR = winVal('win_front_right_posn', 'win_posn_fr');
    final winRL = winVal('win_rear_left_posn', 'win_posn_rl');
    final winRR = winVal('win_rear_right_posn', 'win_posn_rr');
    final sunRoof = NioJsonValue(win['sun_roof_posn']).intValue ?? 0;
    final anyOpen = (winFL ?? 0) > 0 || (winFR ?? 0) > 0 || (winRL ?? 0) > 0 || (winRR ?? 0) > 0 || sunRoof > 0;
    items.add(ParsedDoorItem(
      id: 'windows', title: '车窗天窗', isClosed: !anyOpen,
      closedLabel: '海獭抱紧 🦦', openLabel: '开启中 ⚠️',
    ));

    return items;
  }
}

// MARK: - 数据类型

class NioMissingStatus implements Exception {
  const NioMissingStatus();
  @override
  String toString() => '车辆数据缺少 data.status';
}

class TyreWheelInfo {
  final double? press;
  final int? temp;
  const TyreWheelInfo({this.press, this.temp});

  String get displayPress {
    final p = press;
    if (p == null) return '—';
    if (p > 50) return '${(p / 100.0).toStringAsFixed(1)} bar';
    if (p > 10) return '${(p / 10.0).toStringAsFixed(1)} bar';
    return '${p.toStringAsFixed(1)} bar';
  }

  String get displayTemp => temp == null ? '' : '$temp℃';
}

class TyreStatusInfo {
  final TyreWheelInfo fl;
  final TyreWheelInfo fr;
  final TyreWheelInfo rl;
  final TyreWheelInfo rr;
  const TyreStatusInfo({this.fl = const TyreWheelInfo(), this.fr = const TyreWheelInfo(), this.rl = const TyreWheelInfo(), this.rr = const TyreWheelInfo()});

  bool get hasData =>
      fl.press != null || fr.press != null || rl.press != null || rr.press != null ||
      fl.temp != null || fr.temp != null || rl.temp != null || rr.temp != null;
}

class FotaDisplayInfo {
  final String osName;
  final String shortVer;
  final String fullDisplay;
  final String rawVersion;
  const FotaDisplayInfo({required this.osName, required this.shortVer, required this.fullDisplay, required this.rawVersion});
}

class ParsedDoorItem {
  final String id;
  final String title;
  final bool isClosed;
  final String closedLabel;
  final String openLabel;
  const ParsedDoorItem({
    required this.id,
    required this.title,
    required this.isClosed,
    required this.closedLabel,
    required this.openLabel,
  });
}
