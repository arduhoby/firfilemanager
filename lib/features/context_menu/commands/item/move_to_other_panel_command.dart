import '../../../../core/commands/command_id.dart';
import '../command_action.dart';
import '../command_predicates.dart';

class MoveToOtherPanelCommand extends DelegatingFileCommand {
  MoveToOtherPanelCommand(CommandAction action)
    : super(
        id: CommandId.moveToOtherPanel,
        action: action,
        availability: CommandPredicates.hasEffectiveEntries,
      );
}
