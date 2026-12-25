import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../api/api_client.dart';
import '../models/models.dart';
import '../repository/game_repository.dart';
import '../widgets/brand.dart';
import 'profile_screen.dart';

/// Your friend code, the people you play with, and requests waiting either way.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final ApiClient _api = ApiClient();
  final TextEditingController _codeController = TextEditingController();
  FriendsData? _data;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await _api.friends();
      if (mounted)
        setState(() {
          _data = data;
          _error = null;
        });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  void _toast(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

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

  Future<void> _sendRequest() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      _toast('Type the friend code first.');
      return;
    }
    await _run(() async {
      final status = await _api.requestFriend(code: code);
      _codeController.clear();
      _toast(status == 'accepted' ? 'You are now friends!' : 'Friend request sent.');
    });
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    _toast('Code copied.');
  }

  Future<void> _shareCode(String code) async {
    try {
      await SharePlus.instance.share(
        ShareParams(text: 'Add me on Puzzled with my friend code: $code', subject: 'Puzzled friend code'),
      );
    } catch (_) {
      await _copyCode(code);
    }
  }

  void _openProfile(String id) {
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ProfileScreen(userId: id))).then((_) {
      if (mounted) _load();
    });
  }

  Widget _section(ThemeData theme, String title) => Padding(
        padding: const EdgeInsets.only(left: 6, top: 18, bottom: 8),
        child: Text(
          title.toUpperCase(),
          style: theme.textTheme.labelLarge?.copyWith(letterSpacing: 1.2, color: theme.colorScheme.onSurfaceVariant),
        ),
      );

  Widget _person(ThemeData theme, FriendSummary f, {List<Widget> trailing = const [], bool showScore = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: () => _openProfile(f.id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Text(
                    f.name.isEmpty ? '?' : f.name.substring(0, 1).toUpperCase(),
                    style: TextStyle(fontWeight: FontWeight.w800, color: theme.colorScheme.onPrimaryContainer),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(f.name,
                          overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('Level ${f.level}', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                if (showScore)
                  Text(
                    formatCount(f.score),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ...trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(ThemeData theme) {
    final d = _data;
    if (d == null) {
      final error = _error;
      return error != null
          ? RetryMessage(message: error, onRetry: _load)
          : const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 3),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Your friend code', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text('Share it with someone so they can add you.', style: theme.textTheme.bodySmall),
                const SizedBox(height: 12),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SelectableText(
                    d.code,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 4),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _copyCode(d.code),
                        icon: const Icon(Icons.copy_rounded),
                        label: const Text('Copy'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: () => _shareCode(d.code),
                        icon: const Icon(Icons.share_rounded),
                        label: const Text('Share'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Add a friend', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                TextField(
                  controller: _codeController,
                  textCapitalization: TextCapitalization.characters,
                  maxLength: 9,
                  decoration: const InputDecoration(hintText: 'Their friend code', counterText: ''),
                  onSubmitted: (_) => _sendRequest(),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _busy ? null : _sendRequest,
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('Send request'),
                ),
              ],
            ),
          ),
          if (d.incoming.isNotEmpty) ...[
            _section(theme, 'Requests for you'),
            for (final f in d.incoming)
              _person(theme, f, trailing: [
                IconButton(
                  tooltip: 'Accept',
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                            await _api.acceptFriend(f.id);
                            _toast('You are now friends with ${f.name}!');
                          }),
                  icon: Icon(Icons.check_circle_rounded, color: theme.colorScheme.primary),
                ),
                IconButton(
                  tooltip: 'Decline',
                  onPressed: _busy ? null : () => _run(() => _api.removeFriend(f.id)),
                  icon: const Icon(Icons.cancel_rounded),
                ),
              ]),
          ],
          if (d.outgoing.isNotEmpty) ...[
            _section(theme, 'Waiting for an answer'),
            for (final f in d.outgoing)
              _person(theme, f, trailing: [
                IconButton(
                  tooltip: 'Cancel request',
                  onPressed: _busy ? null : () => _run(() => _api.removeFriend(f.id)),
                  icon: const Icon(Icons.close_rounded),
                ),
              ]),
          ],
          _section(theme, 'Friends (${d.friends.length})'),
          if (d.friends.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'No friends yet. Share your code, or add someone with theirs. '
                'Friends can see each other on the friends leaderboard.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          for (final f in d.friends) _person(theme, f, showScore: true),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.error)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BrandScaffold(
      appBar: AppBar(title: const Text('Friends')),
      body: BrandBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: _body(theme),
            ),
          ),
        ),
      ),
    );
  }
}
