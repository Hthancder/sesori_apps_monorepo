import "dart:async";

import "package:mocktail/mocktail.dart";
import "package:rxdart/rxdart.dart";
import "package:sesori_dart_core/sesori_dart_core.dart";
import "package:sesori_dart_core/src/cubits/attention_inbox/attention_inbox_cubit.dart";
import "package:sesori_dart_core/src/cubits/attention_inbox/attention_inbox_state.dart";
import "package:sesori_shared/sesori_shared.dart";
import "package:test/test.dart";

import "../../helpers/test_helpers.dart";

class _MockProjectInventory extends Mock implements ProjectInventoryService {}

class _MockSseEventTracker extends Mock implements SseEventTracker {}

class _MockConnectionService extends Mock implements ConnectionService {}

const _project = ProjectSummary(id: "project", name: "Fixture project", path: "/fixture", time: null);
const _waiting = SessionActivityInfo(
  awaitingInput: true,
  isRunning: true,
  lastUserActivityAt: null,
  updatedAt: null,
  sending: null,
);
const _question = PendingQuestion(
  id: "question",
  sessionID: "child",
  displaySessionId: "outside-page",
  questions: [QuestionInfo(question: "Which approach?", header: "Approach")],
);
const _permission = PendingPermission(
  id: "permission",
  sessionID: "outside-page",
  displaySessionId: null,
  tool: "write",
  description: "Allow this edit?",
);

ConnectionStatus _connected({required String bridgeId}) => ConnectionStatus.connected(
  config: ServerConnectionConfig(relayHost: "fixture", authToken: "fixture", bridgeId: bridgeId),
  health: testHealthResponse(),
);

