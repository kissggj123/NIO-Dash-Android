// 凭证与配置持久化（对应 iOS 版 UserDefaults 键名，保持备份 JSON 兼容）

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/anime_theme_token.dart';
import 'smart_parse.dart';

class CredentialStore extends ChangeNotifier {
  CredentialStore._();
  static final CredentialStore shared = CredentialStore._();

  late SharedPreferences _prefs;

  // ── 车辆凭证 ──
  String vehicleToken = '';
  String vehicleApiURL = ''; // 支持多行多条抓包 URL
  String vehicleId = '';
  String deviceId = '';
  String vehicleSignSecret = '';
  String vehicleSignAlgo = '';
  String vehicleApiSign = '';
  String changeURL = '';
  String changeToken = '';
  String checkinURL = '';
  String checkinToken = '';
  String capturedAppVer = '';
  String capturedUserAgent = '';
  String capturedUserGuid = '';

  // ── 偏好设置 ──
  bool autoPollEnabled = true;
  int pollIntervalSeconds = 120;
  String carModelSlug = 'et5';
  String carColorSlug = 'cloud_dawn_yellow';
  String launchStyle = 'energy'; // energy | pixel | minimal
  bool preferActualRange = true;

  bool get isConfigured {
    if (vehicleToken.isEmpty) return false;
    return vehicleApiURL.isNotEmpty || vehicleId.isNotEmpty;
  }

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final p = _prefs;
    vehicleToken = p.getString('nio_vehicle_token') ?? '';
    vehicleApiURL = p.getString('nio_vehicle_api_url') ?? '';
    vehicleId = p.getString('nio_vehicle_id') ?? '';
    deviceId = p.getString('nio_device_id') ?? '';
    vehicleSignSecret = p.getString('nio_vehicle_sign_secret') ?? '';
    vehicleSignAlgo = p.getString('nio_vehicle_sign_algo') ?? '';
    vehicleApiSign = p.getString('nio_vehicle_api_sign') ?? '';
    changeURL = p.getString('nio_change_url') ?? '';
    changeToken = p.getString('nio_change_token') ?? '';
    checkinURL = p.getString('nio_checkin_url') ?? '';
    checkinToken = p.getString('nio_checkin_token') ?? '';
    capturedAppVer = p.getString('nio_captured_app_ver') ?? '';
    capturedUserAgent = p.getString('nio_captured_user_agent') ?? '';
    capturedUserGuid = p.getString('nio_captured_user_guid') ?? '';
    autoPollEnabled = p.getBool('nio_is_auto_poll_enabled') ?? true;
    pollIntervalSeconds = p.getInt('nio_vehicle_poll_interval_seconds') ?? 120;
    carModelSlug = p.getString('nio_car_model') ?? 'et5';
    carColorSlug = p.getString('nio_car_color') ?? 'cloud_dawn_yellow';
    launchStyle = p.getString('nio_launch_style') ?? 'energy';
    preferActualRange = p.getBool('nio_prefer_actual_range') ?? true;
    AnimeThemeService.shared.load(p.getString(AnimeThemeService.prefsKey));
  }

  Future<void> _set(String key, Object value) async {
    if (value is String) await _prefs.setString(key, value);
    if (value is bool) await _prefs.setBool(key, value);
    if (value is int) await _prefs.setInt(key, value);
    if (value is double) await _prefs.setDouble(key, value);
    notifyListeners();
  }

  /// 供 NioService 写入附加持久化键（如最后拉取时间）
  Future<void> saveExtra(String key, Object value) => _set(key, value);

  int? getInt(String key) => _prefs.getInt(key);
  bool? getBool(String key) => _prefs.getBool(key);
  String? getString(String key) => _prefs.getString(key);

  Future<void> saveVehicleFields({
    String? token,
    String? apiURL,
    String? vehicleId_,
    String? deviceId_,
    String? signSecret,
    String? signAlgo,
    String? apiSign,
    String? changeURL_,
    String? changeToken_,
    String? checkinURL_,
    String? checkinToken_,
    String? appVer,
    String? userAgent,
    String? userGuid,
  }) async {
    if (token != null) {
      vehicleToken = token;
      await _set('nio_vehicle_token', token);
    }
    if (apiURL != null) {
      vehicleApiURL = apiURL;
      await _set('nio_vehicle_api_url', apiURL);
    }
    if (vehicleId_ != null) {
      vehicleId = vehicleId_;
      await _set('nio_vehicle_id', vehicleId_);
    }
    if (deviceId_ != null) {
      deviceId = deviceId_;
      await _set('nio_device_id', deviceId_);
    }
    if (signSecret != null) {
      vehicleSignSecret = signSecret;
      await _set('nio_vehicle_sign_secret', signSecret);
    }
    if (signAlgo != null) {
      vehicleSignAlgo = signAlgo;
      await _set('nio_vehicle_sign_algo', signAlgo);
    }
    if (apiSign != null) {
      vehicleApiSign = apiSign;
      await _set('nio_vehicle_api_sign', apiSign);
    }
    if (changeURL_ != null) {
      changeURL = changeURL_;
      await _set('nio_change_url', changeURL_);
    }
    if (changeToken_ != null) {
      changeToken = changeToken_;
      await _set('nio_change_token', changeToken_);
    }
    if (checkinURL_ != null) {
      checkinURL = checkinURL_;
      await _set('nio_checkin_url', checkinURL_);
    }
    if (checkinToken_ != null) {
      checkinToken = checkinToken_;
      await _set('nio_checkin_token', checkinToken_);
    }
    if (appVer != null) {
      capturedAppVer = appVer;
      await _set('nio_captured_app_ver', appVer);
    }
    if (userAgent != null) {
      capturedUserAgent = userAgent;
      await _set('nio_captured_user_agent', userAgent);
    }
    if (userGuid != null) {
      capturedUserGuid = userGuid;
      await _set('nio_captured_user_guid', userGuid);
    }
    notifyListeners();
  }

  Future<void> savePreference(String key, Object value, {String? localField, void Function()? apply}) async {
    if (apply != null) apply();
    await _set(key, value);
    notifyListeners();
  }

  // MARK: - 智能填充

  /// 应用智能解析结果（对应 iOS 版 applySmartParseResult）
  /// 返回应用的字段数
  Future<int> applySmartParse(NioSmartParseResult r) async {
    var count = 0;
    void field(String? value, void Function(String) setter) {
      if (value != null && value.isNotEmpty) {
        setter(value);
        count++;
      }
    }

    field(r.vehicleToken, (v) => vehicleToken = v);
    field(r.vehicleId, (v) => vehicleId = v);
    field(r.deviceId, (v) => deviceId = v);
    field(r.signSecret, (v) => vehicleSignSecret = v);
    field(r.signAlgo, (v) => vehicleSignAlgo = v);
    field(r.sign, (v) => vehicleApiSign = v);
    field(r.changeURL, (v) => changeURL = v);
    field(r.changeToken, (v) => changeToken = v);
    field(r.checkinURL, (v) => checkinURL = v);
    field(r.checkinToken, (v) => checkinToken = v);
    field(r.appVer, (v) => capturedAppVer = v);
    field(r.userAgent, (v) => capturedUserAgent = v);
    field(r.userGuid, (v) => capturedUserGuid = v);
    if (r.vehicleURL != null && r.vehicleURL!.isNotEmpty) {
      vehicleApiURL = r.vehicleURL!;
      count++;
    }

    await saveVehicleFields(
      token: vehicleToken,
      apiURL: vehicleApiURL,
      vehicleId_: vehicleId,
      deviceId_: deviceId,
      signSecret: vehicleSignSecret,
      signAlgo: vehicleSignAlgo,
      apiSign: vehicleApiSign,
      changeURL_: changeURL,
      changeToken_: changeToken,
      checkinURL_: checkinURL,
      checkinToken_: checkinToken,
      appVer: capturedAppVer,
      userAgent: capturedUserAgent,
      userGuid: capturedUserGuid,
    );
    return count;
  }

  // MARK: - 备份与恢复（与 iOS 版 JSON 结构兼容）

  static const _backupKeys = [
    'nio_vehicle_token', 'nio_vehicle_api_url', 'nio_vehicle_id', 'nio_device_id',
    'nio_vehicle_sign_secret', 'nio_vehicle_sign_algo', 'nio_vehicle_api_sign',
    'nio_change_url', 'nio_change_token', 'nio_checkin_url', 'nio_checkin_token',
    'nio_captured_app_ver', 'nio_captured_user_agent', 'nio_captured_user_guid',
    'nio_is_auto_poll_enabled', 'nio_vehicle_poll_interval_seconds',
    'nio_car_model', 'nio_car_color', 'nio_launch_style', 'nio_prefer_actual_range',
    AnimeThemeService.prefsKey,
  ];

  Map<String, dynamic> exportBackup() {
    final defaults = <String, dynamic>{};
    for (final key in _backupKeys) {
      final v = _prefs.get(key);
      if (v != null) defaults[key] = v;
    }
    return {'backup_version': 1, 'defaults': defaults};
  }

  Future<int> importBackup(Map<String, dynamic> bundle) async {
    final defaults = bundle['defaults'];
    if (defaults is! Map<String, dynamic>) return 0;
    var count = 0;
    for (final key in _backupKeys) {
      if (defaults.containsKey(key)) {
        final v = defaults[key];
        if (v is String) await _prefs.setString(key, v);
        if (v is bool) await _prefs.setBool(key, v);
        if (v is int) await _prefs.setInt(key, v);
        if (v is double) await _prefs.setDouble(key, v);
        count++;
      }
    }
    await load();
    return count;
  }
}
