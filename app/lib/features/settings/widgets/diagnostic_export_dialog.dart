import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/bridge/native_bridge.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';

class DiagnosticExportDialog extends StatelessWidget {
  final String report;

  const DiagnosticExportDialog({
    super.key,
    required this.report,
  });

  @override
  Widget build(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);
    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.mdAll,
        side: const BorderSide(color: AppColors.border),
      ),
      title: Row(
        children: [
          const Icon(Icons.bug_report_outlined, color: AppColors.accent),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Text(
              'Exportar diagnóstico (sanitizado)',
              style: AppTypography.title.copyWith(color: AppColors.text),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        height: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Prévia sem nome de usuário, caminhos pessoais, tokens ou chaves.',
              style: AppTypography.caption.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: Spacing.sm),
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(Spacing.md),
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: Radii.smAll,
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    report,
                    style: AppTypography.mono.copyWith(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: report));
            messenger.showSnackBar(
              const SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text(
                  'Diagnóstico sanitizado copiado para a área de transferência.',
                ),
              ),
            );
          },
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: const Text('Copiar'),
        ),
        FilledButton.icon(
          onPressed: () async {
            try {
              final ts = DateTime.now()
                  .toUtc()
                  .toIso8601String()
                  .replaceAll(':', '-')
                  .replaceAll('.', '-');
              final fileName = 'universal_emu_diagnostico_$ts.txt';
              final outFile = File(
                '${NativeBridge.instance.dataRootDir}${Platform.pathSeparator}$fileName',
              );
              await outFile.writeAsString(report, flush: true);
              if (context.mounted) {
                Navigator.pop(context);
              }
              messenger.showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text('Diagnóstico salvo como $fileName.'),
                ),
              );
            } catch (e) {
              messenger.showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text('Falha ao salvar diagnóstico: $e'),
                ),
              );
            }
          },
          icon: const Icon(Icons.save_alt_rounded, size: 16),
          label: const Text('Salvar .txt'),
        ),
      ],
    );
  }
}
