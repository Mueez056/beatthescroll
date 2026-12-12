import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/theme/app_theme.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/place_repository.dart';
import 'data/repositories/session_repository.dart';
import 'data/repositories/user_repository.dart';
import 'data/services/device_service.dart';
import 'data/services/location_service.dart';
import 'data/services/places_api.dart';
import 'firebase_options.dart';
import 'state/connectivity_store.dart';
import 'state/focus_controller.dart';
import 'state/places_controller.dart';
import 'state/user_store.dart';
import 'ui/app_shell.dart';
import 'ui/screens/auth_screen.dart';
import 'ui/widgets/state_views.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF141A2A),
  ));
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final prefs = await SharedPreferences.getInstance();
  runApp(BeatTheScrollApp(prefs: prefs));
}

class BeatTheScrollApp extends StatelessWidget {
  const BeatTheScrollApp({super.key, required this.prefs});
  final SharedPreferences prefs;

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    return MultiProvider(
      providers: [
        Provider.value(value: prefs),
        Provider(create: (_) => DeviceService(prefs)),
        Provider(create: (_) => AuthRepository(FirebaseAuth.instance, db)),
        ChangeNotifierProvider(create: (_) => ConnectivityStore()),
      ],
      child: const _AuthGate(),
    );
  }
}

class _AppFrame extends StatelessWidget {
  const _AppFrame({required this.home});
  final Widget home;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Beat The Scroll',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        home: home,
      );
}

/// Shows the login screen or, once signed in, builds all per-user objects.
///
/// The per-user providers are placed ABOVE the MaterialApp so that every
/// route pushed with Navigator (place details, etc.) can still read them.
class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: context.read<AuthRepository>().authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const _AppFrame(home: Scaffold(body: LoadingView()));
        }
        final user = snap.data;
        if (user == null) return const _AppFrame(home: AuthScreen());
        return _SignedIn(
          key: ValueKey(user.uid),
          uid: user.uid,
          child: _AppFrame(
            home: AppShell(deviceId: context.read<DeviceService>().deviceId),
          ),
        );
      },
    );
  }
}

class _SignedIn extends StatelessWidget {
  const _SignedIn({super.key, required this.uid, required this.child});
  final String uid;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    final deviceId = context.read<DeviceService>().deviceId;
    final prefs = context.read<SharedPreferences>();

    return MultiProvider(
      providers: [
        Provider(create: (_) => PlaceRepository(db, uid)),
        ChangeNotifierProvider(create: (_) => UserStore(UserRepository(db, uid))),
        ChangeNotifierProvider(
          create: (_) => FocusController(SessionRepository(db, uid, deviceId), prefs),
        ),
        ChangeNotifierProvider(
          create: (ctx) => PlacesController(
            LocationService(),
            createPlacesApi(http.Client()),
            ctx.read<PlaceRepository>(),
          ),
        ),
      ],
      child: child,
    );
  }
}
