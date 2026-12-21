import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/bridge/native_bridge.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';

enum _LogFilterLevel { todos, info, warn, error }

/// Diálogo de visualização de logs nativos em tempo real com filtro por nível,
/// busca textual, cópia para área de transferência e gatilho de diagnóstico.
class LogViewerDialog extends StatefulWidget {
  final String Function()? logsLoader;
  final VoidCallback? onExportDiagnostic;

  const LogViewerDialog({
    super.key,
    this.logsLoader,
    this.onExportDiagnostic,
  });

  @override
  State<LogViewerDialog> createState() => _LogViewerDialogState();
}

class _LogViewerDialogState extends State<LogViewerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  _LogFilterLevel _level = _LogFilterLevel.todos;
  List<String> _allLines = const <String>[];

  @override
  void initState() {
    super.initState();
    _refreshLogs();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _refreshLogs() {
    final raw = widget.logsLoader != null
        ? widget.logsLoader!()
        : NativeBridge.instance.getRecentLogs();
    final lines = raw
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trimRight())
        .where((l) => l.isNotEmpty)
        .toList();
    setState(() {
      _allLines = lines;
    });
  }

  bool _matchesLevel(String line) {
    if (_level == _LogFilterLevel.todos) return true;
    final upper = line.toUpperCase();
    return switch (_level) {
      _LogFilterLevel.todos => true,
      _LogFilterLevel.info =>
        upper.contains('[INFO]') || upper.contains(' INFO '),
      _LogFilterLevel.warn =>
        upper.contains('[WARN]') ||
            upper.contains('[WARNING]') ||
            upper.contains(' WARN '),
      _LogFilterLevel.error =>
        upper.contains('[ERROR]') ||
            upper.contains('[ERR]') ||
            upper.contains(' ERROR '),
    };
  }

  List<String> get _filteredLines {
    final query = _searchCtrl.text.trim().toLowerCase();
    return _allLines.where((line) {
      if (!_matchesLevel(line)) return false;
      if (query.isNotEmpty && !line.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList();
  }

  Color _lineColor(String line) {
    final upper = line.toUpperCase();
    if (upper.contains('[ERROR]') || upper.contains(' ERROR ')) {
      return AppColors.danger;
    }
    if (upper.contains('[WARN]') || upper.contains(' WARN ')) {
      return AppColors.warning;
    }
    if (upper.contains('[INFO]') || upper.contains(' INFO ')) {
      return AppColors.info;
    }
    return AppColors.textSecondary;
  }

  @override
  Widget build(BuildContext context) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final filtered = _filteredLines;
    final screen = MediaQuery.sizeOf(context);
    final dialogWidth = (screen.width - 48).clamp(280.0, 680.0);
    final dialogHeight = (screen.height * 0.62).clamp(260.0, 480.0);

    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.mdAll,
        side: const BorderSide(color: AppColors.border),
      ),
      title: Row(
        children: [
          const Icon(Icons.terminal_rounded, color: AppColors.accent, size: 20),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Text(
              'Logs do Sistema',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.title.copyWith(color: AppColors.text),
            ),
          ),
          IconButton(
            tooltip: 'Atualizar logs',
            onPressed: _refreshLogs,
            icon: const Icon(
              Icons.refresh_rounded,
              size: 18,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: Spacing.xs,
              runSpacing: Spacing.xs,
              children: [
                _buildLevelChip(_LogFilterLevel.todos, 'TODOS'),
                _buildLevelChip(_LogFilterLevel.info, 'INFO'),
                _buildLevelChip(_LogFilterLevel.warn, 'WARN'),
                _buildLevelChip(_LogFilterLevel.error, 'ERROR'),
              ],
            ),
            const SizedBox(height: Spacing.sm),
            TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              style: AppTypography.body.copyWith(fontSize: 13),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Filtrar logs por texto...',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 16),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {});
                        },
                      ),
                filled: true,
                fillColor: AppColors.bg,
                border: OutlineInputBorder(
                  borderRadius: Radii.smAll,
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: Radii.smAll,
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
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
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          _allLines.isEmpty
                              ? 'Nenhum log registrado nesta sessão.'
                              : 'Nenhuma linha corresponde ao filtro atual.',
                          textAlign: TextAlign.center,
                          style: AppTypography.caption,
                        ),
                      )
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, index) {
                          final line = filtered[index];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 1.5),
                            child: SelectableText(
                              line,
                              style: AppTypography.mono.copyWith(
                                fontSize: 11.5,
                                color: _lineColor(line),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fechar'),
        ),
        OutlinedButton.icon(
          onPressed: filtered.isEmpty
              ? null
              : () async {
                  await Clipboard.setData(
                    ClipboardData(text: filtered.join('\n')),
                  );
                  messenger?.showSnackBar(
                    const SnackBar(
                      behavior: SnackBarBehavior.floating,
                      content: Text(
                        'Logs copiados para a área de transferência.',
                      ),
                    ),
                  );
                },
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: const Text('Copiar'),
        ),
        if (widget.onExportDiagnostic != null)
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.onAccent,
            ),
            onPressed: () {
              Navigator.of(context).pop();
              widget.onExportDiagnostic!();
            },
            icon: const Icon(Icons.bug_report_outlined, size: 16),
            label: const Text('Exportar diagnóstico'),
          ),
      ],
    );
  }

  Widget _buildLevelChip(_LogFilterLevel level, String label) {
    final selected = _level == level;
    return ChoiceChip(
      label: Text(
        label,
        style: AppTypography.mono.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: selected ? AppColors.onAccent : AppColors.textSecondary,
        ),
      ),
      selected: selected,
      selectedColor: AppColors.accent,
      backgroundColor: AppColors.surfaceAlt,
      side: BorderSide(
        color: selected ? AppColors.accent : AppColors.border,
      ),
      visualDensity: VisualDensity.compact,
      onSelected: (_) => setState(() => _level = level),
    );
  }
}
