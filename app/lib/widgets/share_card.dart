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

  @override
  Widget build(BuildContext context) {
    final credit = attribution;
    final sign = points > 0 ? '+' : '';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: kBrandGradient,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text('🧩', style: TextStyle(fontSize: 18)),
              const SizedBox(width: 6),
              const Text(
                'Puzzled',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17),
              ),
              const Spacer(),
              Text(
                '$gridSize × $gridSize',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 1,
              child: Image.memory(picture, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Solved in ${formatDuration(elapsedMs)}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 22),
          ),
          const SizedBox(height: 4),
          Text(
            '$moves ${moves == 1 ? 'move' : 'moves'} · $sign${formatCount(points)} points',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          if (credit != null && credit.title.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Photo: ${credit.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}
