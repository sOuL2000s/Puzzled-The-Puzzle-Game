import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../models/models.dart';
import '../repository/game_repository.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/brand.dart';

/// A player's public profile: level, totals, badges, and what you can do with them.
/// Pass no [userId] to see your own profile, where you can change your name.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.userId});

  final String? userId;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ApiClient _api = ApiClient();
  ProfileInfo? _profile;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await _api.profile(widget.userId);
      if (mounted) setState(() { _profile = p; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  void _toast(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Runs a change, reports any problem, then reloads the profile.
  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _load();
  }

  Future<bool> _confirm(String title, String body, String yes) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(yes)),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _editName(ProfileInfo p) async {
    final controller = TextEditingController(text: p.name);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(
          controller: controller,
          maxLength: 40,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'How friends see you'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    await _run(() async {
      final updated = await _api.renameMe(name);
      await Session.current.setName(name);
      _toast('Saved as ${updated.name}.');
    });
  }

  Future<void> _addFriend(ProfileInfo p) => _run(() async {
        final status = await _api.requestFriend(userId: p.id);
        _toast(status == 'accepted' ? 'You are now friends!' : 'Friend request sent.');
      });

  Future<void> _accept(ProfileInfo p) => _run(() async {
        await _api.acceptFriend(p.id);
        _toast('You are now friends!');
      });

  Future<void> _removeFriend(ProfileInfo p) async {
    final sure = await _confirm('Remove ${p.name}?', 'You will no longer see each other on the friends board.', 'Remove');
    if (!sure) return;
    await _run(() => _api.removeFriend(p.id));
  }

  /// Decline a request, or cancel one you sent.
  Future<void> _removeRequest(ProfileInfo p, String verb) => _run(() async {
        await _api.removeFriend(p.id);
        _toast('Request $verb.');
      });

  Widget _actions(ThemeData theme, ProfileInfo p) {
    final buttons = <Widget>[];
    switch (p.relation) {
      case 'self':
        buttons.add(
          FilledButton.tonalIcon(
            onPressed: _busy ? null : () => _editName(p),
            icon: const Icon(Icons.edit_rounded),
            label: const Text('Change my name'),
          ),
        );
        break;
      case 'friend':
        buttons.add(
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _removeFriend(p),
            icon: const Icon(Icons.person_remove_rounded),
            label: const Text('Remove friend'),
          ),
        );
        break;
      case 'incoming':
        buttons.add(
          FilledButton.icon(
            onPressed: _busy ? null : () => _accept(p),
            icon: const Icon(Icons.check_rounded),
            label: const Text('Accept request'),
          ),
        );
        buttons.add(
          OutlinedButton(
            onPressed: _busy ? null : () => _removeRequest(p, 'declined'),
            child: const Text('Decline'),
          ),
        );
        break;
      case 'outgoing':
        buttons.add(
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _removeRequest(p, 'cancelled'),
            icon: const Icon(Icons.close_rounded),
            label: const Text('Cancel request'),
          ),
        );
        break;
      default:
        buttons.add(
          FilledButton.icon(
            onPressed: _busy ? null : () => _addFriend(p),
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const Text('Add friend'),
          ),
        );
        break;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final b in buttons) ...[b, const SizedBox(height: 10)]]);
  }

  /// Every badge with what it takes to earn it. One column on narrow phones, two when there is room.
  Widget _badges(ThemeData theme, List<BadgeInfo> badges) {
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 420 ? 2 : 1;
        const gap = 14.0;
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final b in badges)
              SizedBox(
                width: width,
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: b.earned ? kSun : scheme.surfaceContainerHighest,
                      child: Icon(
                        b.earned ? Icons.workspace_premium_rounded : Icons.lock_outline_rounded,
                        size: 22,
                        color: b.earned ? const Color(0xFF4A3600) : scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            b.title,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: b.earned ? scheme.onSurface : scheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            b.description,
                            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = _profile;
    return BrandScaffold(
      appBar: AppBar(title: Text(p == null ? 'Profile' : (p.isSelf ? 'My profile' : p.name))),
      body: BrandBackground(
        child: SafeArea(
          child: p == null
              ? (_error != null
                  ? RetryMessage(message: _error!, onRetry: _load)
                  : const Center(child: CircularProgressIndicator()))
              : Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_busy) const LinearProgressIndicator(minHeight: 3),
                          SoftCard(
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 34,
                                  backgroundColor: theme.colorScheme.primaryContainer,
                                  child: Text(
                                    p.name.isEmpty ? '?' : p.name.substring(0, 1).toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      color: theme.colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(p.name, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                                      Text('Level ${p.level}', style: theme.textTheme.bodyMedium),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          SoftCard(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
                            child: StatStrip(
                              items: [
                                StatItem(
                                  icon: Icons.extension_rounded,
                                  value: formatCount(p.puzzlesSolved),
                                  label: 'solved',
                                ),
                                StatItem(icon: Icons.stars_rounded, value: formatCount(p.score), label: 'score'),
                                StatItem(
                                  icon: Icons.local_fire_department_rounded,
                                  value: '${p.bestDailyStreak}',
                                  label: 'best streak',
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          _actions(theme, p),
                          const SizedBox(height: 22),
                          Text(
                            'BADGES',
                            style: theme.textTheme.labelLarge?.copyWith(letterSpacing: 1.2, color: theme.colorScheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 10),
                          SoftCard(child: _badges(theme, p.badges)),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.error)),
                          ],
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
