// 主题令牌（自 iOS 版 WheaterAttributes.swift 逐字移植 · 6 浅 + 4 深）
// 字段与 iOS 端一一对应，色值为 hex 字符串。

import 'package:flutter/material.dart';

class AnimeThemeToken {
  final String backgroundPrimary;
  final String backgroundSecondary;
  final String accentColor;
  final String glowColor;
  final String warmAccent;
  final String gradientStart;
  final String gradientEnd;
  final String cardBackground;
  final String cardBorder;
  final String textPrimary;
  final String textSecondary;
  final bool isDark;

  const AnimeThemeToken({
    required this.backgroundPrimary,
    required this.backgroundSecondary,
    required this.accentColor,
    required this.glowColor,
    required this.warmAccent,
    required this.gradientStart,
    required this.gradientEnd,
    required this.cardBackground,
    required this.cardBorder,
    required this.textPrimary,
    required this.textSecondary,
    required this.isDark,
  });

  // ── 奶甜系（浅色粉紫蓝橘）────────────────────────────
  static const strawberryShake = AnimeThemeToken(
    backgroundPrimary: 'FFF4F1', backgroundSecondary: 'FFE9E4',
    accentColor: 'FF6FA5', glowColor: 'B9A6FF', warmAccent: 'FFC94D',
    gradientStart: 'FF8FBB', gradientEnd: 'A78BFF',
    cardBackground: 'FFFFFF', cardBorder: 'FFE0D9',
    textPrimary: '4A2E3A', textSecondary: '8C5F72', isDark: false,
  );

  static const taroBoba = AnimeThemeToken(
    backgroundPrimary: 'F4F0FB', backgroundSecondary: 'EAE3F7',
    accentColor: '9F6FE8', glowColor: 'FF9ED4', warmAccent: 'FFC48A',
    gradientStart: 'B18CF7', gradientEnd: 'FF9ED4',
    cardBackground: 'FFFFFF', cardBorder: 'E2DAF2',
    textPrimary: '3A2E4D', textSecondary: '7A6B95', isDark: false,
  );

  static const cloudGummy = AnimeThemeToken(
    backgroundPrimary: 'F0F6FF', backgroundSecondary: 'E2EDFB',
    accentColor: '5FA8FF', glowColor: 'FFA9D4', warmAccent: 'FFD37A',
    gradientStart: '7DB9FF', gradientEnd: 'FFAFD8',
    cardBackground: 'FFFFFF', cardBorder: 'DAE7F5',
    textPrimary: '2E3D52', textSecondary: '64798F', isDark: false,
  );

  static const peachOolong = AnimeThemeToken(
    backgroundPrimary: 'FFF6EC', backgroundSecondary: 'FFEAD6',
    accentColor: 'FF8A5C', glowColor: 'FFC25E', warmAccent: 'FFB84D',
    gradientStart: 'FF9A66', gradientEnd: 'FFB84D',
    cardBackground: 'FFFFFF', cardBorder: 'F8E3CE',
    textPrimary: '4D3526', textSecondary: '96755E', isDark: false,
  );

  // ── 清新系（浅色绿黄）────────────────────────────────
  static const mintMilk = AnimeThemeToken(
    backgroundPrimary: 'EFFAF2', backgroundSecondary: 'DEF2E6',
    accentColor: '2FB37C', glowColor: '6FD8BE', warmAccent: 'FFC48A',
    gradientStart: '52C98E', gradientEnd: '9FE8B8',
    cardBackground: 'FFFFFF', cardBorder: 'D5EBDD',
    textPrimary: '263D2F', textSecondary: '5F7F6C', isDark: false,
  );

  static const lemonSoda = AnimeThemeToken(
    backgroundPrimary: 'FFFCEB', backgroundSecondary: 'FFF5CC',
    accentColor: 'F5A623', glowColor: 'FFD34D', warmAccent: 'FF9D76',
    gradientStart: 'FFCC4D', gradientEnd: 'FFE38A',
    cardBackground: 'FFFFFF', cardBorder: 'F3EAC4',
    textPrimary: '4A3A1E', textSecondary: '94805A', isDark: false,
  );

