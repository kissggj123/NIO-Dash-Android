// 能耗评分 / SOC 差值实测电耗 / 维保追踪 / 订单解析
// （自 iOS 版 NIOEfficiencyLib + NIOConsumptionLib + NIOMaintenanceTracker + NIOOrderLib 移植）

import 'package:flutter/material.dart' show IconData, Icons;

import '../models/nio_extra_models.dart';
import '../models/nio_models.dart';
import 'nio_vehicle_lib.dart';

// MARK: - 能耗达成率与百公里电耗评分

class EfficiencyScore {
  final double achievementRate;
  final String grade;
  final String title;
  final String subtitle;
  final IconData icon;
  final double estimatedKwhPer100Km;

  const EfficiencyScore({
    required this.achievementRate,
    required this.grade,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.estimatedKwhPer100Km,
  });
}

class NioEfficiencyLib {
  static EfficiencyScore? computeScore(
      double? nominalRange, double? actualRange, {double batteryCapacityKwh = 75.0}) {
    if (nominalRange == null || nominalRange <= 0) return null;
    final act = (actualRange != null && actualRange > 0)
        ? actualRange
        : NioVehicleLib.cltcToEstimatedRange(nominalRange).toDouble();
    final rate = (act / nominalRange * 100.0).clamp(10.0, 150.0);
    final kwh100 = ((16.5 / (rate / 100.0)) * 10).roundToDouble() / 10;

    if (rate >= 90.0) {
      return EfficiencyScore(
        achievementRate: rate, grade: 'S 级',
        title: '黄金脚法 · 超强续航 ✨',
        subtitle: '百公里电耗极低，动能回收与匀速巡航大师',
        icon: Icons.emoji_events, estimatedKwhPer100Km: kwh100,
      );
    } else if (rate >= 80.0) {
      return EfficiencyScore(
        achievementRate: rate, grade: 'A 级',
        title: '节能先锋 · 高效巡航 🍃',
        subtitle: '日常驾驶平顺，电能利用效率优异',
        icon: Icons.eco, estimatedKwhPer100Km: kwh100,
      );
    } else if (rate >= 70.0) {
      return EfficiencyScore(
        achievementRate: rate, grade: 'B 级',
        title: '从容自若 · 标准表现 🚗',
        subtitle: '兼顾舒适与电耗，符合城市综合工况',
        icon: Icons.directions_car, estimatedKwhPer100Km: kwh100,
      );
    } else {
      return EfficiencyScore(
        achievementRate: rate, grade: 'C 级',
        title: '澎湃驾趣 · 动力优先 🔥',
        subtitle: '加速强劲热血，追求极致驾驶快感',
        icon: Icons.local_fire_department, estimatedKwhPer100Km: kwh100,
      );
    }
  }

  /// 续航达成率推算（实际估算 / 标准续航，返回如 79.5 表示 79.5%）
  static double? rangeAchievementRatio(double? actual, double? standard) {
    if (standard == null || standard <= 0) return null;
    if (actual != null && actual > 0) return actual / standard * 100.0;
    final estimated = NioVehicleLib.cltcToEstimatedRange(standard).toDouble();
    return estimated / standard * 100.0;
  }
}

// MARK: - SOC 差值实测电耗

class MeasuredConsumption {
  final double kwhPer100Km;
  final double distanceKm;
  final int segmentCount;
  final DateTime? lastSegmentTime;
  const MeasuredConsumption({
    required this.kwhPer100Km,
    required this.distanceKm,
    required this.segmentCount,
    this.lastSegmentTime,
  });
}

class ConsumptionSegment {
  final double kwhPer100Km;
  final double distanceKm;
  final DateTime endTime;
  const ConsumptionSegment({required this.kwhPer100Km, required this.distanceKm, required this.endTime});
}

class NioConsumptionLib {
  /// 单段最小里程：低于此值 SOC 采样精度误差过大
  static const minSegmentDistanceKm = 20.0;
  /// 单段最大里程：超出视为跨天长途，中间大概率有采样盲区
  static const maxSegmentDistanceKm = 600.0;
  /// 单段最长时长
  static const maxSegmentDurationMs = 24 * 3600 * 1000;
  /// 段内 SOC 上升容忍度：超过即判定中间发生过充电/换电，整段作废
  static const socRiseTolerance = 1.5;
  /// 实测电耗合理区间，区间外视为采样噪声直接丢弃
  static final plausibleRange = Range<double>(8.0, 45.0);
  /// 参与均值的最近段数上限
  static const maxSegments = 10;
  static int get segmentTarget => maxSegments;

