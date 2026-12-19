import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/ai/ai_exception.dart';
import '../../core/ai/custom_service.dart';
import '../../core/ai/custom_service_client.dart';
import '../../core/ai/custom_service_store.dart';
import '../../l10n/generated/app_localizations.dart';
import '../assistant/assistant_panel.dart' show errorText;

/// Makes the client the form asks with; replaced in tests.
final customServiceClientProvider =
    Provider<CustomServiceClient Function(Uri address, String? key)>(
      (ref) =>
          (address, key) => CustomServiceClient(address: address, key: key),
    );

/// Adds or changes a service that speaks the OpenAI format.
class CustomServiceDialog extends ConsumerStatefulWidget {
  const CustomServiceDialog({super.key, this.service});

  /// The service to change; null adds one.
  final CustomService? service;

  static Future<void> show(BuildContext context, {CustomService? service}) =>
      showDialog<void>(
        context: context,
        builder: (context) => CustomServiceDialog(service: service),
      );

  @override
  ConsumerState<CustomServiceDialog> createState() =>
      _CustomServiceDialogState();
}

class _CustomServiceDialogState extends ConsumerState<CustomServiceDialog> {
  late final _name = TextEditingController(text: widget.service?.name);
  late final _address = TextEditingController(
    text: widget.service?.address.toString(),
  );
  final _key = TextEditingController();
  late final _model = TextEditingController(text: widget.service?.model);
  final _modelFocus = FocusNode();
  ServiceTemplate? _template;

  List<OfferedModel> _models = const [];
  var _freeOnly = false;
  String? _status;
  CustomServiceClient? _client;
  var _busy = false;

  /// What the last trial found, and what exactly it tried.
  ServiceTrial? _trial;
  (Uri, String)? _tried;

  @override
  void initState() {
    super.initState();
    final service = widget.service;
    if (service?.canUseTools case final canUseTools?) {
      _trial = ServiceTrial(
        canUseTools: canUseTools,
        refusedFields: service!.refusedFields,
      );
      _tried = (service.address, service.model);
    }
  }

  @override
  void dispose() {
    _client?.close();
    _name.dispose();
    _address.dispose();
    _key.dispose();
    _model.dispose();
    _modelFocus.dispose();
    super.dispose();
  }

  ServiceAddress get _parsed => ServiceAddress.parse(_address.text);

  String? _addressError(AppLocalizations l10n) => _address.text.trim().isEmpty
      ? null
      : switch (_parsed.problem) {
          null => null,
          AddressProblem.invalid => l10n.assistantServiceAddressInvalid,
          AddressProblem.containsSecret => l10n.assistantServiceAddressSecret,
          AddressProblem.notEncrypted => l10n.assistantServiceAddressPlain,
        };

  String? _keyError(AppLocalizations l10n) {
    final key = _key.text.trim();
    if (key.isEmpty) return null;
    if (!isUsableKey(key)) return l10n.assistantServiceKeyInvalid;
    final address = _parsed.uri;
    return address == null || mayReceiveKey(address)
        ? null
        : l10n.assistantServiceKeyPlain;
  }

  void _useTemplate(ServiceTemplate? template) => setState(() {
    _template = template;
    _models = const [];
    if (template == null) return;
    _name.text = template.label;
    _address.text = template.address;
    _model.text = template.model ?? '';
  });

  /// Runs [work] with the address and key in the form.
  Future<void> _ask(
    Future<String> Function(CustomServiceClient client, Uri address) work,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final address = _parsed.uri!;
    final typed = _key.text.trim();
    final saved = widget.service;
    setState(() {
      _busy = true;
      _status = l10n.assistantServiceAsking;
    });
    final client = ref.read(customServiceClientProvider)(
      address,
      typed.isNotEmpty
          ? typed
          : saved == null
          ? null
          : await ref
                .read(customServicesProvider.notifier)
                .keyFor(
                  CustomService(
                    id: saved.id,
                    name: saved.name,
                    address: address,
                    model: saved.model,
                  ),
                ),
    );
    if (!mounted) return client.close();
    _client = client;
    String status;
    try {
      status = await work(client, address);
    } on AiException catch (error) {
      status = _errorText(l10n, error);
    } finally {
      client.close();
    }
    if (!mounted) return;
    setState(() {
      _client = null;
      _busy = false;
      _status = status;
    });
  }

  Future<void> _getModels() => _ask((client, _) async {
    final l10n = AppLocalizations.of(context)!;
    final models = await client.models();
    _models = models ?? const [];
    _freeOnly = false;
    if (_models.isEmpty) return l10n.assistantServiceNoList;
    final found = l10n.assistantServiceModelsFound(_models.length);
    return _models.any((m) => m.isFree != null)
        ? found
        : '$found ${l10n.assistantServiceNoPrices}';
  });

