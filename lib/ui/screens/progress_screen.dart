import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../../domain/gamification.dart';
import '../../state/user_store.dart';
import '../widgets/common.dart';
import '../widgets/state_views.dart';

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<UserStore>();
    final p = store.profile;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Progress'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => _signOut(context),
          ),
        ],
      ),
      body: p == null
          ? const LoadingView()
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                _levelCard(t, p.level, p.pointsIntoLevel, p.levelProgress, p.points),
                const SizedBox(height: 12),
                GridView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent: 112, // fixed height: never overflows on small phones
                  ),
                  children: [
                    StatTile(icon: Icons.timer_rounded, value: formatStudyTime(p.totalFocusSeconds), label: 'Total focus time', color: AppColors.primary),
                    StatTile(icon: Icons.check_circle_rounded, value: '${p.completedSessions}', label: 'Sessions completed', color: AppColors.secondary),
                    StatTile(icon: Icons.local_fire_department_rounded, value: '${p.currentStreak}', label: 'Current streak', color: const Color(0xFFFF7A59)),
                    StatTile(icon: Icons.emoji_events_rounded, value: '${p.longestStreak}', label: 'Best streak', color: AppColors.accent),
                  ],
                ),
                const SectionTitle('Last 7 days'),
                _weekChart(context, store),
                SectionTitle('Badges', trailing: Text(
                  '${allBadges.where((b) => b.unlocked(p)).length}/${allBadges.length}',
                  style: t.bodyMedium,
                )),
                GridView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent: 128,
                  ),
                  children: [for (final b in allBadges) _badge(t, b, b.unlocked(p))],
                ),
                const SectionTitle('Leaderboard'),
                _leaderboard(context, p.uid),
                const SectionTitle('Recent sessions'),
                if (store.recentSessions.isEmpty)
                  Panel(child: Text('No sessions yet — start your first one!', style: t.bodyMedium))
                else
                  for (final s in store.recentSessions.take(8))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Panel(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Row(
                          children: [
                            Icon(s.isPerfect ? Icons.shield_rounded : Icons.check_circle_outline_rounded,
                                color: s.isPerfect ? AppColors.secondary : AppColors.textSecondary),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.label ?? '${s.plannedMinutes} min focus', style: t.titleMedium),
                                  Text(
                                    s.completedAt == null ? s.day : relativeDate(s.completedAt!),
                                    style: t.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Text('+${s.pointsAwarded}', style: t.titleMedium?.copyWith(color: AppColors.accent)),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
    );
  }

  Future<void> _signOut(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Sign out?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (ok == true && context.mounted) context.read<AuthRepository>().signOut();
  }

  Widget _levelCard(TextTheme t, int level, int into, double progress, int points) => Panel(
        gradient: AppColors.focusGradient,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Level $level', style: t.headlineMedium?.copyWith(color: Colors.white)),
            Text('$points points total', style: t.bodyMedium?.copyWith(color: Colors.white70)),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: Colors.white24,
                valueColor: const AlwaysStoppedAnimation(Colors.white),
              ),
            ),
            const SizedBox(height: 6),
            Text('${250 - into} points to level ${level + 1}',
                style: t.bodySmall?.copyWith(color: Colors.white70)),
          ],
        ),
      );

  Widget _weekChart(BuildContext context, UserStore store) {
    final t = Theme.of(context).textTheme;
    final days = store.lastSevenDays;
    final maxMin = days.fold<int>(30, (m, d) => d.minutes > m ? d.minutes : m);
    return Panel(
      child: SizedBox(
        height: 150,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final d in days)
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(d.minutes == 0 ? '' : '${d.minutes}', style: t.bodySmall),
                    const SizedBox(height: 4),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      height: 6 + 90 * (d.minutes / maxMin),
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        gradient: d.minutes == 0 ? null : AppColors.focusGradient,
                        color: d.minutes == 0 ? AppColors.surfaceHigh : null,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(d.label, style: t.bodySmall?.copyWith(fontSize: 11)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _badge(TextTheme t, BadgeDef b, bool unlocked) => Opacity(
        opacity: unlocked ? 1 : 0.4,
        child: Panel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(unlocked ? b.icon : Icons.lock_outline_rounded, color: unlocked ? b.color : AppColors.textMuted, size: 28),
              const Spacer(),
              Text(b.title, style: t.titleMedium?.copyWith(fontSize: 14)),
              Text(b.description, style: t.bodySmall?.copyWith(fontSize: 11), maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      );

  Widget _leaderboard(BuildContext context, String myUid) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<List<LeaderboardEntry>>(
      stream: context.read<UserStore>().repo.leaderboard(limit: 10),
      builder: (context, snap) {
        if (snap.hasError) {
          return Panel(child: Text('Leaderboard unavailable right now.', style: t.bodyMedium));
        }
        final rows = snap.data;
        if (rows == null) return const Panel(child: LoadingView());
        if (rows.isEmpty) return Panel(child: Text('Be the first on the board!', style: t.bodyMedium));
        return Panel(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++)
                ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    radius: 15,
                    backgroundColor: i < 3 ? AppColors.accent.withValues(alpha: 0.2) : AppColors.surfaceHigh,
                    child: Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w800, color: i < 3 ? AppColors.accent : AppColors.textSecondary)),
                  ),
                  title: Text(rows[i].uid == myUid ? '${rows[i].displayName} (you)' : rows[i].displayName,
                      style: t.titleMedium?.copyWith(fontSize: 14.5)),
                  subtitle: Text('${rows[i].streak}-day streak', style: t.bodySmall),
                  trailing: Text('${rows[i].points} pts', style: t.titleMedium?.copyWith(color: AppColors.accent, fontSize: 14)),
                ),
            ],
          ),
        );
      },
    );
  }
}