  static List<ConsumptionSegment> segments(List<NioVehicleSnapshot> history, double batteryCapacityKwh) {
    if (batteryCapacityKwh <= 0) return [];
    final valid = history
        .where((s) => s.ts > 0 && s.soc > 0 && s.mileage > 0)
        .toList()
      ..sort((a, b) => a.ts.compareTo(b.ts));
    if (valid.length < 2) return [];

    final result = <ConsumptionSegment>[];
    var anchorIndex = 0;
    for (var index = 1; index < valid.length; index++) {
      final snap = valid[index];
      final anchor = valid[anchorIndex];
      final distance = snap.mileage - anchor.mileage;
      if (distance < minSegmentDistanceKm) {
        // 车没动但 SOC 明显下降（驻车空调/哨兵等静态耗电）：前移锚点，不计入行驶电耗
        if (distance < 0.5 && snap.soc < anchor.soc - socRiseTolerance) {
          anchorIndex = index;
        }
        continue;
      }
      // 段内任何 SOC 回升都说明中途充过电，这段不纯净
      var interiorRises = false;
      for (var i = anchorIndex + 1; i < index; i++) {
        if (valid[i].soc > anchor.soc + socRiseTolerance) {
          interiorRises = true;
          break;
        }
      }
      if (interiorRises || !(snap.soc < anchor.soc - socRiseTolerance)) {
        anchorIndex = index;
        continue;
      }
      final duration = snap.ts - anchor.ts;
      if (duration <= 0 || duration > maxSegmentDurationMs || distance > maxSegmentDistanceKm) {
        anchorIndex = index;
        continue;
      }
      final energyKwh = (anchor.soc - snap.soc) / 100.0 * batteryCapacityKwh;
      final consumption = energyKwh / (distance / 100.0);
      if (consumption >= plausibleRange.start && consumption <= plausibleRange.end) {
        result.add(ConsumptionSegment(
          kwhPer100Km: consumption,
          distanceKm: distance,
          endTime: DateTime.fromMillisecondsSinceEpoch(snap.ts),
        ));
      }
      anchorIndex = index;
    }
    return result;
  }

  /// 近期有效段按里程加权平均；无有效段返回 null
  static MeasuredConsumption? measuredConsumption(List<NioVehicleSnapshot> history, double batteryCapacityKwh) {
    final all = segments(history, batteryCapacityKwh);
    final segs = all.length > maxSegments ? all.sublist(all.length - maxSegments) : all;
    final totalDistance = segs.fold(0.0, (s, x) => s + x.distanceKm);
    if (segs.isEmpty || totalDistance <= 0) return null;
    final totalEnergy = segs.fold(0.0, (s, x) => s + x.kwhPer100Km * x.distanceKm / 100.0);
    return MeasuredConsumption(
      kwhPer100Km: (totalEnergy / totalDistance * 1000).roundToDouble() / 10.0,
      distanceKm: (totalDistance * 10).roundToDouble() / 10.0,
      segmentCount: segs.length,
      lastSegmentTime: segs.last.endTime,
    );
  }

  /// 当前累计的有效行驶段数（不截断），供"推测电耗采集中"进度展示
  static int validSegmentCount(List<NioVehicleSnapshot> history, double batteryCapacityKwh) =>
      segments(history, batteryCapacityKwh).length;
}

class Range<T> {
  final T start;
  final T end;
  const Range(this.start, this.end);
}

// MARK: - 维保周期与耗材寿命追踪

