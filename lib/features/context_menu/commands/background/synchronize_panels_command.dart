import '../../../../core/commands/command_availability.dart';
import '../../../../core/commands/command_id.dart';
import '../command_action.dart';

class SynchronizePanelsCommand extends DelegatingFileCommand {
  SynchronizePanelsCommand(CommandAction action)
    : super(
        id: CommandId.synchronizePanels,
        action: action,
        availability: (context) => context.targetPanelIds.isEmpty
            ? const CommandAvailability.disabled('Başka panel yok.')
            : const CommandAvailability.available(),
      );
}
