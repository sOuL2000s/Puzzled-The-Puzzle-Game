List<int> _ints(dynamic list) => (list as List).map((e) => (e as num).toInt()).toList();

class Player {
  const Player({
    required this.level,
    required this.xp,
    required this.puzzlesSolved,
    this.totalMoves = 0,
    this.score = 0,
  });

  factory Player.fresh() => const Player(level: 1, xp: 0, puzzlesSolved: 0);

  final int level;
  final int xp;
  final int puzzlesSolved;
  final int totalMoves;

  /// Leaderboard points: puzzle rewards minus hint costs.
  final int score;

  int get nextLevelXp => 100 * level;

  Player copyWith({int? level, int? xp, int? puzzlesSolved, int? totalMoves, int? score}) => Player(
        level: level ?? this.level,
        xp: xp ?? this.xp,
        puzzlesSolved: puzzlesSolved ?? this.puzzlesSolved,
        totalMoves: totalMoves ?? this.totalMoves,
        score: score ?? this.score,
      );

  factory Player.fromJson(Map<String, dynamic> j) => Player(
        level: (j['level'] as num).toInt(),
        xp: (j['xp'] as num).toInt(),
        puzzlesSolved: (j['puzzlesSolved'] as num).toInt(),
        totalMoves: (j['totalMoves'] as num?)?.toInt() ?? 0,
        score: (j['score'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'level': level,
        'xp': xp,
        'puzzlesSolved': puzzlesSolved,
        'totalMoves': totalMoves,
        'score': score,
      };
}

/// Where a picture comes from: shown under the board.
class Attribution {
  Attribution({required this.title, required this.source, this.sourceUrl});

  final String title;
  final String source;
  final String? sourceUrl; // https only

  static Attribution? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final title = (raw['title'] as String?) ?? '';
    final source = (raw['source'] as String?) ?? '';
    if (title.isEmpty && source.isEmpty) return null;
    return Attribution(title: title, source: source, sourceUrl: raw['sourceUrl'] as String?);
  }

  Map<String, dynamic> toJson() => {'title': title, 'source': source, 'sourceUrl': sourceUrl};
}

class Puzzle {
  const Puzzle({
    required this.id,
    required this.imageId,
    required this.imageUrl,
    required this.level,
    required this.gridSize,
    required this.tiles,
    required this.moves,
    required this.elapsedMs,
    required this.status,
    this.hintsUsed = 0,
    this.hintPoints = 0,
    this.dailyDate,
    this.attribution,
  });

  final String id;
  final String imageId;
  final String imageUrl;
  final int level;
  final int gridSize;
  final List<int> tiles; // tiles[slot] = piece index
  final int moves;
  final int elapsedMs;
  final String status;

  /// Hints and peeks used on this puzzle so far.
  final int hintsUsed;

  /// Points spent on hints and peeks for this puzzle.
  final int hintPoints;

  /// Set for the daily challenge (UTC date, YYYY-MM-DD).
  final String? dailyDate;

  final Attribution? attribution;

  bool get isDaily => dailyDate != null;

  factory Puzzle.fromJson(Map<String, dynamic> j) => Puzzle(
        id: j['id'] as String,
        imageId: (j['imageId'] as String?) ?? '',
        imageUrl: j['imageUrl'] as String,
        level: (j['level'] as num).toInt(),
        gridSize: (j['gridSize'] as num).toInt(),
        tiles: _ints(j['tiles']),
        moves: (j['moves'] as num).toInt(),
        elapsedMs: (j['elapsedMs'] as num).toInt(),
        status: (j['status'] as String?) ?? 'in_progress',
        hintsUsed: (j['hintsUsed'] as num?)?.toInt() ?? 0,
        hintPoints: (j['hintPoints'] as num?)?.toInt() ?? 0,
        dailyDate: j['dailyDate'] as String?,
        attribution: Attribution.tryParse(j['attribution']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'imageId': imageId,
        'imageUrl': imageUrl,
        'level': level,
        'gridSize': gridSize,
        'tiles': tiles,
        'moves': moves,
        'elapsedMs': elapsedMs,
        'status': status,
        'hintsUsed': hintsUsed,
        'hintPoints': hintPoints,
        'dailyDate': dailyDate,
        'attribution': attribution?.toJson(),
      };

  Puzzle copyWith({List<int>? tiles, int? moves, int? elapsedMs, int? hintsUsed, int? hintPoints}) => Puzzle(
        id: id,
        imageId: imageId,
        imageUrl: imageUrl,
        level: level,
        gridSize: gridSize,
        tiles: tiles ?? this.tiles,
        moves: moves ?? this.moves,
        elapsedMs: elapsedMs ?? this.elapsedMs,
        status: status,
        hintsUsed: hintsUsed ?? this.hintsUsed,
        hintPoints: hintPoints ?? this.hintPoints,
        dailyDate: dailyDate,
        attribution: attribution,
      );
}

/// Hints used on one phone puzzle. [hints] and [points] are running totals; [sentPoints] is what the
/// server has acknowledged. The server keeps the largest total, so resending is always safe.
class PendingHints {
  PendingHints({
    required this.clientId,
    required this.hints,
    required this.points,
    required this.sentPoints,
    required this.at,
  });

