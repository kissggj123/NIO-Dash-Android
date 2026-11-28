// 看板卡片（下）：行驶泊车 / 车辆信息 / 连接 / 能耗评分 / 外设 / 维保 / 订单 / 趋势 / 诊断

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/models/nio_extra_models.dart';
import '../../core/models/nio_models.dart';
import '../../core/services/nio_analytics.dart';
import '../../core/services/nio_service.dart';
import '../../core/services/nio_vehicle_lib.dart';
import '../../core/theme/anime_theme_token.dart';
import 'dash_card_shell.dart';

/// 行驶与泊车卡
class ExteriorCard extends StatelessWidget {
  final NioVehicleStatus? status;
  const ExteriorCard({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final ext = status?.exteriorStatus;
    if (ext == null) return const SizedBox.shrink();

    return DashCardShell(
      title: '行驶与泊车',
      icon: Icons.speed,
      jsonProvider: () => ext.toJson(),
      child: Column(
        children: [
          InfoRow('车辆状态', NioVehicleLib.vehicleStateLabel(ext.vehicleState ?? 0),
              emphasize: true, valueColor: paint.accent),
          if (ext.speed != null && ext.speed! > 0)
            InfoRow('实时车速', '${ext.speed!.toStringAsFixed(0)} km/h', emphasize: true, valueColor: paint.accent),
          InfoRow('驾驶模式', NioVehicleLib.vehlModeLabel(ext.vehlMode ?? 0)),
          InfoRow('总里程', '${(ext.mileage ?? 0).toStringAsFixed(0)} km'),
        ],
      ),
    );
  }
}

/// 软件版本与 GPS 卡
class SoftwareGpsCard extends StatelessWidget {
  final NioVehicleStatus? status;
  const SoftwareGpsCard({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final fota = status?.fotaStatus;
    final pos = status?.positionStatus;
    final hasAny = fota?.currentVersion?.isNotEmpty == true ||
        (pos?.latitude != null && NioVehicleLib.isValidGPS(pos?.latitude ?? 0, pos?.longitude ?? 0));
    if (!hasAny) return const SizedBox.shrink();

    final fotaInfo = NioVehicleLib.parseFotaInfo(fota?.currentVersion);
    final validGps = pos != null && NioVehicleLib.isValidGPS(pos.latitude ?? 0, pos.longitude ?? 0);

    return DashCardShell(
      title: '软件版本与定位',
      icon: Icons.system_update,
      jsonProvider: () => {
        if (fota != null) 'fota_status': fota.toJson(),
        if (pos != null) 'position_status': pos.toJson(),
      },
      child: Column(
        children: [
          if (fotaInfo.shortVer.isNotEmpty)
            InfoRow('车机固件', fotaInfo.fullDisplay, emphasize: true, valueColor: paint.accent),
          if (validGps)
            InfoRow('定位', '${pos.latitude!.toStringAsFixed(5)}, ${pos.longitude!.toStringAsFixed(5)}'),
          if (validGps)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: paint.accent,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.map, size: 16),
                  label: const Text('高德地图查看停车位置'),
                  onPressed: () {
                    final (wLat, wLng) = NioVehicleLib.gcj02ToWgs84(pos.latitude!, pos.longitude!);
                    // ignore: unused_local_variable
                    final url = NioVehicleLib.mapsUrl(wLat, wLng);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('WGS-84: ${wLat.toStringAsFixed(5)}, ${wLng.toStringAsFixed(5)}')),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 连接与在线状态卡
class ConnectionCard extends StatelessWidget {
  final NioVehicleStatus? status;
  const ConnectionCard({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    final conn = status?.connectionStatus;
    if (conn == null) return const SizedBox.shrink();

    return DashCardShell(
      title: '连接与在线状态',
      icon: Icons.wifi,
      jsonProvider: () => conn.toJson(),
      child: Column(
        children: [
          InfoRow('车机在线', _yesNo(conn.connected)),
          InfoRow('CDC 连接', _yesNo(conn.cdcConnected)),
          InfoRow('ADC 连接', _yesNo(conn.adcConnected)),
        ],
      ),
    );
  }

  static String _yesNo(bool? v) {
    if (v == null) return '—';
    return v ? '在线 ✅' : '离线';
  }
}

/// 能耗评分卡（达成率 + 近期实测电耗）
class EnergyScoreCard extends StatelessWidget {
  final NioVehicleStatus? status;
  const EnergyScoreCard({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final soc = status?.socStatus;
    if (soc == null) return const SizedBox.shrink();
    final score = NioEfficiencyLib.computeScore(soc.remainingRange, soc.remainingActualRange);
    final service = NioService.shared;
    final measured = NioConsumptionLib.measuredConsumption(service.store.history, service.batteryCapacityKwh);
    if (score == null && measured == null) return const SizedBox.shrink();

    return DashCardShell(
      title: '能耗评分',
      subtitle: score != null ? score.grade : null,
      icon: Icons.auto_graph,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (score != null) ...[
            Row(
              children: [
                Icon(score.icon, color: paint.accent, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(score.title,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: paint.text)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(score.subtitle, style: TextStyle(fontSize: 12, color: paint.textSoft)),
            const SizedBox(height: 10),
            EnergyBar(value: score.achievementRate, labelRight: '达成率 ${score.achievementRate.toStringAsFixed(1)}%'),
            const SizedBox(height: 4),
            InfoRow('推算百公里电耗', '${score.estimatedKwhPer100Km.toStringAsFixed(1)} kWh/100km'),
          ],
          if (measured != null) ...[
            if (score != null) const SizedBox(height: 6),
            InfoRow('近期实测',
                '${measured.kwhPer100Km.toStringAsFixed(1)} kWh/100km · ${measured.segmentCount} 段 / ${measured.distanceKm.toStringAsFixed(0)} km',
                emphasize: true, valueColor: paint.accent),
          ] else if (score == null) ...[
            Text('推测电耗采集中（行驶 ≥20km 的纯行驶段自动测算）',
                style: TextStyle(fontSize: 12, color: paint.textSoft)),
          ],
        ],
      ),
    );
  }
}

/// 智能外设卡（12V 电瓶 / 冰箱 / 座椅加热 / 车灯）
class PeripheralsCard extends StatelessWidget {
  final NioVehicleStatus? status;
  const PeripheralsCard({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final rows = <Widget>[];

    // 12V 小电瓶
    final lv = status?.lvBattStatus;
    if (lv != null && lv.isNotEmpty) {
      final soc = NioJsonValue(lv['lv_batt_soc']).intValue;
      final volt = NioJsonValue(lv['lv_batt_volt']).doubleValue;
      if (soc != null || volt != null) {
        String health;
        if (volt == null) {
          health = '';
        } else if (volt >= 12.4) {
          health = '优良';
        } else if (volt >= 12.0) {
          health = '正常';
        } else {
          health = '偏低 ⚠️';
        }
        rows.add(InfoRow(
          '12V 电瓶',
          '${volt != null ? volt.toStringAsFixed(1) : "--"} V${soc != null ? " · $soc%" : ""} $health',
          emphasize: true,
          valueColor: volt != null && volt < 12.0 ? const Color(0xFFE07040) : paint.accent,
        ));
      }
    }

    // 车载冰箱
    final frdg = status?.frdgStatus;
    if (frdg != null && frdg.isNotEmpty) {
      final pwr = NioJsonValue(frdg['frdg_pwr_sts']).intValue ?? NioJsonValue(frdg['frdg_pwr']).intValue;
      final curT = NioJsonValue(frdg['frdg_cur_t']).doubleValue;
      final tarT = NioJsonValue(frdg['frdg_tar_t']).doubleValue;
      if (pwr != null || curT != null) {
        rows.add(InfoRow(
          '车载冰箱',
          pwr != null && pwr >= 1
              ? '运行中${curT != null ? " · ${curT.toStringAsFixed(1)}℃${tarT != null ? " → ${tarT.toStringAsFixed(1)}℃" : ""}" : ""}'
              : '关闭',
          valueColor: pwr != null && pwr >= 1 ? paint.accent : null,
        ));
      }
    }

    // 座椅加热
    final heating = status?.heatingStatus;
    if (heating != null && heating.isNotEmpty) {
      final seatKeys = [
        ('主驾加热', 'seat_heat_sts_fl', 'seat_heating_front_left'),
        ('副驾加热', 'seat_heat_sts_fr', 'seat_heating_front_right'),
        ('方向盘加热', 'str_wheel_heat_sts', 'steering_wheel_heat_status'),
      ];
      for (final (label, k1, k2) in seatKeys) {
        final v = NioJsonValue(heating[k1]).intValue ?? NioJsonValue(heating[k2]).intValue;
        if (v != null && v > 0) {
          rows.add(InfoRow(label, '${NioVehicleLib.heatLevelLabel(v)} 🔥', valueColor: paint.warm));
        }
      }
    }

    // 车外灯光
    final light = status?.lightStatus;
    if (light != null && light.isNotEmpty) {
      final lightRows = <(String, List<String>)>[
        ('近光灯', ['low_beam_status', 'low_beam_sts']),
        ('远光灯', ['high_beam_status', 'high_beam_sts']),
        ('示宽灯', ['position_lamp_status', 'side_lamp_sts']),
        ('双闪灯', ['hazard_lamp_status', 'double_flash_sts']),
      ];
      for (final (label, keys) in lightRows) {
        int? v;
        for (final k in keys) {
          v = NioJsonValue(light[k]).intValue;
          if (v != null) break;
        }
        if (v != null && v >= 1) {
          rows.add(InfoRow(label, '点亮 💡', valueColor: paint.warm));
        }
      }
    }

    if (rows.isEmpty) return const SizedBox.shrink();

    return DashCardShell(
      title: '智能外设',
      icon: Icons.devices_other,
      jsonProvider: () => {
        if (lv != null && lv.isNotEmpty) 'lv_batt_status': lv,
        if (frdg != null && frdg.isNotEmpty) 'frdg_status': frdg,
        if (heating != null && heating.isNotEmpty) 'heating_status': heating,
        if (light != null && light.isNotEmpty) 'light_status': light,
      },
      child: Column(children: rows),
    );
  }
}

/// 维保状态卡
class MaintainCard extends StatelessWidget {
  final NioVehicleStatus? status;
  const MaintainCard({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    final maint = status?.maintainStatus;
    if (maint == null) return const SizedBox.shrink();
    final list = maint.currentMaintenanceList;
    if ((list == null || list.isEmpty) && maint.maintainStatus == null) {
      return const SizedBox.shrink();
    }

    return DashCardShell(
      title: '维保状态',
      icon: Icons.build,
      jsonProvider: () => maint.toJson(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (maint.maintainStatus != null)
            InfoRow('维保状态', maint.maintainStatus == 0 ? '正常' : '提示 (code=${maint.maintainStatus})'),
          if (list != null)
            for (final item in list)
              if (item is Map<String, dynamic> && item['name'] != null)
                InfoRow(item['name'].toString(), item['is_health_check'] == true ? '健康检查项' : '保养项'),
        ],
      ),
    );
  }
}

/// 换电与财务大屏卡
class OrdersCard extends StatelessWidget {
  final NioServiceSummary? summary;
  final bool isLoading;
  const OrdersCard({super.key, this.summary, this.isLoading = false});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    if (summary == null || summary!.orders.isEmpty) {
      if (!isLoading) return const SizedBox.shrink();
    }

    return DashCardShell(
      title: '换电与服务足迹',
      subtitle: isLoading ? '拉取中…' : null,
      icon: Icons.receipt_long,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _bigStat(paint, '${summary?.swapCompleted ?? 0}', '累计换电'),
              _bigStat(paint, '${(summary?.swapSpent ?? 0).toStringAsFixed(0)}', '换电支出 ¥'),
              _bigStat(paint, '${summary?.total ?? 0}', '总订单'),
            ],
          ),
          if (summary?.topSwapStations.isNotEmpty ?? false) ...[
            const SizedBox(height: 10),
            SectionHeader('常用换电站 TOP${math.min(3, summary!.topSwapStations.length)}'),
            for (final st in summary!.topSwapStations.take(3))
              InfoRow(st.name.length > 14 ? '${st.name.substring(0, 14)}…' : st.name,
                  '${st.count} 次 · ¥${st.spent.toStringAsFixed(0)}'),
          ],
        ],
      ),
    );
  }

  Widget _bigStat(NIOThemePaint paint, String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: paint.text,
              height: 1.1,
            ),
          ),
          Text(label, style: TextStyle(fontSize: 11, color: paint.textSoft)),
        ],
      ),
    );
  }
}

