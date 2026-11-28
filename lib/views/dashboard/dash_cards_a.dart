// 看板卡片（上）：电池 / 充电 / 车门车窗 / 胎压 / 座舱温度 / 特殊模式

import 'package:flutter/material.dart';

import '../../core/models/nio_models.dart';
import '../../core/services/nio_analytics.dart';
import '../../core/services/nio_vehicle_lib.dart';
import '../../core/theme/anime_theme_token.dart';
import 'dash_card_shell.dart';

/// 电池与续航卡
class BatteryCard extends StatelessWidget {
  final NioVehicleStatus? status;
  const BatteryCard({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final soc = status?.socStatus;
    if (soc == null) return const SizedBox.shrink();
    final socV = soc.soc ?? 0;
    final fullRangeKm = NioVehicleLib.fullChargeRangeKm(soc.remainingRange ?? 0, socV) ?? 0;
    final best = NioVehicleLib.bestRange(soc.remainingRange, soc.remainingActualRange);
    final achievement = NioEfficiencyLib.rangeAchievementRatio(
        soc.remainingActualRange, soc.remainingRange);

    return DashCardShell(
      title: '电池与续航',
      subtitle: NioVehicleLib.batteryPackLabel(fullRangeKm),
      icon: Icons.battery_charging_full,
      jsonProvider: () => soc.toJson(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                socV <= 0 ? '--' : (socV == socV.roundToDouble() ? '${socV.toInt()}' : socV.toStringAsFixed(1)),
                style: TextStyle(
                  fontSize: 42,
                  fontWeight: FontWeight.w800,
                  color: paint.text,
                  height: 1.0,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6),
                child: Text('%', style: TextStyle(fontSize: 18, color: paint.accent, fontWeight: FontWeight.bold)),
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (best != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text('${best.$1}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: paint.accent)),
                        Text(' km ${best.$2 ? "·实估" : ""}', style: TextStyle(fontSize: 11, color: paint.textSoft)),
                      ],
                    ),
                  Text('标准 ${(soc.remainingRange ?? 0).round()} km',
                      style: TextStyle(fontSize: 11, color: paint.textSoft)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          EnergyBar(
            value: socV,
            colors: socV <= 20
                ? [const Color(0xFFFF8A5C), const Color(0xFFFFC94D)]
                : null,
          ),
          const SizedBox(height: 8),
          InfoRow('总里程', '${(status?.exteriorStatus?.mileage ?? 0).toStringAsFixed(0)} km'),
          if (achievement != null)
            InfoRow('续航达成率', '${achievement.toStringAsFixed(1)}%'),
          InfoRow('满电 CLTC 推算', '$fullRangeKm km'),
        ],
      ),
    );
  }
}

/// 充电详情卡
class ChargingCard extends StatelessWidget {
  final NioVehicleStatus? status;
  const ChargingCard({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final soc = status?.socStatus;
    if (soc == null) return const SizedBox.shrink();
    final charging = NioVehicleLib.isRealCharging(soc, status?.offcarModeStatus);
    final stateText = NioVehicleLib.smartChargeStateDescription(soc, status?.offcarModeStatus);
    final powerW = soc.chargingPower ?? 0;
    final powerKw = powerW > 1000 ? powerW / 1000.0 : powerW;
    final etaText = NioVehicleLib.chargeRemainingTimeText(soc.estimateChargeEndTime);
    final limitSoc = NioVehicleLib.chargeLimitSoc(soc);

    return DashCardShell(
      title: '充电详情',
      subtitle: stateText,
      icon: Icons.bolt,
      jsonProvider: () => soc.toJson(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                charging ? Icons.bolt : Icons.power_off,
                size: 20,
                color: charging ? paint.accent : paint.textSoft,
              ),
              const SizedBox(width: 6),
              Text(
                charging ? '充电中' : stateText,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: charging ? paint.accent : paint.text,
                ),
              ),
              const Spacer(),
              StatusBadge(NioVehicleLib.chargerTypeLabel(soc.chargerType ?? 0),
                  color: paint.accent),
            ],
          ),
          const SizedBox(height: 10),
          InfoRow('充电功率', charging ? '${powerKw.toStringAsFixed(1)} kW' : '—',
              emphasize: charging, valueColor: charging ? paint.accent : null),
          InfoRow('充电电流', soc.chargerRealCurA != null ? '${soc.chargerRealCurA!.toStringAsFixed(1)} A' : '—'),
          InfoRow('充电电压', soc.chargerRealVolV != null ? '${soc.chargerRealVolV!.toStringAsFixed(0)} V' : '—'),
          InfoRow('目标限充', limitSoc != null ? '${limitSoc.toStringAsFixed(0)}%' : '—'),
          InfoRow('充满预估', etaText ?? '—'),
          if ((soc.v2lStatus ?? 0) == 1)
            InfoRow('对外放电', 'V2L 进行中 ⚡️', valueColor: paint.warm, emphasize: true),
        ],
      ),
    );
  }
}

