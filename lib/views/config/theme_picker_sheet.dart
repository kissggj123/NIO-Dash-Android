// 主题选择面板（奶甜 / 清新 / 星夜 三系 · 10 套主题）

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/anime_theme_token.dart';

class ThemePickerSheet extends StatelessWidget {
  const ThemePickerSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final service = AnimeThemeService.shared;
    final categories = AnimeThemeCategory.values;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: nioPaint.stroke,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '选择主题',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: nioPaint.text),
            ),
            const SizedBox(height: 12),
            for (final category in categories) ...[
              Row(
                children: [
                  Icon(category.icon, size: 14, color: nioPaint.accent),
                  const SizedBox(width: 6),
                  Text(category.displayName + '系',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: nioPaint.textSoft)),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final style in AnimeThemeStyle.values.where((s) => s.category == category))
                    _ThemeCard(style: style, selected: service.currentStyle == style),
                ],
              ),
              const SizedBox(height: 14),
            ],
          ],
        ),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  final AnimeThemeStyle style;
  final bool selected;
  const _ThemeCard({required this.style, required this.selected});

  @override
  Widget build(BuildContext context) {
    final (start, end) = style.previewColors;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        AnimeThemeService.shared.setStyle(style);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(AnimeThemeService.prefsKey, style.name);
        if (context.mounted) Navigator.pop(context);
      },
      child: Container(
        width: 104,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? nioPaint.accent.withValues(alpha: 0.12) : nioPaint.fill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? nioPaint.accent : nioPaint.stroke,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 30,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [hexColor(start), hexColor(end)],
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Icon(style.themeIcon, size: 16, color: Colors.white),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              style.displayName,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: selected ? nioPaint.accent : nioPaint.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
