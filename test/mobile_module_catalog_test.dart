import 'dart:io';

import 'package:ngo_tools_mobile_platform/mobile_platform_tooling.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

void main() {
  late Directory repository;
  late MobileModuleCatalog catalog;

  setUpAll(() async {
    repository = Directory.current.absolute;
    final result = await MobileModuleCatalog.loadFromRepository(repository);

    expect(result.errors, isEmpty);
    catalog = result.catalog!;
  });

  test('loads descriptors in deterministic identifier order', () {
    expect(catalog.modules.map((module) => module.id), [
      'chat',
      'contacts',
      'events',
      'notes',
      'profile',
    ]);
    expect(catalog['chat']?.status, 'planned');
    expect(catalog['contacts']?.status, 'available');
    expect(catalog['events']?.status, 'available');
    expect(catalog['notes']?.status, 'planned');
    expect(catalog['profile']?.status, 'available');
  });

  test('rejects an empty catalog', () {
    final schema = File(
      path.join(repository.path, 'schemas', 'mobile-module.schema.json'),
    ).readAsStringSync();
    final result = MobileModuleCatalog.load(
      schemaSource: schema,
      descriptorSources: const {},
    );

    expect(
      result.errors,
      contains('The module catalog must contain at least one descriptor.'),
    );
  });

  test('searches identifiers and both localized texts', () {
    expect(catalog.search('kontakte').map((module) => module.id), [
      'contacts',
      'notes',
    ]);
    expect(catalog.search('sanitized').single.id, 'profile');
    expect(catalog.search('CONTACT').map((module) => module.id), [
      'contacts',
      'notes',
    ]);
    expect(catalog.search('gesprächsnotizen').single.id, 'notes');
  });

  test('validates dependencies and required API scopes in manifests', () {
    final errors = catalog.validateManifest({
      'features': {
        'modules': ['contacts'],
      },
      'permissions': {
        'apiScopes': ['profile:read'],
        'device': <Object?>[],
      },
    });

    expect(errors, [
      'Module contacts requires selected module profile.',
      'Module contacts requires API scope contacts:read.',
      'Module contacts requires API scope contacts:write.',
    ]);
  });

  test('rejects selecting a module that is not available yet', () {
    final errors = catalog.validateManifest({
      'features': {
        'modules': ['chat', 'profile'],
      },
      'permissions': {
        'apiScopes': ['chat:login', 'chat:read', 'profile:read'],
        'device': ['camera', 'photos'],
      },
    });

    expect(errors, ['Module chat is planned and cannot be selected.']);
  });

  test('describes the chat module contract', () {
    final chat = catalog['chat']!;

    expect(chat.package, 'ngotools_chat_module');
    expect(chat.apiScopes, ['chat:login', 'chat:read']);
    expect(chat.features, ['chat']);
  });

  test('describes the contact notes module contract', () {
    final notes = catalog['notes']!;

    expect(notes.requiredModules, ['contacts']);
    expect(notes.apiScopes, ['contact-notes:read', 'contact-notes:write']);
    expect(notes.permissions, ['contact-notes:read', 'contact-notes:write']);
    expect(notes.features, ['contacts']);
  });

  test('rejects directory mismatches, missing dependencies, and cycles', () {
    final schema = File(
      path.join(repository.path, 'schemas', 'mobile-module.schema.json'),
    ).readAsStringSync();
    final profile = File(
      path.join(repository.path, 'modules', 'profile', 'module.yaml'),
    ).readAsStringSync();
    final cyclic = profile
        .replaceFirst('id: profile', 'id: cycle')
        .replaceFirst('  modules: []', '  modules:\n    - cycle');
    final result = MobileModuleCatalog.load(
      schemaSource: schema,
      descriptorSources: {'modules/wrong/module.yaml': cyclic},
    );

    expect(
      result.errors,
      containsAll([
        'modules/wrong/module.yaml: metadata.id must match its parent directory.',
        'Module dependency cycle: cycle -> cycle.',
      ]),
    );
  });

  test('available modules cannot depend on unavailable modules', () {
    final schema = File(
      path.join(repository.path, 'schemas', 'mobile-module.schema.json'),
    ).readAsStringSync();
    final contacts = File(
      path.join(repository.path, 'modules', 'contacts', 'module.yaml'),
    ).readAsStringSync().replaceFirst('status: planned', 'status: available');
    final profile = File(
      path.join(repository.path, 'modules', 'profile', 'module.yaml'),
    ).readAsStringSync().replaceFirst('status: available', 'status: planned');
    final result = MobileModuleCatalog.load(
      schemaSource: schema,
      descriptorSources: {
        'modules/contacts/module.yaml': contacts,
        'modules/profile/module.yaml': profile,
      },
    );

    expect(
      result.errors,
      contains(
        'Available module contacts requires unavailable module profile.',
      ),
    );
  });

  test('renders stable snapshots independently of source order', () async {
    final schema = await File(
      path.join(repository.path, 'schemas', 'mobile-module.schema.json'),
    ).readAsString();
    final contacts = await File(
      path.join(repository.path, 'modules', 'contacts', 'module.yaml'),
    ).readAsString();
    final events = await File(
      path.join(repository.path, 'modules', 'events', 'module.yaml'),
    ).readAsString();
    final profile = await File(
      path.join(repository.path, 'modules', 'profile', 'module.yaml'),
    ).readAsString();
    final chat = await File(
      path.join(repository.path, 'modules', 'chat', 'module.yaml'),
    ).readAsString();
    final notes = await File(
      path.join(repository.path, 'modules', 'notes', 'module.yaml'),
    ).readAsString();
    final reversed = MobileModuleCatalog.load(
      schemaSource: schema,
      descriptorSources: {
        'modules/profile/module.yaml': profile,
        'modules/notes/module.yaml': notes,
        'modules/events/module.yaml': events,
        'modules/contacts/module.yaml': contacts,
        'modules/chat/module.yaml': chat,
      },
    ).catalog!;

    expect(reversed.renderSnapshot(), catalog.renderSnapshot());
    expect(
      catalog.renderMarkdown(moduleIds: const ['profile']),
      contains('## Profile (`profile`)'),
    );
    expect(
      catalog.renderMarkdown(moduleIds: const ['profile']),
      isNot(contains('## Contacts')),
    );
  });
}