  // ── 星夜系（深色 · 文字全部高对比提亮）──────────────
  static const strawberryNocturne = AnimeThemeToken(
    backgroundPrimary: '1F1219', backgroundSecondary: '2A1822',
    accentColor: 'FF7FA8', glowColor: 'D9A0FF', warmAccent: 'FFC94D',
    gradientStart: 'FF7FA8', gradientEnd: 'C77DFF',
    cardBackground: '2B1A24', cardBorder: '4A2A3D',
    textPrimary: 'FFF3F7', textSecondary: 'F0C6D8', isDark: true,
  );

  static const taroPlanet = AnimeThemeToken(
    backgroundPrimary: '191227', backgroundSecondary: '241A38',
    accentColor: 'B577FF', glowColor: 'F08AD8', warmAccent: 'FFC48A',
    gradientStart: 'B577FF', gradientEnd: 'F08AD8',
    cardBackground: '231836', cardBorder: '41305E',
    textPrimary: 'F8F2FF', textSecondary: 'DFC9F5', isDark: true,
  );

  static const nebulaMarshmallow = AnimeThemeToken(
    backgroundPrimary: '121828', backgroundSecondary: '1A2338',
    accentColor: '6FB0FF', glowColor: 'C79BFF', warmAccent: 'FFC48A',
    gradientStart: '6FB0FF', gradientEnd: 'C79BFF',
    cardBackground: '1C2542', cardBorder: '33436B',
    textPrimary: 'F5F9FF', textSecondary: 'C6D6EF', isDark: true,
  );

  static const caramelPudding = AnimeThemeToken(
    backgroundPrimary: '1E1712', backgroundSecondary: '2A2117',
    accentColor: 'FFB05C', glowColor: 'FFD493', warmAccent: 'F0B45C',
    gradientStart: 'FFB05C', gradientEnd: 'E08B4A',
    cardBackground: '2C2216', cardBorder: '4C3A24',
    textPrimary: 'FFF6EA', textSecondary: 'EFD6B8', isDark: true,
  );

  static const defaultToken = strawberryShake;

  /// 旧版主题 rawValue → 新主题兼容映射（iOS 存档迁移用）
  static AnimeThemeToken? legacyAlias(String raw) {
    switch (raw) {
      case 'kawaiiLight': return strawberryShake;
      case 'kawaii': return strawberryNocturne;
      case 'healing': return mintMilk;
      case 'minimalLight': return cloudGummy;
      case 'minimalDark':
      case 'cyber':
      case 'makoto': return nebulaMarshmallow;
      default: return null;
    }
  }

  static AnimeThemeToken preset(String? raw) {
    switch (raw) {
      case 'strawberryShake': return strawberryShake;
      case 'taroBoba': return taroBoba;
      case 'cloudGummy': return cloudGummy;
      case 'peachOolong': return peachOolong;
      case 'mintMilk': return mintMilk;
      case 'lemonSoda': return lemonSoda;
      case 'strawberryNocturne': return strawberryNocturne;
      case 'taroPlanet': return taroPlanet;
      case 'nebulaMarshmallow': return nebulaMarshmallow;
      case 'caramelPudding': return caramelPudding;
      default: return legacyAlias(raw ?? '') ?? defaultToken;
    }
  }
}

// MARK: - 主题枚举（甜品软萌系 · 6 浅 + 4 深）

enum AnimeThemeCategory { sweet, fresh, nocturne }

extension AnimeThemeCategoryX on AnimeThemeCategory {
  String get displayName => switch (this) {
        AnimeThemeCategory.sweet => '奶甜',
        AnimeThemeCategory.fresh => '清新',
        AnimeThemeCategory.nocturne => '星夜',
      };