  final String clientId;
  int hints;
  int points;
  int sentPoints;
  DateTime at;

  bool get unsent => points > sentPoints;

  Map<String, dynamic> toJson() => {
        'clientId': clientId,
        'hints': hints,
        'points': points,
        'sentPoints': sentPoints,
        'at': at.toUtc().toIso8601String(),
      };

  factory PendingHints.fromJson(Map<String, dynamic> j) {
    // Older saves kept only a count of hints, each costing 20 points.
    final hints = (j['hints'] as num?)?.toInt() ?? (j['count'] as num?)?.toInt() ?? 0;
    return PendingHints(
      clientId: j['clientId'] as String,
      hints: hints,
      points: (j['points'] as num?)?.toInt() ?? hints * 20,
      sentPoints: (j['sentPoints'] as num?)?.toInt() ?? ((j['sent'] as num?)?.toInt() ?? 0) * 20,
      at: DateTime.parse(j['at'] as String),
    );
  }
}

/// What a peek returns: its cost and the new totals.
class PeekResult {
  PeekResult({required this.cost, required this.hintsUsed, required this.hintPoints, required this.score});

  final int cost;
  final int hintsUsed;
  final int hintPoints;
  final int score;

  factory PeekResult.fromJson(Map<String, dynamic> j) => PeekResult(
        cost: (j['cost'] as num).toInt(),
        hintsUsed: (j['hintsUsed'] as num).toInt(),
        hintPoints: (j['hintPoints'] as num).toInt(),
        score: (j['score'] as num).toInt(),
      );
}

/// What a hint returns: the move to show (toSlot is null at level 1), the cost and the new totals.
class HintResult {
  HintResult({
    required this.fromSlot,
    required this.toSlot,
    required this.level,
    required this.cost,
    required this.hintsUsed,
    required this.hintPoints,
    required this.score,
  });

  final int fromSlot;
  final int? toSlot;
  final int level;
  final int cost;
  final int hintsUsed;
  final int hintPoints;
  final int score;

  factory HintResult.fromJson(Map<String, dynamic> j) {
    final hint = j['hint'] as Map<String, dynamic>;
    return HintResult(
      fromSlot: (hint['fromSlot'] as num).toInt(),
      toSlot: (hint['toSlot'] as num?)?.toInt(),
      level: (j['level'] as num).toInt(),
      cost: (j['cost'] as num).toInt(),
      hintsUsed: (j['hintsUsed'] as num).toInt(),
      hintPoints: (j['hintPoints'] as num).toInt(),
      score: (j['score'] as num).toInt(),
    );
  }
}

/// Today's daily challenge for this player.
class DailyStatus {
  DailyStatus({required this.date, required this.status, required this.streak, required this.bestStreak});

  final String date;
  final String status; // none | in_progress | completed
  final int streak;
  final int bestStreak;

