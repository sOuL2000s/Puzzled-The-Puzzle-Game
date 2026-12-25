import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Thrown when the player stops a download.
class DownloadCancelled implements Exception {
  const DownloadCancelled();
}

Future<void> _previous = Future.value(); // the last download, until it has cleaned up

/// Downloads [url] to [target], reporting progress as it goes. Everything else in the target's folder
/// is removed first. The file only gets its final name once every byte has arrived, so a half-finished
/// download is never mistaken for a complete one.
Future<File> downloadFile(
  Uri url,
  File target, {
  required int? expectedBytes,
  required void Function(int received, int? total) onProgress,
  required Future<void> cancelled,
  Duration stallTimeout = const Duration(seconds: 30),
}) async {
  // One at a time: a stopped download must finish tidying before the next one uses the same folder.
  final before = _previous;
  final done = Completer<void>();
  _previous = done.future;
  await before;
  try {
    return await _download(url, target, expectedBytes, onProgress, cancelled, stallTimeout);
  } finally {
    done.complete();
  }
}

Future<File> _download(
  Uri url,
  File target,
  int? expectedBytes,
  void Function(int received, int? total) onProgress,
  Future<void> cancelled,
  Duration stallTimeout,
) async {
  if (expectedBytes != null && await target.exists() && await target.length() == expectedBytes) {
    onProgress(expectedBytes, expectedBytes);
    return target;
  }
  final folder = target.parent;
  if (await folder.exists()) await folder.delete(recursive: true);
  await folder.create(recursive: true);

  final partial = File('${target.path}.part');
  final client = http.Client();
  var stopped = false;
  unawaited(cancelled.then((_) {
    stopped = true;
    client.close(); // ends the transfer at once
  }));

  IOSink? sink;
  try {
    final response = await client.send(http.Request('GET', url)).timeout(stallTimeout);
    if (response.statusCode != 200) {
      throw HttpException('The server answered with ${response.statusCode}.');
    }
    final total = expectedBytes ?? response.contentLength;
    var received = 0;
    sink = partial.openWrite();
    onProgress(0, total);
    await sink.addStream(
      response.stream.timeout(stallTimeout).map((chunk) {
        if (stopped) throw const DownloadCancelled();
        received += chunk.length;
        onProgress(received, total);
        return chunk;
      }),
    );
    await sink.close();
    sink = null;
    if (stopped) throw const DownloadCancelled();
    if (received == 0 || (total != null && received != total)) {
      throw HttpException('Only $received of $total bytes arrived.');
    }
    return await partial.rename(target.path);
  } catch (_) {
    try {
      await sink?.close();
    } catch (_) {
      // The first error is the one that matters.
    }
    if (await partial.exists()) await partial.delete();
    if (stopped) throw const DownloadCancelled();
    rethrow;
  } finally {
    client.close();
  }
}