  Future<void> _try() => _ask((client, address) async {
    final l10n = AppLocalizations.of(context)!;
    final model = _model.text.trim();
    final trial = await client.tryModel(model);
    _trial = trial;
    _tried = (address, model);
    return trial.canUseTools
        ? l10n.assistantServiceWorks
        : l10n.assistantServiceWorksNoTools;
  });

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    final address = _parsed.uri!;
    final model = _model.text.trim();
    final trial = _tried == (address, model) ? _trial : null;
    final key = _key.text.trim();
    final kept = await ref
        .read(customServicesProvider.notifier)
        .save(
          CustomService(
            id:
                widget.service?.id ??
                DateTime.now().microsecondsSinceEpoch.toRadixString(36),
            name: _name.text.trim(),
            address: address,
            model: model,
            canUseTools: trial?.canUseTools,
            refusedFields: trial?.refusedFields ?? const {},
          ),
          key: key.isEmpty ? null : key,
        );
    if (!kept) {
      messenger?.showSnackBar(
        SnackBar(content: Text(l10n.assistantServiceKeySession)),
      );
    }
    if (mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final address = _parsed.uri;
    final sound = address != null && _keyError(l10n) == null;
    final hasModel = _model.text.trim().isNotEmpty;
    final keyPage = _template?.keyPage;
    void changed(String _) => setState(() {});

    return AlertDialog(
      title: Text(
        widget.service == null
            ? l10n.assistantServiceAdd
            : l10n.assistantServiceEdit,
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if (widget.service == null)
                DropdownButtonFormField<ServiceTemplate?>(
                  key: const ValueKey('service-template'),
                  initialValue: _template,
                  decoration: InputDecoration(
                    labelText: l10n.assistantServiceTemplate,
                  ),
                  items: [
                    for (final template in ServiceTemplate.values)
                      DropdownMenuItem(
                        value: template,
                        child: Text(template.label),
                      ),
                    DropdownMenuItem(
                      child: Text(l10n.assistantServiceTemplateOther),
                    ),
                  ],
                  onChanged: _busy ? null : _useTemplate,
                ),
              TextField(
                key: const ValueKey('service-name'),
                controller: _name,
                onChanged: changed,
                decoration: InputDecoration(
                  labelText: l10n.assistantServiceName,
                ),
              ),
              TextField(
                key: const ValueKey('service-address'),
                controller: _address,
                enabled: !_busy,
                onChanged: changed,
                decoration: InputDecoration(
                  labelText: l10n.assistantServiceAddress,
                  hintText: 'https://…/v1',
                  helperText: address == null
                      ? null
                      : l10n.assistantServiceAddressUsed('$address'),
                  helperMaxLines: 2,
                  errorText: _addressError(l10n),
                  errorMaxLines: 3,
                ),
              ),
              TextField(
                key: const ValueKey('service-key'),
                controller: _key,
                enabled: !_busy,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                onChanged: changed,
                decoration: InputDecoration(
                  labelText: l10n.assistantServiceKey,
                  helperText: widget.service == null
                      ? null
                      : l10n.assistantServiceKeyKept,
                  helperMaxLines: 3,
                  errorText: _keyError(l10n),
                  errorMaxLines: 3,
                ),
              ),
              if (keyPage != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: () => unawaited(launchUrl(Uri.parse(keyPage))),
                    child: Text(l10n.assistantServiceKeyPage),
                  ),
                ),
              _modelField(l10n, changed),
              if (_models.any((model) => model.isFree != null))
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(l10n.assistantServiceFreeOnly),
                  value: _freeOnly,
                  onChanged: (value) => setState(() => _freeOnly = value!),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    key: const ValueKey('service-models'),
                    onPressed: sound && !_busy
                        ? () => unawaited(_getModels())
                        : null,
                    child: Text(l10n.assistantServiceGetModels),
                  ),
                  OutlinedButton(
                    key: const ValueKey('service-try'),
                    onPressed: sound && hasModel && !_busy
                        ? () => unawaited(_try())
                        : null,
                    child: Text(l10n.assistantServiceTry),
                  ),
                ],
              ),
              if (_status case final status?)
                Text(status, key: const ValueKey('service-status')),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('service-save'),
          onPressed: sound && hasModel && !_busy && _name.text.trim().isNotEmpty
              ? () => unawaited(_save())
              : null,
          child: Text(MaterialLocalizations.of(context).saveButtonLabel),
        ),
      ],
    );
  }

  /// The service's models to pick from; any other name can be typed too.
  Widget _modelField(AppLocalizations l10n, ValueChanged<String> changed) =>
      RawAutocomplete<String>(
        textEditingController: _model,
        focusNode: _modelFocus,
        onSelected: changed,
        optionsBuilder: (value) {
          final typed = value.text.trim().toLowerCase();
          return [
            for (final model in _models)
              if (!_freeOnly || (model.isFree ?? false))
                if (model.id.toLowerCase().contains(typed)) model.id,
          ];
        },
        fieldViewBuilder: (context, controller, focus, submit) => TextField(
          key: const ValueKey('service-model'),
          controller: controller,
          focusNode: focus,
          enabled: !_busy,
          onChanged: changed,
          decoration: InputDecoration(
            labelText: l10n.assistantServiceModel,
            helperText: l10n.assistantServiceModelHint,
            helperMaxLines: 2,
          ),
        ),
        optionsViewBuilder: (context, select, options) => Align(
          alignment: AlignmentDirectional.topStart,
          child: Material(
            elevation: 4,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460, maxHeight: 240),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, index) {
                  final id = options.elementAt(index);
                  return ListTile(
                    dense: true,
                    title: Text(id),
                    onTap: () => select(id),
                  );
                },
              ),
            ),
          ),
        ),
      );
}

String _errorText(AppLocalizations l10n, AiException error) =>
    switch (error.code) {
      AiErrorCode.unreachable => l10n.assistantServiceUnreachable,
      AiErrorCode.modelRemoved => l10n.assistantServiceNotFound,
      AiErrorCode.rateLimited when error.retryAfter != null =>
        l10n.assistantErrorRateLimitedWait(error.retryAfter!.inSeconds),
      final code => errorText(l10n, code),
    };