  IconData get icon => switch (this) {
        AnimeThemeCategory.sweet => Icons.favorite,
        AnimeThemeCategory.fresh => Icons.eco,
        AnimeThemeCategory.nocturne => Icons.nightlight_round,
      };
}

enum AnimeThemeStyle {
  strawberryShake, taroBoba, cloudGummy, peachOolong,
  mintMilk, lemonSoda,
  strawberryNocturne, taroPlanet, nebulaMarshmallow, caramelPudding,
}

extension AnimeThemeStyleX on AnimeThemeStyle {
  AnimeThemeCategory get category => switch (this) {
        AnimeThemeStyle.strawberryShake ||
        AnimeThemeStyle.taroBoba ||
        AnimeThemeStyle.cloudGummy ||
        AnimeThemeStyle.peachOolong => AnimeThemeCategory.sweet,
        AnimeThemeStyle.mintMilk ||
        AnimeThemeStyle.lemonSoda => AnimeThemeCategory.fresh,
        _ => AnimeThemeCategory.nocturne,
      };

  String get displayName => switch (this) {
        AnimeThemeStyle.strawberryShake => '草莓奶昔',
        AnimeThemeStyle.taroBoba => '香芋啵啵',
        AnimeThemeStyle.cloudGummy => '云朵软糖',
        AnimeThemeStyle.peachOolong => '蜜桃乌龙',
        AnimeThemeStyle.mintMilk => '薄荷奶绿',
        AnimeThemeStyle.lemonSoda => '柠檬汽水',
        AnimeThemeStyle.strawberryNocturne => '草莓夜曲',
        AnimeThemeStyle.taroPlanet => '芋泥星球',
        AnimeThemeStyle.nebulaMarshmallow => '星云棉花糖',
        AnimeThemeStyle.caramelPudding => '焦糖布丁',
      };

  IconData get themeIcon => switch (this) {
        AnimeThemeStyle.strawberryShake => Icons.favorite,
        AnimeThemeStyle.taroBoba => Icons.auto_awesome,
        AnimeThemeStyle.cloudGummy => Icons.cloud,
        AnimeThemeStyle.peachOolong => Icons.local_cafe,
        AnimeThemeStyle.mintMilk => Icons.eco,
        AnimeThemeStyle.lemonSoda => Icons.wb_sunny,
        AnimeThemeStyle.strawberryNocturne => Icons.nightlight_round,
        AnimeThemeStyle.taroPlanet => Icons.public,
        AnimeThemeStyle.nebulaMarshmallow => Icons.star,
        AnimeThemeStyle.caramelPudding => Icons.local_fire_department,
      };

  String get description => switch (this) {
        AnimeThemeStyle.strawberryShake => '奶油粉底 · 樱花粉主色，奶fufu甜度最高',
        AnimeThemeStyle.taroBoba => '芋泥紫主色 · 泡泡糖粉点缀，梦幻软糯',
        AnimeThemeStyle.cloudGummy => '云朵蓝主色 · 蜜桃粉点缀，清爽软萌',
        AnimeThemeStyle.peachOolong => '蜜桃橘粉 · 焦糖奶渐变，温暖元气',
        AnimeThemeStyle.mintMilk => '薄荷绿主色 · 奶绿渐变，清新治愈',
        AnimeThemeStyle.lemonSoda => '柠檬黄主色 · 奶黄渐变，活泼气泡',
        AnimeThemeStyle.strawberryNocturne => '莓果深夜 · 高对比莓粉文字，软萌不刺眼',
        AnimeThemeStyle.taroPlanet => '芋泥深空 · 亮芋紫文字，梦幻夜巡',
        AnimeThemeStyle.nebulaMarshmallow => '星云蓝紫 · 棉花糖亮字，夜空甜梦',
        AnimeThemeStyle.caramelPudding => '焦糖琥珀 · 奶油亮字，温柔暖夜',
      };

  (String, String) get previewColors {
    final t = AnimeThemeToken.preset(name);
    return (t.gradientStart, t.gradientEnd);
  }

