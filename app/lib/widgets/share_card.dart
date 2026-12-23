import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';

/// The solved picture with its result, laid out so it can be captured and shared as an image.
class ShareCard extends StatelessWidget {
  const ShareCard({
    super.key,
    required this.picture,
    required this.gridSize,
    required this.elapsedMs,
    required this.moves,
    required this.points,
    this.attribution,
  });

  final Uint8List picture;
  final int gridSize;
  final int elapsedMs;
  final int moves;

  /// Points gained for this solve, after hint costs.
  final int points;
  final Attribution? attribution;

  String get _time {
    final seconds = elapsedMs ~/ 1000;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final credit = attribution;
    final sign = points > 0 ? '+' : '';
    return Container(
      width: 320,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [kViolet, Color(0xFF9B6BFF), kCoral],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Text('🧩', style: TextStyle(fontSize: 22)),
              SizedBox(width: 8),
              Text(
                'Puzzled',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 1,
              child: Image.memory(picture, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Solved in $_time',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 22),
          ),
          const SizedBox(height: 4),
          Text(
            '$gridSize × $gridSize · $moves moves · $sign$points points',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          if (credit != null && credit.title.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Photo: ${credit.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}
