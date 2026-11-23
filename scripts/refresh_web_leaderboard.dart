import 'dart:convert';
import 'dart:io';

import 'package:my_assistant/modules/info_query/models/ai_model.dart';
import 'package:my_assistant/modules/info_query/services/ai_leaderboard_parser.dart';

Future<void> main() async {
  const source = 'https://artificialanalysis.ai/leaderboards/models';
  final target = File('web/ai-leaderboard.json');
  final client = HttpClient()..findProxy = HttpClient.findProxyFromEnvironment;

  try {
    final snapshot = await (() async {
      final request = await client.getUrl(Uri.parse(source));
      request.headers.set(HttpHeaders.acceptHeader, 'text/html');
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Leaderboard returned HTTP ${response.statusCode}');
      }
      final html = await response.transform(utf8.decoder).join();
      return AiSnapshot(
        fetchedAt: DateTime.now().toUtc(),
        models: parseAiLeaderboard(html),
      );
    })()
        .timeout(const Duration(seconds: 35));

    final temporary = File('${target.path}.tmp');
    try {
      final json =
          const JsonEncoder.withIndent('  ').convert(snapshot.toJson());
      await temporary.writeAsString('$json\n', flush: true);
      await temporary.rename(target.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
    stdout.writeln('Saved ${snapshot.models.length} models to ${target.path}');
  } catch (error) {
    stderr.writeln('Could not refresh the published leaderboard: $error');
    exitCode = 1;
  } finally {
    client.close(force: true);
  }
}
