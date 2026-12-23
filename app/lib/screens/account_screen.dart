import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../api/api_client.dart';
import '../appearance.dart';
import '../repository/game_repository.dart';
import '../services/backup_service.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/update_dialog.dart';
import 'auth_screen.dart';
import 'friends_screen.dart';
import 'leaderboard_screen.dart';
import 'profile_screen.dart';
import 'splash_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.repo});

  final GameRepository repo;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _busy = false;
  String _version = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = info.version);
    });
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      _toast(await BackupService.exportBackup());
    } on ApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not create the backup. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    setState(() => _busy = true);
    try {
      final result = await BackupService.importBackup();
      if (result == null) return; // cancelled
      await widget.repo.syncNow();
      if (!mounted) return;

      final lines = <String>[
        'Added ${result.added} puzzle${result.added == 1 ? '' : 's'}.',
        if (result.alreadyHad > 0)
          '${result.alreadyHad} ${result.alreadyHad == 1 ? 'was' : 'were'} already on your account, so ${result.alreadyHad == 1 ? 'it was' : 'they were'} skipped.',
        if (result.skipped > 0) '${result.skipped} could not be read and were skipped.',
        'You are now level ${result.player.level} with ${result.player.puzzlesSolved} puzzles solved.',
      ];
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Text('📦', style: TextStyle(fontSize: 40)),
          title: const Text('Backup restored', textAlign: TextAlign.center),
          content: Text(lines.join('\n\n')),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Nice!')),
          ],
        ),
      );
    } on FormatException catch (e) {
      _toast(e.message);
    } on ApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not restore the backup. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    final repo = widget.repo;
    if (repo.pendingCount > 0 || repo.hasUnsyncedHints) {
      final waiting = repo.pendingCount > 0
          ? '${repo.pendingCount} finished ${repo.pendingCount == 1 ? 'puzzle is' : 'puzzles are'} '
              'still waiting to save to your account.'
          : 'Points from hints you used are still waiting to save to your account.';
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Not quite yet'),
          content: Text(
            '$waiting Connect to the internet so they\'re saved first, then log out.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('OK')),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                repo.syncNow();
              },
              child: const Text('Save now'),
            ),
          ],
        ),
      );
      return;
    }

    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          'Your progress is safe in your account. Log back in any time to pick it up. '
          'A puzzle you are in the middle of stays on this device.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Stay logged in')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Log out')),
        ],
      ),
    );
    if (sure != true || !mounted) return;

    await Session.current.logout();
    await repo.resetStatsForLogout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const SplashScreen()),
      (route) => false,
    );
  }

  void _signIn({required bool signup}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => AuthScreen(startInSignup: signup)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = Session.current;
    final p = widget.repo.player;
    final loggedIn = session.isLoggedIn;
    final initial = loggedIn ? session.displayName.substring(0, 1).toUpperCase() : '?';

    return BrandScaffold(
      appBar: AppBar(title: const Text('Your account')),
      body: BrandBackground(
        child: SafeArea(
          child: Column(
            children: [
              if (_busy) const LinearProgressIndicator(minHeight: 3),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SoftCard(
                            gradient: loggedIn
                                ? const LinearGradient(
                                    colors: [kViolet, Color(0xFF9B6BFF)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  )
                                : null,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 32,
                                      backgroundColor: loggedIn
                                          ? Colors.white24
                                          : theme.colorScheme.primaryContainer,
                                      child: Text(
                                        initial,
                                        style: TextStyle(
                                          fontSize: 26,
                                          fontWeight: FontWeight.w800,
                                          color: loggedIn ? Colors.white : theme.colorScheme.onPrimaryContainer,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            loggedIn ? session.displayName : 'Playing as a guest',
                                            style: theme.textTheme.titleLarge?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: loggedIn ? Colors.white : null,
                                            ),
                                          ),
                                          Text(
                                            loggedIn ? (session.email ?? '') : 'Guest mode · progress stays on this device',
                                            style: theme.textTheme.bodyMedium?.copyWith(
                                              color: loggedIn ? Colors.white70 : theme.colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (!loggedIn) ...[
                                  const SizedBox(height: 16),
                                  Text(
                                    'Guest progress is lost if you uninstall or reinstall the app, or clear your browser data. Create an account to keep it safe on every device.',
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                  const SizedBox(height: 16),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton(
                                          onPressed: () => _signIn(signup: true),
                                          child: const Text('Create account'),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: () => _signIn(signup: false),
                                          child: const Text('Log in'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(child: _StatTile(icon: Icons.bolt_rounded, value: '${p?.level ?? 1}', label: 'Level')),
                              const SizedBox(width: 12),
                              Expanded(child: _StatTile(icon: Icons.extension_rounded, value: '${p?.puzzlesSolved ?? 0}', label: 'Solved')),
                              const SizedBox(width: 12),
                              Expanded(child: _StatTile(icon: Icons.touch_app_rounded, value: '${p?.totalMoves ?? 0}', label: 'Moves')),
                              const SizedBox(width: 12),
                              Expanded(child: _StatTile(icon: Icons.stars_rounded, value: '${p?.score ?? 0}', label: 'Score')),
                            ],
                          ),
                          const SizedBox(height: 20),
                          _SectionTitle('Your progress'),
                          SoftCard(
                            padding: EdgeInsets.zero,
                            child: Column(
                              children: [
                                if (loggedIn) ...[
                                  ListTile(
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                                    leading: const Icon(Icons.person_rounded),
                                    title: const Text('My profile'),
                                    subtitle: const Text('Your level, badges and name'),
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
                                    ),
                                  ),
                                  const Divider(height: 1, indent: 20, endIndent: 20),
                                  ListTile(
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                                    leading: const Icon(Icons.group_rounded),
                                    title: const Text('Friends'),
                                    subtitle: const Text('Add friends with a code, and see their scores'),
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(builder: (_) => const FriendsScreen()),
                                    ),
                                  ),
                                  const Divider(height: 1, indent: 20, endIndent: 20),
                                ],
                                ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                                  leading: const Icon(Icons.emoji_events_rounded),
                                  title: const Text('Leaderboard'),
                                  subtitle: const Text('See who has the highest score this week, this month or all time'),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(builder: (_) => const LeaderboardScreen()),
                                  ),
                                ),
                                const Divider(height: 1, indent: 20, endIndent: 20),
                                ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                                  leading: const Icon(Icons.file_download_outlined),
                                  title: const Text('Back up my progress'),
                                  subtitle: const Text('Save a file with every finished puzzle'),
                                  onTap: _busy ? null : _export,
                                ),
                                const Divider(height: 1, indent: 20, endIndent: 20),
                                ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                                  leading: const Icon(Icons.file_upload_outlined),
                                  title: const Text('Restore from a backup'),
                                  subtitle: const Text('Add puzzles from a backup file, skipping duplicates'),
                                  onTap: _busy ? null : _import,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          _SectionTitle('Appearance'),
                          SoftCard(
                            child: ValueListenableBuilder<ThemeMode>(
                              valueListenable: AppearanceSetting.mode,
                              builder: (context, mode, _) => Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Theme',
                                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'System follows your phone or computer setting.',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 14),
                                  SegmentedButton<ThemeMode>(
                                    segments: const [
                                      ButtonSegment(
                                        value: ThemeMode.light,
                                        icon: Icon(Icons.light_mode_rounded),
                                        label: Text('Light'),
                                      ),
                                      ButtonSegment(
                                        value: ThemeMode.dark,
                                        icon: Icon(Icons.dark_mode_rounded),
                                        label: Text('Dark'),
                                      ),
                                      ButtonSegment(
                                        value: ThemeMode.system,
                                        icon: Icon(Icons.brightness_auto_rounded),
                                        label: Text('System'),
                                      ),
                                    ],
                                    selected: {mode},
                                    onSelectionChanged: (choice) => AppearanceSetting.choose(choice.first),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          _SectionTitle('App'),
                          SoftCard(
                            padding: EdgeInsets.zero,
                            child: Column(
                              children: [
                                ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                                  leading: const Icon(Icons.system_update_alt_rounded),
                                  title: const Text('Check for updates'),
                                  subtitle: Text(_version.isEmpty ? 'Get the newest version from GitHub' : 'You have version $_version'),
                                  onTap: () => showUpdateCheck(context),
                                ),
                                const Divider(height: 1, indent: 20, endIndent: 20),
                                ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                                  leading: const Icon(Icons.info_outline_rounded),
                                  title: const Text('About Puzzled'),
                                  onTap: () => showAboutDialog(
                                    context: context,
                                    applicationName: 'Puzzled',
                                    applicationVersion: _version,
                                    applicationIcon: const AppLogo(size: 56),
                                    children: const [
                                      SizedBox(height: 12),
                                      Text('Slide it. Solve it. Brag about it.'),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (loggedIn) ...[
                            const SizedBox(height: 28),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _logout,
                              icon: Icon(Icons.logout_rounded, color: theme.colorScheme.error),
                              label: Text('Log out', style: TextStyle(color: theme.colorScheme.error)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 10),
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              letterSpacing: 1.2,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SoftCard(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      child: Column(
        children: [
          Icon(icon, color: theme.colorScheme.primary),
          const SizedBox(height: 6),
          Text(value, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          Text(label, style: theme.textTheme.labelMedium),
        ],
      ),
    );
  }
}
