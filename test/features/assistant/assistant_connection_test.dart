import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/llama_server.dart';
import 'package:fir_file_manager/core/ai/local_model_service.dart';
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/assistant/assistant_connection.dart';
import 'package:fir_file_manager/features/assistant/assistant_connection_cards.dart';
import 'package:fir_file_manager/features/assistant/assistant_context.dart';
import 'package:fir_file_manager/features/assistant/assistant_controller.dart';
import 'package:fir_file_manager/features/assistant/assistant_planner.dart';
import 'package:fir_file_manager/features/assistant/assistant_tools.dart';
import 'package:fir_file_manager/features/connections/network_scanner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _ScriptedModel extends LocalModelService {
  _ScriptedModel()
    : super(
        config: () async =>
            const LlamaServerConfig(serverPath: '', modelPath: ''),
      );

  final List<AiReply> replies = [];

  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
    bool thinking = false,
  }) async => replies.removeAt(0);
}

AiReply _call(String name, [Map<String, Object?> arguments = const {}]) =>
    AiReply(
      text: '',
      toolCalls: [AiToolCall(id: 'c', name: name, arguments: arguments)],
    );

void main() {
  group('connection from the model', () {
    ConnectionProfile draft(Map<String, Object?> arguments) =>
        (parseAssistantConnection(arguments) as ValidConnection).draft;

    test('an SMB address with a share', () {
      final profile = draft({
        'type': 'smb',
        'address': 'smb://nas.local/belgeler',
        'username': 'melih',
      });
      expect(
        (
          profile.type,
          profile.host,
          profile.effectivePort,
          profile.username,
          profile.defaultPath,
        ),
        (ConnectionType.smb, 'nas.local', 445, 'melih', '/belgeler'),
      );
    });

    test('a Windows share path means SMB', () {
      final profile = draft({'address': r'\\SUNUCU\Ortak'});
      expect(
        (profile.type, profile.host, profile.defaultPath),
        (ConnectionType.smb, 'SUNUCU', '/Ortak'),
      );
    });

    test('a WebDAV URL keeps its port and path', () {
      final profile = draft({
        'type': 'webdav',
        'address': 'https://bulut.ornek.com:8443/remote.php/dav',
      });
      expect(
        (profile.host, profile.port, profile.defaultPath),
        ('bulut.ornek.com', 8443, '/remote.php/dav'),
      );
      expect(draft({'address': 'http://192.168.1.5/dav'}).port, 80);
    });

    test('a password written into the address is dropped', () {
      final profile = draft({
        'type': 'sftp',
        'address': 'melih:gizli@10.0.0.2:2222',
      });
      expect(
        (profile.username, profile.host, profile.port),
        ('melih', '10.0.0.2', 2222),
      );
      expect(profile.toString(), isNot(contains('gizli')));
    });

    test('Turkish and loose type names', () {
      expect(draft({'type': 'SSH', 'address': 'h'}).type, ConnectionType.sftp);
      expect(
        draft({'type': 'Windows paylaşımı', 'address': 'h'}).type,
        ConnectionType.smb,
      );
      expect(draft({'type': 'Google Drive'}).type, ConnectionType.gdrive);
      expect(draft({'type': 'Google Drive'}).host, isNull);
    });

    test('what cannot be used is reported', () {
      for (final (arguments, problem) in [
        (<String, Object?>{'address': 'nas'}, ConnectionProblem.unknownType),
        (<String, Object?>{'type': 'ftp'}, ConnectionProblem.missingAddress),
        (
          <String, Object?>{'type': 'ftp', 'address': 'a b'},
          ConnectionProblem.missingAddress,
        ),
        (
          <String, Object?>{'type': 'ftp', 'address': 'h', 'port': 70000},
          ConnectionProblem.invalidPort,
        ),
        (
          <String, Object?>{'type': 'ftp', 'address': 'h', 'port': 'yirmi'},
          ConnectionProblem.invalidPort,
        ),
      ]) {
        expect(
          (parseAssistantConnection(arguments) as InvalidConnection).problem,
          problem,
          reason: '$arguments',
        );
      }
    });

    test('a scanned server becomes a draft of its kind', () {
      final profile = draftFromService(
        DiscoveredService(
          name: 'SMB at 192.168.1.9',
          host: '192.168.1.9',
          port: 445,
          type: 'SMB',
        ),
      );
      expect((profile.type, profile.host), (ConnectionType.smb, '192.168.1.9'));
    });
  });

  group('planner and controller', () {
    late Directory home;
    late ProviderContainer container;
    late _ScriptedModel model;
    final saved = ConnectionProfile(
      type: ConnectionType.smb,
      name: 'NAS',
      host: 'nas.local',
      username: 'melih',
    );
    var scans = 0;

    AssistantController controller() =>
        container.read(assistantControllerProvider.notifier);
    List<AssistantItem> items() =>
        container.read(assistantControllerProvider).items;

    setUp(() {
      home = Directory.systemTemp.createTempSync('fir-assistant-conn-');
      final local = LocalProvider(homePathOverride: home.path);
      model = _ScriptedModel();
      scans = 0;
      container = ProviderContainer(
        overrides: [
          localModelServiceProvider.overrideWithValue(model),
          assistantContextProvider.overrideWithValue(
            () async => AssistantContext(
              active: AssistantPanel(provider: local, path: home.path),
              local: local,
              connections: [saved],
            ),
          ),
          assistantRefreshPanelsProvider.overrideWithValue(() async {}),
          assistantNetworkScanProvider.overrideWithValue(() async {
            scans++;
            return [
              DiscoveredService(
                name: 'SFTP at 192.168.1.20',
                host: '192.168.1.20',
                port: 22,
                type: 'SFTP',
              ),
            ];
          }),
        ],
      );
    });

    tearDown(() {
      container.dispose();
      home.deleteSync(recursive: true);
    });

    test('a connection already saved is not offered again', () async {
      model.replies
        ..add(
          _call(AssistantTools.prepareConnection, {
            'type': 'smb',
            'address': 'NAS.local',
            'username': 'Melih',
          }),
        )
        ..add(
          _call(AssistantTools.prepareConnection, {
            'type': 'smb',
            'address': 'nas.local',
            'username': 'misafir',
          }),
        );

      await controller().send('nas a bağlan');
      await controller().send('nas a misafir olarak bağlan');

      final refusal = (items()[1] as AssistantRefusalItem).refusal;
      expect(refusal.reason, AssistantRefusalReason.connectionExists);
      expect(refusal.detail, 'NAS');
      expect(
        (items().last as AssistantProposalItem).proposal,
        isA<ConnectionDraftProposal>(),
      );
    });

    test('a draft is finished in the form, not by approve', () async {
      model.replies.add(
        _call(AssistantTools.prepareConnection, {
          'type': 'ftp',
          'address': 'ftp.ornek.com',
        }),
      );
      await controller().send('ftp ekle');
      final id = items().last.id;

      await controller().approve(id);
      expect(
        (items().last as AssistantProposalItem).status,
        ProposalStatus.pending,
      );

      controller().connectionFormClosed(id, saved: false);
      expect(
        (items().last as AssistantProposalItem).status,
        ProposalStatus.declined,
      );
    });

    test('the network is scanned only after approval', () async {
      model.replies
        ..add(_call(AssistantTools.scanNetwork))
        ..add(_call(AssistantTools.listConnections))
        // After a lookup the model gets one more turn.
        ..add(const AiReply(text: 'Bir bağlantın var.', toolCalls: []));
      await controller().send('ağdaki sunucuları bul');
      expect(scans, 0);

      await controller().approve(items().last.id);

      expect(scans, 1);
      final result = items().last as AssistantScanResultItem;
      expect(result.services.single.host, '192.168.1.20');

      await controller().send('bağlantılarım');
      expect(
        items().whereType<AssistantConnectionListItem>().single.connections,
        [saved],
      );
    });
  });
}
