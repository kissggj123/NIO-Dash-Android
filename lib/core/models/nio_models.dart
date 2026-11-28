// 蔚来 NIO 数据模型（自 iOS 版 NIOModels.swift 移植）
// RVS 响应字段全部宽容解析：服务端字段可能为 int/double/string 混合。

/// 通用 JSON 值（对应 iOS NIOJSONValue）
class NioJsonValue {
  dynamic raw;
  NioJsonValue(this.raw);

  int? get intValue {
    if (raw is int) return raw as int;
    if (raw is num) return (raw as num).toInt();
    if (raw is bool) return raw == true ? 1 : 0;
    if (raw is String) return int.tryParse(raw);
    return null;
  }

  double? get doubleValue {
    if (raw is num) return (raw as num).toDouble();
    if (raw is bool) return raw == true ? 1.0 : 0.0;
    if (raw is String) {
      final v = double.tryParse(raw);
      return (v != null && v.isFinite) ? v : null;
    }
    return null;
  }

  bool? get boolValue {
    if (raw is bool) return raw as bool;
    if (raw is num) return (raw as num) != 0;
    if (raw is String) {
      final s = raw.toLowerCase();
      return s == 'true' || s == '1' || s == 'yes' || s == 'on';
    }
    return null;
  }

  String? get stringValue {
    if (raw is String) return raw as String;
    if (raw is num) return raw.toString();
    if (raw is bool) return raw.toString();
    return null;
  }

  Map<String, dynamic>? get mapValue => raw is Map<String, dynamic> ? raw as Map<String, dynamic> : null;

  String get displayString {
    if (raw == null) return '—';
    if (raw is bool) return raw == true ? '是' : '否';
    if (raw is num) return raw == raw.toDouble().roundToDouble() ? '${raw.toInt()}' : '$raw';
    if (raw is String) return raw as String;
    if (raw is List) return '[…]';
    if (raw is Map) return '{…}';
    return '$raw';
  }
}

/// 宽容取值工具：int / double / string 混合兼容
class NioParse {
  static double? d(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) {
      final x = double.tryParse(v);
      return (x != null && x.isFinite) ? x : null;
    }
    return null;
  }

  static int? i(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is double) return v.round();
    if (v is String) return int.tryParse(v) ?? double.tryParse(v)?.round();
    return null;
  }

  static bool? b(dynamic v) => NioJsonValue(v).boolValue;

  static String? s(dynamic v) {
    if (v is String) return v;
    if (v is num || v is bool) return v.toString();
    return null;
  }
}

/// 车辆 RVS 状态响应（顶层）
class NioVehicleResponse {
  String? requestId;
  String? resultCode;
  double? serverTime;
  NioVehicleData? data;

  NioVehicleResponse({this.requestId, this.resultCode, this.serverTime, this.data});

  factory NioVehicleResponse.fromJson(Map<String, dynamic> j) => NioVehicleResponse(
        requestId: NioParse.s(j['request_id']),
        resultCode: NioParse.s(j['result_code']) ?? NioParse.i(j['result_code'])?.toString(),
        serverTime: NioParse.d(j['server_time']),
        data: j['data'] == null ? null : NioVehicleData.fromJson(j['data']),
      );

  Map<String, dynamic> toJson() => {
        if (requestId != null) 'request_id': requestId,
        if (resultCode != null) 'result_code': resultCode,
        if (serverTime != null) 'server_time': serverTime,
        if (data != null) 'data': data!.toJson(),
      };
}

class NioVehicleData {
  NioCheckedIn? checkedIn;
  NioVehicleStatus? status;

  NioVehicleData({this.checkedIn, this.status});

  factory NioVehicleData.fromJson(Map<String, dynamic> j) => NioVehicleData(
        checkedIn: j['checked_in'] == null ? null : NioCheckedIn.fromJson(j['checked_in']),
        status: j['status'] == null ? null : NioVehicleStatus.fromJson(j['status']),
      );

  Map<String, dynamic> toJson() => {
        if (checkedIn != null) 'checked_in': checkedIn!.checked,
        if (status != null) 'status': status!.toJson(),
      };
}

class NioCheckedIn {
  bool? checked;
  int? days;

