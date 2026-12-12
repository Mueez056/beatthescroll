import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/places_controller.dart';
import '../widgets/common.dart';
import '../widgets/state_views.dart';
import 'places_screen.dart';

class FavouritesScreen extends StatelessWidget {
  const FavouritesScreen({super.key, required this.onFindPlaces});
  final VoidCallback onFindPlaces;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<PlacesController>();
    final pos = c.position;
    // Favourites are stored with the account, so they remain after sign-in
    // on any session. Distance is recomputed when we know the user's location.
    final favs = [
      for (final p in c.favourites)
        pos == null ? p : p.withDistanceFrom(pos.latitude, pos.longitude),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('My favourites')),
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(
            child: favs.isEmpty
                ? MessageView(
                    icon: Icons.favorite_border_rounded,
                    title: 'No favourites yet',
                    message: 'Tap the heart on any study place to keep it here for later.',
                    actionLabel: 'Find places',
                    onAction: onFindPlaces,
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    itemCount: favs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => Dismissible(
                      key: ValueKey(favs[i].id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 24),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                      ),
                      onDismissed: (_) async {
                        try {
                          await c.toggleFavourite(favs[i]);
                        } catch (e) {
                          if (context.mounted) showSnack(context, e.toString(), error: true);
                        }
                      },
                      child: PlaceCard(place: favs[i]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
