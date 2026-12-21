import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/cloud/cloud_sync_service.dart';
import '../../../core/cloud/google_drive_auth.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';

/// Modal para configurar as credenciais OAuth 2.0 do Google Drive
/// (`cloud_sync_config.json`), aceitando colagem direta do JSON baixado do
/// Google Cloud Console ou preenchimento manual de Client ID / Client Secret.
class CloudDriveSetupDialog extends StatefulWidget {
  final CloudSyncService service;

  const CloudDriveSetupDialog({
    super.key,
    required this.service,
  });

  static Future<bool> show(
    BuildContext context, {
    required CloudSyncService service,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => CloudDriveSetupDialog(service: service),
    );
    return result == true;
  }

  @override
  State<CloudDriveSetupDialog> createState() => _CloudDriveSetupDialogState();
}

class _CloudDriveSetupDialogState extends State<CloudDriveSetupDialog> {
  final TextEditingController _clientIdCtrl = TextEditingController();
  final TextEditingController _clientSecretCtrl = TextEditingController();
  final TextEditingController _jsonCtrl = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _showJsonImport = false;
  String? _error;

  bool get _isAndroid => Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  Future<void> _loadCurrent() async {
    try {
      final cfg = await widget.service.loadOAuthConfig();
      if (!mounted) return;
      _clientIdCtrl.text =
          _isAndroid ? cfg.androidClientId : cfg.desktopClientId;
      if (!_isAndroid) {
        _clientSecretCtrl.text = cfg.desktopClientSecret;
      }
    } catch (_) {
      // Ignore load error and let user enter values manually.
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  void dispose() {
    _clientIdCtrl.dispose();
    _clientSecretCtrl.dispose();
    _jsonCtrl.dispose();
    super.dispose();
  }

  void _applyJsonPaste() {
    final parsed = GoogleDriveOAuthConfig.parseCredentialsJson(_jsonCtrl.text);
    if (parsed == null || parsed.clientId == null || parsed.clientId!.isEmpty) {
      setState(() {
        _error =
            'JSON inválido. Cole o conteúdo do arquivo client_secret_*.json baixado do Google Cloud Console.';
      });
      return;
    }
    _clientIdCtrl.text = parsed.clientId!;
    if (!_isAndroid &&
        parsed.clientSecret != null &&
        parsed.clientSecret!.isNotEmpty) {
      _clientSecretCtrl.text = parsed.clientSecret!;
    }
    setState(() {
      _error = null;
      _showJsonImport = false;
    });
  }

  Future<void> _openGoogleCloudConsole() async {
    const url = 'https://console.cloud.google.com/apis/credentials';
    try {
      if (Platform.isWindows) {
        await Process.start(
          'rundll32',
          <String>['url.dll,FileProtocolHandler', url],
        );
      } else if (Platform.isMacOS) {
        await Process.start('open', <String>[url]);
      } else if (Platform.isLinux) {
        await Process.start('xdg-open', <String>[url]);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Abra manualmente no navegador: $url';
      });
    }
  }

  Future<void> _save() async {
    final clientId = _clientIdCtrl.text.trim();
    final clientSecret = _clientSecretCtrl.text.trim();

    if (clientId.isEmpty) {
      setState(() {
        _error = 'Informe o Client ID OAuth 2.0 do Google Cloud.';
      });
      return;
    }
    if (!clientId.contains('.apps.googleusercontent.com')) {
      setState(() {
        _error =
            'O Client ID normalmente termina em .apps.googleusercontent.com. Verifique o valor copiado.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      if (_isAndroid) {
        await widget.service.saveOAuthConfig(androidClientId: clientId);
      } else {
        await widget.service.saveOAuthConfig(
          desktopClientId: clientId,
          desktopClientSecret: clientSecret,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Falha ao salvar configuração: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.mdAll,
        side: const BorderSide(color: AppColors.border),
      ),
      insetPadding: const EdgeInsets.all(Spacing.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Spacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.add_to_drive_rounded,
                    color: AppColors.accent,
                    size: 24,
                  ),
                  const SizedBox(width: Spacing.sm),
                  Expanded(
                    child: Text(
                      'Configurar Google Drive (OAuth)',
                      style: AppTypography.title.copyWith(
                        fontSize: 16,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(false),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(Spacing.md),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: Radii.smAll,
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Como obter seu Client ID gratuito (1 minuto):',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: Spacing.xs),
                    Text(
                      _isAndroid
                          ? '1. No Google Cloud Console, ative a Google Drive API.\n'
                              '2. Em Credenciais → Criar credenciais → ID do cliente OAuth → Android.\n'
                              '3. Cole o Client ID gerado abaixo.'
                          : '1. No Google Cloud Console, ative a Google Drive API.\n'
                              '2. Em Credenciais → Criar credenciais → ID do cliente OAuth → App para computador.\n'
                              '3. Baixe o JSON (ou copie Client ID + Client Secret) e cole abaixo.',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textMuted,
                        height: 1.45,
                      ),
                    ),
                    if (!_isAndroid) ...[
                      const SizedBox(height: Spacing.sm),
                      Wrap(
                        spacing: Spacing.sm,
                        runSpacing: Spacing.xs,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _openGoogleCloudConsole,
                            icon: const Icon(Icons.open_in_new_rounded, size: 15),
                            label: const Text('Abrir Google Cloud Console'),
                          ),
                          TextButton.icon(
                            onPressed: () => setState(
                              () => _showJsonImport = !_showJsonImport,
                            ),
                            icon: Icon(
                              _showJsonImport
                                  ? Icons.edit_note_rounded
                                  : Icons.data_object_rounded,
                              size: 16,
                            ),
                            label: Text(
                              _showJsonImport
                                  ? 'Preencher campos'
                                  : 'Colar JSON do Google Cloud',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: Spacing.md),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: Spacing.lg),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_showJsonImport) ...[
                TextField(
                  controller: _jsonCtrl,
                  minLines: 4,
                  maxLines: 7,
                  style: AppTypography.mono.copyWith(fontSize: 12),
                  decoration: InputDecoration(
                    labelText: 'Cole o conteúdo de client_secret_*.json',
                    hintText: '{"installed":{"client_id":"...","client_secret":"..."}}',
                    filled: true,
                    fillColor: AppColors.bg,
                    border: OutlineInputBorder(borderRadius: Radii.smAll),
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.onAccent,
                    ),
                    onPressed: _applyJsonPaste,
                    icon: const Icon(Icons.check_rounded, size: 16),
                    label: const Text('Extrair Client ID do JSON'),
                  ),
                ),
              ] else ...[
                TextField(
                  controller: _clientIdCtrl,
                  style: AppTypography.mono.copyWith(fontSize: 12.5),
                  decoration: InputDecoration(
                    labelText: _isAndroid
                        ? 'Google Drive Client ID (Android)'
                        : 'Google Drive Client ID (Desktop)',
                    hintText: '1234567890-abcdef.apps.googleusercontent.com',
                    filled: true,
                    fillColor: AppColors.bg,
                    border: OutlineInputBorder(borderRadius: Radii.smAll),
                  ),
                ),
                if (!_isAndroid) ...[
                  const SizedBox(height: Spacing.sm),
                  TextField(
                    controller: _clientSecretCtrl,
                    obscureText: true,
                    style: AppTypography.mono.copyWith(fontSize: 12.5),
                    decoration: InputDecoration(
                      labelText: 'Client Secret (Desktop — recomendado)',
                      hintText: 'GOCSPX-...',
                      helperText:
                          'O Google OAuth para "App para computador" exige o Client Secret na troca do token.',
                      helperMaxLines: 2,
                      filled: true,
                      fillColor: AppColors.bg,
                      border: OutlineInputBorder(borderRadius: Radii.smAll),
                    ),
                  ),
                ],
              ],
              if (_error != null) ...[
                const SizedBox(height: Spacing.sm),
                Text(
                  _error!,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: Spacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const Text('Cancelar'),
                  ),
                  const SizedBox(width: Spacing.sm),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.onAccent,
                    ),
                    onPressed: (_saving || _loading || _showJsonImport)
                        ? null
                        : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.onAccent,
                            ),
                          )
                        : const Icon(Icons.save_rounded, size: 16),
                    label: Text(_saving ? 'Salvando...' : 'Salvar e Conectar'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
