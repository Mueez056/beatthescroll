import 'package:flutter/material.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';

/// Full-area message used for empty, error and permission states.
class MessageView extends StatelessWidget {
  const MessageView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryLabel,
    this.onSecondary,
    this.color = AppColors.primary,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final Color color;

  /// Maps a failure to the right icon, title and recovery action.
  factory MessageView.error(
    AppException error, {
    required VoidCallback onRetry,
    VoidCallback? onOpenLocationSettings,
    VoidCallback? onOpenAppSettings,
  }) {
    return switch (error.kind) {
      FailureKind.locationServiceDisabled => MessageView(
          icon: Icons.location_off_rounded,
          title: 'Location is off',
          message: error.message,
          actionLabel: 'Turn on location',
          onAction: onOpenLocationSettings,
          secondaryLabel: 'Try again',
          onSecondary: onRetry,
          color: AppColors.accent,
        ),
      FailureKind.locationDenied => MessageView(
          icon: Icons.share_location_rounded,
          title: 'Location permission needed',
          message: error.message,
          actionLabel: 'Allow location',
          onAction: onRetry,
          color: AppColors.accent,
        ),
      FailureKind.locationDeniedForever => MessageView(
          icon: Icons.lock_outline_rounded,
          title: 'Permission blocked',
          message: error.message,
          actionLabel: 'Open app settings',
          onAction: onOpenAppSettings,
          secondaryLabel: 'I\'ve enabled it',
          onSecondary: onRetry,
          color: AppColors.accent,
        ),
      FailureKind.network => MessageView(
          icon: Icons.wifi_off_rounded,
          title: 'You\'re offline',
          message: error.message,
          actionLabel: 'Retry',
          onAction: onRetry,
          color: AppColors.danger,
        ),
      _ => MessageView(
          icon: Icons.cloud_off_rounded,
          title: 'Something went wrong',
          message: error.message,
          actionLabel: 'Retry',
          onAction: onRetry,
          color: AppColors.danger,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 40, color: color),
            ),
            const SizedBox(height: 20),
            Text(title, style: t.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(message, style: t.bodyMedium, textAlign: TextAlign.center),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 24),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
            if (secondaryLabel != null && onSecondary != null) ...[
              const SizedBox(height: 8),
              TextButton(onPressed: onSecondary, child: Text(secondaryLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message});
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          if (message != null) ...[
            const SizedBox(height: 16),
            Text(message!, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ],
      ),
    );
  }
}

/// Skeleton placeholder rows shown while a list loads.
class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key, this.count = 6});
  final int count;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.35, end: 0.8).animate(_c),
      child: ListView.separated(
        padding: const EdgeInsets.all(20),
        physics: const NeverScrollableScrollPhysics(),
        itemCount: widget.count,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, _) => Container(
          height: 84,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
    );
  }
}

void showSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(
        children: [
          Icon(
            error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            color: error ? AppColors.danger : AppColors.secondary,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
        ],
      ),
    ));
}
