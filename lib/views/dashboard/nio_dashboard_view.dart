// 全景车况主看板（对应 iOS 版 IOSNIODashboardView）
// 8 大分类：概览 / 车辆详情 / 模式与外设 / 能量与能耗 / 轮胎与位置 / 趋势与轨迹 / 维保与记录 / 同步诊断

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/services/nio_service.dart';
import '../../core/services/nio_vehicle_lib.dart';
import '../../core/theme/anime_theme_token.dart';
import 'dash_cards_a.dart';
import 'dash_cards_b.dart';

class _Category {
  final String label;
  final IconData icon;
  const _Category(this.label, this.icon);
}

class NioDashboardView extends StatelessWidget {
  final NioService service;
  final VoidCallback onOpenConfig;
  final VoidCallback onRefresh;

  const NioDashboardView({
    super.key,
    required this.service,
    required this.onOpenConfig,
    required this.onRefresh,
  });

  static const _categories = [
    _Category('概览', Icons.dashboard),
    _Category('车辆详情', Icons.directions_car),
    _Category('模式与外设', Icons.tune),
    _Category('能量与能耗', Icons.battery_charging_full),
    _Category('轮胎与位置', Icons.tire_repair),
    _Category('趋势与轨迹', Icons.insights),
    _Category('维保与记录', Icons.receipt_long),
    _Category('同步诊断', Icons.bug_report),
  ];

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final isWide = MediaQuery.of(context).size.width >= 780;

