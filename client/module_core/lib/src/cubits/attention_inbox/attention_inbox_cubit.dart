import "package:bloc/bloc.dart";
import "package:sesori_shared/sesori_shared.dart";

import "../../capabilities/server_connection/connection_service.dart";
import "../../repositories/session_repository.dart";
import "../../services/project_inventory_service.dart";
import "../../services/sse_event_tracker.dart";
import "attention_inbox_state.dart";

/// RED checkpoint: the contract compiles, but pending-session loading is not
/// implemented yet. The focused cloud test must fail before this is wired to UI.
class AttentionInboxCubit extends Cubit<AttentionInboxState> {
  AttentionInboxCubit({
    required SessionRepository sessionRepository,
    required ProjectInventoryService projectInventory,
    required SseEventTracker sseEventTracker,
    required ConnectionService connectionService,
  }) : super(const AttentionInboxLoading(items: []));

  Future<void> refresh() async {}

  Session? sessionToOpen({required String sessionId}) => null;
}
