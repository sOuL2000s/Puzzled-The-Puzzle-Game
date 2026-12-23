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

  /// Hints used on this puzzle so far. Each one has already cost [kHintCost] points.
  final int hintsUsed;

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
      };

  Puzzle copyWith({List<int>? tiles, int? moves, int? elapsedMs, int? hintsUsed}) => Puzzle(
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
      );
}

/// Hints used on one phone puzzle. [count] is the running total; [sent] is the total the server
/// has acknowledged. A hint is only sent once, and the server keeps the largest total.
class PendingHints {
  PendingHints({required this.clientId, required this.count, required this.sent, required this.at});

  final String clientId;
  int count;
  int sent;
  DateTime at;

  bool get unsent => count > sent;

  Map<String, dynamic> toJson() => {
        'clientId': clientId,
        'count': count,
        'sent': sent,
        'at': at.toUtc().toIso8601String(),
      };

  factory PendingHints.fromJson(Map<String, dynamic> j) => PendingHints(
        clientId: j['clientId'] as String,
        count: (j['count'] as num).toInt(),
        sent: (j['sent'] as num?)?.toInt() ?? 0,
        at: DateTime.parse(j['at'] as String),
      );
}

/// What a hint returns: the move to make, plus the new hint total and score.
class HintResult {
  HintResult({required this.fromSlot, required this.toSlot, required this.hintsUsed, required this.score});

  final int fromSlot;
  final int toSlot;
  final int hintsUsed;
  final int score;

  factory HintResult.fromJson(Map<String, dynamic> j) {
    final hint = j['hint'] as Map<String, dynamic>;
    return HintResult(
      fromSlot: (hint['fromSlot'] as num).toInt(),
      toSlot: (hint['toSlot'] as num).toInt(),
      hintsUsed: (j['hintsUsed'] as num).toInt(),
      score: (j['score'] as num).toInt(),
    );
  }
}

/// One row on the leaderboard.
class LeaderboardEntry {
  LeaderboardEntry({
    required this.rank,
    required this.name,
    required this.score,
    required this.solved,
    required this.isYou,
  });

  final int rank;
  final String name;
  final int score;
  final int solved;
  final bool isYou;

  factory LeaderboardEntry.fromJson(Map<String, dynamic> j) => LeaderboardEntry(
        rank: (j['rank'] as num).toInt(),
        name: j['name'] as String,
        score: (j['score'] as num).toInt(),
        solved: (j['solved'] as num).toInt(),
        isYou: j['isYou'] == true,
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
  ImageRef({required this.id, required this.url, required this.path});

  final String id;
  final String url;
  final String path;

  factory ImageRef.fromJson(Map<String, dynamic> j) => ImageRef(
        id: j['id'] as String,
        url: j['url'] as String,
        path: (j['path'] as String?) ?? '',
      );
}

/// A picture saved on this phone so it can be used without internet.
class CachedImage {
  CachedImage({
    required this.id,
    required this.url,
    required this.fileName,
    required this.cachedAt,
  });

  final String id;
  final String url;
  final String fileName;
  final int cachedAt; // milliseconds since epoch

  Map<String, dynamic> toJson() => {
        'id': id,
        'url': url,
        'fileName': fileName,
        'cachedAt': cachedAt,
      };

  factory CachedImage.fromJson(Map<String, dynamic> j) => CachedImage(
        id: j['id'] as String,
        url: j['url'] as String,
        fileName: j['fileName'] as String,
        cachedAt: (j['cachedAt'] as num).toInt(),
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
