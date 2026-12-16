import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:golden_app/app.dart';
import 'package:ngotools_api/ngotools_api.dart';
import 'package:ngotools_auth/ngotools_auth.dart';
import 'package:ngotools_mobile_core/ngotools_mobile_core.dart';
import 'package:ngotools_testing/ngotools_testing.dart';

void main() {
  testWidgets('shows the selected synthetic environment', (tester) async {
    await tester.pumpWidget(
      GoldenApp(
        environment: MobileEnvironment.staging,
        configuration: SyntheticMobileFixture.configuration,
      ),
    );

    expect(find.text(appDisplayName), findsWidgets);
    expect(find.text('Environment: staging'), findsOneWidget);
    expect(
      find.text('This environment shows sample data only.'),
      findsOneWidget,
    );
    expect(find.byType(Semantics), findsWidgets);
  });

  testWidgets('declares German and English locales', (tester) async {
    await tester.pumpWidget(
      const GoldenApp(environment: MobileEnvironment.development),
    );

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));

    expect(app.supportedLocales, const [Locale('de'), Locale('en')]);
  });

  testWidgets('shows only server-authorized destinations', (tester) async {
    final capabilities = MobileRuntimeCapabilities(
      schemaVersion: 1,
      features: const ['profile'],
      permissions: const ['profile:read'],
      importsEnabled: false,
      importTypes: const {},
    );

    await tester.pumpWidget(
      GoldenApp(
        environment: MobileEnvironment.development,
        authStatus: MobileAuthStatus.authenticated,
        capabilities: capabilities,
      ),
    );

    expect(find.text('Contacts'), findsNothing);
    expect(find.text('Diagnostics'), findsOneWidget);
  });

  testWidgets('fails closed when contacts write access is missing', (
    tester,
  ) async {
    final capabilities = MobileRuntimeCapabilities(
      schemaVersion: 1,
      features: const ['contacts', 'profile'],
      permissions: const ['contacts:read', 'profile:read'],
      importsEnabled: false,
      importTypes: const {},
    );

    await tester.pumpWidget(
      GoldenApp(
        environment: MobileEnvironment.development,
        authStatus: MobileAuthStatus.authenticated,
        capabilities: capabilities,
        contactsRepository: const SyntheticContactsRepository(),
      ),
    );

    expect(find.text('Contacts'), findsNothing);
    expect(find.text('Diagnostics'), findsOneWidget);
  });

  testWidgets('recognizes contacts permissions in the role spelling', (
    tester,
  ) async {
    final capabilities = MobileRuntimeCapabilities(
      schemaVersion: 1,
      features: const ['contacts'],
      permissions: const ['read contacts', 'write contacts'],
      importsEnabled: false,
      importTypes: const {},
    );

    await tester.pumpWidget(
      GoldenApp(
        environment: MobileEnvironment.development,
        authStatus: MobileAuthStatus.authenticated,
        capabilities: capabilities,
        contactsRepository: const SyntheticContactsRepository(),
      ),
    );

    expect(find.text('Contacts'), findsOneWidget);
  });

  testWidgets(
    'shows duties in a regular app and hides diagnostics on request',
    (tester) async {
      await tester.pumpWidget(
        GoldenApp(
          environment: MobileEnvironment.development,
          configuration: SyntheticMobileFixture.configuration,
          authStatus: MobileAuthStatus.authenticated,
          capabilities: _eventsCapabilities(),
          eventsRepository: SyntheticEventsRepository(today: DateTime.now()),
          showDiagnostics: false,
        ),
      );

      expect(find.text('Events'), findsOneWidget);
      expect(find.text('Duties'), findsOneWidget);
      expect(find.text('Diagnostics'), findsNothing);
    },
  );

  testWidgets('hides duties in a live preview', (tester) async {
    await tester.pumpWidget(
      GoldenApp(
        environment: MobileEnvironment.development,
        configuration: _previewConfiguration(),
        authStatus: MobileAuthStatus.authenticated,
        capabilities: _eventsCapabilities(),
        eventsRepository: SyntheticEventsRepository(today: DateTime.now()),
      ),
    );

    expect(find.text('Events'), findsOneWidget);
    expect(find.text('Duties'), findsNothing);
  });

  testWidgets('hides the profile without the profile feature and permission', (
    tester,
  ) async {
    var loads = 0;
    Future<MobileUserProfile> loadProfile() async {
      loads += 1;

      return const MobileUserProfile(
        name: 'Synthetic Tester',
        email: 'tester@example.invalid',
      );
    }

    for (final capabilities in [
      null,
      _eventsCapabilities(),
      MobileRuntimeCapabilities(
        schemaVersion: 1,
        features: const ['profile'],
        permissions: const [],
        importsEnabled: false,
        importTypes: const {},
      ),
    ]) {
      await tester.pumpWidget(
        GoldenApp(
          environment: MobileEnvironment.development,
          authStatus: MobileAuthStatus.authenticated,
          capabilities: capabilities,
          loadProfile: loadProfile,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Profile'), findsNothing);
    }

    expect(loads, 0);
  });

  testWidgets('shows the profile and signs out from it', (tester) async {
    var signOuts = 0;

    await tester.pumpWidget(
      GoldenApp(
        environment: MobileEnvironment.development,
        authStatus: MobileAuthStatus.authenticated,
        capabilities: SyntheticMobileFixture.capabilities,
        loadProfile: () async => const MobileUserProfile(
          name: 'Synthetic Tester',
          email: 'tester@example.invalid',
        ),
        onSignIn: () async {},
        onSignOut: () async => signOuts += 1,
      ),
    );
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();

    expect(find.text('Synthetic Tester'), findsOneWidget);
    expect(find.text('tester@example.invalid'), findsOneWidget);

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();

    expect(signOuts, 1);
  });

  testWidgets('shows sanitized diagnostics', (tester) async {
    await tester.pumpWidget(
      GoldenApp(
        environment: MobileEnvironment.staging,
        authStatus: MobileAuthStatus.authenticated,
        capabilities: SyntheticMobileFixture.capabilities,
      ),
    );
    await tester.tap(find.text('Diagnostics'));
    await tester.pump();

    expect(find.text('staging.example.invalid'), findsOneWidget);
    expect(find.text('Synthetic User'), findsNothing);
    expect(find.textContaining('Bearer'), findsNothing);
  });

  testWidgets('previews contacts with synthetic data only', (tester) async {
    await tester.pumpWidget(
      GoldenApp(
        environment: MobileEnvironment.development,
        authStatus: MobileAuthStatus.authenticated,
        capabilities: SyntheticMobileFixture.capabilities,
        contactsRepository: const SyntheticContactsRepository(),
      ),
    );
    await tester.tap(find.text('Contacts'));
    await tester.pumpAndSettle();

    expect(find.text('Erika Beispiel'), findsOneWidget);
    expect(find.textContaining('erika@example.invalid'), findsOneWidget);
    expect(find.textContaining('@ngo.tools'), findsNothing);
  });

  testWidgets('previews events and duties with synthetic data only', (
    tester,
  ) async {
    final capabilities = MobileRuntimeCapabilities(
      schemaVersion: 1,
      features: const ['events', 'profile'],
      permissions: const ['profile:read'],
      importsEnabled: false,
      importTypes: const {},
    );

    await tester.pumpWidget(
      GoldenApp(
        environment: MobileEnvironment.development,
        configuration: SyntheticMobileFixture.configuration,
        authStatus: MobileAuthStatus.authenticated,
        capabilities: capabilities,
        eventsRepository: SyntheticEventsRepository(today: DateTime.now()),
        showDuties: true,
      ),
    );
    await tester.tap(find.text('Events'));
    await tester.pumpAndSettle();

    expect(find.text('Mitarbeiterschulung Technik'), findsOneWidget);
    expect(find.text('You: Technik'), findsOneWidget);
    expect(find.text('Contacts'), findsNothing);

    await tester.tap(find.text('Duties'));
    await tester.pumpAndSettle();

    expect(find.text('PLEASE GIVE YOUR AVAILABILITY · 2'), findsOneWidget);
    expect(find.textContaining('@ngo.tools'), findsNothing);
  });

  testWidgets('offers sign-in and marks a live preview', (tester) async {
    var signIns = 0;
    final preview = _previewConfiguration();

    await tester.pumpWidget(
      GoldenApp(
        environment: MobileEnvironment.development,
        configuration: preview,
        onSignIn: () async => signIns += 1,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Live preview with real data: only the approved access, ends after 8 hours.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Sign in with NGO.Tools'));
    await tester.pump();

    expect(signIns, 1);
  });

  testWidgets('asks the chat before signing out', (tester) async {
    var signOuts = 0;
    var allowed = false;
    final asked = <bool>[];

    await tester.pumpWidget(
      GoldenApp(
        environment: MobileEnvironment.development,
        authStatus: MobileAuthStatus.authenticated,
        onSignIn: () async {},
        onSignOut: () async => signOuts += 1,
        confirmSignOut: (context, {required isGerman}) async {
          asked.add(isGerman);

          return allowed;
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();

    expect(asked, [false]);
    expect(signOuts, 0);

    allowed = true;
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();

    expect(signOuts, 1);
  });

  testWidgets('shows the chat only with the booked chat feature', (
    tester,
  ) async {
    Future<void> pump(List<String> features) => tester.pumpWidget(
      GoldenApp(
        environment: MobileEnvironment.development,
        authStatus: MobileAuthStatus.authenticated,
        capabilities: MobileRuntimeCapabilities(
          schemaVersion: 1,
          features: features,
          permissions: const ['profile:read'],
          importsEnabled: false,
          importTypes: const {},
        ),
        chatBuilder: (context, {required isGerman}) =>
            const Text('synthetic chat'),
      ),
    );

    await pump(const ['profile']);
    expect(find.text('Chat'), findsNothing);

    await pump(const ['profile', 'chat']);
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    expect(find.text('synthetic chat'), findsOneWidget);
  });
}

MobileRuntimeCapabilities _eventsCapabilities() => MobileRuntimeCapabilities(
  schemaVersion: 1,
  features: const ['events'],
  permissions: const ['profile:read'],
  importsEnabled: false,
  importTypes: const {},
);

MobileAppConfiguration _previewConfiguration() => MobileAppConfiguration(
  appId: 'prv_01J00000000000000000000000',
  tenant: 'synthetic-demo',
  defaultLocale: 'de',
  locales: const ['de', 'en'],
  environments: {
    MobileEnvironment.development: MobileEnvironmentConfiguration(
      environment: MobileEnvironment.development,
      id: 'env_01J00000000000000000000009',
      apiBaseUrl: Uri.https('synthetic-demo.example.invalid', '/api/v3'),
      configRevision: 'cfg_01J00000000000000000000009',
      attestationMode: MobileAttestationMode.disabled,
      oidc: MobileOidcConfiguration(
        issuer: Uri.https('identity.example.invalid', '/realms/synthetic'),
        clientId: 'mobile-preview-01j00000000000000000000000',
        redirectUri: Uri.parse(
          'ngotools-01j00000000000000000000000://oauth/callback',
        ),
        scopes: const ['openid', 'profile', 'email'],
      ),
    ),
  },
);
