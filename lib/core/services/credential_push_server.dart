// 局域网凭证直推服务器（移植自 iOS 版 NIOCredentialReceiver）
// 监听 0.0.0.0:8997，接收 Shadowrocket / Surge / mitmproxy / Reqable 脚本
// POST 过来的蔚来凭证 JSON，自动回填并弹横幅通知，无需手动复制粘贴。
// 协议与 iOS 版完全兼容：同一套抓包脚本可同时直推两端。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'credential_store.dart';
import 'nio_service.dart';
import 'smart_parse.dart';

class CredentialPushServer extends ChangeNotifier {
  CredentialPushServer._();
  static final CredentialPushServer shared = CredentialPushServer._();

  static const int port = 8997;
  static const String enabledPrefsKey = 'nio_push_server_enabled';
  static const String _inboxPrefsKey = 'nio_last_push_payload';

  HttpServer? _server;
  bool isListening = false;
  String statusMessage = '未启动';
  DateTime? lastReceivedAt;
  int receiveCount = 0;
  Map<String, dynamic>? inboxPayload;
  String _lastFingerprint = '';
  DateTime _lastInvalidRepushRefreshAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// App 启动时调用：恢复收件箱存档，并按上次开关状态自启
  Future<void> startupFromPrefs() async {
    final creds = CredentialStore.shared;
    final raw = creds.getString(_inboxPrefsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final obj = jsonDecode(raw);
        if (obj is Map<String, dynamic>) inboxPayload = obj;
      } catch (_) {}
    }
    if (creds.getBool(enabledPrefsKey) == true) {
      await start();
    }
  }

  /// 启动监听，失败返回错误文案（端口被占用等）
  Future<String?> start() async {
    if (_server != null) return null;
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, port, shared: true);
    } catch (e) {
      isListening = false;
      statusMessage = '🔴 启动失败：端口 $port 被占用或不可用';
      notifyListeners();
      return statusMessage;
    }
    isListening = true;
    statusMessage = '🟢 等待推送凭证…';
    notifyListeners();
    _server!.listen(_handleRequest, onError: (_) {}, cancelOnError: false);
    return null;
  }

  void stop() {
    _server?.close(force: true);
    _server = null;
    isListening = false;
    statusMessage = '⚪️ 已停止';
    notifyListeners();
  }

  Future<void> setEnabled(bool on) async {
    await CredentialStore.shared.saveExtra(enabledPrefsKey, on);
    if (on) {
      await start();
    } else {
      stop();
    }
  }

  /// 本机局域网地址（供脚本推送目标），如 http://192.168.1.23:8997
  static Future<List<String>> lanAddresses() async {
    final out = <String>[];
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final itf in interfaces) {
        for (final addr in itf.addresses) {
          final s = addr.address;
          final isPrivate = s.startsWith('192.168.') ||
              s.startsWith('10.') ||
              RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(s);
          if (isPrivate && !out.contains(s)) out.add(s);
        }
      }
    } catch (_) {}
    return out.map((s) => 'http://$s:$port').toList();
  }

  // MARK: - 请求处理（dart:io HttpServer 天然完成报文累积，无需复刻 iOS 的分包逻辑）

  Future<void> _handleRequest(HttpRequest req) async {
    var body = '';
    try {
      body = await utf8.decoder.bind(req).join();
    } catch (_) {}

    if (req.method == 'OPTIONS') {
      req.response.headers
        ..set('Access-Control-Allow-Origin', '*')
        ..set('Access-Control-Allow-Methods', 'POST, GET, OPTIONS');
      await req.response.close();
      return;
    }

    Map<String, dynamic>? json;
    if (body.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) json = decoded;
      } catch (_) {}
    }

    if (json != null) {
      await _applyPayload(json);
    } else if (body.trim().isNotEmpty) {
      // 非 JSON 文本兜底：整段交给 SmartParse（兼容手写 cURL / URL 直推）
      final r = SmartParse.parse(body);
      final hasAny = (r.vehicleToken != null && r.vehicleToken!.isNotEmpty) ||
          (r.vehicleURL != null && r.vehicleURL!.isNotEmpty) ||
          (r.changeURL != null && r.changeURL!.isNotEmpty) ||
          (r.checkinURL != null && r.checkinURL!.isNotEmpty);
      if (hasAny) {
        await _applyResult(r, rawPayload: {'raw_text': body.trim()});
      } else {
        statusMessage = '⚠️ 收到请求但无法识别凭证（JSON 解析失败）';
        notifyListeners();
      }
    } else {
      statusMessage = '⚠️ 收到空请求';
      notifyListeners();
    }
    await req.response.close();
  }

  // MARK: - 字段清洗（与 iOS 版 clean 一致：去反引号/包裹引号，数组伪 token 丢弃）

  static String clean(String raw) {
    var v = raw.trim();
    if (v.length >= 2 &&
        ((v.startsWith('`') && v.endsWith('`')) || (v.startsWith('"') && v.endsWith('"')))) {
      v = v.substring(1, v.length - 1).trim();
    }
    v = v.trim();
    if (v.startsWith('[')) return '';
    return v;
  }

  static String _pick(Map<String, dynamic> json, List<String> keys) {
    for (final k in keys) {
      final v = json[k];
      if (v is String) {
        final c = clean(v);
        if (c.isNotEmpty) return c;
      }
    }
    return '';
  }

  // MARK: - 回填（字段映射与 iOS 版 applyCredentials 对齐）

  Future<void> _applyPayload(Map<String, dynamic> json) async {
    // 收件箱存档（重启可查；无论是否去重都更新，保证样本区始终最新）
    inboxPayload = json;
    try {
      await CredentialStore.shared.saveExtra(_inboxPrefsKey, jsonEncode(json));
    } catch (_) {}

    final token = _pick(json, ['vehicle_token', 'token']);
    final userToken = _pick(json, ['user_token']);
    final vehicleId = _pick(json, ['vehicle_id']);
    final deviceId = _pick(json, ['device_id']);
    final vehicleUrl = _pick(json, ['vehicle_url']);
    final rvsUrl = _pick(json, ['rvs_url']);
    final sign = _pick(json, ['sign']);
    final timestamp = _pick(json, ['timestamp']);
    final userGuid = _pick(json, ['user_guid']);
    final appVer = _pick(json, ['app_ver']);
    final userAgent = _pick(json, ['user_agent']);
    final changeUrl = _pick(json, ['change_url']);
    final changeToken = _pick(json, ['change_token']);
    final checkinUrl = _pick(json, ['checkin_url']);
    final checkinToken = _pick(json, ['checkin_token']);
    final signSecret = _pick(json, ['sign_secret', 'secret']);
    // 设备标识：device_id 优先，User-Guid 兜底（网关请求无 query device_id）
    final effectiveDeviceId = deviceId.isEmpty ? userGuid : deviceId;

    final r = NioSmartParseResult()
      ..mode = 'url'
      ..vehicleToken = token.isNotEmpty ? token : (userToken.isNotEmpty ? userToken : null)
      ..userToken = userToken.isNotEmpty ? userToken : null
      ..vehicleId = vehicleId.isNotEmpty ? vehicleId : null
      ..deviceId = effectiveDeviceId.isNotEmpty ? effectiveDeviceId : null
      ..sign = sign.isNotEmpty ? sign : null
      ..signSecret = signSecret.isNotEmpty ? signSecret : null
      ..timestamp = timestamp.isNotEmpty ? timestamp : null
      ..changeURL = changeUrl.isNotEmpty ? changeUrl : null
      ..changeToken = changeToken.isNotEmpty ? changeToken : null
      ..checkinURL = checkinUrl.isNotEmpty ? checkinUrl : null
      ..checkinToken = checkinToken.isNotEmpty ? checkinToken : null
      ..appVer = appVer.isNotEmpty ? appVer : null
      ..userAgent = userAgent.isNotEmpty ? userAgent : null
      ..userGuid = userGuid.isNotEmpty ? userGuid : null;
    // rvs_url 优先于 vehicle_url（iOS 同规则），且仅接受蔚来域名
    final urlCandidate = rvsUrl.isNotEmpty ? rvsUrl : vehicleUrl;
    if (urlCandidate.contains('nio.com')) r.vehicleURL = urlCandidate;

    final fingerprint = [
      token, vehicleId, effectiveDeviceId, userToken, sign, changeUrl, checkinUrl,
    ].join('|');
    await _applyResult(r, rawPayload: json, fingerprint: fingerprint);
  }

  Future<void> _applyResult(NioSmartParseResult r, {
    Map<String, dynamic>? rawPayload,
    String? fingerprint,
  }) async {
    final fp = fingerprint ?? [r.vehicleToken ?? '', r.vehicleId ?? '', r.deviceId ?? '', r.sign ?? ''].join('|');

    // 去重：核心要素与上次完全相同 → 静默忽略（脚本会随蔚来 App 每次请求重推）。
    // 例外：Token 已失效（401/403）时重推说明用户在尝试恢复，60 秒冷却内强制重验一次。
    if (fp == _lastFingerprint && _lastFingerprint.isNotEmpty) {
      lastReceivedAt = DateTime.now();
      final service = NioService.shared;
      if (service.is403Detected) {
        statusMessage = '🚨 凭证未变化但 Token 已失效 · 打开蔚来 App 爱车页下拉刷新即可';
        notifyListeners();
        if (DateTime.now().difference(_lastInvalidRepushRefreshAt).inSeconds >= 60) {
          _lastInvalidRepushRefreshAt = DateTime.now();
          await service.fetchVehicle(force: true);
        }
      } else {
        statusMessage = '🔁 重复推送已忽略（凭证未变化）';
        notifyListeners();
      }
      return;
    }

    final count = await CredentialStore.shared.applySmartParse(r);
    if (count == 0) {
      statusMessage = '⚠️ 收到推送但未找到有效凭证';
      notifyListeners();
      return;
    }

    _lastFingerprint = fp;
    receiveCount++;
    lastReceivedAt = DateTime.now();
    statusMessage = '✅ 已回填 $count 个字段';
    notifyListeners();

    final service = NioService.shared;
    service.publishTransientNotice(
        NoticeKind.success, '🌸 凭证已直推回填（$count 项）· 正在刷新车况');
    await service.fetchVehicle(force: true, announce: true);
  }
}
