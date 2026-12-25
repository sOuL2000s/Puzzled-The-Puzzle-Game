import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../repository/game_repository.dart';
import '../repository/offline_game_repository.dart';
import '../repository/remote_game_repository.dart';
import '../services/server_wake.dart';
import '../session.dart';
import '../widgets/brand.dart';
import 'home_screen.dart';
import 'welcome_screen.dart';

const _appLines = [
  'Shuffling the pixels…',
  'Untangling the pieces…',
  'Bribing the tiles with snacks…',
  'Finding a picture worth puzzling over…',
  'Teaching the corners some manners…',
];

const _webLines = [
  'Waking up the server. Free hosting naps when idle…',
  'Still warming up. Good puzzles take a moment…',
  'Almost there. Hold on to your tiles…',
];

/// Shown on launch.
/// Phones open straight away, because they play without internet.
/// The website waits until the API is awake and connected to its database.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _intro;
  Duration _elapsed = Duration.zero;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
    _connect();
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (kIsWeb) {
      await _openWebsite();
    } else {
      await _openApp();
    }
  }

  Future<void> _openApp() async {
    try {
      final results = await Future.wait<Object?>([
        OfflineGameRepository.open(),
        Future<Object?>.delayed(const Duration(milliseconds: 1800), () => null),
      ]);
      if (!mounted) return;
      _goHome(results[0] as GameRepository);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _openWebsite() async {
    final ready = await ServerWaker.waitUntilReady(
      onTick: (elapsed) {
        if (mounted) setState(() => _elapsed = elapsed);
      },
    );
    if (!mounted) return;
    if (!ready) {
      setState(() => _failed = true);
      return;
    }
    _goHome(RemoteGameRepository(ApiClient()));
  }

  /// New players choose between an account and guest mode first. Everyone else goes straight home.
  void _goHome(GameRepository repo) {
    final session = Session.current;
    final needsChoice = !session.isLoggedIn && !session.onboardingDone;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (context, animation, secondary) =>
            needsChoice ? WelcomeScreen(repo: repo) : HomeScreen(repo: repo),
        transitionsBuilder: (context, animation, secondary, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return Scaffold(
      body: BrandBackground(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ScaleTransition(
                    scale: CurvedAnimation(parent: _intro, curve: Curves.elasticOut),
                    child: const AppLogo(size: 132),
                  ),
                  const SizedBox(height: 28),
                  FadeTransition(
                    opacity: CurvedAnimation(parent: _intro, curve: const Interval(0.4, 1)),
                    child: Text(
                      'Puzzled',
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FadeTransition(
                    opacity: CurvedAnimation(parent: _intro, curve: const Interval(0.6, 1)),
                    child: Text(
                      'Slide it. Solve it. Brag about it.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(color: muted),
                    ),
                  ),
                  const SizedBox(height: 40),
                  if (!_failed) ...[
                    const SizedBox(
                      width: 220,
                      child: LinearProgressIndicator(minHeight: 6),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(48),
                      child: WittyLine(
                        lines: kIsWeb ? _webLines : _appLines,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    if (kIsWeb && _elapsed.inSeconds > 8)
                      Text(
                        'The first start can take up to a minute.',
                        style: theme.textTheme.bodySmall?.copyWith(color: muted),
                      ),
                  ] else ...[
                    Text(
                      kIsWeb
                          ? "Couldn't reach the server after a few minutes. Check your connection and try again."
                          : "Couldn't start Puzzled. Please try again.",
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () {
                        setState(() => _failed = false);
                        _connect();
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try again'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
