import 'dart:io';

import 'package:ngo_tools_mobile_platform/mobile_platform_tooling.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../tool/live_preview.dart';

void main() {
  late Directory app;

  setUp(() async {
    app = await Directory.systemTemp.createTemp('live-preview-command-');
    await File(path.join(app.path, 'ngo-tools.mobile.yaml')).writeAsString('''
backend:
  environments:
    development:
      oidc:
        redirectUri: ngotools-synthetic-demo-preview://oauth/callback
localization:
  defaultLocale: de
  locales: [de, en]
features:
  modules: [events, profile]
''');
  });

  tearDown(() => app.delete(recursive: true));

  Future<(int, String, String, List<Uri>)> run(String baseUrlArgument) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final uris = <Uri>[];

    final code = await runLivePreview(
      ['--app=${app.path}', '--tenant=synthetic-demo', baseUrlArgument],
      out: out,
      err: err,
      transport: (uri, body) async {
        uris.add(uri);

        return (404, <String, Object?>{});
      },
      sleep: (_) async {},
    );

    return (code, '$out', '$err', uris);
  }

  test(
    'sends the first request to the instance passed as --base-url',
    () async {
      final (code, _, err, uris) = await run(
        '--base-url=https://synthetic-demo.test.invalid',
      );

      expect(code, 1);
      expect(err, contains('not enabled'));
      expect(
        uris.first,
        Uri.parse(
          'https://synthetic-demo.test.invalid/api/v3/mobile-app-previews',
        ),
      );
    },
  );

  test('rejects an explicitly empty base URL before any request', () async {
    for (final argument in ['--base-url=', '--base-url=   ']) {
      final (code, _, err, uris) = await run(argument);

      expect(code, 1, reason: argument);
      expect(uris, isEmpty, reason: argument);
      expect(err, contains('HTTPS origin'), reason: argument);
    }
  });

  test('never prints credentials of an invalid base URL', () async {
    final (code, out, err, uris) = await run(
      '--base-url=https://synthetic-user:synthetic-secret@synthetic-demo.test.invalid',
    );

    expect(code, 1);
    expect(uris, isEmpty);
    expect('$out$err', isNot(contains('synthetic-secret')));
    expect('$out$err', isNot(contains('synthetic-user')));
  });

  test('keeps production as the default without --base-url', () {
    expect(
      livePreviewBaseUrl('synthetic-demo'),
      Uri.parse('https://synthetic-demo.ngo.tools'),
    );
  });
}