/// 签到连击卡
class CheckinCard extends StatelessWidget {
  final NioCheckinData? data;
  final VoidCallback? onManual;
  const CheckinCard({super.key, this.data, this.onManual});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    if (data == null) return const SizedBox.shrink();

    return DashCardShell(
      title: '签到连击',
      icon: Icons.emoji_events,
      child: Row(
        children: [
          Icon(Icons.local_fire_department, size: 28, color: paint.warm),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '连续签到 ${data!.continuousDays} 天',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: paint.text),
              ),
              Text(
                data!.checkedIn ? '今日已签 ✅' : '今日未签',
                style: TextStyle(fontSize: 12, color: paint.textSoft),
              ),
            ],
          ),
          const Spacer(),
          if (!data!.checkedIn)
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: paint.accent),
              onPressed: onManual,
              child: const Text('签到'),
            ),
        ],
      ),
    );
  }
}

/// 每日里程趋势卡（柱状图）
class TrendCard extends StatelessWidget {
  final List<NioVehicleSnapshot> history;
  const TrendCard({super.key, required this.history});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final deltas = NioVehicleLib.computeDailyMileageDeltas(history);
    if (deltas.length < 2) return const SizedBox.shrink();
    final recent = deltas.length > 14 ? deltas.sublist(deltas.length - 14) : deltas;
    final maxDelta = recent.map((d) => d.delta).fold(0.0, (a, b) => a > b ? a : b);
    if (maxDelta <= 0) return const SizedBox.shrink();

