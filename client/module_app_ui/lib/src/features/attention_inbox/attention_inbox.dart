import "package:flutter/widgets.dart";
import "package:sesori_shared/sesori_shared.dart";

typedef OpenAttentionSession = void Function({required Session session, required String projectName});

/// RED checkpoint: the fixed Home slot exists; inbox presentation is not wired.
class const AttentionInboxButton({super.key, required final VoidCallback onPressed}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => SizedBox.square(
    key: const Key("home-attention-inbox"),
    dimension: 44,
    child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onPressed),
  );
}

/// RED checkpoint: opening has no presentation until the widget contract fails.
Future<void> showAttentionInboxSheet({
  required BuildContext context,
  required OpenAttentionSession onOpenSession,
}) async {}