class NioMaintenanceTracker {
  static NioMaintenanceReport generateReport(double currentMileage, List<NioServiceOrder> orders) {
    final maintOrders = orders
        .where((o) => o.orderType == 'nsom_so_maintenance')
        .toList()
      ..sort((a, b) => b.createTime.compareTo(a.createTime));
    final completed = maintOrders.where(NioOrderLib.isCompletedOrder).toList();
    final totalSpent = completed.fold(0.0, (s, o) => s + NioOrderLib.orderSpentAmount(o));

    final lastOrder = completed.isEmpty ? null : completed.first;
    final lastDate = lastOrder != null ? NioOrderLib.fmtSwapDate(lastOrder.createTime) : '未记录';
    final lastStation = lastOrder?.resourceAddress ?? lastOrder?.address ?? '官方服务中心';

    final configs = <(String, IconData, double, int)>[
      ('空调滤清器 (CN95)', Icons.air, 10000, 12),
      ('轮胎动平衡与换位', Icons.album, 20000, 12),
      ('制动液 (刹车油)', Icons.local_gas_station, 40000, 24),
      ('整车冷却液 (防冻液)', Icons.ac_unit, 60000, 36),
      ('雨刮胶条与洗涤系统', Icons.shower, 15000, 12),
    ];

    final items = <NioConsumableItem>[];
    var totalHealth = 0.0;

    for (final cfg in configs) {
      final (name, icon, km, months) = cfg;
      final usedKm = currentMileage % km;
      final remainKm = (km - usedKm).clamp(0.0, km);
      final health = ((remainKm / km) * 100.0).clamp(0.0, 100.0);
      totalHealth += health;

      final isUrgent = health < 15.0;
      final status = health > 60.0
          ? '寿命充足 (${health.round()}%)'
          : health > 20.0
              ? '状态正常 (${health.round()}%)'
              : '建议近期检查保养 ⚠️';

      items.add(NioConsumableItem(
        name: name, icon: icon, intervalKm: km, intervalMonths: months,
        remainingKm: remainKm, remainingDays: (remainKm / 35.0).round(),
        healthPercentage: health, statusDesc: status, isUrgent: isUrgent,
      ));
    }

    final avgHealth = items.isEmpty ? 100 : (totalHealth / items.length).round();
    final nextKm = items.map((i) => i.remainingKm).fold(5000.0, (a, b) => a < b ? a : b);

    return NioMaintenanceReport(
      totalCount: completed.length, totalSpent: totalSpent,
      lastServiceDate: lastDate, lastServiceStation: lastStation,
      nextServiceKm: nextKm, items: items, overallHealthScore: avgHealth,
    );
  }
}

// MARK: - 订单解析

class NioOrderLib {
  static const typeLabels = <String, String>{
    'pe_shaman': '换电',
    'pe_shaman_change': '换电补价',
    'service_pe_discharge': '对外放电',
    'battery_flexible_upgrade': '电池灵活升级',
    'nsom_so_maintenance': '维保',
    'nsom_so_chauffeur': '代驾',
    'chauffeur_vehicle_delivery': '交付',
    'so_case_accident': '事故工单',
  };

  static String typeLabel(String type) => typeLabels[type] ?? type;

  static bool isCompletedOrder(NioServiceOrder o) {
    final s = (o.orderStatus ?? '').toLowerCase();
    final name = o.orderStatusName ?? '';
    return s == 'completed' || s == 'finished' || s == 'done' ||
        name.contains('完成') || name.contains('已支付') || name.contains('成功');
  }

  static bool isCancelledOrder(NioServiceOrder o) {
    final s = (o.orderStatus ?? '').toLowerCase();
    final name = o.orderStatusName ?? '';
    return s == 'cancelled' || s == 'canceled' || name.contains('取消');
  }

  static double orderSpentAmount(NioServiceOrder o) {
    final v = double.tryParse(o.priceCash ?? '');
    if (v != null) return v;
    return 0;
  }

