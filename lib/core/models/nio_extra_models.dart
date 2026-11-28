// 车辆快照 / 服务订单 / 签到 / 日志模型（自 iOS 版移植）

import 'package:flutter/material.dart' show IconData;

/// 车辆历史快照（趋势图表与轨迹计算用）
class NioVehicleSnapshot {
  final int ts; // 毫秒时间戳
  final double soc;
  final double range;
  final double actualRange;
  final double mileage;
  final double lat;
  final double lng;
  final double insideTemp;
  final double outsideTemp;

  const NioVehicleSnapshot({
    required this.ts,
    required this.soc,
    required this.range,
    required this.actualRange,
    required this.mileage,
    required this.lat,
    required this.lng,
    required this.insideTemp,
    required this.outsideTemp,
  });

  Map<String, dynamic> toJson() => {
        'ts': ts, 'soc': soc, 'range': range, 'actual_range': actualRange,
        'mileage': mileage, 'lat': lat, 'lng': lng,
        'inside_temp': insideTemp, 'outside_temp': outsideTemp,
      };

  factory NioVehicleSnapshot.fromJson(Map<String, dynamic> j) => NioVehicleSnapshot(
        ts: (j['ts'] as num?)?.toInt() ?? 0,
        soc: (j['soc'] as num?)?.toDouble() ?? 0,
        range: (j['range'] as num?)?.toDouble() ?? 0,
        actualRange: (j['actual_range'] as num?)?.toDouble() ?? 0,
        mileage: (j['mileage'] as num?)?.toDouble() ?? 0,
        lat: (j['lat'] as num?)?.toDouble() ?? 0,
        lng: (j['lng'] as num?)?.toDouble() ?? 0,
        insideTemp: (j['inside_temp'] as num?)?.toDouble() ?? 0,
        outsideTemp: (j['outside_temp'] as num?)?.toDouble() ?? 0,
      );

  String get snapshotKey => '$ts:${(lat * 10000).round()}:${(lng * 10000).round()}';

  bool get isValidGps {
    if (lat.isNaN || lng.isNaN || lat.isInfinite || lng.isInfinite) return false;
    return !(lat.abs() < 0.01 && lng.abs() < 0.01);
  }
}

/// 每日轨迹聚合
class NioDailyPath {
  final String day; // "YYYY-MM-DD"
  final String label; // "MM月dd日 周X"
  final List<NioVehicleSnapshot> points;
  final double distanceKm;
  final int startTime;
  final int endTime;

  const NioDailyPath({
    required this.day,
    required this.label,
    required this.points,
    required this.distanceKm,
    required this.startTime,
    required this.endTime,
  });

  String get id => day;
}

/// 每日里程增量
class NioDailyDelta {
  final String day;
  final String label;
  final double delta;
  const NioDailyDelta({required this.day, required this.label, required this.delta});
}

/// 换电 / 服务订单
class NioServiceOrder {
  final String orderType;
  final String? orderName;
  final int createTime;
  final String? orderStatus;
  final String? orderStatusName;
  final String? orderNo;
  final String? vinCode;
  final String? vehicleId;
  final String? paymentStatus;
  final int? oipStatus;
  final String? priceCash;
  final String? payDesc;
  final bool? isRight;
  final String? resourceAddress;
  final String? pickUpName;
  final String? returnName;
  final String? address;

  const NioServiceOrder({
    required this.orderType,
    this.orderName,
    required this.createTime,
    this.orderStatus,
    this.orderStatusName,
    this.orderNo,
    this.vinCode,
    this.vehicleId,
    this.paymentStatus,
    this.oipStatus,
    this.priceCash,
    this.payDesc,
    this.isRight,
    this.resourceAddress,
    this.pickUpName,
    this.returnName,
    this.address,
  });

  String get id => orderNo ?? '$createTime';

  factory NioServiceOrder.fromJson(Map<String, dynamic> j) => NioServiceOrder(
        orderType: (j['orderType'] ?? j['order_type'] ?? '').toString(),
        orderName: j['orderName']?.toString(),
        createTime: (j['createTime'] as num?)?.toInt() ?? 0,
        orderStatus: j['orderStatus']?.toString(),
        orderStatusName: j['orderStatusName']?.toString(),
        orderNo: j['orderNo']?.toString(),
        vinCode: j['vinCode']?.toString(),
        vehicleId: j['vehicleId']?.toString(),
        paymentStatus: j['paymentStatus']?.toString(),
        oipStatus: (j['oipStatus'] as num?)?.toInt(),
        priceCash: j['priceCash']?.toString(),
        payDesc: j['payDesc']?.toString(),
        isRight: j['isRight'] is bool ? j['isRight'] as bool : null,
        resourceAddress: j['resourceAddress']?.toString(),
        pickUpName: j['pickUpName']?.toString(),
        returnName: j['returnName']?.toString(),
        address: j['address']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'orderType': orderType, 'orderName': orderName, 'createTime': createTime,
        'orderStatus': orderStatus, 'orderStatusName': orderStatusName,
        'orderNo': orderNo, 'vinCode': vinCode, 'vehicleId': vehicleId,
        'paymentStatus': paymentStatus, 'oipStatus': oipStatus,
        'priceCash': priceCash, 'payDesc': payDesc, 'isRight': isRight,
        'resourceAddress': resourceAddress, 'pickUpName': pickUpName,
        'returnName': returnName, 'address': address,
      };
}

