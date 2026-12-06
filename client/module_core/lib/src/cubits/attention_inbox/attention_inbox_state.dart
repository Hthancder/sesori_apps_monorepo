import "package:sesori_shared/sesori_shared.dart";

import "../../errors/remote_failure_reason.dart";

/// A root session with requests that the bridge still reports as pending.
final class AttentionInboxItem {
  AttentionInboxItem({
    required this.session,
    required this.project,
    required List<PendingQuestion> questions,
    required List<PendingPermission> permissions,
  }) : questions = List.unmodifiable(questions),
       permissions = List.unmodifiable(permissions);

  final Session session;
  final ProjectSummary project;
  final List<PendingQuestion> questions;
  final List<PendingPermission> permissions;
}

sealed class const AttentionInboxState();

/// Previous rows stay in place while revalidating, but cannot be opened.
final class AttentionInboxLoading extends AttentionInboxState {
  const AttentionInboxLoading({required this.items});

  final List<AttentionInboxItem> items;
}

final class AttentionInboxLoaded extends AttentionInboxState {
  AttentionInboxLoaded({
    required List<AttentionInboxItem> items,
    required this.unavailableSessionCount,
  }) : items = List.unmodifiable(items);

  final List<AttentionInboxItem> items;

  /// Failed reads are not an empty/all-clear inbox.
  final int unavailableSessionCount;
}

final class const AttentionInboxOffline() extends AttentionInboxState;

final class const AttentionInboxFailed({required final RemoteFailureReason reason}) extends AttentionInboxState;
