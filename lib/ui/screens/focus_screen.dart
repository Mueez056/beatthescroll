import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../state/focus_controller.dart';
import '../widgets/common.dart';
import '../widgets/state_views.dart';

class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key});

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  final _label = TextEditingController();
  bool _custom = false;
  final _customCtrl = TextEditingController();

  @override
  void dispose() {
    _label.dispose();
    _customCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = context.watch<FocusController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Focus')),
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: switch (f.phase) {
                FocusPhase.idle || FocusPhase.starting => _setup(context, f),
                FocusPhase.running || FocusPhase.paused => _running(context, f),
                FocusPhase.saving => const LoadingView(message: 'Verifying your session…'),
                FocusPhase.saveFailed => _saveFailed(f),
                FocusPhase.finished => _finished(context, f),
              },
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ setup
  Widget _setup(BuildContext context, FocusController f) {
    final t = Theme.of(context).textTheme;
    final starting = f.phase == FocusPhase.starting;
    return ListView(
      key: const ValueKey('setup'),
      padding: const EdgeInsets.all(20),
      children: [
        Text('How long do you want to focus?', style: t.titleLarge),
        const SizedBox(height: 4),
        Text('Pick a duration. Leaving the app pauses the timer.', style: t.bodyMedium),
        const SizedBox(height: 24),
        Center(
          child: ProgressRing(
            progress: 0,
            size: 220,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${f.plannedMinutes}', style: t.displayLarge?.copyWith(fontWeight: FontWeight.w800)),
                Text('minutes', style: t.bodyMedium),
              ],
            ),
          ),
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            for (final m in AppConfig.presetDurations)
              ChoiceChip(
                label: Text('$m min'),
                selected: !_custom && f.plannedMinutes == m,
                onSelected: (_) {
                  setState(() => _custom = false);
                  f.selectDuration(m);
                },
              ),
            ChoiceChip(
              label: const Text('Custom'),
              selected: _custom,
              onSelected: (_) => setState(() => _custom = true),
            ),
          ],
        ),
        if (_custom) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _customCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Minutes (${AppConfig.minSessionMinutes}–${AppConfig.maxSessionMinutes})',
              prefixIcon: const Icon(Icons.edit_rounded),
            ),
            onChanged: (v) {
              final n = int.tryParse(v);
              if (n != null) f.selectDuration(n);
            },
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _label,
          maxLength: 40,
          decoration: const InputDecoration(
            labelText: 'What are you studying? (optional)',
            prefixIcon: Icon(Icons.menu_book_rounded),
            counterText: '',
          ),
        ),
        if (f.error != null) ...[
          const SizedBox(height: 12),
          _Banner(text: f.error!.message, color: AppColors.danger, icon: Icons.error_outline_rounded),
        ],
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: starting ? null : () => f.start(label: _label.text),
          icon: starting
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.play_arrow_rounded),
          label: Text(starting ? 'Starting…' : 'Start focus session'),
        ),
        const SizedBox(height: 12),
        Text(
          'Earn ${f.plannedMinutes} points + bonuses for staying in the app.',
          style: t.bodySmall,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- running
  Widget _running(BuildContext context, FocusController f) {
    final t = Theme.of(context).textTheme;
    final paused = f.phase == FocusPhase.paused;
    return Padding(
      key: const ValueKey('running'),
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          if (f.notice != null)
            _Banner(text: f.notice!, color: AppColors.accent, icon: Icons.info_outline_rounded),
          const Spacer(),
          ProgressRing(
            progress: f.progress,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatClock(f.remainingSeconds),
                  style: t.displayLarge?.copyWith(fontWeight: FontWeight.w800, fontSize: 56),
                ),
                Text(paused ? 'Paused' : (f.label ?? 'Stay focused'), style: t.bodyMedium),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.shield_outlined, size: 16, color: AppColors.textMuted),
              const SizedBox(width: 6),
              Text(
                f.distractions == 0 ? 'Deep focus streak' : '${f.distractions} distraction${f.distractions == 1 ? '' : 's'}',
                style: t.bodySmall,
              ),
            ],
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _confirmGiveUp(context, f),
                  child: const Text('Give up'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: paused ? f.resume : f.pause,
                  icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                  label: Text(paused ? 'Resume' : 'Pause'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmGiveUp(BuildContext context, FocusController f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Give up this session?'),
        content: const Text('You won\'t earn points for an unfinished session.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep going')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Give up', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok == true) f.giveUp();
  }

  // -------------------------------------------------------------- save fail
  Widget _saveFailed(FocusController f) => MessageView(
        key: const ValueKey('failed'),
        icon: Icons.cloud_off_rounded,
        title: 'Session not saved yet',
        message: f.error?.message ?? 'We couldn\'t reach the server.',
        actionLabel: 'Retry',
        onAction: f.retrySave,
        secondaryLabel: 'Discard session',
        onSecondary: f.giveUp,
        color: AppColors.danger,
      );

  // --------------------------------------------------------------- finished
  Widget _finished(BuildContext context, FocusController f) {
    final t = Theme.of(context).textTheme;
    final r = f.reward;
    if (r == null) {
      return MessageView(
        key: const ValueKey('done-norew'),
        icon: Icons.info_outline_rounded,
        title: 'Session ended',
        message: f.error?.message ?? 'No points were awarded for this session.',
        actionLabel: 'Back',
        onAction: f.dismissResult,
        color: AppColors.accent,
      );
    }
    final score = f.distractions == 0 ? 100 : (100 - f.distractions * 15).clamp(10, 100);
    return ListView(
      key: const ValueKey('done'),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 12),
        const Center(child: GradientIconBadge(icon: Icons.emoji_events_rounded, size: 88, gradient: AppColors.rewardGradient)),
        const SizedBox(height: 20),
        Text('Session complete!', style: t.headlineMedium, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text('Focus score $score/100', style: t.bodyMedium, textAlign: TextAlign.center),
        const SizedBox(height: 24),
        Panel(
          child: Column(
            children: [
              _row(t, 'Session (${f.plannedMinutes} min)', '+${r.basePoints}'),
              _row(t, 'Completion bonus', '+${r.completionBonus}'),
              if (r.focusBonus > 0) _row(t, 'Deep focus bonus', '+${r.focusBonus}'),
              if (r.challengeBonus > 0) _row(t, 'Daily challenge', '+${r.challengeBonus}'),
              const Divider(height: 24),
              _row(t, 'Total points', '+${r.total}', bold: true),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Panel(
          child: Row(
            children: [
              const Icon(Icons.local_fire_department_rounded, color: Color(0xFFFF7A59)),
              const SizedBox(width: 12),
              Text('${r.newStreak}-day streak', style: t.titleMedium),
            ],
          ),
        ),
        for (final b in r.newBadges) ...[
          const SizedBox(height: 12),
          Panel(
            gradient: AppColors.rewardGradient,
            child: Row(
              children: [
                const Icon(Icons.workspace_premium_rounded, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Badge unlocked: $b',
                      style: t.titleMedium?.copyWith(color: Colors.white)),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton(onPressed: f.dismissResult, child: const Text('Continue')),
      ],
    );
  }

  Widget _row(TextTheme t, String l, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(l, style: bold ? t.titleMedium : t.bodyMedium)),
            Text(v,
                style: (bold ? t.titleLarge : t.titleMedium)?.copyWith(
                  color: bold ? AppColors.accent : AppColors.textPrimary,
                )),
          ],
        ),
      );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.color, required this.icon});
  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13.5))),
          ],
        ),
      );
}
