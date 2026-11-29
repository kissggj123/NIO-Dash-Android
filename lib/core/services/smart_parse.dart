// 智能 URL / cURL / JSON 解析器（自 iOS 版 NIOVehicleLib.smartParseInput 移植）

import 'dart:convert';

/// 粘贴内容类型
enum NioSmartContentKind { backupBundle, stargazingJSON, vehicleCapture, unknown }

class NioSmartParseResult {
  String? mode; // "url" | "widget"
  String? vehicleURL;
  String? vehicleToken;
  String? userToken;
  String? vehicleId;
  String? deviceId;
  String? sign;
  String? signSecret;
  String? signAlgo;
  String? timestamp;
  String? changeURL;
  String? changeToken;
  String? checkinURL;
  String? checkinToken;
  // 防多端登录设备指纹
  String? appVer;
  String? userAgent;
  String? userGuid;
  List<String> notes = [];
}

class SmartParse {
  /// 粘贴内容分类（备份合集 / 观星行程 / 车辆凭证），与 iOS 版 NIOVehicleLib.classifySmartText 对齐
  static NioSmartContentKind classifySmartText(String text) {
    final sanitized = sanitizeJsonText(text);
    try {
      final obj = jsonDecode(sanitized);
      if (obj is Map<String, dynamic>) {
        if (obj['backup_version'] != null && obj['defaults'] != null) {
          return NioSmartContentKind.backupBundle;
        }
        // 观星特征：单行程 / 年历包裹 / 行程关键字段（对应 iOS 判定）
        if (obj['event_id'] != null ||
            obj['events'] != null ||
            obj['best_viewing_window'] != null ||
            obj['recommended_locations'] != null ||
            obj['observation_score'] != null ||
            obj['radiant'] != null) {
          return NioSmartContentKind.stargazingJSON;
        }
        // 其他 JSON 对象按观星宽容解析（导入会给出明确错误）
        return NioSmartContentKind.stargazingJSON;
      }
      if (obj is List) {
        final hasTrip = obj.any((e) =>
            e is Map && (e['event_id'] != null || e['best_viewing_window'] != null));
        return hasTrip ? NioSmartContentKind.stargazingJSON : NioSmartContentKind.vehicleCapture;
      }
    } catch (_) {}
    // 车辆凭证特征：NIO 域名 / Bearer / JWT 头
    final lower = text.toLowerCase();
    if (lower.contains('nio.com') ||
        lower.contains('bearer ') ||
        lower.contains('authorization:') ||
        lower.contains('vehicle_token') ||
        text.trim().startsWith('eyJ')) {
      return NioSmartContentKind.vehicleCapture;
    }
    return NioSmartContentKind.unknown;
  }

  /// 清理常见杂质：BOM / 反引号包裹 / 代码块围栏 / 编辑器前后缀（截取最外层 JSON 块）
  static String sanitizeJsonText(String text) {
    var t = text;
    for (final bom in ['\uFEFF', '\uFFFE']) {
      if (t.startsWith(bom)) t = t.substring(1);
    }
    t = t.trim();
    if (t.startsWith('```')) {
      t = t.replaceFirst(RegExp(r'^```[a-zA-Z]*\n?'), '').replaceFirst(RegExp(r'```$'), '').trim();
    }
    if (t.startsWith('`') && t.endsWith('`') && t.length >= 2) {
      t = t.substring(1, t.length - 1).trim();
    }
    if (t.startsWith('{') || t.startsWith('[')) return t;
    // 编辑器包裹 / 聊天粘贴带前缀文本 → 定位第一个 { 或 [ 与最后一个 } 或 ]
    final start = t.indexOf(RegExp(r'[{[]'));
    final end = t.lastIndexOf(RegExp(r'[}\]]'));
    if (start >= 0 && end > start) return t.substring(start, end + 1);
    return t;
  }

