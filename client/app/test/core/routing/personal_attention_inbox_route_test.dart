import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:mocktail/mocktail.dart";
import "package:sesori_app_ui/sesori_app_ui.dart";
import "package:sesori_dart_core/sesori_dart_core.dart";
import "package:sesori_mobile/core/sesori_personal_build.dart";
import "package:sesori_shared/sesori_shared.dart";

import "../../helpers/test_helpers.dart";
import "adaptive_session_router_test_harness.dart";

// Catch a missing Personal Home provider/callback, a wrong displayed-root route,
// or a stale row opening after disconnect. Only transport reads are fixtures;
// Home, its SessionScope, the inbox cubit/sheet and the app router stay real.
void main() {
  setUpAll(registerAllFallbackValues);

  Future<AdaptiveSessionRouterTestHarness> pumpHome({required WidgetTester tester}) async {
    final harness = AdaptiveSessionRouterTestHarness();
    await harness.setUp(
      initialLocation: "/sessions",
      currentRouteDef: AppRouteDef.home,
      sessionsByProject: {
        "p1": [adaptiveTestSession(projectId: "p1", id: "visible", title: "Visible fixture")],
      },
    );
    final waiting = adaptiveTestSession(projectId: "p1", id: "waiting", title: "Review fixture");
    when(() => harness.connectionService.currentStatus).thenAnswer((_) => harness.statusController.value);
    when(() => harness.sessionRepository.getSession(sessionId: "waiting")).thenAnswer(
      (_) async => ApiResponse.success(waiting),
    );
    when(() => harness.sessionRepository.getPendingQuestions(sessionId: "waiting")).thenAnswer(
      (_) async => ApiResponse.success(
        const PendingQuestionResponse(
          data: [
            PendingQuestion(
              id: "question",
              sessionID: "child",
              displaySessionId: "waiting",
              questions: [QuestionInfo(question: "Which approach?", header: "Approach")],
            ),
          ],
        ),
      ),
    );
    when(() => harness.sessionRepository.getPendingPermissions(sessionId: "waiting")).thenAnswer(
      (_) async => ApiResponse.success(const PendingPermissionResponse(data: [])),
    );
    when(() => harness.sessionDetailLoadService.loadMetadata(sessionId: "waiting")).thenAnswer(
      (_) async => SessionDetailMetadataLoadResult.found(session: waiting),
    );
    harness.sseEventTracker.emitSessionActivity({
      "p1": {
        "waiting": const SessionActivityInfo(
          awaitingInput: true,
          isRunning: true,
          lastUserActivityAt: null,
          updatedAt: null,
          sending: null,
        ),
      },
    });
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      harness.router.dispose();
      await harness.tearDown();
    });
    await tester.pumpWidget(harness.buildApp());
    await tester.pumpAndSettle();
    return harness;
  }

  testWidgets("Home exposes the needs-attention entry only in Personal builds", (tester) async {
    await pumpHome(tester: tester);

    expect(find.text("Visible fixture"), findsOneWidget);
    expect(find.byKey(const Key("home-attention-inbox")), sesoriPersonalBuild ? findsOneWidget : findsNothing);
    expect(tester.takeException(), isNull);
  });

  if (sesoriPersonalBuild) {
    testWidgets("Home inbox opens an off-page displayed root through the real session router", (tester) async {
      final harness = await pumpHome(tester: tester);
      expect(find.text("Review fixture"), findsNothing, reason: "the waiting session is not on Home's page");
      final rowPosition = tester.getTopLeft(find.text("Visible fixture"));

      await tester.tap(find.byKey(const Key("home-attention-inbox")));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey("attention-session-waiting")), findsOneWidget);
      expect(find.textContaining("Project One"), findsOneWidget);
      expect(tester.getTopLeft(find.text("Visible fixture")), rowPosition);

      await tester.tap(find.byKey(const ValueKey("attention-session-waiting")));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      final uri = Uri.parse(harness.currentLocation);
      expect(uri.path, "/sessions/p1/waiting");
      expect(uri.queryParameters["title"], "Review fixture");
      expect(uri.queryParameters["readOnly"], "false");
      expect(find.byKey(const ValueKey("session-detail-waiting")), findsOneWidget);
      expect(find.byKey(const ValueKey("attention-session-waiting")), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets("disconnect invalidates an open Home inbox instead of opening the old session", (tester) async {
      final harness = await pumpHome(tester: tester);
      await tester.tap(find.byKey(const Key("home-attention-inbox")));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey("attention-session-waiting")), findsOneWidget);

      harness.statusController.add(
        const ConnectionStatus.bridgeOffline(
          config: ServerConnectionConfig(relayHost: "relay.example.com", authToken: null, bridgeId: null),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey("attention-session-waiting")), findsNothing);
      expect(find.text("Reconnect to check requests on this computer."), findsOneWidget);
      expect(find.text("No questions or permissions waiting."), findsNothing);
      expect(harness.currentLocation, "/sessions");
      expect(tester.takeException(), isNull);
    });
  }
}
