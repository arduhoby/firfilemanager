import '../../../../core/commands/command_id.dart';
import '../command_action.dart';
import '../command_predicates.dart';

class CopyToOtherPanelCommand extends DelegatingFileCommand {
  CopyToOtherPanelCommand(CommandAction action)
    : super(
        id: CommandId.copyToOtherPanel,
        action: action,
        availability: CommandPredicates.hasEffectiveEntries,
      );
}