/// 车门状态卡（动态解析实际存在的传感器部件）
class DoorsCard extends StatelessWidget {
  final NioVehicleStatus? status;
  final bool isCharging;
  const DoorsCard({super.key, this.status, this.isCharging = false});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final doors = status?.doorStatus;
    if (doors == null || doors.isEmpty) return const SizedBox.shrink();
    final items = NioVehicleLib.parseAvailableDoors(
      doors, status?.windowStatus, isCharging: isCharging,
    );

    return DashCardShell(
      title: '车门与部件状态',
      icon: Icons.directions_car,
      jsonProvider: () => doors,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final item in items)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: item.isClosed ? paint.fill : const Color(0x28FF6B35),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: item.isClosed ? paint.stroke : const Color(0x88FF8A5C),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    item.isClosed ? Icons.lock : Icons.warning_amber_rounded,
                    size: 13,
                    color: item.isClosed ? paint.accent : const Color(0xFFFF8A5C),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${item.title} ${item.isClosed ? item.closedLabel : item.openLabel}',
                    style: TextStyle(
                      fontSize: 12,
                      color: item.isClosed ? paint.text : const Color(0xFFE07040),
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

/// 车窗与天窗开度卡
class WindowCard extends StatelessWidget {
  final NioVehicleStatus? status;
  const WindowCard({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final win = status?.windowStatus;
    if (win == null || win.isEmpty) return const SizedBox.shrink();

    int? pos(List<String> keys) {
      for (final k in keys) {
        final v = NioJsonValue(win[k]).intValue;
        if (v != null) return v;
      }
      return null;
    }

    final items = <(String, int)>[
      ('左前车窗', pos(['win_posn_fl', 'win_front_left_posn']) ?? 0),
      ('右前车窗', pos(['win_posn_fr', 'win_front_right_posn']) ?? 0),
      ('左后车窗', pos(['win_posn_rl', 'win_rear_left_posn']) ?? 0),
      ('右后车窗', pos(['win_posn_rr', 'win_rear_right_posn']) ?? 0),
      ('全景天窗', pos(['sun_roof_posn', 'sunroof_posn']) ?? 0),
    ];

    return DashCardShell(
      title: '车窗与天窗开度',
      icon: Icons.window,
      jsonProvider: () => win,
      child: Column(
        children: [
          for (final (label, v) in items) ...[
            Row(
              children: [
                SizedBox(
                  width: 76,
                  child: Text(label, style: TextStyle(fontSize: 13, color: paint.textSoft)),
                ),
                Expanded(
                  child: EnergyBar(value: (v <= 4 ? (v - 1) * 33.3 : v.toDouble()).clamp(0, 100), height: 8),
                ),
                SizedBox(
                  width: 64,
                  child: Text(
                    NioVehicleLib.windowPosLabel(v),
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 12, color: paint.text),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          // 后视镜折叠
          if (NioJsonValue(win['mirror_fold_status']).intValue != null ||
              NioJsonValue(win['rearview_mirror_status']).intValue != null)
            InfoRow('后视镜', (NioJsonValue(win['mirror_fold_status'] ?? win['rearview_mirror_status']).intValue ?? 0) == 1 ? '已折叠' : '展开'),
        ],
      ),
    );
  }
}

/// 胎压胎温卡（4 轮宫格）
class TyreCard extends StatelessWidget {
  final NioVehicleStatus? status;
  const TyreCard({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final tyre = NioVehicleLib.extractTyreInfo(status);
    if (!tyre.hasData) return const SizedBox.shrink();

    Widget wheel(String label, TyreWheelInfo info) {
      final p = info.press ?? 0;
      final warn = p > 0 && (p < 2.2 || p > 3.0);
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: paint.fill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: warn ? const Color(0x88FF8A5C) : paint.stroke),
        ),
        child: Column(
          children: [
            Text(label, style: TextStyle(fontSize: 11, color: paint.textSoft)),
            const SizedBox(height: 4),
            Text(
              info.displayPress,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: warn ? const Color(0xFFE07040) : paint.text,
              ),
            ),
            if (info.displayTemp.isNotEmpty)
              Text(info.displayTemp, style: TextStyle(fontSize: 11, color: paint.textSoft)),
          ],
        ),
      );
    }

    return DashCardShell(
      title: '轮胎胎压与温度',
      subtitle: '冷车推荐 2.5 bar',
      icon: Icons.circle_outlined,
      jsonProvider: () => status?.tyreStatus,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: wheel('左前 FL', tyre.fl)),
              const SizedBox(width: 8),
              Expanded(child: wheel('右前 FR', tyre.fr)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: wheel('左后 RL', tyre.rl)),
              const SizedBox(width: 8),
              Expanded(child: wheel('右后 RR', tyre.rr)),
            ],
          ),
        ],
      ),
    );
  }
}

