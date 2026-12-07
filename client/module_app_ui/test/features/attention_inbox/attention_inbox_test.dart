import "dart:async";

import "package:bloc_test/bloc_test.dart";
import "package:flutter_bloc/flutter_bloc.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:mocktail/mocktail.dart";
import "package:sesori_app_ui/sesori_app_ui.dart";
import "package:sesori_dart_core/sesori_dart_core.dart";
import "package:sesori_dart_core/testing.dart";
import "package:sesori_shared/sesori_shared.dart";
import "package:theme_prego/module_prego.dart";

class _MockAttentionInboxCubit() extends MockCubit<AttentionInboxState> implements AttentionInboxCubit;

const _project = ProjectSummary(id: "project", name: "Fixture project", path: "/fixture", time: null);

AttentionInboxItem _item() => AttentionInboxItem(
  session: testSession(id: "session").copyWith(projectID: "project", title: "Review fixture"),
  project: _project,
  questions: const [
    PendingQuestion(
      id: "question",
      sessionID: "child",
      displaySessionId: "session",
      questions: [QuestionInfo(question: "Which approach?", header: "Approach")],
    ),
  ],
  permissions: const [
    PendingPermission(
      id: "permission",
      sessionID: "session",
      displaySessionId: null,
      tool: "write",
      description: "Allow fixture edit?",
    ),
  ],
);

void main() {
  late _MockAttentionInboxCubit cubit;
  late StreamController<AttentionInboxState> states;
  late List<Session> opened;

  setUp(() {
    cubit = _MockAttentionInboxCubit();
    states = StreamController.broadcast();
    opened = [];
    when(() => cubit.refresh()).thenAnswer((_) async {});
    when(() => cubit.sessionToOpen(sessionId: "session")).thenAnswer((_) => _item().session);
    addTearDown(states.close);
  });

  Future<void> pump({required WidgetTester tester, required AttentionInboxState state}) async {
    whenListen(cubit, states.stream, initialState: state);
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BlocProvider<AttentionInboxCubit>.value(
        value: cubit,
        child: MaterialApp(
          theme: buildPregoThemeData(brightness: Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  AttentionInboxButton(
                    onPressed: () => unawaited(
                      showAttentionInboxSheet(
                        context: context,
                        onOpenSession: ({required session, required projectName}) => opened.add(session),
                      ),
                    ),
                  ),
                  const Text("Home list stays here", key: Key("fixture-home-list")),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets("the fixed opener does not move Home when the pending count changes", (tester) async {
    await pump(
      tester: tester,
      state: AttentionInboxLoaded(items: [], unavailableSessionCount: 0),
    );
    final listTop = tester.getTopLeft(find.byKey(const Key("fixture-home-list")));
    final buttonRect = tester.getRect(find.byKey(const Key("home-attention-inbox")));
    states.add(AttentionInboxLoaded(items: [_item()], unavailableSessionCount: 0));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.byKey(const Key("fixture-home-list"))), listTop);
    expect(tester.getRect(find.byKey(const Key("home-attention-inbox"))), buttonRect);
    expect(find.bySemanticsLabel("Needs you, 1 session"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a sheet names session, project and blockers and only navigates to the current session", (tester) async {
    await pump(
      tester: tester,
      state: AttentionInboxLoaded(items: [_item()], unavailableSessionCount: 0),
    );
    await tester.tap(find.byKey(const Key("home-attention-inbox")));
    await tester.pumpAndSettle();

    expect(find.text("Review fixture"), findsOneWidget);
    expect(find.textContaining("Fixture project"), findsOneWidget);
    expect(find.textContaining("Question and permission"), findsOneWidget);
    expect(find.text("Approve"), findsNothing);
    expect(find.text("Send"), findsNothing);
    await tester.tap(find.byKey(const ValueKey("attention-session-session")));
    await tester.pumpAndSettle();

    expect(opened.map((session) => session.id), ["session"]);
    expect(find.text("Review fixture"), findsNothing);
    verify(() => cubit.sessionToOpen(sessionId: "session")).called(1);
  });

  testWidgets("revalidating rows remain visible but cannot navigate", (tester) async {
    await pump(
      tester: tester,
      state: AttentionInboxLoading(items: [_item()]),
    );
    await tester.tap(find.byKey(const Key("home-attention-inbox")));
    await tester.pumpAndSettle();
    expect(find.text("Review fixture"), findsOneWidget);
    await tester.tap(find.text("Review fixture"));
    expect(opened, isEmpty);
    verifyNever(() => cubit.sessionToOpen(sessionId: "session"));
  });

  testWidgets("offline replaces actionable content and cannot look like all-clear", (tester) async {
    await pump(
      tester: tester,
      state: AttentionInboxLoaded(items: [_item()], unavailableSessionCount: 0),
    );
    await tester.tap(find.byKey(const Key("home-attention-inbox")));
    await tester.pumpAndSettle();
    states.add(const AttentionInboxOffline());
    await tester.pumpAndSettle();

    expect(find.text("Review fixture"), findsNothing);
    expect(find.text("Reconnect to check requests on this computer."), findsOneWidget);
    expect(find.text("No questions or permissions waiting."), findsNothing);
    expect(opened, isEmpty);
  });

  testWidgets("partial failure is explicit and retry uses the inbox refresh boundary", (tester) async {
    await pump(
      tester: tester,
      state: AttentionInboxLoaded(items: [_item()], unavailableSessionCount: 2),
    );
    await tester.tap(find.byKey(const Key("home-attention-inbox")));
    await tester.pumpAndSettle();

    expect(find.text("2 sessions could not be checked."), findsOneWidget);
    expect(find.text("No questions or permissions waiting."), findsNothing);
    await tester.tap(find.byKey(const Key("attention-inbox-retry")));
    await tester.pumpAndSettle();
    // Opening the sheet also revalidates it.
    verify(() => cubit.refresh()).called(2);
  });
}
