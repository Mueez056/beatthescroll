import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/geo.dart';
import '../../core/utils/validators.dart';
import '../../data/models/place.dart';
import '../../data/models/review.dart';
import '../../data/repositories/place_repository.dart';
import '../../state/places_controller.dart';
import '../widgets/common.dart';
import '../widgets/state_views.dart';

class PlaceDetailScreen extends StatelessWidget {
  const PlaceDetailScreen({super.key, required this.place});
  final Place place;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.watch<PlacesController>();
    final repo = context.read<PlaceRepository>();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final fav = c.isFavourite(place.id);
    final d = place.distanceMeters;

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: fav ? 'Remove favourite' : 'Save favourite',
            icon: Icon(fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                color: fav ? AppColors.danger : null),
            onPressed: () async {
              try {
                await c.toggleFavourite(place);
                if (context.mounted) showSnack(context, fav ? 'Removed from favourites' : 'Saved to favourites');
              } catch (e) {
                if (context.mounted) showSnack(context, e.toString(), error: true);
              }
            },
          ),
        ],
      ),
      body: StreamBuilder<List<Review>>(
        stream: repo.reviews(place.id),
        builder: (context, snap) {
          final reviews = snap.data ?? const <Review>[];
          final summary = RatingSummary(reviews);
          final mine = reviews.where((r) => r.uid == uid).firstOrNull;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            children: [
              Text(place.name, style: t.headlineMedium),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(place.category.icon, size: 18, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Text(place.category.singular, style: t.bodyMedium),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (d != null)
                    Expanded(
                      child: StatTile(
                        icon: Icons.near_me_rounded,
                        value: formatDistance(d),
                        label: walkingTime(d),
                        color: AppColors.primary,
                      ),
                    ),
                  if (d != null) const SizedBox(width: 12),
                  Expanded(
                    child: StatTile(
                      icon: Icons.star_rounded,
                      value: summary.count == 0 ? '—' : summary.average.toStringAsFixed(1),
                      label: summary.count == 0 ? 'No reviews yet' : '${summary.count} review${summary.count == 1 ? '' : 's'}',
                      color: AppColors.accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Panel(
                child: Column(
                  children: [
                    _info(Icons.place_outlined, place.address ?? 'Address not available'),
                    _info(Icons.schedule_rounded, place.openingHours ?? 'Opening hours not available'),
                    _info(Icons.wifi_rounded,
                        place.hasWifi == null ? 'Wi‑Fi info not available' : place.hasWifi! ? 'Wi‑Fi available' : 'No Wi‑Fi'),
                    if (place.wheelchair != null)
                      _info(Icons.accessible_rounded, place.wheelchair! ? 'Wheelchair accessible' : 'Not wheelchair accessible'),
                    if (place.phone != null) _info(Icons.call_outlined, place.phone!),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _open(context, Uri.parse(
                          'https://www.openstreetmap.org/directions?to=${place.lat}%2C${place.lon}')),
                      icon: const Icon(Icons.directions_rounded),
                      label: const Text('Directions'),
                    ),
                  ),
                  if (place.website != null) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _open(context, Uri.parse(place.website!)),
                        icon: const Icon(Icons.language_rounded),
                        label: const Text('Website'),
                      ),
                    ),
                  ],
                ],
              ),
              SectionTitle('Reviews', trailing: TextButton(
                onPressed: () => _writeReview(context, mine),
                child: Text(mine == null ? 'Write a review' : 'Edit yours'),
              )),
              if (summary.count > 0) _distribution(t, summary),
              const SizedBox(height: 12),
              if (snap.hasError)
                Panel(child: Text('Couldn\'t load reviews. Check your connection.', style: t.bodyMedium))
              else if (snap.connectionState == ConnectionState.waiting && reviews.isEmpty)
                const Padding(padding: EdgeInsets.all(24), child: LoadingView())
              else if (reviews.isEmpty)
                Panel(child: Text('Be the first to review this place.', style: t.bodyMedium))
              else
                for (final r in reviews)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(r.uid == uid ? '${r.authorName} (you)' : r.authorName, style: t.titleMedium)),
                              if (r.updatedAt != null) Text(relativeDate(r.updatedAt!), style: t.bodySmall),
                            ],
                          ),
                          const SizedBox(height: 4),
                          StarRating(value: r.rating.toDouble(), size: 16),
                          if (r.comment.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(r.comment, style: t.bodyMedium?.copyWith(color: AppColors.textPrimary)),
                          ],
                        ],
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }

  Widget _info(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: AppColors.textSecondary),
            const SizedBox(width: 12),
            Expanded(child: Text(text)),
          ],
        ),
      );

  Widget _distribution(TextTheme t, RatingSummary s) => Panel(
        child: Column(
          children: [
            for (var star = 5; star >= 1; star--)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(width: 14, child: Text('$star', style: t.bodySmall)),
                    const Icon(Icons.star_rounded, size: 14, color: AppColors.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: s.count == 0 ? 0 : s.distribution[star - 1] / s.count,
                          minHeight: 6,
                          backgroundColor: AppColors.surfaceHigh,
                          valueColor: const AlwaysStoppedAnimation(AppColors.accent),
                        ),
                      ),
                    ),
                    SizedBox(width: 28, child: Text('${s.distribution[star - 1]}', style: t.bodySmall, textAlign: TextAlign.end)),
                  ],
                ),
              ),
          ],
        ),
      );

  Future<void> _open(BuildContext context, Uri uri) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) showSnack(context, 'Couldn\'t open that link.', error: true);
    } catch (_) {
      if (context.mounted) showSnack(context, 'Couldn\'t open that link.', error: true);
    }
  }

  Future<void> _writeReview(BuildContext context, Review? existing) async {
    final repo = context.read<PlaceRepository>();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final result = await showModalBottomSheet<_ReviewDraft>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ReviewSheet(existing: existing),
    );
    if (result == null) return;
    try {
      if (result.delete) {
        await repo.deleteReview(place.id);
      } else {
        await repo.submitReview(
          place: place,
          authorName: user.displayName ?? 'Student',
          rating: result.rating,
          comment: result.comment,
        );
      }
      if (context.mounted) showSnack(context, result.delete ? 'Review deleted' : 'Thanks for your review!');
    } catch (e) {
      if (context.mounted) showSnack(context, e.toString(), error: true);
    }
  }
}

