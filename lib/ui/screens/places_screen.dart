import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/geo.dart';
import '../../data/models/place.dart';
import '../../state/places_controller.dart';
import '../widgets/common.dart';
import '../widgets/state_views.dart';
import 'place_detail_screen.dart';

class PlacesScreen extends StatefulWidget {
  const PlacesScreen({super.key});

  @override
  State<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends State<PlacesScreen> {
  bool _map = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = context.read<PlacesController>();
      if (c.status == PlacesStatus.initial) c.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<PlacesController>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Study places'),
        actions: [
          IconButton(
            tooltip: _map ? 'Show list' : 'Show map',
            icon: Icon(_map ? Icons.view_list_rounded : Icons.map_rounded),
            onPressed: () => setState(() => _map = !_map),
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.my_location_rounded),
            onPressed: () => c.load(refreshLocation: true),
          ),
        ],
      ),
      body: Column(
        children: [
          const OfflineBanner(),
          _filters(context, c),
          Expanded(child: _body(context, c)),
        ],
      ),
    );
  }

  Widget _filters(BuildContext context, PlacesController c) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        child: Column(
          children: [
            TextField(
              onChanged: c.setQuery,
              decoration: const InputDecoration(
                hintText: 'Search by name or address',
                prefixIcon: Icon(Icons.search_rounded),
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: c.category == null,
                    onSelected: (_) => c.setCategory(null),
                  ),
                  for (final cat in PlaceCategory.values) ...[
                    const SizedBox(width: 8),
                    ChoiceChip(
                      avatar: Icon(cat.icon, size: 16),
                      label: Text(cat.label),
                      selected: c.category == cat,
                      onSelected: (_) => c.setCategory(cat),
                    ),
                  ],
                  const SizedBox(width: 16),
                  DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: c.radius,
                      borderRadius: BorderRadius.circular(14),
                      dropdownColor: AppColors.surfaceHigh,
                      items: const [1000, 2000, 5000, 10000]
                          .map((m) => DropdownMenuItem(value: m, child: Text('within ${m ~/ 1000} km')))
                          .toList(),
                      onChanged: (v) => v == null ? null : c.setRadius(v),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _body(BuildContext context, PlacesController c) {
    switch (c.status) {
      case PlacesStatus.initial:
      case PlacesStatus.locating:
        return const LoadingView(message: 'Finding your location…');
      case PlacesStatus.loading:
        return const SkeletonList();
      case PlacesStatus.error:
        return MessageView.error(
          c.error!,
          onRetry: () => c.load(refreshLocation: true),
          onOpenLocationSettings: c.openLocationSettings,
          onOpenAppSettings: c.openAppSettings,
        );
      case PlacesStatus.ready:
        final results = c.results;
        if (results.isEmpty) {
          return MessageView(
            icon: Icons.search_off_rounded,
            title: 'No places found',
            message: c.query.isNotEmpty
                ? 'Nothing matches "${c.query}". Try a different search.'
                : 'Nothing within ${c.radius ~/ 1000} km. Try a wider radius or another category.',
            actionLabel: c.radius < 10000 ? 'Widen search to 10 km' : null,
            onAction: c.radius < 10000 ? () => c.setRadius(10000) : null,
          );
        }
        return _map ? _mapView(context, c, results) : _list(context, c, results);
    }
  }

  Widget _list(BuildContext context, PlacesController c, List<Place> results) => RefreshIndicator(
        onRefresh: () => c.load(refreshLocation: true),
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          itemCount: results.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            if (i == results.length) {
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Data © ${c.providerName}', style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
              );
            }
            return PlaceCard(place: results[i]);
          },
        ),
      );

  Widget _mapView(BuildContext context, PlacesController c, List<Place> results) {
    final pos = c.position!;
    final me = LatLng(pos.latitude, pos.longitude);
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: FlutterMap(
        options: MapOptions(initialCenter: me, initialZoom: 14),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.beatthescroll.app',
          ),
          MarkerLayer(
            markers: [
              Marker(
                point: me,
                width: 28,
                height: 28,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                ),
              ),
              for (final p in results)
                Marker(
                  point: LatLng(p.lat, p.lon),
                  width: 44,
                  height: 44,
                  child: GestureDetector(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlaceDetailScreen(place: p))),
                    child: Container(
                      decoration: const BoxDecoration(color: AppColors.secondary, shape: BoxShape.circle),
                      child: Icon(p.category.icon, color: Colors.white, size: 22),
                    ),
                  ),
                ),
            ],
          ),
          SimpleAttributionLayer(builder: (_) => const Text('© OpenStreetMap contributors')),
        ],
      ),
    );
  }
}

class PlaceCard extends StatelessWidget {
  const PlaceCard({super.key, required this.place});
  final Place place;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.watch<PlacesController>();
    final fav = c.isFavourite(place.id);
    final d = place.distanceMeters;
    return Panel(
      padding: const EdgeInsets.all(14),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlaceDetailScreen(place: place))),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(place.category.icon, color: AppColors.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(place.name, style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  [place.category.singular, if (d != null) formatDistance(d)].join(' · '),
                  style: t.bodyMedium,
                ),
                if (place.address != null)
                  Text(place.address!, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          IconButton(
            tooltip: fav ? 'Remove favourite' : 'Save favourite',
            icon: Icon(fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                color: fav ? AppColors.danger : AppColors.textSecondary),
            onPressed: () => _toggle(context, c),
          ),
        ],
      ),
    );
  }

  Future<void> _toggle(BuildContext context, PlacesController c) async {
    try {
      await c.toggleFavourite(place);
    } catch (e) {
      if (context.mounted) showSnack(context, e.toString(), error: true);
    }
  }
}
