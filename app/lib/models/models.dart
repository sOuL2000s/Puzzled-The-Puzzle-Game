class Player {
  Player({
    required this.level,
    required this.xp,
    required this.nextLevelXp,
    required this.puzzlesSolved,
  });

  final int level;
  final int xp;
  final int nextLevelXp;
  final int puzzlesSolved;

  factory Player.fromJson(Map<String, dynamic> j) => Player(
        level: j['level'] as int,
        xp: j['xp'] as int,
        nextLevelXp: j['nextLevelXp'] as int,
        puzzlesSolved: j['puzzlesSolved'] as int,
      );
}

class Puzzle {
  Puzzle({
    required this.id,
    required this.imageUrl,
    required this.level,
    required this.gridSize,
    required this.tiles,
    required this.moves,
    required this.elapsedMs,
    required this.status,
  });

  final String id;
  final String imageUrl;
  final int level;
  final int gridSize;
  final List<int> tiles; // tiles[slot] = piece index
  final int moves;
  final int elapsedMs;
  final String status;

  factory Puzzle.fromJson(Map<String, dynamic> j) => Puzzle(
        id: j['id'] as String,
        imageUrl: j['imageUrl'] as String,
        level: j['level'] as int,
        gridSize: j['gridSize'] as int,
        tiles: List<int>.from(j['tiles'] as List),
        moves: j['moves'] as int,
        elapsedMs: j['elapsedMs'] as int,
        status: j['status'] as String,
      );

  Puzzle copyWith({List<int>? tiles, int? moves, int? elapsedMs}) => Puzzle(
        id: id,
        imageUrl: imageUrl,
        level: level,
        gridSize: gridSize,
        tiles: tiles ?? this.tiles,
        moves: moves ?? this.moves,
        elapsedMs: elapsedMs ?? this.elapsedMs,
        status: status,
      );
}

class CompletionResult {
  CompletionResult({
    required this.xpAwarded,
    required this.levelsGained,
    required this.player,
  });

  final int xpAwarded;
  final int levelsGained;
  final Player player;

  factory CompletionResult.fromJson(Map<String, dynamic> j) => CompletionResult(
        xpAwarded: j['xpAwarded'] as int,
        levelsGained: j['levelsGained'] as int,
        player: Player.fromJson(j['player'] as Map<String, dynamic>),
      );
}