class _ReviewDraft {
  const _ReviewDraft(this.rating, this.comment, {this.delete = false});
  final int rating;
  final String comment;
  final bool delete;
}

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet({this.existing});
  final Review? existing;

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  final _key = GlobalKey<FormState>();
  late final _comment = TextEditingController(text: widget.existing?.comment);
  late int _rating = widget.existing?.rating ?? 0;
  String? _ratingError;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  void _submit() {
    final ratingErr = Validators.rating(_rating);
    setState(() => _ratingError = ratingErr);
    if (!_key.currentState!.validate() || ratingErr != null) return;
    Navigator.pop(context, _ReviewDraft(_rating, _comment.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.existing == null ? 'Rate this place' : 'Edit your review', style: t.titleLarge),
            const SizedBox(height: 14),
            Center(child: StarRating(value: _rating.toDouble(), size: 40, onChanged: (v) => setState(() => _rating = v))),
            if (_ratingError != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_ratingError!, style: const TextStyle(color: AppColors.danger, fontSize: 12.5), textAlign: TextAlign.center),
              ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _comment,
              maxLines: 4,
              maxLength: Validators.reviewMax,
              decoration: const InputDecoration(hintText: 'Quiet? Good Wi‑Fi? Enough power sockets?'),
              validator: Validators.reviewComment,
            ),
            const SizedBox(height: 8),
            FilledButton(onPressed: _submit, child: const Text('Submit review')),
            if (widget.existing != null)
              TextButton(
                onPressed: () => Navigator.pop(context, const _ReviewDraft(0, '', delete: true)),
                child: const Text('Delete my review', style: TextStyle(color: AppColors.danger)),
              ),
          ],
        ),
      ),
    );
  }
}