  NioCheckedIn({this.checked, this.days});

  factory NioCheckedIn.fromJson(dynamic v) {
    if (v is bool) return NioCheckedIn(checked: v);
    if (v is num) return NioCheckedIn(checked: v != 0, days: v.toInt());
    if (v is Map<String, dynamic>) {
      return NioCheckedIn(
        checked: NioParse.b(v['checked']) ?? (NioParse.i(v['checked']) != null ? NioParse.i(v['checked']) != 0 : null),
        days: NioParse.i(v['days']),
      );
    }
    return NioCheckedIn();
  }
}

/// 车辆 RVS 状态（全部数据块）
class NioVehicleStatus {
  NioHvacStatus? hvacStatus;
  Map<String, dynamic>? heatingStatus;
  NioPositionStatus? positionStatus;
  NioConnectionStatus? connectionStatus;
  Map<String, dynamic>? offcarModeStatus;
  NioMaintainStatus? maintainStatus;
  Map<String, dynamic>? windowStatus;
  NioExteriorStatus? exteriorStatus;
  NioFotaStatus? fotaStatus;
  NioSocStatus? socStatus;
  String? vehicleId;
  Map<String, dynamic>? doorStatus;
  Map<String, dynamic>? tyreStatus;
  Map<String, dynamic>? lightStatus;
  Map<String, dynamic>? keyStatus;
  Map<String, dynamic>? specialStatus;
  Map<String, dynamic>? lvBattStatus;
  Map<String, dynamic>? deviceStatus;
  Map<String, dynamic>? boxStatus;
  Map<String, dynamic>? frdgStatus;

  NioVehicleStatus({
    this.hvacStatus,
    this.heatingStatus,
    this.positionStatus,
    this.connectionStatus,
    this.offcarModeStatus,
    this.maintainStatus,
    this.windowStatus,
    this.exteriorStatus,
    this.fotaStatus,
    this.socStatus,
    this.vehicleId,
    this.doorStatus,
    this.tyreStatus,
    this.lightStatus,
    this.keyStatus,
    this.specialStatus,
    this.lvBattStatus,
    this.deviceStatus,
    this.boxStatus,
    this.frdgStatus,
  });

  factory NioVehicleStatus.fromJson(Map<String, dynamic> j) {
    Map<String, dynamic>? block(List<String> keys) {
      for (final k in keys) {
        final v = j[k];
        if (v is Map<String, dynamic> && v.isNotEmpty) return v;
      }
      return null;
    }

    return NioVehicleStatus(
      hvacStatus: j['hvac_status'] is Map ? NioHvacStatus.fromJson(j['hvac_status']) : null,
      heatingStatus: block(['heating_status']),
      positionStatus: j['position_status'] is Map ? NioPositionStatus.fromJson(j['position_status']) : null,
      connectionStatus: j['connection_status'] is Map ? NioConnectionStatus.fromJson(j['connection_status']) : null,
      offcarModeStatus: block(['offcar_mode_status']),
      maintainStatus: j['maintain_status'] is Map ? NioMaintainStatus.fromJson(j['maintain_status']) : null,
      windowStatus: block(['window_status']),
      exteriorStatus: j['exterior_status'] is Map ? NioExteriorStatus.fromJson(j['exterior_status']) : null,
      fotaStatus: j['fota_status'] is Map ? NioFotaStatus.fromJson(j['fota_status']) : null,
      socStatus: j['soc_status'] is Map ? NioSocStatus.fromJson(j['soc_status']) : null,
      vehicleId: NioParse.s(j['vehicle_id']),
      doorStatus: block(['door_status']),
      tyreStatus: block([
        'tyre_status', 'tire_status', 'tyre', 'tire', 'tyres', 'tires',
        'tyre_pressure', 'tire_pressure', 'tpms_status', 'tyre_press_status',
      ]),
      lightStatus: block(['light_status']),
      keyStatus: block(['key_status']),
      specialStatus: block(['special_status']),
      lvBattStatus: block(['lv_batt_status']),
      deviceStatus: block(['device_status']),
      boxStatus: block(['box_status']),
      frdgStatus: block(['frdg_status']),
    );
  }

