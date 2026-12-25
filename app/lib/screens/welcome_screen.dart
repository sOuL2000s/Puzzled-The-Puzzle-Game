import 'package:flutter/material.dart';

import '../repository/game_repository.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import 'auth_screen.dart';
import 'home_screen.dart';

/// The first screen a new player sees. They choose an account, or guest mode to just play.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.repo});

  final GameRepository repo;

  void _openAuth(BuildContext context, {required bool signup}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => AuthScreen(startInSignup: signup)),
    );
  }

  Future<void> _playAsGuest(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final bullet = theme.textTheme.bodyMedium;
        return AlertDialog(
          scrollable: true,
          icon: Icon(Icons.warning_amber_rounded, size: 44, color: theme.colorScheme.tertiary),
          title: const Text('Play as a guest?', textAlign: TextAlign.center),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Guest progress is saved only on this device or browser.', style: bullet),
              const SizedBox(height: 12),
              Text('• Uninstalling or reinstalling the app erases it.', style: bullet),
              const SizedBox(height: 4),
              Text('• Clearing browser data, or switching browser or device, means starting over.', style: bullet),
              const SizedBox(height: 4),
              Text("• It can't follow you to other devices.", style: bullet),
              const SizedBox(height: 14),
              Text(
                'You can create an account at any time, and your guest progress moves into it.',
                style: bullet?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Go back'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Play as a guest'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) return;

    await Session.current.setOnboardingDone();
    if (!context.mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => HomeScreen(repo: repo)),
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
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: AppLogo(size: 88)),
                    const SizedBox(height: 18),
                    Text(
                      'Welcome to Puzzled!',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(44),
                      child: WittyLine(
                        lines: const [
                          'How do you want to play?',
                          'Accounts keep your levels safe. Guests keep things simple.',
                          'Either way, the puzzles are the same. The tiles are not.',
                        ],
                        style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                      ),
                    ),
                    const SizedBox(height: 24),
                    SoftCard(
                      gradient: kBrandGradient,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(color: kSun, borderRadius: BorderRadius.circular(999)),
                            child: const Text(
                              'Recommended',
                              style: TextStyle(color: Color(0xFF3B2C00), fontSize: 12, fontWeight: FontWeight.w800),
                            ),
                          ),
                          Row(
                            children: [
                              const Icon(Icons.cloud_sync_rounded, color: Colors.white),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Create an account',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Your level, XP and history follow you to every phone and browser. Nothing is lost if you reinstall.',
                            style: TextStyle(color: Colors.white),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF3A2DB0)),
                                  onPressed: () => _openAuth(context, signup: true),
                                  child: const Text('Sign up'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    side: const BorderSide(color: Colors.white70, width: 1.5),
                                  ),
                                  onPressed: () => _openAuth(context, signup: false),
                                  child: const Text('Log in'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SoftCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Just play for fun',
                            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'No account needed. Your progress stays on this device or browser, so it can be lost if you uninstall, reinstall or clear your browser data.',
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: () => _playAsGuest(context),
                            icon: const Icon(Icons.sports_esports_rounded),
                            label: const Text('Play as a guest'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
