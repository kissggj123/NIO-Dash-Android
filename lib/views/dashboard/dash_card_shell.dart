// 统一卡片外壳与通用小组件（对应 iOS 版 NIODashCardShell）

import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/theme/anime_theme_token.dart';

/// 卡片外壳：极光三色标题条 + 顶部虹彩光晕 + { } JSON 检视按钮
class DashCardShell extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget child;
  final Map<String, dynamic>? Function()? jsonProvider;

  const DashCardShell({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    required this.child,
    this.jsonProvider,
  });

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    return Container(
      decoration: BoxDecoration(
        color: paint.cardBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: paint.cardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: paint.glow.withValues(alpha: 0.10),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 卡片标题条：极光渐变竖条 + 虹彩光晕
          DecoratedBox(
            decoration: BoxDecoration(gradient: nioPaint.cardSheen),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
              child: Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    gradient: nioPaint.auroraGradient,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                if (icon != null) ...[
                  Icon(icon, size: 16, color: paint.accent),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: paint.text,
                    ),
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: TextStyle(fontSize: 12, color: paint.textSoft),
                  ),
                if (jsonProvider != null)
                  IconButton(
                    icon: Text(
                      '{ }',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: paint.textSoft,
                      ),
                    ),
                    tooltip: '底层 JSON',
                    onPressed: () => _showJson(context),
                  ),
              ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: child,
          ),
        ],
      ),
    );
  }

  void _showJson(BuildContext context) {
    final json = jsonProvider?.call();
    if (json == null || json.isEmpty) return;
    const enc = JsonEncoder.withIndent('  ');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: nioPaint.cardBackground,
        title: Text('$title · 底层数据', style: TextStyle(color: nioPaint.text, fontSize: 16)),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(
              enc.convert(json),
              style: TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                color: nioPaint.textSoft,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}

/// 信息行：名称 + 值（可选徽章色）
class InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool emphasize;

  const InfoRow(this.label, this.value, {super.key, this.valueColor, this.emphasize = false});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: paint.textSoft),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: emphasize ? 14 : 13,
                fontWeight: emphasize ? FontWeight.bold : FontWeight.w500,
                color: valueColor ?? paint.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 动态能量条（0-100%）
class EnergyBar extends StatelessWidget {
  final double value; // 0-100
  final double height;
  final List<Color>? colors;
  final String? labelRight;

  const EnergyBar({super.key, required this.value, this.height = 10, this.colors, this.labelRight});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    final v = value.clamp(0.0, 100.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: height,
          decoration: BoxDecoration(
            color: paint.fill,
            borderRadius: BorderRadius.circular(height / 2),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(height / 2),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: v / 100.0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: colors != null
                      ? LinearGradient(colors: colors!)
                      : nioPaint.accentGradient,
                ),
              ),
            ),
          ),
        ),
        if (labelRight != null) ...[
          const SizedBox(height: 4),
          Text(labelRight!, style: TextStyle(fontSize: 11, color: paint.textSoft)),
        ],
      ],
    );
  }
}

/// 状态徽章
class StatusBadge extends StatelessWidget {
  final String text;
  final Color color;
  final bool filled;

  const StatusBadge(this.text, {super.key, required this.color, this.filled = false});

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: filled ? color.withValues(alpha: 0.18) : paint.fill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}

/// 区块小标题
class SectionHeader extends StatelessWidget {
  final String text;
  const SectionHeader(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: nioPaint.textSoft),
      ),
    );
  }
}