  Map<String, dynamic> toJson() => {
        if (hvacStatus != null) 'hvac_status': _encodeBlock(hvacStatus!.toJson()),
        if (heatingStatus != null) 'heating_status': heatingStatus,
        if (positionStatus != null) 'position_status': positionStatus!.toJson(),
        if (connectionStatus != null) 'connection_status': connectionStatus!.toJson(),
        if (offcarModeStatus != null) 'offcar_mode_status': offcarModeStatus,
        if (maintainStatus != null) 'maintain_status': maintainStatus!.toJson(),
        if (windowStatus != null) 'window_status': windowStatus,
        if (exteriorStatus != null) 'exterior_status': exteriorStatus!.toJson(),
        if (fotaStatus != null) 'fota_status': fotaStatus!.toJson(),
        if (socStatus != null) 'soc_status': socStatus!.toJson(),
        if (vehicleId != null) 'vehicle_id': vehicleId,
        if (doorStatus != null) 'door_status': doorStatus,
        if (tyreStatus != null) 'tyre_status': tyreStatus,
        if (lightStatus != null) 'light_status': lightStatus,
        if (keyStatus != null) 'key_status': keyStatus,
        if (specialStatus != null) 'special_status': specialStatus,
        if (lvBattStatus != null) 'lv_batt_status': lvBattStatus,
        if (deviceStatus != null) 'device_status': deviceStatus,
        if (boxStatus != null) 'box_status': boxStatus,
        if (frdgStatus != null) 'frdg_status': frdgStatus,
      };

  static Map<String, dynamic> _encodeBlock(Map<String, dynamic> m) =>
      m.map((k, v) => MapEntry(k, v));
}

class NioHvacStatus {
  double? temperature;
  double? outsideTemperature;
  bool? airConditionerOn;
  int? sampleTime;
  int? cbnHiTDrySts;
  int? ccuMaxDefrstSts;
  int? ccuAcmaxLampReq;
  int? ccuHeatgMaxLampReq;
  int? cbnOvrHtActSts;
  int? remSensClimateSetSts;

  NioHvacStatus({
    this.temperature, this.outsideTemperature, this.airConditionerOn,
    this.sampleTime, this.cbnHiTDrySts, this.ccuMaxDefrstSts,
    this.ccuAcmaxLampReq, this.ccuHeatgMaxLampReq, this.cbnOvrHtActSts,
    this.remSensClimateSetSts,
  });

  factory NioHvacStatus.fromJson(Map<String, dynamic> j) {
    double? temp(List<String> keys) {
      for (final k in keys) {
        final d = NioParse.d(j[k]);
        if (d != null) return d;
      }
      return null;
    }

    bool? acOn(List<String> keys) {
      for (final k in keys) {
        final b = NioParse.b(j[k]);
        if (b != null) return b;
        final s = NioParse.s(j[k]);
        if (s == '1' || s?.toLowerCase() == 'true' || s == 'on') return true;
      }
      return null;
    }

    return NioHvacStatus(
      temperature: temp(['temperature', 'ccu_cbn_t', 'cbn_t', 'inside_temperature',
        'cabin_temperature', 'in_temp', 'cabin_temp', 'temp']),
      outsideTemperature: temp(['outside_temperature', 'ccu_amb_t', 'amb_t',
        'ambient_temperature', 'out_temp', 'outside_temp']),
      airConditionerOn: acOn(['air_conditioner_on', 'ac_on', 'ccu_ac_on']),
      sampleTime: NioParse.i(j['sample_time']),
      cbnHiTDrySts: NioParse.i(j['cbn_hi_t_dry_sts']),
      ccuMaxDefrstSts: NioParse.i(j['ccu_max_defrst_sts']),
      ccuAcmaxLampReq: NioParse.i(j['ccu_acmax_lamp_req']),
      ccuHeatgMaxLampReq: NioParse.i(j['ccu_heatg_max_lamp_req']),
      cbnOvrHtActSts: NioParse.i(j['cbn_ovr_ht_act_sts']),
      remSensClimateSetSts: NioParse.i(j['rem_sens_climate_set_sts']),
    );
  }

