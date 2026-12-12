import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../state/focus_controller.dart';
import '../../state/user_store.dart';
import '../widgets/common.dart';
import '../widgets/state_views.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onStartFocus, required this.onOpenPlaces});
  final VoidCallback onStartFocus;
  final VoidCallback onOpenPlaces;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<UserStore>();
    final focus = context.watch<FocusController>();
    final t = Theme.of(context).textTheme;
    final p = store.profile;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const OfflineBanner(),
            Expanded(
              child: p == null
                  ? const LoadingView()
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                      children: [
                        Text('${greeting()},', style: t.bodyMedium),
                        Text(p.firstName, style: t.headlineLarge),
                        const SizedBox(height: 20),
                        if (focus.hasActiveSession) _resumeCard(context, onStartFocus, focus),
                        _goalCard(context, store),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: StatTile(
                                icon: Icons.local_fire_department_rounded,
                                value: '${p.currentStreak}',
                                label: 'Day streak',
                                color: const Color(0xFFFF7A59),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: StatTile(
                                icon: Icons.stars_rounded,
                                value: '${p.points}',
                                label: 'Points',
                                color: AppColors.accent,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: StatTile(
                                icon: Icons.check_circle_rounded,
                                value: '${store.todaysSessions.length}',
                                label: 'Sessions today',
                                color: AppColors.secondary,
                              ),
                            ),
                          ],
                        ),
                        const SectionTitle('Daily challenge'),
                        _challengeCard(context, store),
                        const SectionTitle('Need a change of scenery?'),
                        Panel(
                          onTap: onOpenPlaces,
                          child: Row(
                            children: [
                              const GradientIconBadge(icon: Icons.near_me_rounded),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Find a study spot nearby', style: t.titleMedium),
                                    Text('Libraries, study centres & cafés around you', style: t.bodySmall),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: focus.hasActiveSession
          ? null
          : FloatingActionButton.extended(
              onPressed: onStartFocus,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start focus', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
    );
  }

  Widget _resumeCard(BuildContext context, VoidCallback go, FocusController f) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Panel(
          gradient: AppColors.focusGradient,
          onTap: go,
          child: Row(
            children: [
              const Icon(Icons.timer_rounded, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Session in progress · ${formatClock(f.remainingSeconds)} left',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white),
            ],
          ),
        ),
      );

  Widget _goalCard(BuildContext context, UserStore store) {
    final t = Theme.of(context).textTheme;
    final goal = store.profile!.dailyGoalMinutes;
    final done = store.todaySeconds;
    return Panel(
      child: Row(
        children: [
          ProgressRing(
            progress: store.dailyGoalProgress,
            size: 96,
            stroke: 9,
            child: Text('${(store.dailyGoalProgress * 100).round()}%', style: t.titleMedium),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Daily goal', style: t.bodyMedium),
                Text(formatStudyTime(done), style: t.headlineSmall),
                Text('of ${formatStudyTime(goal * 60)}', style: t.bodySmall),
                const SizedBox(height: 4),
                InkWell(
                  onTap: () => _editGoal(context, store),
                  child: const Text('Change goal',
                      style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editGoal(BuildContext context, UserStore store) async {
    final current = store.profile!.dailyGoalMinutes;
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Daily study goal', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              for (final m in [30, 60, 90, 120, 180])
                ListTile(
                  title: Text(formatStudyTime(m * 60)),
                  trailing: m == current ? const Icon(Icons.check_rounded, color: AppColors.secondary) : null,
                  onTap: () => Navigator.pop(context, m),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && context.mounted) {
      try {
        await store.repo.updateDailyGoal(picked);
      } catch (e) {
        if (context.mounted) showSnack(context, e.toString(), error: true);
      }
    }
  }

  Widget _challengeCard(BuildContext context, UserStore store) {
    final t = Theme.of(context).textTheme;
    final c = store.challenge;
    final claimed = store.challengeClaimedToday;
    final progress = c.progress(store.todaysSessions);
    final done = claimed || progress >= c.target;
    return Panel(
      child: Row(
        children: [
          GradientIconBadge(
            icon: done ? Icons.check_rounded : c.icon,
            gradient: done ? AppColors.focusGradient : AppColors.rewardGradient,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.title, style: t.titleMedium),
                Text(c.description, style: t.bodySmall),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress / c.target,
                    minHeight: 6,
                    backgroundColor: AppColors.surfaceHigh,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Text(claimed ? 'Claimed' : '+${c.bonus}',
              style: t.titleMedium?.copyWith(color: AppColors.accent)),
        ],
      ),
    );
  }
}
