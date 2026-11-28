// 双引擎车况服务（自 iOS 版 NIOService.swift 移植）
// 链路 1: Widget 动态签名接口（实时 SOC / 充电 / 行车 / 车锁 / 定位 / 温度）
// 链路 2: RVS 全量遥测接口（胎压 / FOTA / 12V / 车窗 / 灯光 / 座椅加热 / 冰箱 / 离车模式）
// 智能数据继承引擎自动融合两路数据与离线缓存。

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/nio_extra_models.dart';
import '../models/nio_models.dart';
import 'credential_store.dart';
import 'nio_analytics.dart';
import 'nio_vehicle_lib.dart';
import 'snapshot_store.dart';

/// 横幅通知类型
enum NoticeKind { success, warn, neutral, error }

class NioService extends ChangeNotifier {
  NioService._();
  static final NioService shared = NioService._();

  final store = SnapshotStore.shared;
  final creds = CredentialStore.shared;

  NioVehicleResponse? vehicleData;
  String? lastError;
  bool is403Detected = false;
  bool isLoadingVehicle = false;
  bool isLoadingChange = false;
  bool isLoadingCheckin = false;
  int? lastVehicleFetchMs;
  NioCheckinData? checkinData;
  NioServiceSummary? changeSummary;
  String? lastRefreshNotice; // "已更新" / "无数据更新"

  DateTime? _lastFetchTimestamp;
  DateTime? _lastChangeFetch;
  DateTime? _lastCheckinFetch;
  DateTime? _lastTelemetryFetch;
  DateTime? _rvsBlockedUntil;
  bool _pendingVehicleRefresh = false;
  Timer? _vehicleTimer;
  String? _lastPollLane;

  static const telemetryRefreshIntervalSec = 15 * 60;
  static const backoff403Sec = 900;

  NoticeKind? noticeKind;
  String? noticeText;
  Timer? _noticeTimer;

  Future<void> _init() async {
    await store.loadAll();
    final cached = store.loadVehicleDataSync();
    if (cached != null) {
      try {
        vehicleData = NioVehicleResponse.fromJson(cached);
      } catch (_) {}
    }
    final savedFetch = creds.getInt('nio_last_vehicle_fetch');
    if (savedFetch != null && savedFetch > 0) {
      lastVehicleFetchMs = savedFetch;
    }
    final ck = store.loadCheckinSync();
    if (ck != null) {
      checkinData = NioCheckinLib.parse(ck);
    }
    final orders = store.orders;
    if (orders.isNotEmpty) {
      changeSummary = NioOrderLib.buildSummary(orders);
    }
    startScheduling();
  }

  /// 冷启动预热（main 调用）：等待本地缓存加载完成后再进入 UI
  Future<void> warmup() => _initFuture;

  late final Future<void> _initFuture = _init();

  // MARK: - 统一设备指纹（防多端登录踢 Token）

  String normalizeBearer(String token) {
    final t = token.trim();
    if (t.toLowerCase().startsWith('bearer ')) return t;
    return 'Bearer $t';
  }

  String unifiedUserAgent(String? url) {
    // 优先级：当前请求 URL > 直推捕获的 App 版本 > 抓包 URL > 兜底
    final captured = (url != null ? NioVehicleLib.extractQueryParam(url, 'app_ver') : null) ??
        (creds.capturedAppVer.isNotEmpty ? creds.capturedAppVer : null) ??
        NioVehicleLib.extractQueryParam(creds.vehicleApiURL, 'app_ver');
    final version = captured ?? '6.7.15';
    // 安卓端使用安卓客户端 UA 语义（与签名 app_id=10001 身份一致）
    final build = _versionCompare(version, '6.6.0') < 0 ? 2586 : 2644;
    return 'NextevCar/$version (com.do1.WeiLaiNIOApp; build:$build; Android 15) okhttp/4.12.0';
  }