  Map<String, dynamic> toJson() => {
        if (temperature != null) 'temperature': temperature,
        if (outsideTemperature != null) 'outside_temperature': outsideTemperature,
        if (airConditionerOn != null) 'air_conditioner_on': airConditionerOn,
        if (sampleTime != null) 'sample_time': sampleTime,
        if (cbnHiTDrySts != null) 'cbn_hi_t_dry_sts': cbnHiTDrySts,
        if (ccuMaxDefrstSts != null) 'ccu_max_defrst_sts': ccuMaxDefrstSts,
        if (ccuAcmaxLampReq != null) 'ccu_acmax_lamp_req': ccuAcmaxLampReq,
        if (ccuHeatgMaxLampReq != null) 'ccu_heatg_max_lamp_req': ccuHeatgMaxLampReq,
        if (cbnOvrHtActSts != null) 'cbn_ovr_ht_act_sts': cbnOvrHtActSts,
        if (remSensClimateSetSts != null) 'rem_sens_climate_set_sts': remSensClimateSetSts,
      };
}

class NioPositionStatus {
  double? longitude;
  double? latitude;
  int? sampleTime;

  NioPositionStatus({this.longitude, this.latitude, this.sampleTime});

  factory NioPositionStatus.fromJson(Map<String, dynamic> j) => NioPositionStatus(
        longitude: NioParse.d(j['longitude']),
        latitude: NioParse.d(j['latitude']),
        sampleTime: NioParse.i(j['sample_time']),
      );

  Map<String, dynamic> toJson() => {
        if (longitude != null) 'longitude': longitude,
        if (latitude != null) 'latitude': latitude,
        if (sampleTime != null) 'sample_time': sampleTime,
      };
}

class NioConnectionStatus {
  bool? connected;
  bool? cdcConnected;
  bool? adcConnected;
  int? updateTime;

  NioConnectionStatus({this.connected, this.cdcConnected, this.adcConnected, this.updateTime});

  factory NioConnectionStatus.fromJson(Map<String, dynamic> j) => NioConnectionStatus(
        connected: NioParse.b(j['connected']),
        cdcConnected: NioParse.b(j['cdc_connected']),
        adcConnected: NioParse.b(j['adc_connected']),
        updateTime: NioParse.i(j['update_time']),
      );

  Map<String, dynamic> toJson() => {
        if (connected != null) 'connected': connected,
        if (cdcConnected != null) 'cdc_connected': cdcConnected,
        if (adcConnected != null) 'adc_connected': adcConnected,
        if (updateTime != null) 'update_time': updateTime,
      };
}

class NioMaintainStatus {
  int? maintainStatus;
  List<dynamic>? currentMaintenanceList;
  int? sampleTime;

  NioMaintainStatus({this.maintainStatus, this.currentMaintenanceList, this.sampleTime});

  factory NioMaintainStatus.fromJson(Map<String, dynamic> j) => NioMaintainStatus(
        maintainStatus: NioParse.i(j['maintain_status']),
        currentMaintenanceList: j['current_maintenance_list'] is List ? j['current_maintenance_list'] : null,
        sampleTime: NioParse.i(j['sample_time']),
      );

  Map<String, dynamic> toJson() => {
        if (maintainStatus != null) 'maintain_status': maintainStatus,
        if (currentMaintenanceList != null) 'current_maintenance_list': currentMaintenanceList,
        if (sampleTime != null) 'sample_time': sampleTime,
      };
}

class NioExteriorStatus {
  int? vehicleState;
  double? mileage;
  int? sampleTime;
  int? vehlMode;
  double? speed;

  NioExteriorStatus({this.vehicleState, this.mileage, this.sampleTime, this.vehlMode, this.speed});

  factory NioExteriorStatus.fromJson(Map<String, dynamic> j) => NioExteriorStatus(
        vehicleState: NioParse.i(j['vehicle_state']),
        mileage: NioParse.d(j['mileage']),
        sampleTime: NioParse.i(j['sample_time']),
        vehlMode: NioParse.i(j['vehl_mode']),
        speed: NioParse.d(j['speed']),
      );

  Map<String, dynamic> toJson() => {
        if (vehicleState != null) 'vehicle_state': vehicleState,
        if (mileage != null) 'mileage': mileage,
        if (sampleTime != null) 'sample_time': sampleTime,
        if (vehlMode != null) 'vehl_mode': vehlMode,
        if (speed != null) 'speed': speed,
      };
}

