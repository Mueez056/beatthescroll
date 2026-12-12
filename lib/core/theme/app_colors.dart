import 'package:flutter/material.dart';

/// Central colour palette. A calm, low-stimulation dark palette was chosen on
/// purpose: the product is about *reducing* distraction, so the UI avoids
/// loud, saturated backgrounds and keeps colour for meaning (progress, points).
abstract final class AppColors {
  static const background = Color(0xFF0B0F1A);
  static const surface = Color(0xFF141A2A);
  static const surfaceHigh = Color(0xFF1C2338);
  static const outline = Color(0xFF2A3350);

  static const primary = Color(0xFF5B8CFF); // focus blue
  static const secondary = Color(0xFF2FD3A5); // growth mint
  static const accent = Color(0xFFFFB547); // points / rewards amber
  static const danger = Color(0xFFFF6B6B);

  static const textPrimary = Color(0xFFF2F5FF);
  static const textSecondary = Color(0xFF9AA4C2);
  static const textMuted = Color(0xFF6B7491);

  static const focusGradient = LinearGradient(
    colors: [primary, secondary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const rewardGradient = LinearGradient(
    colors: [Color(0xFFFFB547), Color(0xFFFF7A59)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
