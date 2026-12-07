import "package:sesori_shared/sesori_shared.dart";

import "../../errors/remote_failure_reason.dart";

/// A root session with requests that the bridge still reports as pending.
final class AttentionInboxItem({
  required final Session session,
  required final ProjectSummary project,
  required List<PendingQuestion> questions,
  required List<PendingPermission> permissions,
}) {
  final List<PendingQuestion> questions = List.unmodifiable(questions);
  final List<PendingPermission> permissions = List.unmodifiable(permissions);
}

sealed class const AttentionInboxState();

/// Previous rows stay in place while revalidating, but cannot be opened.
final class const AttentionInboxLoading({required final List<AttentionInboxItem> items}) extends AttentionInboxState;

final class AttentionInboxLoaded({
  required List<AttentionInboxItem> items,

  /// Failed reads are not an empty/all-clear inbox.
  required final int unavailableSessionCount,
}) extends AttentionInboxState {
  final List<AttentionInboxItem> items = List.unmodifiable(items);
}

final class const AttentionInboxOffline() extends AttentionInboxState;

final class const AttentionInboxFailed({required final RemoteFailureReason reason}) extends AttentionInboxState;