class NioFotaStatus {
  String? lastPartNo;
  String? lastVersion;
  String? currentPartNo;
  String? currentVersion;
  int? fotaStatus;
  int? sampleTime;

  NioFotaStatus({this.lastPartNo, this.lastVersion, this.currentPartNo, this.currentVersion, this.fotaStatus, this.sampleTime});

  factory NioFotaStatus.fromJson(Map<String, dynamic> j) => NioFotaStatus(
        lastPartNo: NioParse.s(j['last_part_no']),
        lastVersion: NioParse.s(j['last_version']),
        currentPartNo: NioParse.s(j['current_part_no']),
        currentVersion: NioParse.s(j['current_version']),
        fotaStatus: NioParse.i(j['fota_status']),
        sampleTime: NioParse.i(j['sample_time']),
      );

  Map<String, dynamic> toJson() => {
        if (lastPartNo != null) 'last_part_no': lastPartNo,
        if (lastVersion != null) 'last_version': lastVersion,
        if (currentPartNo != null) 'current_part_no': currentPartNo,
        if (currentVersion != null) 'current_version': currentVersion,
        if (fotaStatus != null) 'fota_status': fotaStatus,
        if (sampleTime != null) 'sample_time': sampleTime,
      };
}

class NioSocStatus {
  double? soc;
  int? chargeState;
  double? maxSoc;
  double? remainingRange;
  double? remainingActualRange;
  int? sampleTime;
  double? lockSoc;
  double? chargingPower;
  int? chargerType;
  int? v2lStatus;
  double? chargerRealCurA;
  double? chargerRealVolV;
  double? targetSocPercentage;
  int? estimateChargeEndTime;

  NioSocStatus({
    this.soc, this.chargeState, this.maxSoc, this.remainingRange,
    this.remainingActualRange, this.sampleTime, this.lockSoc,
    this.chargingPower, this.chargerType, this.v2lStatus,
    this.chargerRealCurA, this.chargerRealVolV, this.targetSocPercentage,
    this.estimateChargeEndTime,
  });

  factory NioSocStatus.fromJson(Map<String, dynamic> j) => NioSocStatus(
        soc: NioParse.d(j['soc']),
        chargeState: NioParse.i(j['charge_state']),
        maxSoc: NioParse.d(j['max_soc']),
        remainingRange: NioParse.d(j['remaining_range']),
        remainingActualRange: NioParse.d(j['remaining_actual_range']),
        sampleTime: NioParse.i(j['sample_time']),
        lockSoc: NioParse.d(j['lock_soc']),
        chargingPower: NioParse.d(j['charging_power']),
        chargerType: NioParse.i(j['charger_type']),
        v2lStatus: NioParse.i(j['v2l_status']),
        chargerRealCurA: NioParse.d(j['charger_real_cur_a']),
        chargerRealVolV: NioParse.d(j['charger_real_vol_v']),
        targetSocPercentage: NioParse.d(j['target_soc_percentage']),
        estimateChargeEndTime: NioParse.i(j['estimate_charge_end_time']),
      );

  Map<String, dynamic> toJson() => {
        if (soc != null) 'soc': soc,
        if (chargeState != null) 'charge_state': chargeState,
        if (maxSoc != null) 'max_soc': maxSoc,
        if (remainingRange != null) 'remaining_range': remainingRange,
        if (remainingActualRange != null) 'remaining_actual_range': remainingActualRange,
        if (sampleTime != null) 'sample_time': sampleTime,
        if (lockSoc != null) 'lock_soc': lockSoc,
        if (chargingPower != null) 'charging_power': chargingPower,
        if (chargerType != null) 'charger_type': chargerType,
        if (v2lStatus != null) 'v2l_status': v2lStatus,
        if (chargerRealCurA != null) 'charger_real_cur_a': chargerRealCurA,
        if (chargerRealVolV != null) 'charger_real_vol_v': chargerRealVolV,
        if (targetSocPercentage != null) 'target_soc_percentage': targetSocPercentage,
        if (estimateChargeEndTime != null) 'estimate_charge_end_time': estimateChargeEndTime,
      };
}