  factory DailyStatus.fromJson(Map<String, dynamic> j) => DailyStatus(
        date: j['date'] as String,
        status: j['status'] as String,
        streak: (j['streak'] as num).toInt(),
        bestStreak: (j['bestStreak'] as num).toInt(),
      );
}

/// "12,840": a whole number with commas, so big scores are easy to read.
String formatCount(int n) {
  final digits = n.abs().toString();
  final out = StringBuffer(n < 0 ? '−' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

/// "1:05" or "1:02:03": a readable time for a number of milliseconds.
String formatDuration(int ms) {
  final total = ms ~/ 1000;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
}

/// One row on the leaderboard.
class LeaderboardEntry {
  LeaderboardEntry({
    required this.rank,
    required this.name,
    required this.score,
    required this.solved,
    required this.isYou,
    this.timeMs = 0,
    this.userId,
  });

  final int rank;
  final String name;
  final int score;
  final int solved;
  final bool isYou;

  /// Total time spent solving in the period. Breaks ties: less time ranks higher.
  final int timeMs;

  /// The account id, used to open that player's profile.
  final String? userId;

  factory LeaderboardEntry.fromJson(Map<String, dynamic> j) => LeaderboardEntry(
        rank: (j['rank'] as num).toInt(),
        name: j['name'] as String,
        score: (j['score'] as num).toInt(),
        solved: (j['solved'] as num).toInt(),
        isYou: j['isYou'] == true,
        timeMs: (j['timeMs'] as num?)?.toInt() ?? 0,
        userId: j['userId'] as String?,
      );
}

/// A friend, or someone waiting for an answer, as shown in the friends list.
class FriendSummary {
  FriendSummary({required this.id, required this.name, required this.level, required this.score});

  final String id;
  final String name;
  final int level;
  final int score;

  factory FriendSummary.fromJson(Map<String, dynamic> j) => FriendSummary(
        id: j['id'] as String,
        name: j['name'] as String,
        level: (j['level'] as num?)?.toInt() ?? 1,
        score: (j['score'] as num?)?.toInt() ?? 0,
      );
}

class FriendsData {
  FriendsData({required this.code, required this.friends, required this.incoming, required this.outgoing});

  final String code;
  final List<FriendSummary> friends;
  final List<FriendSummary> incoming;
  final List<FriendSummary> outgoing;

  factory FriendsData.fromJson(Map<String, dynamic> j) {
    List<FriendSummary> list(String key) => (j[key] as List? ?? const [])
        .map((e) => FriendSummary.fromJson(e as Map<String, dynamic>))
        .toList();
    return FriendsData(
      code: j['code'] as String,
      friends: list('friends'),
      incoming: list('incoming'),
      outgoing: list('outgoing'),
    );
  }
}

class BadgeInfo {
  BadgeInfo({required this.id, required this.title, required this.description, required this.earned});

  final String id;
  final String title;
  final String description;
  final bool earned;

  factory BadgeInfo.fromJson(Map<String, dynamic> j) => BadgeInfo(
        id: j['id'] as String,
        title: j['title'] as String,
        description: j['description'] as String,
        earned: j['earned'] == true,
      );
}

/// A public profile. [relation] is self, friend, incoming, outgoing or none.
class ProfileInfo {
  ProfileInfo({
    required this.id,
    required this.name,
    required this.level,
    required this.puzzlesSolved,
    required this.score,
    required this.bestDailyStreak,
    required this.relation,
    required this.badges,
  });

  final String id;
  final String name;
  final int level;
  final int puzzlesSolved;
  final int score;
  final int bestDailyStreak;
  final String relation;
  final List<BadgeInfo> badges;

  bool get isSelf => relation == 'self';

  factory ProfileInfo.fromJson(Map<String, dynamic> j) => ProfileInfo(
        id: j['id'] as String,
        name: j['name'] as String,
        level: (j['level'] as num).toInt(),
        puzzlesSolved: (j['puzzlesSolved'] as num).toInt(),
        score: (j['score'] as num).toInt(),
        bestDailyStreak: (j['bestDailyStreak'] as num?)?.toInt() ?? 0,
        relation: j['relation'] as String,
        badges: (j['badges'] as List? ?? const [])
            .map((e) => BadgeInfo.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class Leaderboard {
  Leaderboard({
    required this.period,
    required this.totalPlayers,
    required this.entries,
    required this.you,
  });

  final String period;
  final int totalPlayers;
  final List<LeaderboardEntry> entries;

  /// The logged-in player's own row, even when they are outside the top list. Null if no points yet.
  final LeaderboardEntry? you;

  factory Leaderboard.fromJson(Map<String, dynamic> j) => Leaderboard(
        period: j['period'] as String,
        totalPlayers: (j['totalPlayers'] as num).toInt(),
        entries: (j['entries'] as List)
            .map((e) => LeaderboardEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
        you: j['you'] == null ? null : LeaderboardEntry.fromJson(j['you'] as Map<String, dynamic>),
      );
}

/// A solved puzzle that has not reached the server yet. Sent by the sync step.
class PendingCompletion {
  PendingCompletion({
    required this.clientId,
    required this.imageId,
    required this.imageUrl,
    required this.gridSize,
    required this.tiles,
    required this.moves,
    required this.elapsedMs,
    required this.completedAt,
  });

  final String clientId;
  final String imageId;
  final String imageUrl;
  final int gridSize;
  final List<int> tiles;
  final int moves;
  final int elapsedMs;
  final DateTime completedAt;

  Map<String, dynamic> toJson() => {
        'clientId': clientId,
        'imageId': imageId,
        'imageUrl': imageUrl,
        'gridSize': gridSize,
        'tiles': tiles,
        'moves': moves,
        'elapsedMs': elapsedMs,
        'completedAt': completedAt.toUtc().toIso8601String(),
      };

  factory PendingCompletion.fromJson(Map<String, dynamic> j) => PendingCompletion(
        clientId: j['clientId'] as String,
        imageId: j['imageId'] as String,
        imageUrl: j['imageUrl'] as String,
        gridSize: (j['gridSize'] as num).toInt(),
        tiles: _ints(j['tiles']),
        moves: (j['moves'] as num).toInt(),
        elapsedMs: (j['elapsedMs'] as num).toInt(),
        completedAt: DateTime.parse(j['completedAt'] as String),
      );
}

/// A picture reference from the server's /api/images/sample endpoint.
class ImageRef {
  ImageRef({required this.id, required this.url, required this.path, this.attribution});

  final String id;
  final String url;
  final String path;
  final Attribution? attribution;

  factory ImageRef.fromJson(Map<String, dynamic> j) => ImageRef(
        id: j['id'] as String,
        url: j['url'] as String,
        path: (j['path'] as String?) ?? '',
        attribution: Attribution.tryParse(j['attribution']),
      );
}

/// A picture saved on this phone so it can be used without internet.
class CachedImage {
  CachedImage({
    required this.id,
    required this.url,
    required this.fileName,
    required this.cachedAt,
    this.attribution,
  });

  final String id;
  final String url;
  final String fileName;
  final int cachedAt; // milliseconds since epoch
  final Attribution? attribution;

  Map<String, dynamic> toJson() => {
        'id': id,
        'url': url,
        'fileName': fileName,
        'cachedAt': cachedAt,
        'attribution': attribution?.toJson(),
      };

  factory CachedImage.fromJson(Map<String, dynamic> j) => CachedImage(
        id: j['id'] as String,
        url: j['url'] as String,
        fileName: j['fileName'] as String,
        cachedAt: (j['cachedAt'] as num).toInt(),
        attribution: Attribution.tryParse(j['attribution']),
      );
}

class CompletionResult {
  CompletionResult({
    required this.xpAwarded,
    required this.levelsGained,
    required this.player,
    this.pendingSync = false,
    this.online = true,
  });

  final int xpAwarded;
  final int levelsGained;
  final Player player;

  /// True when the score is only on this phone and is waiting to reach the server.
  final bool pendingSync;

  /// Whether the server could be reached at the moment the puzzle was finished.
  final bool online;

  factory CompletionResult.fromJson(Map<String, dynamic> j) => CompletionResult(
        xpAwarded: (j['xpAwarded'] as num).toInt(),
        levelsGained: (j['levelsGained'] as num).toInt(),
        player: Player.fromJson(j['player'] as Map<String, dynamic>),
      );
}

class AccountInfo {
  AccountInfo({required this.id, required this.email, required this.name});

  final String id;
  final String email;
  final String name;

  factory AccountInfo.fromJson(Map<String, dynamic> j) => AccountInfo(
        id: j['id'] as String,
        email: j['email'] as String,
        name: (j['name'] as String?) ?? '',
      );
}

class AuthResult {
  AuthResult({required this.token, required this.account, required this.player});

  final String token;
  final AccountInfo account;
  final Player player;

  factory AuthResult.fromJson(Map<String, dynamic> j) => AuthResult(
        token: j['token'] as String,
        account: AccountInfo.fromJson(j['user'] as Map<String, dynamic>),
        player: Player.fromJson(j['player'] as Map<String, dynamic>),
      );
}

class SyncResult {
  SyncResult({
    required this.player,
    required this.applied,
    required this.duplicates,
    required this.rejected,
  });

  final Player player;
  final int applied; // new puzzles added to the account
  final int duplicates; // already on the account, so skipped
  final int rejected; // not valid puzzles, so skipped

  factory SyncResult.fromJson(Map<String, dynamic> j) => SyncResult(
        player: Player.fromJson(j['player'] as Map<String, dynamic>),
        applied: (j['applied'] as num?)?.toInt() ?? 0,
        duplicates: (j['duplicates'] as num?)?.toInt() ?? 0,
        rejected: (j['rejected'] as num?)?.toInt() ?? 0,
      );
}
