import 'package:flutter/material.dart';

/// 与高保真原型保持一致的浅色户外配色
class AppColors {
  AppColors._();

  static const Color bg = Color(0xFFF3F6F1);
  static const Color card = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF1B2A22);
  static const Color sub = Color(0xFF7A8B80);
  static const Color faint = Color(0xFFA8B5AB);
  static const Color line = Color(0xFFE5EBE2);
  static const Color green = Color(0xFF276B4F);
  static const Color green2 = Color(0xFF3E8C68);
  static const Color greenLight = Color(0xFFE9F4EC);
  static const Color orange = Color(0xFFE2843C);
  static const Color orangeLight = Color(0xFFFFF1E2);
  static const Color red = Color(0xFFC85A4A);
  static const Color redLight = Color(0xFFFCECE9);
  static const Color gold = Color(0xFFF2A93B);
}

class AppTheme {
  AppTheme._();

  static ThemeData get light {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.green,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: AppColors.bg,
      fontFamily: null, // 使用系统中文字体（iOS: PingFang SC / Android: Noto Sans CJK）
    );
    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.ink,
        elevation: 0,
        centerTitle: false,
      ),
      // 卡片圆角统一由 AppTheme.cardDecoration 提供，
      // 不依赖 CardTheme / CardThemeData 在不同 Flutter 版本上的类型差异。
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.white,
        selectedItemColor: AppColors.green,
        unselectedItemColor: AppColors.faint,
        type: BottomNavigationBarType.fixed,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.ink,
        displayColor: AppColors.ink,
      ),
    );
  }

  static const Radius cardRadius = Radius.circular(18);
  static const EdgeInsets screenPadding =
      EdgeInsets.symmetric(horizontal: 18);

  static BoxDecoration get cardDecoration => BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF1F402D).withValues(alpha:0.07),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      );
}