/// 座舱温度与空调卡
class TemperatureCard extends StatelessWidget {
  final NioVehicleStatus? status;
  const TemperatureCard({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final hvac = status?.hvacStatus;
    if (hvac == null) return const SizedBox.shrink();
    final inside = hvac.temperature;
    final outside = hvac.outsideTemperature;
    if (inside == null && outside == null) return const SizedBox.shrink();

    final rows = <Widget>[
      if (inside != null)
        InfoRow('车内温度', '${inside.toStringAsFixed(1)} ℃', emphasize: true, valueColor: paint.accent),
      if (outside != null)
        InfoRow('车外温度', '${outside.toStringAsFixed(1)} ℃'),
      if (hvac.airConditionerOn != null)
        InfoRow('空调', hvac.airConditionerOn! ? '运行中 ❄️' : '关闭'),
      if ((hvac.cbnHiTDrySts ?? 0) >= 1)
        InfoRow('高温干燥', '超强干燥进行中', valueColor: paint.warm, emphasize: true),
      if ((hvac.ccuMaxDefrstSts ?? 0) >= 1)
        InfoRow('极速除霜', '除霜进行中', valueColor: paint.warm, emphasize: true),
      if ((hvac.cbnOvrHtActSts ?? 0) >= 1)
        InfoRow('过热保护', '座舱过热保护开启', valueColor: paint.warm, emphasize: true),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();

    return DashCardShell(
      title: '座舱温度与空调',
      icon: Icons.thermostat,
      jsonProvider: () => hvac.toJson(),
      child: Column(children: rows),
    );
  }
}

/// 特殊模式卡（守卫 / 宠物 / 露营 / 离车不下电）
class ModesCard extends StatelessWidget {
  final NioVehicleStatus? status;
  const ModesCard({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    final offcar = status?.offcarModeStatus;
    if (offcar == null || offcar.isEmpty) return const SizedBox.shrink();

    bool active(List<String> keys) {
      for (final k in keys) {
        if (offcar[k] != null && NioVehicleLib.modeActive(offcar[k])) return true;
      }
      return false;
    }

    final rows = <Widget>[
      _modeRow('守卫模式', Icons.shield,
          active(['defender_mode_status', 'defender_mode']),
          warnCount: NioJsonValue(offcar['defender_mode_warn_count']).intValue ?? 0),
      _modeRow('宠物模式', Icons.pets, active(['pet_mode_status', 'pet_mode'])),
      _modeRow('露营模式', Icons.forest, active(['camping_mode_status', 'camping_mode', 'camp_mode_status'])),
      _modeRow('离车不下电', Icons.power, active(['power_hold_mode_status', 'power_hold_mode', 'offcar_power_hold'])),
      _modeRow('遥控泊车', Icons.radar, active(['rpa_status', 'rpa_active'])),
    ].where((w) => w is! SizedBox).toList();

    if (rows.isEmpty) return const SizedBox.shrink();

    return DashCardShell(
      title: '特殊驻车模式',
      icon: Icons.gpp_good,
      jsonProvider: () => offcar,
      child: Column(children: rows),
    );
  }

  Widget _modeRow(String label, IconData icon, bool isActive, {int warnCount = 0}) {
    final paint = nioPaint;
    if (!isActive) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: isActive ? paint.accent : paint.textSoft),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(fontSize: 13, color: paint.text)),
          const Spacer(),
          if (warnCount > 0)
            StatusBadge('告警 $warnCount 次', color: const Color(0xFFE07040), filled: true)
          else
            StatusBadge('进行中', color: paint.accent, filled: true),
        ],
      ),
    );
  }
}
