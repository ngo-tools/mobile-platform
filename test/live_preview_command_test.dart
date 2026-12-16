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

  Future<(String, List<Object?>)> start(
    List<String> arguments, {
    String manifestModules = '[events, profile]',
  }) async {
    final manifest = File(path.join(app.path, 'ngo-tools.mobile.yaml'));
    await manifest.writeAsString(
      (await manifest.readAsString()).replaceFirst(
        'modules: [events, profile]',
        'modules: $manifestModules',
      ),
    );
    final out = StringBuffer();
    final requested = <Object?>[];

    await runLivePreview(
      ['--app=${app.path}', '--tenant=synthetic-demo', ...arguments],
      out: out,
      err: StringBuffer(),
      transport: (uri, body) async {
        if (uri.path.endsWith('/mobile-app-previews')) {
          requested.add(body['modules']);

          return (
            201,
            <String, Object?>{
              'data': {
                'preview_id': 'prv_01J00000000000000000000000',
                'poll_token': 'synthetic-poll-token',
                'user_code': 'K7QM-2XRA-P9TD',
                'authorization_url':
                    'https://synthetic-demo.test.invalid/mobile-app-previews/K7QM-2XRA-P9TD',
                'expires_in': 2,
                'poll_interval': 1,
              },
            },
          );
        }

        return (410, <String, Object?>{'code': 'expired_preview'});
      },
      sleep: (_) async {},
    );

    return ('$out', requested);
  }

  test('requests notes only when passed explicitly with --modules', () async {
    final (out, requested) = await start(
      const [],
      manifestModules: '[contacts, notes]',
    );

    expect(requested.single, ['contacts']);
    expect(out, contains('8 Stunden lang lesen.'));
    expect(out, isNot(contains('Gesprächsnotizen')));
  });

  test('discloses write access to notes before the approval', () async {
    final (out, requested) = await start(const ['--modules=contacts,notes']);

    expect(requested.single, ['contacts', 'notes']);
    expect(out, contains('lesen und Gesprächsnotizen an Kontakten anlegen.'));
  });

  test('requests chat only when passed explicitly with --modules', () async {
    final (out, requested) = await start(
      const [],
      manifestModules: '[chat, contacts, profile]',
    );

    expect(requested.single, ['contacts', 'profile']);
    expect(out, contains('8 Stunden lang lesen.'));
    expect(out, isNot(contains('Chat')));
  });

  test('discloses the chat sign-in before the approval', () async {
    final (out, requested) = await start(const [
      '--modules=contacts,profile,notes,chat',
    ]);

    expect(requested.single, ['contacts', 'profile', 'notes', 'chat']);
    expect(
      out,
      contains(
        'lesen und Gesprächsnotizen an Kontakten anlegen sowie sich im Chat '
        'anmelden und dort Nachrichten senden.',
      ),
    );
  });

  test('keeps production as the default without --base-url', () {
    expect(
      livePreviewBaseUrl('synthetic-demo'),
      Uri.parse('https://synthetic-demo.ngo.tools'),
    );
  });
}