  int _versionCompare(String a, String b) {
    final pa = a.split(RegExp(r'[.\s]')).map((e) => int.tryParse(e) ?? 0).toList();
    final pb = b.split(RegExp(r'[.\s]')).map((e) => int.tryParse(e) ?? 0).toList();
    for (var i = 0; i < math.max(pa.length, pb.length); i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  Map<String, String> deviceFingerprintHeaders(String? url) {
    final headers = <String, String>{
      'User-Agent': unifiedUserAgent(url),
    };
    if (creds.deviceId.isNotEmpty) {
      headers['User-Guid'] = creds.deviceId;
    }
    return headers;
  }

  // MARK: - 轮询调度（智能退避 + 自适应快车道 + Jitter）

  void startScheduling() {
    _vehicleTimer?.cancel();
    if (!creds.isConfigured || !creds.autoPollEnabled) return;
    refreshAll();
    _scheduleNextVehiclePoll();
  }

  void stopScheduling() {
    _vehicleTimer?.cancel();
    _vehicleTimer = null;
  }

  void _scheduleNextVehiclePoll() {
    _vehicleTimer?.cancel();
    if (!creds.isConfigured || !creds.autoPollEnabled) return;

    // 基础周期：403 触发则退避 15 分钟避免撞车封禁
    final baseInterval = is403Detected ? backoff403Sec : math.max(60, creds.pollIntervalSeconds);

    // 自适应快车道：行驶中 / 充电中把轮询提到 1 分钟
    final vehicleState = vehicleData?.data?.status?.exteriorStatus?.vehicleState;
    final isFastLane = vehicleState == 1 || vehicleState == 3 || vehicleState == 4;
    final effectiveInterval = isFastLane ? 60 : baseInterval;
    final lane = isFastLane ? '快车道' : '常规车道';
    if (lane != _lastPollLane) {
      appendLog(NioFetchLogEntry(
        category: 'scheduler', level: 'info',
        message: '轮询切换至$lane（${effectiveInterval}s）',
        detail: vehicleState != null ? 'vehicleState=$vehicleState' : 'vehicleState 未知',
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      ));
      _lastPollLane = lane;
    }

    // 注入随机 Jitter，错开并发时间窗口
    final jitter = effectiveInterval <= 60
        ? (-5.0 + math.Random().nextDouble() * 15)
        : (-15.0 + math.Random().nextDouble() * 50);
    final finalInterval = math.max(60.0, effectiveInterval + jitter);

    _vehicleTimer = Timer(Duration(seconds: finalInterval.round()), () {
      fetchVehicle();
      _scheduleNextVehiclePoll();
    });
  }

  // MARK: - 全量刷新

  void refreshAll({bool force = false, bool announce = false}) {
    fetchVehicle(force: force, announce: announce);
    fetchChange(force: force);
    fetchCheckin(force: force);
  }

  void publishTransientNotice(NoticeKind kind, String text) {
    noticeKind = kind;
    noticeText = text;
    notifyListeners();
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(seconds: 4), () {
      noticeKind = null;
      noticeText = null;
      notifyListeners();
    });
  }

  // MARK: - 车辆双 API 协同拉取

  Future<void> fetchVehicle({bool force = false, bool announce = false}) async {
    if (!creds.isConfigured) return;
    if (isLoadingVehicle) {
      if (force) _pendingVehicleRefresh = true;
      return;
    }

    // 防抖节流阀
    if (!force && _lastFetchTimestamp != null &&
        DateTime.now().difference(_lastFetchTimestamp!).inMilliseconds < 8000) {
      return;
    }

    isLoadingVehicle = true;
    var needsReschedule = false;
    try {
      final token = normalizeBearer(creds.vehicleToken);
      if (creds.vehicleToken.trim().isEmpty) {
        lastError = '未配置有效的 Access Token';
        return;
      }

      // 1. Widget 动态小组件实时状态（高频动态）
      NioVehicleStatus? widgetStatus;
      final widgetUrl = _buildWidgetTargetURL();
      if (widgetUrl != null) {
        widgetStatus = await _fetchWidgetData(widgetUrl, token);
      }

      // 跨设备连通自愈：备选算法重试一次
      if (widgetStatus == null) {
        final currentAlgo = creds.vehicleSignAlgo.isEmpty ? 'md5_append' : creds.vehicleSignAlgo;
        final alternateAlgo = currentAlgo == 'md5_full' ? 'md5_append' : 'md5_full';
        final altUrl = _buildWidgetTargetURL(algoOverride: alternateAlgo);
        if (altUrl != null) {
          appendLog(NioFetchLogEntry(
            category: 'vehicle_widget', level: 'info',
            message: '跨设备连通自愈 · 当前算法 $currentAlgo 未获数据，尝试备选签名算法 $alternateAlgo…',
            timestampMs: DateTime.now().millisecondsSinceEpoch,
            requestURL: altUrl, requestMethod: 'GET',
          ));
          final altStatus = await _fetchWidgetData(altUrl, token);
          if (altStatus != null) {
            widgetStatus = altStatus;
            await creds.saveVehicleFields(signAlgo: alternateAlgo);
            appendLog(NioFetchLogEntry(
              category: 'vehicle_widget', level: 'info',
              message: '跨设备连通自愈成功 · 备选签名算法 $alternateAlgo 已记住',
              timestampMs: DateTime.now().millisecondsSinceEpoch,
              statusCode: 200,
            ));
          }
        }
      }

      // 2. RVS 全量遥测（独立节流）
      final hasMissingTelemetry =
          !NioVehicleLib.extractTyreInfo(vehicleData?.data?.status).hasData ||
              (vehicleData?.data?.status?.fotaStatus?.currentVersion?.isEmpty ?? true);
      final telemetryInterval = creds.vehicleSignAlgo == 'md5_full'
          ? math.max(60, creds.pollIntervalSeconds)
          : telemetryRefreshIntervalSec;
      var shouldRefreshTelemetry = force ||
          hasMissingTelemetry ||
          _lastTelemetryFetch == null ||
          DateTime.now().difference(_lastTelemetryFetch!).inSeconds >= telemetryInterval;
      if (_rvsBlockedUntil != null && DateTime.now().isBefore(_rvsBlockedUntil!)) {
        shouldRefreshTelemetry = false;
      }
      NioVehicleStatus? rvsStatus;
      if (shouldRefreshTelemetry) {
        final rvsStatuses = <NioVehicleStatus>[];
        for (final rvsURL in _buildRvsTargetURLs()) {
          final s = await _fetchRvsData(rvsURL, token);
          if (s != null) rvsStatuses.add(s);
        }
        rvsStatus = _mergeRVSStatuses(rvsStatuses);
        if (rvsStatus != null) _lastTelemetryFetch = DateTime.now();
      }

      // 3. 智能融合两路 API 数据与离线缓存
      if (widgetStatus != null || rvsStatus != null) {
        final previousFingerprint = NioVehicleLib.statusFingerprint(vehicleData?.data?.status);
        final merged = _mergeVehicleStatus(widget: widgetStatus, rvs: rvsStatus);
        final newFingerprint = NioVehicleLib.statusFingerprint(merged.data?.status);
        final dataChanged = newFingerprint != previousFingerprint;

        vehicleData = merged;
        if (dataChanged || lastVehicleFetchMs == null) {
          lastVehicleFetchMs = DateTime.now().millisecondsSinceEpoch;
          await creds.saveExtra('nio_last_vehicle_fetch', lastVehicleFetchMs!);
        }
        _lastFetchTimestamp = DateTime.now();
        lastError = null;
        is403Detected = false;

        if (announce) {
          publishTransientNotice(
            dataChanged ? NoticeKind.success : NoticeKind.neutral,
            dataChanged ? '当前记录数据已更新' : '当前记录无数据更新',
          );
        }
        lastRefreshNotice = dataChanged ? '已更新' : '无数据更新';

        try {
          final snap = NioVehicleLib.snapshotFromResponse(merged);
          await store.appendSnapshot(snap);
        } catch (_) {}
        await store.saveVehicleData(merged.toJson());
      } else {
        if (vehicleData == null) {
          lastError = '车辆数据拉取失败，请在蔚来 App 爱车页下拉刷新后重新嗅探';
        }
        if (announce) {
          publishTransientNotice(NoticeKind.warn, '车况拉取失败 · 稍后自动重试');
        }
      }
      needsReschedule = true;
    } finally {
      isLoadingVehicle = false;
      if (_pendingVehicleRefresh) {
        _pendingVehicleRefresh = false;
        Future(() => fetchVehicle(force: true));
      }
      notifyListeners();
      if (needsReschedule) _scheduleNextVehiclePoll();
    }
  }

  String? _buildWidgetTargetURL({String? algoOverride}) {
    final algo = algoOverride ?? (creds.vehicleSignAlgo.isEmpty ? 'md5_append' : creds.vehicleSignAlgo);
    final isFullAlgo = algo == 'md5_full';
    final vid = creds.vehicleId;
    if (vid.isNotEmpty) {
      final devId = creds.deviceId.isEmpty ? 'Android_Device_${vid.substring(0, math.min(6, vid.length))}' : creds.deviceId;
      final secret = creds.vehicleSignSecret.isEmpty ? NioVehicleLib.builtinSignSecret : creds.vehicleSignSecret;
      final built = NioVehicleLib.buildWidgetURL(
        vehicleId: vid,
        deviceId: devId,
        secret: secret,
        algo: algo,
        appId: isFullAlgo ? NioVehicleLib.androidAppID : NioVehicleLib.iOSAppID,
        authorization: isFullAlgo ? normalizeBearer(creds.vehicleToken) : null,
      );
      if (built != null) return built.url;
    }
    if (creds.vehicleApiURL.isNotEmpty) {
      final vid2 = NioVehicleLib.extractQueryParam(creds.vehicleApiURL, 'vehicle_id');
      if (vid2 != null && vid2.isNotEmpty) {
        final devId = NioVehicleLib.extractQueryParam(creds.vehicleApiURL, 'device_id') ??
            'Android_Device_${vid2.substring(0, math.min(6, vid2.length))}';
        final sgn = NioVehicleLib.extractQueryParam(creds.vehicleApiURL, 'sign');
        if (sgn != null && sgn.isNotEmpty) {
          return 'https://app.nio.com/app/api/icar/v2/widget/info?widget_size=large&app_id=10002&widget_functions=rvs_set_doorlock%2Crvs_set_air_conditioner%2Crvs_set_tailgate%2Crvs_exe_findme&lang=zh-CN&region=cn&device_id=$devId&timestamp=${(DateTime.now().millisecondsSinceEpoch ~/ 1000)}&vehicle_id=$vid2&app_ver=6.7.15&sign=$sgn';
        }
      }
    }
    return null;
  }

  List<String> _buildRvsTargetURLs() {
    final urls = <String>[];
    final vid = creds.vehicleId.isNotEmpty
        ? creds.vehicleId
        : (NioVehicleLib.extractQueryParam(creds.vehicleApiURL, 'vehicle_id') ?? '');
    final devId = creds.deviceId.isNotEmpty
        ? creds.deviceId
        : (NioVehicleLib.extractQueryParam(creds.vehicleApiURL, 'device_id') ??
            'Android_Device_${vid.substring(0, math.min(6, vid.length))}');

    // 1. 用户抓包 URL 原样重放（支持多行，field 签名互补）
    final capturedURLs = creds.vehicleApiURL
        .split(RegExp(r'[\n\r]+'))
        .where((u) => u.contains('icar.nio.com') && u.contains('/status'))
        .map((u) => u.trim())
        .toList();
    for (var captured in capturedURLs) {
      if (!captured.toLowerCase().startsWith('http://') &&
          !captured.toLowerCase().startsWith('https://')) {
        captured = 'https://$captured';
      }
      final resigned = NioVehicleLib.autoResignRvsURL(
        captured, creds.vehicleSignSecret, creds.vehicleSignAlgo,
        authorization: normalizeBearer(creds.vehicleToken),
      );
      if (resigned != null && !urls.contains(resigned)) urls.add(resigned);
      if (!urls.contains(captured)) urls.add(captured);
    }

    // 2. 基于 vehicleId 动态构建 RVS 遥测候选 URL
    if (vid.isNotEmpty) {
      final ts = (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
      final baseCandidates = [
        'https://icar.nio.com/api/2/rvs/vehicle/$vid/status',
        'https://icar.nio.com/api/1/vehicle/$vid/status',
      ];
      for (final base in baseCandidates) {
        final params = <String, String>{
          'region': 'cn',
          'lang': 'zh-CN',
          'app_ver': '6.5.3',
          'app_id': NioVehicleLib.androidAppID,
          'device_id': devId,
          'timestamp': ts,
        };
        final effectiveSecret = creds.vehicleSignSecret.isEmpty
            ? NioVehicleLib.builtinSignSecret
            : creds.vehicleSignSecret;
        String? sign;
        if (effectiveSecret.isNotEmpty) {
          if (creds.vehicleSignAlgo == 'md5_full') {
            final path = Uri.parse(base).path;
            sign = NioVehicleLib.computeAndroidSign(
              method: 'GET', path: path, params: params,
              secret: effectiveSecret,
              authorization: normalizeBearer(creds.vehicleToken),
            );
          } else {
            sign = NioVehicleLib.computeWidgetSign(params, effectiveSecret, algo: creds.vehicleSignAlgo);
          }
        } else if (creds.vehicleApiSign.isNotEmpty) {
          sign = creds.vehicleApiSign;
        }
        if (sign != null) params['sign'] = sign;
        final keys = params.keys.toList()..sort();
        final query = keys.map((k) => '$k=${Uri.encodeQueryComponent(params[k]!)}').join('&');
        final u = '$base?$query';
        if (!urls.contains(u)) urls.add(u);
      }
    }
    return urls;
  }

  NioVehicleStatus? _mergeRVSStatuses(List<NioVehicleStatus> statuses) {
    if (statuses.isEmpty) return null;
    final merged = <String, dynamic>{};
    for (final status in statuses) {
      merged.addAll(status.toJson());
    }
    if (merged.isEmpty) return statuses.first;
    return NioVehicleStatus.fromJson(merged);
  }

  // MARK: - 401/403 分类上报

  void _noteAuthFailure(int statusCode, String? body) {
    if (statusCode != 401 && statusCode != 403) return;
    final blob = (body ?? '').toLowerCase();
    final detail = _extractErrorDetail(body);

    if (blob.contains('sign') || blob.contains('timestamp') ||
        blob.contains('签名') || blob.contains('时间戳')) {
      lastError = '接口签名/时间戳校验被拒（HTTP $statusCode）· Token 仍有效，补抓 sign_secret 后自动恢复$detail';
      return;
    }
    if (blob.contains('app_id not login') || blob.contains('no access found')) {
      lastError = 'Token 与接口不匹配（HTTP $statusCode）· 车级 vehicle_token 仅支持 widget/info 接口，RVS 遥测需用户级 access_token$detail';
      return;
    }
    if (blob.contains('<html') || blob.contains('<!doctype')) {
      lastError = '请求被网关/WAF 拦截（HTTP $statusCode）· Token 仍有效，稍后自动重试$detail';
      return;
    }
    if (blob.contains('risk') || blob.contains('captcha') || blob.contains('风控')) {
      lastError = '请求被风控拦截（HTTP $statusCode）· Token 仍有效，稍后自动重试$detail';
      return;
    }
    if (!is403Detected) {
      is403Detected = true;
      lastError = '蔚来 Token 已失效（HTTP $statusCode），自动刷新已降频为 15 分钟重试 · 打开蔚来 App 爱车页下拉刷新即可自动更新$detail';
      publishTransientNotice(NoticeKind.error, '凭证失效 · 请重新配置');
    }
    notifyListeners();
  }

  String _extractErrorDetail(String? body) {
    if (body == null || body.isEmpty) return '';
    try {
      final json = jsonDecode(body);
      if (json is Map<String, dynamic>) {
        final code = json['resultCode']?.toString() ?? '';
        final msg = (json['errorMsg'] ?? json['message'])?.toString() ?? '';
        final parts = <String>[];
        if (code.isNotEmpty) parts.add('code=$code');
        if (msg.isNotEmpty) parts.add('msg=$msg');
        return parts.isEmpty ? '' : ' · ${parts.join(' ')}';
      }
    } catch (_) {}
    return ' · 响应: ${body.substring(0, math.min(80, body.length))}';
  }

  // MARK: - Widget 数据拉取

  Future<NioVehicleStatus?> _fetchWidgetData(String url, String token) async {
    try {
      var resp = await _httpGet(url, token, icarHostRewrite: false);
      // 时间戳过期自愈：刷新 timestamp 保留原 sign 重试一次
      if ((resp.statusCode == 401 || resp.statusCode == 403)) {
        final freshStr = NioVehicleLib.refreshTimestampParam(url);
        if (freshStr != null) {
          resp = await _httpGet(freshStr, token, icarHostRewrite: false);
        }
      }
      if (resp.statusCode == 200) {
        final rawJson = jsonDecode(resp.body);
        if (rawJson is Map<String, dynamic>) {
          final norm = _normalizeRvs(rawJson);
          final decoded = NioVehicleResponse.fromJson(norm);
          appendLog(NioFetchLogEntry(
            category: 'vehicle_widget', level: 'info',
            message: 'Widget 动态接口 · 拉取成功',
            timestampMs: DateTime.now().millisecondsSinceEpoch,
            requestURL: url, requestMethod: 'GET',
            responsePreview: resp.body.substring(0, math.min(200, resp.body.length)),
            statusCode: 200,
          ));
          return decoded.data?.status;
        }
      } else {
        appendLog(NioFetchLogEntry(
          category: 'vehicle_widget', level: 'error',
          message: 'Widget 动态接口 · HTTP ${resp.statusCode}',
          timestampMs: DateTime.now().millisecondsSinceEpoch,
          requestURL: url, requestMethod: 'GET',
          responsePreview: resp.body.substring(0, math.min(200, resp.body.length)),
          statusCode: resp.statusCode,
        ));
        _noteAuthFailure(resp.statusCode, resp.body);
      }
    } catch (e) {
      appendLog(NioFetchLogEntry(
        category: 'vehicle_widget', level: 'error',
        message: 'Widget 动态接口 · $e',
        timestampMs: DateTime.now().millisecondsSinceEpoch,
        requestURL: url, requestMethod: 'GET',
      ));
    }
    return null;
  }

  // MARK: - RVS 数据拉取

  Future<NioVehicleStatus?> _fetchRvsData(String url, String token) async {
    try {
      var resp = await _httpGet(url, token, icarHostRewrite: true);
      if ((resp.statusCode == 401 || resp.statusCode == 403)) {
        final freshStr = NioVehicleLib.refreshTimestampParam(url);
        if (freshStr != null) {
          resp = await _httpGet(freshStr, token, icarHostRewrite: true);
        }
      }
      if (resp.statusCode == 200) {
        final rawJson = jsonDecode(resp.body);
        if (rawJson is Map<String, dynamic>) {
          final norm = _normalizeRvs(rawJson);
          final decoded = NioVehicleResponse.fromJson(norm);
          appendLog(NioFetchLogEntry(
            category: 'vehicle_rvs', level: 'info',
            message: 'RVS 全量接口 · 拉取成功',
            timestampMs: DateTime.now().millisecondsSinceEpoch,
            requestURL: url, requestMethod: 'GET',
            responsePreview: resp.body.substring(0, math.min(200, resp.body.length)),
            statusCode: 200,
          ));
          return decoded.data?.status;
        }
      } else {
        appendLog(NioFetchLogEntry(
          category: 'vehicle_rvs', level: 'error',
          message: 'RVS 全量接口 · HTTP ${resp.statusCode}',
          timestampMs: DateTime.now().millisecondsSinceEpoch,
          requestURL: url, requestMethod: 'GET',
          responsePreview: resp.body.substring(0, math.min(200, resp.body.length)),
          statusCode: resp.statusCode,
        ));
        _noteAuthFailure(resp.statusCode, resp.body);
        if (resp.body.contains('app_id not login') || resp.body.contains('no access found')) {
          _rvsBlockedUntil = DateTime.now().add(const Duration(minutes: 30));
        }
      }
    } catch (e) {
      appendLog(NioFetchLogEntry(
        category: 'vehicle_rvs', level: 'error',
        message: 'RVS 全量接口 · $e',
        timestampMs: DateTime.now().millisecondsSinceEpoch,
        requestURL: url, requestMethod: 'GET',
      ));
    }
    return null;
  }

  Future<http.Response> _httpGet(String url, String token, {required bool icarHostRewrite}) {
    final uri = Uri.parse(url);
    final headers = deviceFingerprintHeaders(url);
    headers['Accept'] = 'application/json,text/json,text/plain,*/*';
    headers['Accept-Language'] = 'zh-CN,zh-Hans;q=0.9';
    headers['Authorization'] = token;
    final client = http.Client();
    return client.get(uri, headers: headers).timeout(const Duration(seconds: 15));
  }

  // MARK: - RVS 归一化器（平铺响应归一化为 data.status 结构）

  static Map<String, dynamic> _normalizeRvs(Map<String, dynamic> raw) {
    final data = raw['data'];
    if (data is! Map<String, dynamic>) return raw;

    final status = <String, dynamic>{};
    final existing = data['status'];
    if (existing is Map<String, dynamic>) status.addAll(existing);

    const fieldMap = [
      ('soc', 'soc_status'), ('position', 'position_status'),
      ('exterior', 'exterior_status'), ('hvac', 'hvac_status'),
      ('door', 'door_status'), ('window', 'window_status'),
      ('connection', 'connection_status'), ('heating', 'heating_status'),
      ('maintain', 'maintain_status'), ('fota', 'fota_status'),
      ('offcar_mode_status', 'offcar_mode_status'), ('tyre', 'tyre_status'),
      ('tire', 'tyre_status'), ('tyres', 'tyre_status'), ('tires', 'tyre_status'),
      ('tire_status', 'tyre_status'), ('lv_batt', 'lv_batt_status'),
      ('device_status', 'device_status'), ('charge_status_order', 'charge_status_order'),
      ('light', 'light_status'), ('key', 'key_status'), ('special', 'special_status'),
      ('trip_share', 'trip_share_status'), ('remote_operate', 'remote_operate_status'),
      ('offcar_power_swap', 'offcar_power_swap_status'), ('box', 'box_status'),
      ('frdg', 'frdg_status'),
    ];

    for (final (from, to) in fieldMap) {
      final v1 = data[from];
      if (v1 is Map<String, dynamic> && status[to] == null) status[to] = v1;
      final v2 = data[to];
      if (v2 is Map<String, dynamic> && status[to] == null) status[to] = v2;
    }

    const directKeys = [
      'light_status', 'key_status', 'special_status', 'trip_share_status',
      'nearby_car_ctrl', 'power_swap_order', 'remote_operate_status',
      'offcar_power_swap_status', 'box_status', 'frdg_status',
      'mix_auth_status', 'tyre_status', 'tire_status', 'window_status',
      'maintain_status', 'lv_batt_status', 'device_status', 'charge_status_order',
    ];
    for (final key in directKeys) {
      final v = data[key];
      if (v is Map<String, dynamic> && status[key] == null) status[key] = v;
    }

    if (status['tyre_status'] == null) {
      for (final alt in ['tire_status', 'tyre', 'tire', 'tyres', 'tires',
        'tyre_pressure', 'tire_pressure', 'tpms_status', 'tyre_press_status']) {
        final v = status[alt];
        if (v is Map<String, dynamic>) {
          status['tyre_status'] = v;
          break;
        }
      }
    }
    if (status['tyre_status'] == null) {
      final extractedTyres = <String, dynamic>{};
      status.forEach((k, v) {
        final lk = k.toLowerCase();
        if (lk.contains('tyre') || lk.contains('tire') || lk.contains('wheel_press') ||
            lk.contains('wheel_temp') || lk.contains('press_bar') ||
            lk.contains('press_fl') || lk.contains('press_fr') ||
            lk.contains('press_rl') || lk.contains('press_rr')) {
          extractedTyres[k] = v;
        }
      });
      if (extractedTyres.isNotEmpty) status['tyre_status'] = extractedTyres;
    }

    final vid = data['vehicle_id'];
    if (vid is String && vid.isNotEmpty && status['vehicle_id'] == null) {
      status['vehicle_id'] = vid;
    }
    if (status.isEmpty) return raw;

    final result = Map<String, dynamic>.from(raw);
    final newData = Map<String, dynamic>.from(data);
    newData['status'] = status;
    result['data'] = newData;
    return result;
  }

  // MARK: - 智能数据继承 / 融合引擎

  NioVehicleResponse _mergeVehicleStatus({NioVehicleStatus? widget, NioVehicleStatus? rvs}) {
    final base = vehicleData ??
        NioVehicleResponse(
          resultCode: 'success',
          data: NioVehicleData(status: NioVehicleStatus(vehicleId: creds.vehicleId)),
        );
    if (base.data == null) {
      base.data = NioVehicleData(status: NioVehicleStatus(vehicleId: creds.vehicleId));
    }
    base.data?.status ??= NioVehicleStatus(vehicleId: creds.vehicleId);
    final st = base.data!.status!;

    // --- 1. 实时动态状态（优先 Widget，其次 RVS）---
    st.socStatus = widget?.socStatus ?? rvs?.socStatus ?? st.socStatus;
    st.connectionStatus = widget?.connectionStatus ?? rvs?.connectionStatus ?? st.connectionStatus;
    st.positionStatus = widget?.positionStatus ?? rvs?.positionStatus ?? st.positionStatus;
    st.exteriorStatus = widget?.exteriorStatus ?? rvs?.exteriorStatus ?? st.exteriorStatus;
    if (widget?.hvacStatus != null || rvs?.hvacStatus != null) {
      var wHvac = widget?.hvacStatus ?? rvs?.hvacStatus;
      if (wHvac != null && wHvac.outsideTemperature == null) {
        wHvac = NioHvacStatus(
          temperature: wHvac.temperature,
          outsideTemperature: rvs?.hvacStatus?.outsideTemperature ?? st.hvacStatus?.outsideTemperature,
          airConditionerOn: wHvac.airConditionerOn,
          sampleTime: wHvac.sampleTime,
          cbnHiTDrySts: wHvac.cbnHiTDrySts,
          ccuMaxDefrstSts: wHvac.ccuMaxDefrstSts,
          ccuAcmaxLampReq: wHvac.ccuAcmaxLampReq,
          ccuHeatgMaxLampReq: wHvac.ccuHeatgMaxLampReq,
          cbnOvrHtActSts: wHvac.cbnOvrHtActSts,
          remSensClimateSetSts: wHvac.remSensClimateSetSts,
        );
      }
      st.hvacStatus = wHvac;
    }

    // --- 2. 全量遥测状态（优先 RVS，其次离线缓存）---
    void mergeBlock(
      Map<String, dynamic>? fromRvs,
      String cacheName,
      void Function(Map<String, dynamic>) apply,
    ) {
      if (fromRvs != null && fromRvs.isNotEmpty) {
        apply(fromRvs);
        store.saveCachedBlock(cacheName, fromRvs);
      } else {
        final cached = store.loadCachedBlockSync(cacheName);
        if (cached != null && cached.isNotEmpty) apply(cached);
      }
    }

    if (rvs?.tyreStatus != null && NioVehicleLib.extractTyreInfo(rvs).hasData) {
      st.tyreStatus = rvs!.tyreStatus;
      store.saveCachedBlock('tyre', rvs.tyreStatus!);
    } else {
      final cached = store.loadCachedBlockSync('tyre');
      if (cached != null) st.tyreStatus = cached;
    }

    if (rvs?.fotaStatus != null && (rvs!.fotaStatus!.currentVersion?.isNotEmpty ?? false)) {
      st.fotaStatus = rvs.fotaStatus;
      store.saveCachedBlock('fota', rvs.fotaStatus!.toJson());
    } else {
      final cached = store.loadCachedBlockSync('fota');
      if (cached != null) st.fotaStatus = NioFotaStatus.fromJson(cached);
    }

    mergeBlock(rvs?.lvBattStatus, 'lv_batt', (v) => st.lvBattStatus = v);
    mergeBlock(rvs?.windowStatus, 'window', (v) => st.windowStatus = v);
    mergeBlock(rvs?.lightStatus, 'light', (v) => st.lightStatus = v);
    mergeBlock(rvs?.heatingStatus, 'heating', (v) => st.heatingStatus = v);
    mergeBlock(rvs?.frdgStatus, 'frdg', (v) => st.frdgStatus = v);
    mergeBlock(rvs?.boxStatus, 'box', (v) => st.boxStatus = v);
    mergeBlock(rvs?.offcarModeStatus, 'offcar', (v) => st.offcarModeStatus = v);
    mergeBlock(rvs?.keyStatus, 'key', (v) => st.keyStatus = v);
    mergeBlock(rvs?.specialStatus, 'special', (v) => st.specialStatus = v);
    mergeBlock(rvs?.deviceStatus, 'device', (v) => st.deviceStatus = v);

    // 2.4 车门与车锁（融合 Widget 实时车锁与 RVS 详细车门）
    var mergedDoors = rvs?.doorStatus ?? store.loadCachedBlockSync('door') ?? st.doorStatus ?? <String, dynamic>{};
    if (widget?.doorStatus != null) {
      mergedDoors = Map<String, dynamic>.from(mergedDoors);
      mergedDoors.addAll(widget!.doorStatus!);
    }
    if (mergedDoors.isNotEmpty) {
      st.doorStatus = mergedDoors;
      store.saveCachedBlock('door', mergedDoors);
    }

    if (rvs?.maintainStatus != null) st.maintainStatus = rvs!.maintainStatus;

    final vid = widget?.vehicleId ?? rvs?.vehicleId ?? st.vehicleId;
    if (vid != null && vid.isNotEmpty) st.vehicleId = vid;

    return base;
  }

  // MARK: - 换电服务拉取（10 分钟节流）

  Future<void> fetchChange({bool force = false}) async {
    if (!creds.isConfigured) return;
    if (isLoadingChange) return;
    if (!force && _lastChangeFetch != null &&
        DateTime.now().difference(_lastChangeFetch!).inSeconds < 600) {
      return;
    }
    _lastChangeFetch = DateTime.now();
    isLoadingChange = true;
    notifyListeners();

    try {
      final urls = <String>[];
      if (creds.changeURL.isNotEmpty) {
        urls.addAll(creds.changeURL
            .split(RegExp(r'[\n\r]+'))
            .map((u) => u.trim())
            .where((u) => u.isNotEmpty));
      } else if (creds.vehicleId.isNotEmpty || creds.vehicleToken.isNotEmpty) {
        urls.add('https://gateway-front-external.nio.com/moat/1100367/api/v1/otd/car/ext/general/serviceOrder/getTabOrder?offset=0&limit=200&orderTypes=pe_shaman,pe_shaman_change,service_pe_discharge,battery_flexible_upgrade,nsom_so_maintenance,nsom_so_chauffeur,chauffeur_vehicle_delivery,so_case_accident&hash_type=sha256&lang=zh&region=US&tz_offset=28800&app_ver=6.5.3');
      }

      for (final url in urls) {
        try {
          final headers = deviceFingerprintHeaders(url);
          headers['Accept'] = 'application/json';
          headers['Authorization'] = creds.changeToken.isNotEmpty
              ? normalizeBearer(creds.changeToken)
              : normalizeBearer(creds.vehicleToken);
          headers['Content-Type'] = 'application/json';
          final uri = Uri.parse(url);
          final resp = await http.post(uri, headers: headers, body: '{}')
              .timeout(const Duration(seconds: 15));
          if (resp.statusCode == 200) {
            final orders = NioOrderLib.parseOrdersResponse(jsonDecode(resp.body));
            if (orders != null && orders.isNotEmpty) {
              changeSummary = NioOrderLib.buildSummary(orders);
              await store.saveOrders(orders);
              appendLog(NioFetchLogEntry(
                category: 'orders', level: 'info',
                message: '服务订单 · 拉取成功（${orders.length} 单）',
                timestampMs: DateTime.now().millisecondsSinceEpoch,
                requestURL: url, requestMethod: 'POST', statusCode: 200,
              ));
              break;
            }
          } else {
            _noteAuthFailure(resp.statusCode, resp.body);
          }
        } catch (e) {
          appendLog(NioFetchLogEntry(
            category: 'orders', level: 'error',
            message: '服务订单 · $e',
            timestampMs: DateTime.now().millisecondsSinceEpoch,
            requestURL: url, requestMethod: 'POST',
          ));
        }
      }
    } finally {
      isLoadingChange = false;
      notifyListeners();
    }
  }

  // MARK: - 每日签到（9:00 窗口自动 + 手动）

  Future<void> fetchCheckin({bool force = false}) async {
    if (!creds.isConfigured) return;
    if (isLoadingCheckin) return;
    if (!force && _lastCheckinFetch != null &&
        DateTime.now().difference(_lastCheckinFetch!).inSeconds < 600) {
      return;
    }
    _lastCheckinFetch = DateTime.now();
    isLoadingCheckin = true;
    notifyListeners();

    try {
      final urls = <String>[];
      if (creds.checkinURL.isNotEmpty) {
        urls.addAll(creds.checkinURL
            .split(RegExp(r'[\n\r]+'))
            .map((u) => u.trim())
            .where((u) => u.isNotEmpty));
      } else {
        urls.add('https://gateway-front-external.nio.com/moat/10086/n/c/award/square?event=checkin&collection_id=1843940587332317185');
      }

      for (final url in urls) {
        try {
          final headers = deviceFingerprintHeaders(url);
          headers['Accept'] = 'application/json';
          headers['Authorization'] = creds.checkinToken.isNotEmpty
              ? normalizeBearer(creds.checkinToken)
              : normalizeBearer(creds.vehicleToken);
          final uri = Uri.parse(url);
          final resp = await http.get(uri, headers: headers)
              .timeout(const Duration(seconds: 15));
          if (resp.statusCode == 200) {
            final data = NioCheckinLib.parse(jsonDecode(resp.body));
            if (data != null) {
              checkinData = data;
              await store.saveCheckin({
                'checked_in': data.checkedIn,
                'continuous_days': data.continuousDays,
                'server_time': data.serverTime,
              });
              appendLog(NioFetchLogEntry(
                category: 'checkin', level: 'info',
                message: '签到状态 · 连签 ${data.continuousDays} 天${data.checkedIn ? " · 今日已签" : ""}',
                timestampMs: DateTime.now().millisecondsSinceEpoch,
                requestURL: url, requestMethod: 'GET', statusCode: 200,
              ));
              break;
            }
          } else {
            _noteAuthFailure(resp.statusCode, resp.body);
          }
        } catch (e) {
          appendLog(NioFetchLogEntry(
            category: 'checkin', level: 'error',
            message: '签到 · $e',
            timestampMs: DateTime.now().millisecondsSinceEpoch,
            requestURL: url, requestMethod: 'GET',
          ));
        }
      }
    } finally {
      isLoadingCheckin = false;
      notifyListeners();
    }
  }

  void appendLog(NioFetchLogEntry entry) => store.appendLog(entry);

  // MARK: - 派生数据

  /// 电池包容量推算（75 / 100 / 150 kWh）
  double get batteryCapacityKwh {
    final soc = vehicleData?.data?.status?.socStatus;
    final range = soc?.remainingRange;
    final socV = soc?.soc;
    if (range != null && range > 0 && socV != null && socV > 0) {
      final full = (range / socV * 100).round();
      if (full >= 850) return 150;
      if (full >= 600) return 100;
      if (full >= 500) return 75;
    }
    return 75;
  }

  NioVehicleSnapshot? get latestSnapshot =>
      store.history.isEmpty ? null : store.history.last;

  @override
  void dispose() {
    _vehicleTimer?.cancel();
    _noticeTimer?.cancel();
    super.dispose();
  }
}