  static String fmtSwapDate(int ms) {
    if (ms <= 0) return '—';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  /// 从订单接口响应中解析订单列表（兼容 resultData/data/data_list 多层包裹）
  static List<NioServiceOrder>? parseOrdersResponse(dynamic raw) {
    dynamic cur = raw;
    for (var depth = 0; depth < 5; depth++) {
      if (cur is Map<String, dynamic>) {
        final rd = cur['resultData'] ?? cur['result_data'] ?? cur['data'];
        if (rd is Map<String, dynamic>) {
          final list = rd['data'] ?? rd['data_list'] ?? rd['orders'] ?? rd['list'];
          if (list is List) {
            return list
                .whereType<Map<String, dynamic>>()
                .map(NioServiceOrder.fromJson)
                .toList();
          }
          cur = rd;
          continue;
        }
        if (rd is List) {
          return rd.whereType<Map<String, dynamic>>().map(NioServiceOrder.fromJson).toList();
        }
      }
      break;
    }
    return null;
  }

  /// 从订单列表生成汇总统计
  static NioServiceSummary buildSummary(List<NioServiceOrder> orders) {
    final byTypeMap = <String, (int, double)>{};
    var swapCompleted = 0, swapCancelled = 0;
    var swapSpent = 0.0;
    var upgradeCount = 0, upgradeCompleted = 0, upgradeCancelled = 0;
    var upgradeSpent = 0.0;
    final swapStations = <String, (int, double)>{};
    final monthMap = <String, (int, double, int, double)>{};
    int? lastOrderTime;

    for (final o in orders) {
      if (lastOrderTime == null || o.createTime > lastOrderTime) lastOrderTime = o.createTime;
      final spent = orderSpentAmount(o);
      final stat = byTypeMap[o.orderType] ?? (0, 0.0);
      byTypeMap[o.orderType] = (stat.$1 + 1, stat.$2 + spent);

      if (o.orderType == 'pe_shaman') {
        if (isCompletedOrder(o)) {
          swapCompleted++;
          swapSpent += spent;
          final station = o.resourceAddress ?? o.address ?? '未知站点';
          final ss = swapStations[station] ?? (0, 0.0);
          swapStations[station] = (ss.$1 + 1, ss.$2 + spent);
        } else if (isCancelledOrder(o)) {
          swapCancelled++;
        }
      }
      if (o.orderType == 'battery_flexible_upgrade') {
        upgradeCount++;
        if (isCompletedOrder(o)) {
          upgradeCompleted++;
          upgradeSpent += spent;
        } else if (isCancelledOrder(o)) {
          upgradeCancelled++;
        }
      }

      // 月度统计
      if (o.createTime > 0) {
        final d = DateTime.fromMillisecondsSinceEpoch(o.createTime);
        final monthKey = '${d.year}-${d.month.toString().padLeft(2, '0')}';
        final isSwap = o.orderType == 'pe_shaman' && isCompletedOrder(o);
        final ms = monthMap[monthKey] ?? (0, 0.0, 0, 0.0);
        monthMap[monthKey] = (
          ms.$1 + (isSwap ? 1 : 0),
          ms.$2 + (isSwap ? spent : 0),
          ms.$3 + 1,
          ms.$4 + spent,
        );
      }
    }

    final byType = byTypeMap.entries
        .map((e) => NioTypeStat(type: e.key, label: typeLabel(e.key), count: e.value.$1, spent: e.value.$2))
        .toList()
      ..sort((a, b) => b.count.compareTo(a.count));

    final topSwapStations = swapStations.entries
        .map((e) => NioStationStat(name: e.key, count: e.value.$1, spent: e.value.$2))
        .toList()
      ..sort((a, b) => b.count.compareTo(a.count));

    final monthlyStats = monthMap.entries
        .map((e) => NioMonthlyStat(
              monthKey: e.key,
              label: '${e.key.split('-')[0]} 年 ${int.parse(e.key.split('-')[1])} 月',
              swapCount: e.value.$1, swapSpent: e.value.$2,
              totalOrders: e.value.$3, totalSpent: e.value.$4,
            ))
        .toList()
      ..sort((a, b) => b.monthKey.compareTo(a.monthKey));

    final swapAvg = swapCompleted > 0 ? swapSpent / swapCompleted : 0.0;
    final upgradeAvg = upgradeCompleted > 0 ? upgradeSpent / upgradeCompleted : 0.0;

    return NioServiceSummary(
      total: orders.length,
      byType: byType,
      swapCompleted: swapCompleted,
      swapCancelled: swapCancelled,
      swapSpent: swapSpent,
      swapAvgSpent: swapAvg,
      upgradeCount: upgradeCount,
      upgradeCompleted: upgradeCompleted,
      upgradeCancelled: upgradeCancelled,
      upgradeSpent: upgradeSpent,
      upgradeAvgSpent: upgradeAvg,
      upgradeDayCount: 0,
      upgradeMonthCount: 0,
      lastOrderTime: lastOrderTime,
      topSwapStations: topSwapStations,
      monthlyStats: monthlyStats,
      orders: orders,
    );
  }
}

// MARK: - 签到解析

class NioCheckinLib {
  /// 兼容多层嵌套与多种字段名解析签到状态
  static NioCheckinData? parse(dynamic rawJson) {
    dynamic cur = rawJson;
    for (var depth = 0; depth < 4 && cur is Map<String, dynamic>; depth++) {
      final checked = _findBool(cur, ['checked_in', 'checked', 'has_checked', 'is_checked']);
      final days = _findInt(cur, ['continuous_days', 'continue_days', 'days', 'continuous_check_in_days']);
      if (checked != null || days != null) {
        return NioCheckinData(
          checkedIn: checked ?? false,
          continuousDays: days ?? 0,
          serverTime: NioParse.i(cur['server_time']),
        );
      }
      cur = cur['data'] ?? cur['result_data'] ?? cur['resultData'] ?? cur['result'];
    }
    return null;
  }

  static bool? _findBool(Map<String, dynamic> m, List<String> keys) {
    for (final k in keys) {
      final b = NioParse.b(m[k]) ?? (NioParse.i(m[k]) != null ? NioParse.i(m[k]) != 0 : null);
      if (b != null) return b;
    }
    return null;
  }

  static int? _findInt(Map<String, dynamic> m, List<String> keys) {
    for (final k in keys) {
      final v = NioParse.i(m[k]);
      if (v != null) return v;
    }
    return null;
  }
}