    return DefaultTabController(
      length: _categories.length,
      child: Scaffold(
        backgroundColor: paint.background,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: paint.text,
          elevation: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('蔚来看板', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: paint.text)),
              Text(
                service.lastVehicleFetchMs != null
                    ? '更新于 ${NioVehicleLibDisplay.fmtTime(service.lastVehicleFetchMs!)}'
                    : '尚未拉取车况',
                style: TextStyle(fontSize: 11, color: paint.textSoft),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: Icon(Icons.settings, color: paint.text),
              tooltip: '配置凭证',
              onPressed: onOpenConfig,
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(44),
            child: Theme(
              data: Theme.of(context).copyWith(
                colorScheme: Theme.of(context).colorScheme.copyWith(
                      primary: paint.accent,
                      surface: paint.background,
                    ),
              ),
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicatorColor: paint.accent,
                labelColor: paint.accent,
                unselectedLabelColor: paint.textSoft,
                dividerColor: Colors.transparent,
                tabs: [
                  for (final c in _categories)
                    Tab(icon: Icon(c.icon, size: 16), text: c.label, iconMargin: EdgeInsets.zero, height: 44),
                ],
              ),
            ),
          ),
        ),
        body: Stack(
          children: [
            RefreshIndicator(
              color: paint.accent,
              backgroundColor: paint.cardBackground,
              onRefresh: () async => onRefresh(),
              child: TabBarView(
                children: [
                  _categoryCard(context, 0, isWide),
                  _categoryCard(context, 1, isWide),
                  _categoryCard(context, 2, isWide),
                  _categoryCard(context, 3, isWide),
                  _categoryCard(context, 4, isWide),
                  _categoryCard(context, 5, isWide),
                  _categoryCard(context, 6, isWide),
                  _categoryCard(context, 7, isWide),
                ],
              ),
            ),
            // 顶部横幅：错误 / 凭证失效 / 通知
            if (service.lastError != null || service.noticeText != null)
              Positioned(
                top: 8,
                left: 12,
                right: 12,
                child: _banner(context, service),
              ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          backgroundColor: paint.accent,
          foregroundColor: Colors.white,
          onPressed: onRefresh,
          child: service.isLoadingVehicle
              ? const SizedBox(
                  width: 20, height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.refresh),
        ),
      ),
    );
  }

  Widget _banner(BuildContext context, NioService service) {
    final paint = nioPaint;
    final hasError = service.lastError != null;
    final text = hasError ? service.lastError! : service.noticeText!;
    final kind = hasError ? NoticeKind.error : (service.noticeKind ?? NoticeKind.neutral);
    final color = switch (kind) {
      NoticeKind.success => const Color(0xFF2FB37C),
      NoticeKind.warn => const Color(0xFFF5A623),
      NoticeKind.error => const Color(0xFFE05555),
      NoticeKind.neutral => paint.accent,
    };
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(12),
      color: paint.cardBackground,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: hasError ? onOpenConfig : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(
                hasError ? Icons.error : Icons.info,
                size: 16,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(fontSize: 12, color: paint.text),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (hasError)
                Icon(Icons.chevron_right, size: 16, color: paint.textSoft),
            ],
          ),
        ),
      ),
    );
  }

  Widget _categoryCard(BuildContext context, int index, bool isWide) {
    final service = this.service;
    final status = service.vehicleData?.data?.status;

    final cards = <Widget>[];
    switch (index) {
      case 0: // 概览
        cards.addAll([
          BatteryCard(status: status),
          ChargingCard(status: status),
          DoorsCard(status: status, isCharging: NioVehicleLib.isRealCharging(status?.socStatus, status?.offcarModeStatus)),
        ]);
      case 1: // 车辆详情
        cards.addAll([
          ExteriorCard(status: status),
          SoftwareGpsCard(status: status),
          ConnectionCard(status: status),
        ]);
      case 2: // 模式与外设
        cards.addAll([
          ModesCard(status: status),
          PeripheralsCard(status: status),
          TemperatureCard(status: status),
        ]);
      case 3: // 能量与能耗
        cards.addAll([
          BatteryCard(status: status),
          ChargingCard(status: status),
          EnergyScoreCard(status: status),
        ]);
      case 4: // 轮胎与位置
        cards.addAll([
          TyreCard(status: status),
          SoftwareGpsCard(status: status),
        ]);
      case 5: // 趋势与轨迹
        cards.addAll([
          TrendCard(history: service.store.history),
          TrailCard(history: service.store.history),
          EnergyScoreCard(status: status),
        ]);
      case 6: // 维保与记录
        cards.addAll([
          CheckinCard(
            data: service.checkinData,
            onManual: () => service.fetchCheckin(force: true),
          ),
          MaintainCard(status: status),
          OrdersCard(summary: service.changeSummary, isLoading: service.isLoadingChange),
        ]);
      case 7: // 同步诊断
        cards.add(const DiagnosticsCard());
    }

    final usable = cards.where((c) => c is! SizedBox).toList();
    if (usable.isEmpty) {
      return _emptyState(context, index);
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      itemCount: (usable.length / (isWide ? 2 : 1)).ceil(),
      itemBuilder: (context, row) {
        final start = row * (isWide ? 2 : 1);
        final end = math.min(start + (isWide ? 2 : 1), usable.length);
        final rowCards = usable.sublist(start, end);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final card in rowCards)
              Expanded(child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: card,
              )),
          ],
        );
      },
    );
  }

  Widget _emptyState(BuildContext context, int index) {
    final paint = nioPaint;
    final configured = service.creds.isConfigured;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.directions_car_filled, size: 56, color: paint.glow.withValues(alpha: 0.6)),
            const SizedBox(height: 16),
            Text(
              configured ? '暂无车况数据' : '开始配置',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: paint.text),
            ),
            const SizedBox(height: 8),
            Text(
              configured
                  ? '下拉刷新或点击右下角按钮拉取车况'
                  : '先在设置页填入抓包凭证或动态签名参数',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: paint.textSoft),
            ),
            if (!configured) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: paint.accent),
                icon: const Icon(Icons.key, size: 16),
                label: const Text('前往配置'),
                onPressed: onOpenConfig,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// 时间格式化（独立避免循环引用）
class NioVehicleLibDisplay {
  static String fmtTime(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    final hh = d.hour.toString().padLeft(2, '0');
    final mi = d.minute.toString().padLeft(2, '0');
    return '$mm/$dd $hh:$mi';
  }
}
