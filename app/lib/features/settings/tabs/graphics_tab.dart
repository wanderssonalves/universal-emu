part of '../settings_screen.dart';

extension _SettingsGraphicsTab on _SettingsScreenState {
  Widget _buildGraphicsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xl,
        Spacing.sm,
        Spacing.xl,
        Spacing.xxl,
      ),
      children: [
        const _EdenSectionHeader(title: 'Perfil de Desempenho (Mobile & PC)'),
        const SizedBox(height: Spacing.sm),
        _EdenDropdownRow<PerformanceProfileId>(
          label: 'Perfil Global:',
          value: _performanceProfile,
          items: [
            for (final spec in PerformanceProfiles.all.values)
              DropdownMenuItem(
                value: spec.id,
                child: Text(spec.label),
              ),
          ],
          onChanged: (v) async {
            if (v == null) return;
            final spec = PerformanceProfiles.specFor(v);
            final caps =
                _detectedHardware ?? await HardwareDetector.instance.detect();
            _updateState(() {
              _performanceProfile = v;
              _hardwareAccel = spec.hwAccel;
              _hwAccelN64Psp = spec.hwAccel;
              if (v != PerformanceProfileId.personalizado) {
                for (final c in _SettingsScreenState._res3dConsoles) {
                  final resolved = PerformanceProfiles.resolveForCore(
                    profile: v,
                    coreId: c.coreId,
                    capabilities: caps,
                  );
                  _coreResolutions[c.coreId] = resolved.scale;
                  NativeBridge.instance.setCoreResolution(
                    c.coreId,
                    resolved.scale,
                  );
                }
              }
              if (spec.preferredFilter != null) {
                _globalFilter = spec.preferredFilter!;
              }
            });
            NativeBridge.instance.setHwAccel(spec.hwAccel);
            LowResourceUiMode.evaluate(
              capabilities: caps,
              forceLowResourceProfile: spec.lowResourceUi,
            );
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.xs),
        Text(
          PerformanceProfiles.specFor(_performanceProfile).description,
          style: AppTypography.caption.copyWith(color: AppColors.textMuted),
        ),
        if (_detectedHardware != null) ...[
          const SizedBox(height: Spacing.md),
          Container(
            padding: const EdgeInsets.all(Spacing.md),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hardware Detectado — Perfil ${_detectedHardware!.classifyTier().label}',
                  style: AppTypography.body.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'CPU: ${_detectedHardware!.cpuCores} núcleos '
                  '(${_detectedHardware!.supportedAbis.isNotEmpty ? _detectedHardware!.supportedAbis.first : _detectedHardware!.platform}) • '
                  'RAM: ${(_detectedHardware!.totalRamMb / 1024).toStringAsFixed(1)} GB • '
                  'GPU: ${_detectedHardware!.hasVulkan ? 'Vulkan + ' : ''}GLES ${_detectedHardware!.glEsMajor}.${_detectedHardware!.glEsMinor}'
                  '${_detectedHardware!.calibrationScore != null ? ' • Calibração: ${_detectedHardware!.calibrationScore!.toStringAsFixed(0)}/100' : ''}',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.xs,
                  children: [
                    OutlinedButton.icon(
                      onPressed:
                          _recalibratingHardware ? null : _recalibrateHardware,
                      icon: const Icon(Icons.speed_rounded, size: 16),
                      label: Text(
                        _recalibratingHardware
                            ? 'Calibrando...'
                            : 'Recalibrar Hardware',
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _restoreAutomaticPerformanceDefaults,
                      icon: const Icon(Icons.restore_rounded, size: 16),
                      label: const Text('Restaurar Padrão Automático'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: Spacing.md),
        _EdenCheckRow(
          label: 'Painel de Desempenho ao Vivo (FPS, RAM e Térmico)',
          value: _showPerformanceHud,
          onChanged: (v) async {
            _updateState(() => _showPerformanceHud = v);
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.lg),
        const Divider(color: AppColors.borderSubtle),
        const SizedBox(height: Spacing.md),
        const _EdenSectionHeader(title: 'API Gráfica & Otimização'),
        const SizedBox(height: Spacing.md),
        _EdenDropdownRow<bool>(
          label: 'Backend Gráfico:',
          value: _hardwareAccel,
          items: const [
            DropdownMenuItem(
              value: true,
              child: Text('OpenGL 4.5 (Hardware)'),
            ),
            DropdownMenuItem(value: false, child: Text('Software (CPU)')),
          ],
          onChanged: (v) async {
            if (v == null) return;
            _updateState(() => _hardwareAccel = v);
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.sm),
        _EdenDropdownRow<bool>(
          label: 'Sincronização Vertical (VSync):',
          value: _vsyncEnabled,
          items: const [
            DropdownMenuItem(value: true, child: Text('Ativado (60 Hz)')),
            DropdownMenuItem(value: false, child: Text('Desativado')),
          ],
          onChanged: (v) async {
            if (v == null) return;
            _updateState(() => _vsyncEnabled = v);
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.lg),
        const Divider(color: AppColors.borderSubtle),
        const SizedBox(height: Spacing.md),
        const _EdenSectionHeader(title: 'Resolução Interna 3D por Console'),
        const SizedBox(height: Spacing.sm),
        for (final console in _SettingsScreenState._res3dConsoles) ...[
          _EdenDropdownRow<int>(
            label: '${console.label}:',
            value: (_coreResolutions[console.coreId] ?? 2).clamp(1, 3),
            items: const [
              DropdownMenuItem(value: 1, child: Text('1x Nativo')),
              DropdownMenuItem(value: 2, child: Text('2x HD')),
              DropdownMenuItem(value: 3, child: Text('3x Full HD')),
            ],
            onChanged: (v) async {
              if (v == null) return;
              _updateState(() => _coreResolutions[console.coreId] = v);
              NativeBridge.instance.setCoreResolution(console.coreId, v);
              await _saveSettings();
            },
          ),
          const SizedBox(height: Spacing.sm),
        ],
        const SizedBox(height: Spacing.sm),
        const Divider(color: AppColors.borderSubtle),
        const SizedBox(height: Spacing.md),
        const _EdenSectionHeader(title: 'Recursos & Melhorias'),
        const SizedBox(height: Spacing.sm),
        _EdenCheckRow(
          label: 'Aceleração por Hardware & Shader Cache',
          value: _hardwareAccel,
          onChanged: (v) async {
            _updateState(() => _hardwareAccel = v);
            await _saveSettings();
          },
        ),
        _EdenCheckRow(
          label: 'Exibir Moldura (Bezel) ao redor da tela',
          value: _showBezel,
          onChanged: (v) async {
            _updateState(() => _showBezel = v);
            await _saveSettings();
          },
        ),
        _EdenCheckRow(
          label: 'Auto Save / Quick Resume ao sair do jogo',
          value: _autoSaveLoad,
          onChanged: (v) async {
            _updateState(() => _autoSaveLoad = v);
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.md),
        _EdenDropdownRow<String>(
          label: 'Filtro de Escala:',
          value: _globalFilter,
          items: const [
            DropdownMenuItem(value: 'crisp', child: Text('Nítido (Nearest)')),
            DropdownMenuItem(
              value: 'crtScanlines',
              child: Text('CRT Scanlines'),
            ),
            DropdownMenuItem(value: 'lcdGrid', child: Text('LCD Grid')),
          ],
          onChanged: (v) async {
            if (v == null) return;
            _updateState(() => _globalFilter = v);
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.sm),
        _EdenDropdownRow<String>(
          label: 'Proporção da Tela (Aspect Ratio):',
          value: _globalAspect,
          items: const [
            DropdownMenuItem(
              value: 'widescreen',
              child: Text('16:9 (Tela Cheia)'),
            ),
            DropdownMenuItem(value: 'original', child: Text('4:3 (Original)')),
            DropdownMenuItem(
              value: 'pixelPerfect',
              child: Text('Pixel Perfect'),
            ),
          ],
          onChanged: (v) async {
            if (v == null) return;
            _updateState(() => _globalAspect = v);
            await _saveSettings();
          },
        ),
      ],
    );
  }
}
