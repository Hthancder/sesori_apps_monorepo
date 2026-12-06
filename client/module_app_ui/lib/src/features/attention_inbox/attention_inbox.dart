import "dart:async";

import "package:flutter_bloc/flutter_bloc.dart";
import "package:material_ui/material_ui.dart";
import "package:sesori_dart_core/sesori_dart_core.dart";
import "package:sesori_shared/sesori_shared.dart";
import "package:theme_prego/components/buttons/prego_buttons_solid.dart";
import "package:theme_prego/module_prego.dart";

import "../../extensions/build_context_x.dart";
import "../../l10n/app_localizations.dart";
import "../project_list/project_path_labels.dart";
import "../pull_request_watches/pull_request_watches_button.dart";

typedef OpenAttentionSession = void Function({required Session session, required String projectName});

/// A permanent Home slot. Count changes never resize or move the session list.
class const AttentionInboxButton({super.key, required final VoidCallback onPressed}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final loc = context.loc;
    final state = context.watch<AttentionInboxCubit>().state;
    final count = state is AttentionInboxLoaded ? state.items.length : 0;
    final label = switch (state) {
      AttentionInboxLoaded() => loc.attentionInboxButton(count),
      AttentionInboxLoading() => loc.attentionInboxButtonChecking,
      AttentionInboxOffline() => loc.attentionInboxButtonOffline,
      AttentionInboxFailed() => loc.attentionInboxButtonFailed,
    };
    return SizedBox.square(
      key: const Key("home-attention-inbox"),
      dimension: PregoButtonsIconGlassSize.lg.diameter,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          PregoButtonsIconGlass(
            icon: TablerRegular.message_question,
            size: PregoButtonsIconGlassSize.lg,
            semanticLabel: label,
            onPressed: onPressed,
          ),
          PositionedDirectional(
            top: -4,
            end: -4,
            child: IgnorePointer(child: PullRequestWatchesCountBadge(count: count)),
          ),
        ],
      ),
    );
  }
}

/// Revalidates the current computer, then presents its requests over Home.
/// Only the existing session screen owns answering questions or permissions.
Future<void> showAttentionInboxSheet({
  required BuildContext context,
  required OpenAttentionSession onOpenSession,
}) {
  final inbox = context.read<AttentionInboxCubit>();
  unawaited(inbox.refresh());
  return showPregoModal<void>(
    context: context,
    title: context.loc.attentionInboxTitle,
    builder: (sheetContext) => BlocProvider.value(
      value: inbox,
      child: _AttentionInboxBody(
        onOpenSession: ({required session, required projectName}) {
          // ignore: no_slop_linter/avoid_navigator_of, pops the pageless sheet this function presented
          Navigator.of(sheetContext).pop();
          onOpenSession(session: session, projectName: projectName);
        },
      ),
    ),
  );
}

class const _AttentionInboxBody({required final OpenAttentionSession onOpenSession}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final loc = context.loc;
    final inbox = context.read<AttentionInboxCubit>();
    final state = context.watch<AttentionInboxCubit>().state;
    final items = switch (state) {
      AttentionInboxLoaded(:final items) || AttentionInboxLoading(:final items) => items,
      _ => const <AttentionInboxItem>[],
    };
    final notice = switch (state) {
      AttentionInboxLoading() => loc.attentionInboxChecking,
      AttentionInboxOffline() => loc.attentionInboxOffline,
      AttentionInboxFailed() => loc.attentionInboxFailed,
      AttentionInboxLoaded(:final unavailableSessionCount) when unavailableSessionCount > 0 =>
        loc.attentionInboxUnavailable(unavailableSessionCount),
      AttentionInboxLoaded() => items.isEmpty ? loc.attentionInboxEmpty : loc.attentionInboxOpenHint,
    };
    final canRetry =
        state is AttentionInboxFailed || (state is AttentionInboxLoaded && state.unavailableSessionCount > 0);
    // The frame stays still while requests refresh, disappear or become offline.
    return SizedBox(
      height: MediaQuery.heightOf(context) * 0.6,
      child: ListView(
        primary: false,
        padding: const EdgeInsets.only(bottom: PregoSpacing.xl),
        children: [
          PregoGroupedRows(
            children: [
              PregoGroupedRow(
                icon: state is AttentionInboxOffline ? TablerRegular.wifi_off : TablerRegular.info_circle,
                title: Text(notice),
                trailing: canRetry
                    ? PregoButtonsSolid(
                        key: const Key("attention-inbox-retry"),
                        label: loc.attentionInboxRetry,
                        hierarchy: PregoButtonsSolidHierarchy.secondary,
                        size: PregoButtonsSolidSize.sm,
                        onPressed: () => unawaited(inbox.refresh()),
                      )
                    : null,
              ),
            ],
          ),
          const SizedBox(height: PregoSpacing.lg),
          PregoGroupedRows(
            children: [
              for (final item in items)
                PregoGroupedRow(
                  key: ValueKey("attention-session-${item.session.id}"),
                  icon: TablerRegular.message_question,
                  title: Text(
                    item.session.title ?? loc.sessionListUntitled,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    "${projectDisplayName(loc: loc, project: item.project)} · ${_reason(loc: loc, item: item)}",
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(TablerRegular.chevron_right),
                  onTap: state is! AttentionInboxLoaded
                      ? null
                      : () {
                          // Re-read live state too: the connection may have changed
                          // since this row's last frame was painted.
                          final session = inbox.sessionToOpen(sessionId: item.session.id);
                          if (session == null) return;
                          onOpenSession(
                            session: session,
                            projectName: projectDisplayName(loc: loc, project: item.project),
                          );
                        },
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _reason({required AppLocalizations loc, required AttentionInboxItem item}) =>
      item.questions.isNotEmpty && item.permissions.isNotEmpty
      ? loc.attentionInboxQuestionAndPermission
      : item.questions.isNotEmpty
      ? loc.attentionInboxQuestion
      : loc.attentionInboxPermission;
}