void main() {
  late MockSessionRepository sessions;
  late _MockProjectInventory inventory;
  late _MockSseEventTracker tracker;
  late _MockConnectionService connection;
  late BehaviorSubject<Map<String, Map<String, SessionActivityInfo>>> activity;
  late BehaviorSubject<ProjectListState> projects;
  late BehaviorSubject<ConnectionStatus> statuses;
  late StreamController<SseEvent> events;
  late StreamController<void> stale;

  setUpAll(() {
    registerFallbackValue(
      const SessionPageRequest(
        mode: SessionPageMode.active,
        projectId: null,
        query: null,
        filter: SessionPageFilter.all,
        cursor: null,
        limit: 1,
      ),
    );
  });

  setUp(() {
    sessions = MockSessionRepository();
    inventory = _MockProjectInventory();
    tracker = _MockSseEventTracker();
    connection = _MockConnectionService();
    activity = BehaviorSubject.seeded({
      "project": {"outside-page": _waiting},
    });
    projects = BehaviorSubject.seeded(
      const ProjectListState.loaded(projects: [_project], folderProjects: [_project], scratchProject: null),
    );
    statuses = BehaviorSubject.seeded(_connected(bridgeId: "one"));
    events = StreamController.broadcast();
    stale = StreamController.broadcast();
    when(() => tracker.sessionActivity).thenAnswer((_) => activity.stream);
    when(() => tracker.currentSessionActivity).thenAnswer((_) => activity.value);
    when(() => inventory.state).thenAnswer((_) => projects.value);
    when(() => inventory.stateStream).thenAnswer((_) => projects.stream);
    when(() => connection.currentStatus).thenAnswer((_) => statuses.value);
    when(() => connection.status).thenAnswer((_) => statuses.stream);
    when(() => connection.events).thenAnswer((_) => events.stream);
    when(() => connection.dataMayBeStale).thenAnswer((_) => stale.stream);
    when(() => sessions.getSession(sessionId: any(named: "sessionId"))).thenAnswer(
      (call) async => ApiResponse.success(
        testSession(id: call.namedArguments[#sessionId] as String).copyWith(projectID: "project"),
      ),
    );
    when(() => sessions.getPendingQuestions(sessionId: any(named: "sessionId"))).thenAnswer(
      (_) async => ApiResponse.success(const PendingQuestionResponse(data: [_question])),
    );
    when(() => sessions.getPendingPermissions(sessionId: any(named: "sessionId"))).thenAnswer(
      (_) async => ApiResponse.success(const PendingPermissionResponse(data: [_permission])),
    );
    addTearDown(activity.close);
    addTearDown(projects.close);
    addTearDown(statuses.close);
    addTearDown(events.close);
    addTearDown(stale.close);
  });

  AttentionInboxCubit create() {
    final cubit = AttentionInboxCubit(
      sessionRepository: sessions,
      projectInventory: inventory,
      sseEventTracker: tracker,
      connectionService: connection,
    );
    addTearDown(cubit.close);
    return cubit;
  }

  AttentionInboxLoaded loaded({required AttentionInboxCubit cubit}) {
    expect(cubit.state, isA<AttentionInboxLoaded>());
    return cubit.state as AttentionInboxLoaded;
  }

  // Restricting the inbox to the visible session page would lose this row.
  test("finds a waiting session outside the loaded page and keeps child request ownership", () async {
    final cubit = create();
    await pumpEventQueue();

    final state = loaded(cubit: cubit);
    expect(state.items.map((item) => item.session.id), ["outside-page"]);
    expect(state.items.single.project.name, "Fixture project");
    expect(state.items.single.questions.single.sessionID, "child");
    expect(state.items.single.permissions.single.description, "Allow this edit?");
    expect(cubit.sessionToOpen(sessionId: "outside-page")?.id, "outside-page");
    verifyNever(() => sessions.getSessionPage(request: any(named: "request")));
  });

  // awaitingInput is a candidate signal, not proof of a pending request.
  test("excludes non-waiting, archived and already-resolved sessions", () async {
    activity.add({
      "project": {
        "running": _waiting.copyWith(awaitingInput: false),
        "archived": _waiting,
        "resolved": _waiting,
      },
    });
    when(() => sessions.getSession(sessionId: "archived")).thenAnswer(
      (_) async => ApiResponse.success(
        testSession(id: "archived").copyWith(
          projectID: "project",
          time: const SessionTime(created: 1, updated: 2, archived: 3),
        ),
      ),
    );
    when(() => sessions.getPendingQuestions(sessionId: "resolved")).thenAnswer(
      (_) async => ApiResponse.success(const PendingQuestionResponse(data: [])),
    );
    when(() => sessions.getPendingPermissions(sessionId: "resolved")).thenAnswer(
      (_) async => ApiResponse.success(const PendingPermissionResponse(data: [])),
    );
    final cubit = create();
    await pumpEventQueue();

    expect(loaded(cubit: cubit).items, isEmpty);
    expect(loaded(cubit: cubit).unavailableSessionCount, 0);
    verifyNever(() => sessions.getSession(sessionId: "running"));
  });

  // A reply on a different device need not change the summary candidate yet.
  test("removes a request answered elsewhere without waiting for another summary", () async {
    final cubit = create();
    await pumpEventQueue();
    expect(loaded(cubit: cubit).items, hasLength(1));
    when(() => sessions.getPendingQuestions(sessionId: "outside-page")).thenAnswer(
      (_) async => ApiResponse.success(const PendingQuestionResponse(data: [])),
    );
    when(() => sessions.getPendingPermissions(sessionId: "outside-page")).thenAnswer(
      (_) async => ApiResponse.success(const PendingPermissionResponse(data: [])),
    );
    events.add(
      SseEvent(
        data: const SesoriSseEvent.questionReplied(
          requestID: "question",
          sessionID: "child",
          displaySessionId: "outside-page",
        ),
      ),
    );
    await pumpEventQueue();

    expect(loaded(cubit: cubit).items, isEmpty);
    expect(cubit.sessionToOpen(sessionId: "outside-page"), isNull);
  });

  test("blocks old rows offline and revalidates after reconnect", () async {
    final cubit = create();
    await pumpEventQueue();
    expect(loaded(cubit: cubit).items, hasLength(1));
    statuses.add(
      const ConnectionStatus.bridgeOffline(
        config: ServerConnectionConfig(relayHost: "fixture", authToken: "fixture", bridgeId: "one"),
      ),
    );
    await pumpEventQueue();

    expect(cubit.state, isA<AttentionInboxOffline>());
    expect(cubit.sessionToOpen(sessionId: "outside-page"), isNull);
    when(() => sessions.getPendingQuestions(sessionId: "outside-page")).thenAnswer(
      (_) async => ApiResponse.success(const PendingQuestionResponse(data: [])),
    );
    when(() => sessions.getPendingPermissions(sessionId: "outside-page")).thenAnswer(
      (_) async => ApiResponse.success(const PendingPermissionResponse(data: [])),
    );
    statuses.add(_connected(bridgeId: "one"));
    await pumpEventQueue();
    expect(loaded(cubit: cubit).items, isEmpty);
  });

  // The user can change computers while a read to the first is still pending.
  test("a read from the previous computer cannot overwrite the new inbox", () async {
    final oldRead = Completer<ApiResponse<Session>>();
    when(() => sessions.getSession(sessionId: "outside-page")).thenAnswer((_) => oldRead.future);
    final cubit = create();
    await pumpEventQueue();

    statuses.add(
      const ConnectionStatus.reconnecting(
        config: ServerConnectionConfig(relayHost: "fixture", authToken: "fixture", bridgeId: "two"),
      ),
    );
    activity.add({});
    await pumpEventQueue();
    expect(cubit.sessionToOpen(sessionId: "outside-page"), isNull);
    statuses.add(_connected(bridgeId: "two"));
    await pumpEventQueue();
    expect(loaded(cubit: cubit).items, isEmpty);

    oldRead.complete(ApiResponse.success(testSession(id: "outside-page").copyWith(projectID: "project")));
    await pumpEventQueue();
    expect(loaded(cubit: cubit).items, isEmpty);
  });

  test("shows read failure instead of all-clear and retries", () async {
    when(() => sessions.getPendingPermissions(sessionId: "outside-page")).thenAnswer(
      (_) async => ApiResponse.error(ApiError.generic()),
    );
    final cubit = create();
    await pumpEventQueue();
    expect(cubit.state, isA<AttentionInboxFailed>());
    expect(cubit.sessionToOpen(sessionId: "outside-page"), isNull);

    when(() => sessions.getPendingPermissions(sessionId: "outside-page")).thenAnswer(
      (_) async => ApiResponse.success(const PendingPermissionResponse(data: [_permission])),
    );
    await cubit.refresh();
    expect(loaded(cubit: cubit).items, hasLength(1));
  });

  test("a partially unavailable inbox does not claim everything was checked", () async {
    activity.add({
      "project": {"outside-page": _waiting, "unavailable": _waiting},
    });
    when(() => sessions.getSession(sessionId: "unavailable")).thenAnswer(
      (_) async => ApiResponse.error(ApiError.generic()),
    );
    final cubit = create();
    await pumpEventQueue();

    final state = loaded(cubit: cubit);
    expect(state.items.map((item) => item.session.id), ["outside-page"]);
    expect(state.unavailableSessionCount, 1);
  });
}