    return DashCardShell(
      title: '每日里程趋势',
      subtitle: '近 ${recent.length} 天',
      icon: Icons.bar_chart,
      child: SizedBox(
        height: 120,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final d in recent)
              Expanded(
                child: Tooltip(
                  message: '${d.label} · ${d.delta.toStringAsFixed(1)} km',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(
                          height: math.max(3.0, d.delta / maxDelta * 100),
                          decoration: BoxDecoration(
                            gradient: nioPaint.accentGradient,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          d.label.substring(3),
                          style: TextStyle(fontSize: 8, color: paint.textSoft),
                          overflow: TextOverflow.clip,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 行驶轨迹按天统计卡
class TrailCard extends StatelessWidget {
  final List<NioVehicleSnapshot> history;
  const TrailCard({super.key, required this.history});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final paths = NioVehicleLib.buildDailyPaths(history);
    if (paths.isEmpty) return const SizedBox.shrink();

    return DashCardShell(
      title: '历史行驶轨迹',
      subtitle: '${paths.length} 天',
      icon: Icons.route,
      child: Column(
        children: [
          for (final p in paths.take(5))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(Icons.place, size: 14, color: paint.accent),
                  const SizedBox(width: 6),
                  Text(p.label, style: TextStyle(fontSize: 13, color: paint.text)),
                  const Spacer(),
                  Text(
                    '${p.distanceKm.toStringAsFixed(1)} km · ${p.points.length} 点',
                    style: TextStyle(fontSize: 12, color: paint.textSoft),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 同步诊断日志卡
class DiagnosticsCard extends StatelessWidget {
  const DiagnosticsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final service = NioService.shared;
    final logs = service.store.logs.reversed.take(30).toList();

    return DashCardShell(
      title: '同步诊断',
      subtitle: '${service.store.logs.length} 条',
      icon: Icons.bug_report,
      child: logs.isEmpty
          ? Text('暂无请求日志', style: TextStyle(fontSize: 12, color: paint.textSoft))
          : Column(
              children: [
                for (final log in logs)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          NioVehicleLib.fmtClock(log.timestampMs),
                          style: TextStyle(fontSize: 11, color: paint.textSoft, fontFamily: 'monospace'),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: log.level == 'error'
                                ? const Color(0x28FF6B35)
                                : paint.fill,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            log.category,
                            style: TextStyle(
                              fontSize: 9,
                              color: log.level == 'error'
                                  ? const Color(0xFFE07040)
                                  : paint.textSoft,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            log.message,
                            style: TextStyle(fontSize: 11, color: paint.text),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (log.statusCode != null)
                          Text(
                            '${log.statusCode}',
                            style: TextStyle(
                              fontSize: 10,
                              color: log.statusCode! < 300 ? paint.accent : const Color(0xFFE07040),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
