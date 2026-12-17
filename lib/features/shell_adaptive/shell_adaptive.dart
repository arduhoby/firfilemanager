import 'package:flutter/material.dart';

import '../../core/platform/llama_server_locator.dart';
import '../assistant/assistant_model_offer.dart';

import 'double_back_exit_wrapper.dart';
import 'dual_pane_shell.dart';
import 'layout_resolver.dart';
import 'mobile_shell.dart';

/// The adaptive shell that switches between dual-pane and category layouts
/// based on screen size and orientation.
///
/// This is the top-level container for the file manager UI. It wraps the
/// router's child widget and provides the appropriate shell layout.
class ShellAdaptive extends StatelessWidget {
  const ShellAdaptive({
    required this.child,
    super.key,
  });

  /// The router child widget to display inside the shell
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final layout = LayoutResolver.resolve(context);

    return DoubleBackExitWrapper(
      child: SafeArea(
        top: true,
        bottom: false,
        child: switch (layout) {
          ShellLayout.dualPane => AssistantModelOffer(
            supported: localAssistantSupported,
            child: DualPaneShell(child: child),
          ),
          ShellLayout.category => const MobileShell(),
          ShellLayout.singleWithToggle => const MobileShell(),
        },
      ),
    );
  }
}