  AnimeThemeToken get token => AnimeThemeToken.preset(name);
}

// MARK: - hex 工具

Color hexColor(String hex) {
  var h = hex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
  if (h.length == 3) {
    h = h.split('').map((c) => '$c$c').join();
  }
  final v = int.tryParse(h, radix: 16) ?? 0xFFFFFFFF;
  if (h.length == 8) {
    return Color(v & 0xFFFFFFFF);
  }
  return Color(0xFF000000 | (v & 0xFFFFFF));
}

// MARK: - 主题服务

class AnimeThemeService extends ChangeNotifier {
  AnimeThemeService._();
  static final AnimeThemeService shared = AnimeThemeService._();

  static const prefsKey = 'nio_app_anime_theme';

  AnimeThemeStyle _currentStyle = AnimeThemeStyle.strawberryShake;
  AnimeThemeStyle get currentStyle => _currentStyle;
  AnimeThemeToken get currentToken => _currentStyle.token;
  bool get isDark => currentToken.isDark;

  void load(String? saved) {
    _currentStyle = AnimeThemeStyle.values.firstWhere(
      (s) => s.name == saved,
      orElse: () => AnimeThemeStyle.strawberryShake,
    );
  }

  void setStyle(AnimeThemeStyle style) {
    _currentStyle = style;
    notifyListeners();
  }
}

// MARK: - 语义色画笔（视图层统一经由此处取色）

/// 全局主题画笔单例
final NIOThemePaint nioPaint = NIOThemePaint._();

class NIOThemePaint {
  NIOThemePaint._();

  AnimeThemeToken get token => AnimeThemeService.shared.currentToken;
  bool get isDark => token.isDark;

  Color get background => hexColor(token.backgroundPrimary);
  Color get backgroundSoft => hexColor(token.backgroundSecondary);
  Color get accent => hexColor(token.accentColor);
  Color get glow => hexColor(token.glowColor);
  Color get warm => hexColor(token.warmAccent);
  Color get gradientStart => hexColor(token.gradientStart);
  Color get gradientEnd => hexColor(token.gradientEnd);
  Color get cardBackground => hexColor(token.cardBackground);
  Color get cardBorder => hexColor(token.cardBorder);
  Color get text => hexColor(token.textPrimary);
  Color get textSoft => hexColor(token.textSecondary);

  Color withAlpha(Color c, double a) => c.withValues(alpha: a);

  /// 主题强调渐变（进度条 / 标题条统一走这套）
  LinearGradient get accentGradient => LinearGradient(
        colors: [gradientStart, gradientEnd],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  /// 极光三色级联渐变：大标题条、环形进度等主视觉华丽化
  LinearGradient get auroraGradient => LinearGradient(
        colors: [gradientStart, glow, gradientEnd],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  /// 卡片顶部虹彩光晕
  LinearGradient get cardSheen => LinearGradient(
        begin: Alignment.topCenter,
        end: const Alignment(0, 0.38),
        colors: [
          accent.withValues(alpha: 0.14),
          glow.withValues(alpha: 0.08),
          Colors.transparent,
        ],
      );

  /// 卡片 / 徽章弱填充
  Color get fill =>
      isDark ? Colors.white.withValues(alpha: 0.06) : Colors.white.withValues(alpha: 0.88);
  Color get chipFill =>
      isDark ? Colors.white.withValues(alpha: 0.08) : backgroundSoft;
  Color get fillStrong =>
      isDark ? Colors.white.withValues(alpha: 0.14) : Colors.white;
  Color get stroke =>
      isDark ? Colors.white.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.08);
  Color get well =>
      isDark ? Colors.black.withValues(alpha: 0.25) : backgroundSoft;
  Color get bar =>
      isDark ? Colors.black.withValues(alpha: 0.35) : Colors.black.withValues(alpha: 0.05);
  Color get onAccent => Colors.white;
}