  /// 智能解析粘贴内容（凭证 JSON / 抓包 URL / cURL / 纯 Token）
  static NioSmartParseResult parse(String input) {
    final res = NioSmartParseResult();
    final trimmed = input.trim();
    if (trimmed.isEmpty) return res;

    var scanText = trimmed;
    final cleaned = sanitizeJsonText(trimmed);

    // 备份整包 / 观星行程防误填：base64 存档与行程字段不是凭证，避免垃圾数据污染 Token 字段
    final kind = classifySmartText(trimmed);
    if (kind == NioSmartContentKind.backupBundle) {
      res.notes.add('识别为智能备份整包 JSON，请到「备份与恢复 → 导入恢复」粘贴导入');
      return res;
    }
    if (kind == NioSmartContentKind.stargazingJSON) {
      res.notes.add('识别为观星行程 JSON（iOS 版功能），安卓版暂不支持观星看板，已忽略');
      return res;
    }

    // 0. 直接粘贴 JSON 格式
    if (cleaned.startsWith('{') && cleaned.endsWith('}')) {
      try {
        final json = jsonDecode(cleaned) as Map<String, dynamic>;
        if (json['mode'] is String && (json['mode'] as String).isNotEmpty) {
          res.mode = json['mode'] as String;
        }
        final vUrl = json['vehicle_url'];
        if (vUrl is String && vUrl.isNotEmpty) res.vehicleURL = vUrl;
        final wUrl = json['widget_url'];
        if (wUrl is String && wUrl.isNotEmpty) {
          if (res.mode == 'widget' || res.vehicleURL == null) res.vehicleURL = wUrl;
        }
        final vTok = _cleanBearer(json['vehicle_token']);
        if (vTok != null) res.vehicleToken = vTok;
        final uTok = _cleanBearer(json['user_token']);
        if (uTok != null) res.userToken = uTok;
        final vId = json['vehicle_id'];
        if (vId is String && vId.isNotEmpty) res.vehicleId = vId;
        final dId = json['device_id'];
        if (dId is String && dId.isNotEmpty) res.deviceId = dId;
        final s = json['sign'];
        if (s is String && s.isNotEmpty) res.sign = s;
        final sSec = (json['sign_secret'] ?? json['secret']);
        if (sSec is String && sSec.isNotEmpty) res.signSecret = sSec;
        final sAlgo = (json['sign_algo'] ?? json['algo']);
        if (sAlgo is String && sAlgo.isNotEmpty) res.signAlgo = sAlgo;
        final ts = json['timestamp'];
        if (ts is String && ts.isNotEmpty) {
          res.timestamp = ts;
        } else if (ts is num) {
          res.timestamp = ts.toString();
        }
        final cUrl = json['change_url'];
        if (cUrl is String && cUrl.isNotEmpty) res.changeURL = cUrl;
        final cTok = _cleanBearer(json['change_token']);
        if (cTok != null) res.changeToken = cTok;
        final kUrl = json['checkin_url'];
        if (kUrl is String && kUrl.isNotEmpty) res.checkinURL = kUrl;
        final kTok = _cleanBearer(json['checkin_token']);
        if (kTok != null) res.checkinToken = kTok;
        // 设备指纹三件套（数组伪 token 自然失败，天然免疫）
        final av = json['app_ver'];
        if (av is String && av.isNotEmpty) res.appVer = av;
        final ua = json['user_agent'];
        if (ua is String && ua.isNotEmpty) res.userAgent = ua;
        final ug = json['user_guid'];
        if (ug is String && ug.isNotEmpty) res.userGuid = ug;

        // 过滤抓包样本：剔除车控/扫码链路样本与非凭证杂项
        const noiseKeys = ['command_samples', 'poseidon_samples', 'source', 'sniffed_at'];
        final removed = noiseKeys.where(json.containsKey).toList();
        if (removed.isNotEmpty) {
          for (final key in removed) {
            json.remove(key);
          }
          scanText = jsonEncode(json);
          res.notes.add('已过滤抓包样本字段（${removed.join('/')}），不影响凭证填充');
        }
      } catch (_) {}
    }

    // 1. 尝试抽取 Authorization Bearer Token
    if (res.vehicleToken == null || res.vehicleToken!.isEmpty) {
      final m = RegExp(
        r'(?:Bearer\s+|Authorization:\s*Bearer\s*|"vehicle_token":\s*"(?:Bearer\s*)?)([A-Za-z0-9\-_./+=]+)',
      ).firstMatch(scanText);
      if (m != null) {
        var token = m.group(1) ?? '';
        token = token
            .replaceAll('Authorization:', '')
            .replaceAll('Bearer', '')
            .replaceAll('"vehicle_token":', '')
            .replaceAll('"', '')
            .trim();
        if (token.isNotEmpty) {
          res.vehicleToken = token;
          res.notes.add('已自动提取 Bearer Token');
        }
      }
    }

    // 2. 检查是否为完整 URL / cURL
    final urlStrings = scanText
        .split(RegExp(r'[\s]+'))
        .where((u) => u.startsWith('http://') || u.startsWith('https://'));
    for (final rawUrl in urlStrings) {
      var initialUrl = rawUrl.replaceAll(RegExp(r'''["'`,;]+$'''), '').replaceAll(RegExp(r'''^["']'''), '');
      final uri = Uri.tryParse(initialUrl);
      if (uri == null || uri.host.isEmpty) continue;
      final path = uri.path.toLowerCase();
      final host = uri.host.toLowerCase();

      // 从路径中抽取 /vehicle/{vid}/status
      if ((res.vehicleId == null || res.vehicleId!.isEmpty) && uri.path.contains('/vehicle/')) {
        final parts = uri.path.split('/vehicle/');
        if (parts.length > 1) {
          final candidate = parts[1].split('/')[0];
          if (candidate.isNotEmpty) res.vehicleId = candidate;
        }
      }

      // 从 queryItems 中抽取 device_id, vehicle_id, sign, timestamp
      for (final item in uri.queryParameters.entries) {
        switch (item.key.toLowerCase()) {
          case 'vehicle_id' || 'vehicleid' || 'vid':
            res.vehicleId ??= item.value;
          case 'device_id' || 'deviceid' || 'did':
            res.deviceId ??= item.value;
          case 'sign':
            res.sign ??= item.value;
          case 'timestamp' || 'ts':
            res.timestamp ??= item.value;
        }
      }

      var normalizedHost = host;
      var normalizedScheme = uri.scheme;
      // 自动修复抓包抓到直连 IP 导致的 TLS 证书域名不匹配问题
      if (!host.contains('nio.com')) {
        if (path.contains('rvs') || path.contains('status')) {
          normalizedHost = 'icar.nio.com';
          normalizedScheme = 'https';
        } else if (path.contains('widget') || path.contains('charge') ||
            path.contains('checkin') || path.contains('order')) {
          normalizedHost = 'app.nio.com';
          normalizedScheme = 'https';
        }
      }
      final cleanUrl = normalizedHost == host
          ? initialUrl
          : initialUrl.replaceFirst('${uri.scheme}://$host', '$normalizedScheme://$normalizedHost');

      if (path.contains('widget') || (host.contains('app.nio.com') && !path.contains('status'))) {
        res.vehicleURL = cleanUrl;
        res.mode ??= 'widget';
        res.notes.add('识别到车辆 Widget 模式接口，已提取 vehicle_id 与 device_id');
      } else if (path.contains('rvs/vehicle') || path.contains('status') || host.contains('icar.nio.com')) {
        res.vehicleURL = cleanUrl;
        res.mode ??= 'url';
        res.notes.add('识别到车辆 RVS 直连接口，已提取 Vehicle ID 与 Device ID');
      } else if (path.contains('gettaborder') || path.contains('serviceorder') || path.contains('service-order')) {
        var cUrl = cleanUrl;
        if (cUrl.contains('app.nio.com/app/api/service_charge')) {
          cUrl = 'https://gateway-front-external.nio.com/moat/1100367/api/v1/otd/car/ext/general/serviceOrder/getTabOrder?offset=0&limit=200&orderTypes=pe_shaman,pe_shaman_change,service_pe_discharge,battery_flexible_upgrade,nsom_so_maintenance,nsom_so_chauffeur,chauffeur_vehicle_delivery,so_case_accident&hash_type=sha256&lang=zh&region=US&tz_offset=28800&app_ver=6.5.3';
        }
        res.changeURL = cUrl;
        res.notes.add('识别到换电 / 服务订单接口');
      } else if (path.contains('award/square') || path.contains('checkin')) {
        var ckUrl = cleanUrl;
        if (ckUrl.contains('app.nio.com/app/api/users/checkin')) {
          ckUrl = 'https://gateway-front-external.nio.com/moat/10086/n/c/award/square?event=checkin&collection_id=1843940587332317185';
        }
        res.checkinURL = ckUrl;
        res.notes.add('识别到签到接口');
      }
    }

    // 3. 纯 Token 粘贴容错
    if (res.vehicleURL == null && res.changeURL == null && res.checkinURL == null) {
      if (cleaned.startsWith('eyJ') || cleaned.length > 40) {
        res.vehicleToken = cleaned.replaceAll('Bearer ', '').trim();
        res.notes.add('识别为纯 Token 文本');
      }
    }

    return res;
  }

  static String? _cleanBearer(dynamic v) {
    if (v is! String || v.isEmpty) return null;
    return v.replaceAll('Bearer ', '').trim();
  }
}
