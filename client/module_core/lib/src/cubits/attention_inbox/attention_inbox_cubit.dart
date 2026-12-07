import "dart:async";

import "package:bloc/bloc.dart";
import "package:rxdart/rxdart.dart";
import "package:sesori_auth/sesori_auth.dart";
import "package:sesori_shared/sesori_shared.dart";

import "../../capabilities/server_connection/connection_service.dart";
import "../../capabilities/server_connection/models/connection_status.dart";
import "../../errors/api_error_remote_failure_x.dart";
import "../../logging/logging.dart";
import "../../repositories/session_repository.dart";
import "../../services/models/project_list_state.dart";
import "../../services/project_inventory_service.dart";
import "../../services/sse_event_tracker.dart";
import "attention_inbox_state.dart";

/// Verifies the current computer's waiting sessions independently of Home's page.
/// Requests stay owned by the existing session screen; this inbox only opens it.
class AttentionInboxCubit extends Cubit<AttentionInboxState> {
  AttentionInboxCubit({
    required SessionRepository sessionRepository,
    required ProjectInventoryService projectInventory,
    required SseEventTracker sseEventTracker,
    required ConnectionService connectionService,
  }) : _sessionRepository = sessionRepository,
       _projectInventory = projectInventory,
       _sseEventTracker = sseEventTracker,
       _connectionService = connectionService,
       _targetBridgeId = connectionService.currentStatus.targetBridgeId,
       super(const AttentionInboxLoading(items: [])) {
    _subscriptions.add(_connectionService.status.skip(1).listen(_onStatus));
    _subscriptions.add(
      MergeStream<void>([
        _sseEventTracker.sessionActivity.skip(1),
        _projectInventory.stateStream.skip(1),
        _connectionService.dataMayBeStale,
        _connectionService.events.where(
          (event) => switch (event.data) {
            SesoriQuestionAsked() ||
            SesoriQuestionReplied() ||
            SesoriQuestionRejected() ||
            SesoriPermissionAsked() ||
            SesoriPermissionReplied() ||
            SesoriPermissionUpdated() ||
            SesoriSessionUpdated() ||
            SesoriSessionDeleted() => true,
            _ => false,
          },
        ),
      ]).debounceTime(Duration.zero).listen((_) => unawaited(refresh())),
    );
    unawaited(refresh());
  }

  final SessionRepository _sessionRepository;
  final ProjectInventoryService _projectInventory;
  final SseEventTracker _sseEventTracker;
  final ConnectionService _connectionService;
  final CompositeSubscription _subscriptions = CompositeSubscription();
  int _generation = 0;
  String? _targetBridgeId;

  void _onStatus(ConnectionStatus status) {
    if (isClosed) return;
    final changedComputer = status.targetBridgeId != _targetBridgeId;
    _targetBridgeId = status.targetBridgeId;
    if (status is! ConnectionConnected) {
      _generation++;
      emit(const AttentionInboxOffline());
      return;
    }
    if (changedComputer) emit(const AttentionInboxLoading(items: []));
    unawaited(refresh());
  }

  /// Retains the rows while checking, but revokes their navigation eligibility.
  Future<void> refresh() async {
    if (isClosed) return;
    final load = ++_generation;
    final status = _connectionService.currentStatus;
    if (status is! ConnectionConnected) {
      emit(const AttentionInboxOffline());
      return;
    }
    final bridgeId = status.targetBridgeId;
    final previous = bridgeId == _targetBridgeId
        ? switch (state) {
            AttentionInboxLoaded(:final items) || AttentionInboxLoading(:final items) => items,
            _ => const <AttentionInboxItem>[],
          }
        : const <AttentionInboxItem>[];
    _targetBridgeId = bridgeId;
    emit(AttentionInboxLoading(items: previous));

    final inventory = _projectInventory.state;
    if (inventory case ProjectListFailed(:final reason)) {
      emit(AttentionInboxFailed(reason: reason));
      return;
    }
    // The inventory's next stream value resumes loading, including on a switch.
    if (inventory is! ProjectListLoaded) return;
    final projects = {for (final project in inventory.projects) project.id: project};
    final candidates = {
      for (final sessions in _sseEventTracker.currentSessionActivity.values)
        for (final entry in sessions.entries)
          if (entry.value.awaitingInput) entry.key,
    };
    final items = <AttentionInboxItem>[];
    var unavailable = 0;
    var failureReason = RemoteFailureReason.unknown;
    for (final sessionId in candidates) {
      try {
        final session = await _read(response: _sessionRepository.getSession(sessionId: sessionId));
        if (!_isCurrent(load: load, bridgeId: bridgeId)) return;
        if (session.time?.archived != null) continue;
        final project = projects[session.projectID];
        if (project == null) {
          unavailable++;
          continue;
        }
        final questions = await _read(response: _sessionRepository.getPendingQuestions(sessionId: sessionId));
        if (!_isCurrent(load: load, bridgeId: bridgeId)) return;
        final permissions = await _read(response: _sessionRepository.getPendingPermissions(sessionId: sessionId));
        if (!_isCurrent(load: load, bridgeId: bridgeId)) return;
        if (questions.data.isEmpty && permissions.data.isEmpty) continue;
        items.add(
          AttentionInboxItem(
            session: session,
            project: project,
            questions: questions.data,
            permissions: permissions.data,
          ),
        );
      } on ApiError catch (error) {
        if (!_isCurrent(load: load, bridgeId: bridgeId)) return;
        unavailable++;
        failureReason = error.remoteFailureReason;
      } on Object catch (error, stackTrace) {
        if (!_isCurrent(load: load, bridgeId: bridgeId)) return;
        logw("Failed to check a waiting session", error, stackTrace);
        unavailable++;
      }
    }
    if (!_isCurrent(load: load, bridgeId: bridgeId)) return;
    if (items.isEmpty && unavailable > 0) {
      emit(AttentionInboxFailed(reason: failureReason));
    } else {
      emit(AttentionInboxLoaded(items: items, unavailableSessionCount: unavailable));
    }
  }

  Future<T> _read<T>({required Future<ApiResponse<T>> response}) async => switch (await response) {
    SuccessResponse(:final data) => data,
    ErrorResponse(:final error) => throw error,
  };

  bool _isCurrent({required int load, required String? bridgeId}) =>
      !isClosed &&
      load == _generation &&
      _connectionService.currentStatus is ConnectionConnected &&
      _connectionService.currentStatus.targetBridgeId == bridgeId;

  Session? sessionToOpen({required String sessionId}) {
    // Consult the live connection too, before its asynchronous stream is delivered.
    if (_connectionService.currentStatus is! ConnectionConnected ||
        _connectionService.currentStatus.targetBridgeId != _targetBridgeId) {
      return null;
    }
    if (state case AttentionInboxLoaded(:final items)) {
      for (final item in items) {
        if (item.session.id == sessionId) return item.session;
      }
    }
    return null;
  }

  @override
  Future<void> close() async {
    _generation++;
    await _subscriptions.cancel();
    return super.close();
  }
}