/// 类型统计
class NioTypeStat {
  final String type;
  final String label;
  final int count;
  final double spent;
  const NioTypeStat({required this.type, required this.label, required this.count, required this.spent});
}

/// 换电站排行
class NioStationStat {
  final String name;
  final int count;
  final double spent;
  const NioStationStat({required this.name, required this.count, required this.spent});
}

/// 月度统计
class NioMonthlyStat {
  final String monthKey; // "2024-08"
  final String label;
  final int swapCount;
  final double swapSpent;
  final int totalOrders;
  final double totalSpent;
  const NioMonthlyStat({
    required this.monthKey, required this.label, required this.swapCount,
    required this.swapSpent, required this.totalOrders, required this.totalSpent,
  });
}

/// 服务订单汇总
class NioServiceSummary {
  final int total;
  final List<NioTypeStat> byType;
  final int swapCompleted;
  final int swapCancelled;
  final double swapSpent;
  final double swapAvgSpent;
  final int upgradeCount;
  final int upgradeCompleted;
  final int upgradeCancelled;
  final double upgradeSpent;
  final double upgradeAvgSpent;
  final int upgradeDayCount;
  final int upgradeMonthCount;
  final int? lastOrderTime;
  final List<NioStationStat> topSwapStations;
  final List<NioMonthlyStat> monthlyStats;
  final List<NioServiceOrder> orders;

  const NioServiceSummary({
    required this.total,
    required this.byType,
    required this.swapCompleted,
    required this.swapCancelled,
    required this.swapSpent,
    required this.swapAvgSpent,
    required this.upgradeCount,
    required this.upgradeCompleted,
    required this.upgradeCancelled,
    required this.upgradeSpent,
    required this.upgradeAvgSpent,
    required this.upgradeDayCount,
    required this.upgradeMonthCount,
    required this.lastOrderTime,
    required this.topSwapStations,
    required this.monthlyStats,
    required this.orders,
  });
}

/// 签到数据
class NioCheckinData {
  final bool checkedIn;
  final int continuousDays;
  final int? serverTime;
  const NioCheckinData({required this.checkedIn, required this.continuousDays, this.serverTime});
}

/// 抓包请求运行日志
class NioFetchLogEntry {
  final String id;
  final String category;
  final String level;
  final String message;
  final String? detail;
  final int timestampMs;
  final String? requestURL;
  final String? requestMethod;
  final String? responsePreview;
  final int? statusCode;

  NioFetchLogEntry({
    String? id,
    required this.category,
    required this.level,
    required this.message,
    this.detail,
    required this.timestampMs,
    this.requestURL,
    this.requestMethod,
    this.responsePreview,
    this.statusCode,
  }) : id = id ?? DateTime.now().microsecondsSinceEpoch.toString();

  Map<String, dynamic> toJson() => {
        'id': id, 'category': category, 'level': level, 'message': message,
        'detail': detail, 'timestamp_ms': timestampMs, 'url': requestURL,
        'method': requestMethod, 'preview': responsePreview, 'status': statusCode,
      };

  factory NioFetchLogEntry.fromJson(Map<String, dynamic> j) => NioFetchLogEntry(
        id: j['id']?.toString(),
        category: j['category'] ?? 'info',
        level: j['level'] ?? 'info',
        message: j['message'] ?? '',
        detail: j['detail']?.toString(),
        timestampMs: (j['timestamp_ms'] as num?)?.toInt() ?? 0,
        requestURL: j['url']?.toString(),
        requestMethod: j['method']?.toString(),
        responsePreview: j['preview']?.toString(),
        statusCode: (j['status'] as num?)?.toInt(),
      );
}

/// 维保耗材追踪
class NioConsumableItem {
  final String name;
  final IconData icon;
  final double intervalKm;
  final int intervalMonths;
  final double remainingKm;
  final int remainingDays;
  final double healthPercentage;
  final String statusDesc;
  final bool isUrgent;

  const NioConsumableItem({
    required this.name, required this.icon, required this.intervalKm,
    required this.intervalMonths, required this.remainingKm,
    required this.remainingDays, required this.healthPercentage,
    required this.statusDesc, required this.isUrgent,
  });
}

class NioMaintenanceReport {
  final int totalCount;
  final double totalSpent;
  final String lastServiceDate;
  final String lastServiceStation;
  final double nextServiceKm;
  final List<NioConsumableItem> items;
  final int overallHealthScore;

  const NioMaintenanceReport({
    required this.totalCount, required this.totalSpent,
    required this.lastServiceDate, required this.lastServiceStation,
    required this.nextServiceKm, required this.items,
    required this.overallHealthScore,
  });
}
