import 'package:filesize/filesize.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'file_operations_service.dart';
import 'operation_manager/operation_job.dart';

/// Read-only view of the scheduler snapshots owned by [FileOperationsService].
class OperationsPage extends ConsumerWidget {
  const OperationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.read(fileOperationsServiceProvider.notifier);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.pending_actions_outlined),
            SizedBox(width: 10),
            Text('İşlemler'),
          ],
        ),
      ),
      body: StreamBuilder<List<OperationJobSnapshot>>(
        stream: service.operationSnapshots,
        initialData: service.operationSnapshot,
        builder: (context, snapshot) => OperationsList(
          operations: snapshot.data ?? const [],
          onCancel: service.cancelScheduledOperation,
        ),
      ),
    );
  }
}

class OperationsList extends StatelessWidget {
  const OperationsList({required this.operations, this.onCancel, super.key});

  final List<OperationJobSnapshot> operations;
  final bool Function(String operationId)? onCancel;

  @override
  Widget build(BuildContext context) {
    if (operations.isEmpty) {
      return const Center(child: Text('Gösterilecek işlem yok.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: operations.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) =>
          _OperationCard(operation: operations[index], onCancel: onCancel),
    );
  }
}

class _OperationCard extends StatelessWidget {
  const _OperationCard({required this.operation, this.onCancel});

  final OperationJobSnapshot operation;
  final bool Function(String operationId)? onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = operation.progress;
    return Card(
      key: ValueKey('operation-${operation.id}'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _iconFor(operation.type),
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    operation.label,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(_stateLabel(operation.state)),
              ],
            ),
            if (operation.source != null) _path('Kaynak', operation.source!),
            if (operation.target != null) _path('Hedef', operation.target!),
            if (operation.totalBytes != null) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 4),
              Text(
                '${filesize(operation.transferredBytes)} / ${filesize(operation.totalBytes!)}',
              ),
            ],
            if (operation.waitingForJobId != null)
              _detail('Bekleme nedeni', operation.waitingForJobId!),
            if (operation.errorSummary != null)
              _detail('Hata', operation.errorSummary!),
            if (_canCancel)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: ValueKey('cancel-operation-${operation.id}'),
                  onPressed: () => onCancel!(operation.id),
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('İptal'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  bool get _canCancel =>
      onCancel != null &&
      (operation.state == OperationJobState.queued ||
          operation.state == OperationJobState.waitingForResources ||
          operation.state == OperationJobState.running);

  Widget _path(String label, String path) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text('$label: $path', maxLines: 2, overflow: TextOverflow.ellipsis),
  );

  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text('$label: $value'),
  );
}

IconData _iconFor(OperationType type) => switch (type) {
  OperationType.copy => Icons.copy_outlined,
  OperationType.move => Icons.drive_file_move_outlined,
  OperationType.delete => Icons.delete_outline,
  OperationType.rename => Icons.drive_file_rename_outline,
  OperationType.createFolder => Icons.create_new_folder_outlined,
  OperationType.createFile => Icons.note_add_outlined,
  OperationType.synchronize => Icons.sync_outlined,
  OperationType.compress => Icons.archive_outlined,
  OperationType.extract => Icons.unarchive_outlined,
  OperationType.split => Icons.call_split_outlined,
  OperationType.merge => Icons.merge_type_outlined,
};

String _stateLabel(OperationJobState state) => switch (state) {
  OperationJobState.queued => 'Sırada',
  OperationJobState.waitingForResources => 'Kaynak bekliyor',
  OperationJobState.running => 'Çalışıyor',
  OperationJobState.cancelling => 'İptal ediliyor',
  OperationJobState.cancelled => 'İptal edildi',
  OperationJobState.completed => 'Tamamlandı',
  OperationJobState.failed => 'Hata',
};
